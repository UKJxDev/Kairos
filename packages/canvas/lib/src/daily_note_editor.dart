import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show DeviceGestureSettings;
import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'canvas_chrome.dart';
import 'canvas_style.dart';
import 'daily_note_controller.dart';
import 'element_painter.dart';

/// What the current one-finger drag is doing.
enum _Op {
  none,
  pan,
  pinch,
  create,
  draw,
  move,
  resize,
  rotate,
  marquee,
  erase,
}

/// The Daily Note canvas editor: an endless surface to pan and zoom, with
/// tools to draw, write, and arrange elements.
///
/// With no tool chosen (the default; tapping the chosen tool again puts it
/// down) one finger moves around the canvas and taps select. Two fingers
/// always pan and pinch-zoom.
///
/// [compact] is the home page card's version, with a small tool set (select,
/// draw, text, eraser); otherwise it's the full-screen editor with every tool,
/// the style panel, and its menu.
class DailyNoteEditor extends StatefulWidget {
  const DailyNoteEditor({
    super.key,
    required this.controller,
    this.compact = false,
    this.pickImage,
    this.onClose,
    this.onTouchHeld,
  });

  final DailyNoteController controller;
  final bool compact;

  /// Lets the user pick an image and returns its stored path, or null if
  /// they cancelled. Without it, the image tool isn't offered.
  final Future<String?> Function()? pickImage;

  /// Called by the menu's Close item (full-screen only).
  final VoidCallback? onClose;

  /// Told `true` when a touch belongs to the canvas — a tool is chosen, it
  /// lands on the selection, or two fingers are down — and `false` once all
  /// fingers lift; e.g. so a scrolling page around the editor holds still.
  /// Other touches (one finger, no tool) are left for the page to scroll.
  final ValueChanged<bool>? onTouchHeld;

  /// The tools the compact editor offers.
  static const compactTools = [
    CanvasTool.select,
    CanvasTool.pencil,
    CanvasTool.text,
    CanvasTool.eraser,
  ];

  static const surfaceKey = ValueKey('daily-note-surface');
  static const textEditorKey = ValueKey('daily-note-text-editor');
  static const undoTooltip = 'Undo';
  static const redoTooltip = 'Redo';
  static const menuTooltip = 'Menu';
  static const styleTooltip = 'Style';
  static const keepToolTooltip = 'Keep the tool selected';
  static const zoomTooltip = 'Zoom';
  static const duplicateTooltip = 'Duplicate';
  static const deleteTooltip = 'Delete';
  static const frontTooltip = 'Bring to front';
  static const backTooltip = 'Send to back';
  static const lockTooltip = 'Lock';
  static const unlockTooltip = 'Unlock';

  /// Smallest and largest zoom.
  static const minZoom = 0.1;

  /// Least zoom for showing everything at once; a canvas more spread out
  /// than that shows its largest group of elements that fits instead.
  static const minFitZoom = 0.25;
  static const maxZoom = 8.0;

  @override
  State<DailyNoteEditor> createState() => DailyNoteEditorState();
}

class DailyNoteEditorState extends State<DailyNoteEditor> {
  DailyNoteController get _controller => widget.controller;
  CanvasState get _canvas => _controller.canvas;

  // Viewport: the canvas point at the screen's top-left, and the zoom.
  Offset _scroll = Offset.zero;
  double _zoom = 1;
  bool _viewportSet = false;
  Size _size = Size.zero;

  /// The viewport: canvas point at the top-left of the view, and the zoom.
  (Offset, double) get viewport => (_scroll, _zoom);

  /// The chosen tool, or null to move around: one finger then pans the
  /// canvas, and taps select (a selected element can still be dragged,
  /// resized, and rotated).
  CanvasTool? _tool;
  bool _keepTool = false;
  CanvasTool? get tool => _tool;

  Set<String> _selected = {};
  Set<String> get selection => _selected;

  // The drag in progress.
  _Op _op = _Op.none;
  CanvasState _before = CanvasState.empty;
  CanvasPoint _start = CanvasPoint.zero;
  Map<String, CanvasElement> _base = {};
  String? _creating;
  BoxCorner? _corner;
  CanvasPoint _cornerOffset = CanvasPoint.zero;
  CanvasPoint _pivot = CanvasPoint.zero;
  CanvasRect? _marquee;
  Set<String> _erasing = {};

  /// Whether one-finger drags are left to the scrolling page around the
  /// editor: in an embedded editor with no tool chosen and nothing selected
  /// (two fingers still zoom, and pan once zooming starts).
  bool get _leavesOneFingerToPage =>
      widget.onTouchHeld != null &&
      _tool == null &&
      _selected.isEmpty &&
      _editing == null;

  /// [child] with gesture settings that, when [_leavesOneFingerToPage],
  /// keep the canvas from ever taking a one-finger drag: the page's scroll
  /// wins it even when a quick swipe's first movement is a long one.
  Widget _gestureSettings(BuildContext context, Widget child) {
    if (!_leavesOneFingerToPage) return child;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        gestureSettings: const DeviceGestureSettings(touchSlop: 100000),
      ),
      child: child,
    );
  }

  /// Whether the current touch was claimed through [DailyNoteEditor.onTouchHeld].
  bool _holdingTouch = false;

  /// Whether a touch at [local] (with [_pointers] fingers down) is the
  /// canvas's to handle, rather than a scroll of the page around it.
  bool _ownsTouch(Offset local) {
    if (_pointers >= 2 || _tool != null || _editing != null) return true;
    if (_handleAt(local) != null) return true;
    final hit = elementAt(_canvas.elements, _toCanvas(local), _tolerance);
    return hit != null && _selected.contains(hit.id) && !hit.locked;
  }

  void _pointerLifted() {
    _pointers = math.max(0, _pointers - 1);
    if (_pointers == 0 && _holdingTouch) {
      _holdingTouch = false;
      widget.onTouchHeld?.call(false);
    }
  }

  /// Where the first finger of the current touch went down. A drag is only
  /// recognised once the finger has moved a little, and should start here,
  /// not where it was recognised.
  Offset? _down;
  int _pointers = 0;
  double _pinchZoom = 1;
  double _pinchScale = 1;
  Offset _pinchFocus = Offset.zero;

  // Text being edited.
  String? _editing;
  CanvasState _editBefore = CanvasState.empty;
  final _text = TextEditingController();
  final _textFocus = FocusNode();

  final _images = <String, ui.Image?>{};

  /// Failed loads so far, by path, and the pending retries (see [_load]).
  final _imageTries = <String, int>{};
  final _imageRetries = <Timer>{};

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
    _textFocus.addListener(() {
      if (!_textFocus.hasFocus) _finishEditing();
    });
  }

  @override
  void didUpdateWidget(DailyNoteEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_changed);
      widget.controller.addListener(_changed);
      _selected = {};
      _editing = null;
      _viewportSet = false;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _text.dispose();
    _textFocus.dispose();
    for (final image in _images.values) {
      image?.dispose();
    }
    for (final retry in _imageRetries) {
      retry.cancel();
    }
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {
      // Forget selected elements that are gone (e.g. after undo).
      _selected = {
        for (final id in _selected)
          if (_canvas.byId(id) != null) id,
      };
    });
  }

  // Coordinates.

  CanvasPoint _toCanvas(Offset local) =>
      CanvasPoint(local.dx / _zoom + _scroll.dx, local.dy / _zoom + _scroll.dy);

  Offset _toScreen(CanvasPoint point) =>
      Offset((point.x - _scroll.dx) * _zoom, (point.y - _scroll.dy) * _zoom);

  /// How near (in canvas units) a touch must be to hit something.
  double get _tolerance => 12 / _zoom;

  /// Shows all of the canvas (at most at full size, at least at
  /// [DailyNoteEditor.minFitZoom]), or its origin when it's empty.
  void fitToContent() {
    final bounds = boundsOf(_canvas.elements);
    if (bounds == null || _size.isEmpty) {
      _zoom = 1;
      _scroll = const Offset(-24, -24);
      return;
    }
    const margin = 24.0;
    // Clear of the tool bars.
    final top = widget.compact ? 0.0 : 64.0;
    final bottom = widget.compact ? 52.0 : 64.0;
    final area = Rect.fromLTRB(
      margin,
      top + margin,
      _size.width - margin,
      _size.height - bottom - margin,
    );
    double fitOf(CanvasRect box) => [
      1.0,
      area.width / math.max(box.width, 1),
      area.height / math.max(box.height, 1),
    ].reduce(math.min);
    bool legible(CanvasRect box) => fitOf(box) >= DailyNoteEditor.minFitZoom;

    // Too spread out to show legibly: show the largest group of elements
    // that is (the newest such group on a tie).
    var shown = bounds;
    if (!legible(bounds)) {
      var most = 0;
      for (final seed in _canvas.elements.reversed) {
        var group = elementBounds(seed);
        var count = 1;
        for (final other in _canvas.elements.reversed) {
          if (identical(other, seed)) continue;
          final grown = group.union(elementBounds(other));
          if (legible(grown)) {
            group = grown;
            count++;
          }
        }
        if (count > most) {
          most = count;
          shown = group;
        }
      }
    }
    _zoom = math.max(fitOf(shown), DailyNoteEditor.minFitZoom);
    final center = shown.center;
    _scroll = Offset(
      center.x - area.center.dx / _zoom,
      center.y - area.center.dy / _zoom,
    );
  }

  /// Shows all of the canvas again, e.g. after it was edited elsewhere.
  void refit() {
    if (!mounted) return;
    setState(() {
      _selected = {};
      fitToContent();
    });
  }

  void _resetZoom() => setState(() {
    final center = _toCanvas(_size.center(Offset.zero));
    _zoom = 1;
    _scroll = Offset(center.x - _size.width / 2, center.y - _size.height / 2);
  });

  // Tools.

  Future<void> _chooseTool(CanvasTool tool) async {
    _finishEditing();
    if (tool == CanvasTool.image) {
      await _insertImage();
      return;
    }
    setState(() {
      // Choosing the current tool again puts it down.
      _tool = _tool == tool ? null : tool;
      if (_tool != null && _tool != CanvasTool.select) _selected = {};
    });
  }

  void _toolDone() {
    if (!_keepTool) _tool = null;
  }

  CanvasElement _newElement(ElementType type, CanvasPoint at) =>
      _controller.style.applyTo(
        CanvasElement(
          id: _canvas.nextId(),
          type: type,
          x: at.x,
          y: at.y,
          seed: _controller.newSeed(),
        ),
      );

  // Gestures.

  void _onScaleStart(ScaleStartDetails details) {
    if (!_controller.loaded) return;
    _finishEditing();
    if (details.pointerCount >= 2) {
      _startPinch(details.localFocalPoint, 1);
    } else {
      final down = _down ?? details.localFocalPoint;
      _startDrag(down);
      // Panning catches up with the finger's movement so far.
      if (_op == _Op.pan) {
        setState(() => _scroll -= (details.localFocalPoint - down) / _zoom);
      }
    }
  }

  void _startPinch(Offset focus, double scale) {
    setState(() {
      _op = _Op.pinch;
      _pinchZoom = _zoom;
      _pinchScale = scale;
      _pinchFocus = Offset(
        focus.dx / _zoom + _scroll.dx,
        focus.dy / _zoom + _scroll.dy,
      );
      _marquee = null;
      _erasing = {};
    });
  }

  void _startDrag(Offset local) {
    final point = _toCanvas(local);
    _start = point;
    _before = _canvas;
    _op = _Op.none;
    final creates = _tool?.creates;
    if (_tool == null) {
      _startMoveAround(local, point);
    } else if (_tool == CanvasTool.select) {
      _startSelectDrag(local, point);
    } else if (creates != null) {
      var element = _newElement(creates, point);
      if (element.hasPoints) {
        element = element.copyWith(
          points: const [CanvasPoint.zero, CanvasPoint.zero],
        );
      }
      _creating = element.id;
      _op = _Op.create;
      _controller.preview(_canvas.withElement(element));
    } else if (_tool == CanvasTool.pencil) {
      final stroke = _newElement(
        ElementType.freedraw,
        point,
      ).copyWith(points: const [CanvasPoint.zero]);
      _creating = stroke.id;
      _op = _Op.draw;
      _controller.preview(_canvas.withElement(stroke));
    } else if (_tool == CanvasTool.eraser) {
      _op = _Op.erase;
      _erasing = {};
      _eraseAt(point);
    } else {
      // The text tool: a drag just moves the canvas.
      _op = _Op.pan;
    }
    setState(() {});
  }

  /// Without a tool: drags on the selection (or its handles) change it;
  /// anywhere else they move the canvas.
  void _startMoveAround(Offset local, CanvasPoint point) {
    final hit = elementAt(_canvas.elements, point, _tolerance);
    final onSelection =
        _handleAt(local) != null ||
        (hit != null && _selected.contains(hit.id) && !hit.locked);
    if (onSelection) {
      _startSelectDrag(local, point);
    } else {
      _op = _Op.pan;
    }
  }

  void _startSelectDrag(Offset local, CanvasPoint point) {
    final handle = _handleAt(local);
    if (handle != null) {
      final selected = _selectedElements;
      _base = {for (final e in selected) e.id: e};
      if (handle.$1 == null) {
        _op = _Op.rotate;
        _pivot = selected.length == 1
            ? selected.single.center
            : boundsOf(selected)!.center;
      } else {
        _op = _Op.resize;
        _corner = handle.$1;
        _cornerOffset = handle.$2 - point;
        if (selected.length > 1) {
          // Several: scale about the opposite corner of their bounds.
          final corners = _boxCorners(boundsOf(selected)!);
          _pivot = corners[(handle.$1!.index + 2) % 4];
          _start = handle.$2;
        }
      }
      return;
    }
    final hit = elementAt(_canvas.elements, point, _tolerance);
    if (hit == null) {
      _op = _Op.marquee;
      _selected = {};
      _marquee = CanvasRect.fromPoints(point, point);
      return;
    }
    if (!_selected.contains(hit.id)) _selected = {hit.id};
    final selected = _selectedElements;
    if (selected.any((e) => e.locked)) return;
    _op = _Op.move;
    _base = {for (final e in selected) e.id: e};
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    if (_op == _Op.none && details.pointerCount < 2) return;
    if (details.pointerCount >= 2 && _op != _Op.pinch) {
      // A second finger: the gesture becomes pan and zoom.
      _cancelDrag();
      _startPinch(details.localFocalPoint, details.scale);
    }
    final local = details.localFocalPoint;
    switch (_op) {
      case _Op.pinch:
        setState(() {
          _zoom = (_pinchZoom * details.scale / _pinchScale).clamp(
            DailyNoteEditor.minZoom,
            DailyNoteEditor.maxZoom,
          );
          _scroll = _pinchFocus - local / _zoom;
        });
      case _Op.pan:
        setState(() => _scroll -= details.focalPointDelta / _zoom);
      default:
        _updateDrag(_toCanvas(local));
    }
  }

  void _updateDrag(CanvasPoint point) {
    switch (_op) {
      case _Op.move:
        final delta = point - _start;
        _controller.preview(
          _before.withUpdated([
            for (final e in _base.values) movedBy(e, delta),
          ]),
        );
      case _Op.resize:
        final selected = _base.values.toList();
        if (selected.length == 1) {
          _controller.preview(
            _before.withUpdated([
              resizedByCorner(selected.single, _corner!, point + _cornerOffset),
            ]),
          );
        } else {
          final reach = _start - _pivot;
          final pulled = point + _cornerOffset - _pivot;
          final factor = math.max(
            0.05,
            (pulled.x * reach.x + pulled.y * reach.y) /
                math.max(reach.x * reach.x + reach.y * reach.y, 1),
          );
          _controller.preview(
            _before.withUpdated([
              for (final e in selected) scaledAbout(e, _pivot, factor),
            ]),
          );
        }
      case _Op.rotate:
        double angleOf(CanvasPoint p) =>
            math.atan2(p.y - _pivot.y, p.x - _pivot.x);
        final delta = angleOf(point) - angleOf(_start);
        _controller.preview(
          _before.withUpdated([
            for (final e in _base.values) rotatedAbout(e, _pivot, delta),
          ]),
        );
      case _Op.marquee:
        final area = CanvasRect.fromPoints(_start, point);
        setState(() {
          _marquee = area;
          _selected = {
            for (final e in _canvas.elements)
              if (area.containsRect(elementBounds(e))) e.id,
          };
        });
      case _Op.create:
        final element = _canvas.byId(_creating!)!;
        final updated = element.hasPoints
            ? element.copyWith(points: [CanvasPoint.zero, point - _start])
            : element.copyWith(
                x: math.min(point.x, _start.x),
                y: math.min(point.y, _start.y),
                width: (point.x - _start.x).abs(),
                height: (point.y - _start.y).abs(),
              );
        _controller.preview(_canvas.withUpdated([updated]));
      case _Op.draw:
        final stroke = _canvas.byId(_creating!)!;
        final relative = point - CanvasPoint(stroke.x, stroke.y);
        final last = stroke.points.last;
        if ((relative - last).x.abs() + (relative - last).y.abs() < 1 / _zoom) {
          return;
        }
        _controller.preview(
          _canvas.withUpdated([
            stroke.copyWith(points: [...stroke.points, relative]),
          ]),
        );
      case _Op.erase:
        _eraseAt(point);
      default:
        break;
    }
  }

  void _eraseAt(CanvasPoint point) {
    for (final element in _canvas.elements) {
      if (!element.locked && hitsElement(element, point, _tolerance)) {
        _erasing.add(element.id);
      }
    }
    setState(() {});
  }

  void _onScaleEnd(ScaleEndDetails details) {
    switch (_op) {
      case _Op.move || _Op.resize || _Op.rotate:
        _controller.commit(_before);
      case _Op.create:
        final element = _canvas.byId(_creating!)!;
        final tiny = element.hasPoints
            ? (element.points.last.x.abs() + element.points.last.y.abs()) < 4
            : element.width < 4 && element.height < 4;
        if (tiny) {
          _controller.preview(_before);
        } else {
          _controller.commit(
            _before,
            _canvas.withUpdated([element.normalized()]),
          );
          _selected = {element.id};
          _toolDone();
        }
      case _Op.draw:
        final stroke = _canvas.byId(_creating!)!;
        _controller.commit(_before, _canvas.withUpdated([stroke.normalized()]));
      case _Op.erase:
        if (_erasing.isNotEmpty) {
          _controller.commit(_before, _canvas.without(_erasing));
        }
      default:
        break;
    }
    setState(() {
      _op = _Op.none;
      _marquee = null;
      _erasing = {};
      _creating = null;
    });
  }

  /// Abandons the drag in progress, putting the canvas back.
  void _cancelDrag() {
    if (_op == _Op.create ||
        _op == _Op.draw ||
        _op == _Op.move ||
        _op == _Op.resize ||
        _op == _Op.rotate) {
      _controller.preview(_before);
    }
    _op = _Op.none;
    _marquee = null;
    _erasing = {};
    _creating = null;
  }

  void _onTapUp(TapUpDetails details) {
    if (!_controller.loaded) return;
    final wasEditing = _editing != null;
    _finishEditing();
    final point = _toCanvas(details.localPosition);
    final hit = elementAt(_canvas.elements, point, _tolerance);
    switch (_tool) {
      case null || CanvasTool.select:
        setState(() {
          if (hit == null) {
            _selected = {};
          } else if (!wasEditing &&
              _selected.length == 1 &&
              _selected.single == hit.id &&
              hit.type == ElementType.text &&
              !hit.locked) {
            // Tapping selected text again edits it.
            _startEditing(hit, _canvas);
          } else {
            _selected = {hit.id};
          }
        });
      case CanvasTool.text:
        if (wasEditing) return;
        if (hit != null && hit.type == ElementType.text && !hit.locked) {
          setState(() => _startEditing(hit, _canvas));
          return;
        }
        final before = _canvas;
        final style = _controller.style;
        final size = measureCanvasText('', style.fontSize);
        final text = _newElement(
          ElementType.text,
          CanvasPoint(point.x, point.y - size.height / 2),
        ).copyWith(width: size.width, height: size.height);
        _controller.preview(_canvas.withElement(text));
        setState(() => _startEditing(text, before));
      case CanvasTool.eraser:
        if (hit != null && !hit.locked) {
          _controller.apply(_canvas.without({hit.id}));
        }
      case CanvasTool.pencil:
        final dot = _newElement(
          ElementType.freedraw,
          point,
        ).copyWith(points: const [CanvasPoint.zero]);
        _controller.apply(_canvas.withElement(dot));
      default:
        break;
    }
  }

  // Text editing.

  void _startEditing(CanvasElement element, CanvasState before) {
    _editing = element.id;
    _editBefore = before;
    _selected = {element.id};
    _text.text = element.text;
    _text.selection = TextSelection.collapsed(offset: element.text.length);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing == element.id) _textFocus.requestFocus();
    });
  }

  void _onTextChanged(String value) {
    final element = _canvas.byId(_editing!);
    if (element == null) return;
    final size = measureCanvasText(value, element.fontSize);
    _controller.preview(
      _canvas.withUpdated([
        element.copyWith(text: value, width: size.width, height: size.height),
      ]),
    );
  }

  void _finishEditing() {
    final id = _editing;
    if (id == null) return;
    _editing = null;
    final element = _canvas.byId(id);
    if (element != null && element.text.trim().isEmpty) {
      _selected = {};
      _controller.commit(_editBefore, _canvas.without({id}));
    } else {
      _controller.commit(_editBefore);
    }
    if (_textFocus.hasFocus) _textFocus.unfocus();
    _toolDone();
    if (mounted) setState(() {});
  }

  // Images.

  Future<void> _insertImage() async {
    final pick = widget.pickImage;
    if (pick == null) return;
    final path = await pick();
    if (path == null || !mounted) return;
    final image = await _load(path);
    if (!mounted) return;
    // Fit within a box a little smaller than the view.
    final longest = math.min(_size.shortestSide * 0.7, 360.0) / _zoom;
    final w = image?.width.toDouble() ?? 1;
    final h = image?.height.toDouble() ?? 1;
    final scale = longest / math.max(w, h);
    final center = _toCanvas(_size.center(Offset.zero));
    final element = _newElement(ElementType.image, CanvasPoint.zero).copyWith(
      x: center.x - w * scale / 2,
      y: center.y - h * scale / 2,
      width: w * scale,
      height: h * scale,
      imagePath: path,
    );
    _controller.apply(_canvas.withElement(element));
    setState(() {
      _tool = null;
      _selected = {element.id};
    });
  }

  Future<ui.Image?> _load(String path) async {
    if (_images.containsKey(path)) return _images[path];
    _images[path] = null;
    try {
      final bytes = await File(path).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return null;
      }
      setState(() => _images[path] = frame.image);
      return frame.image;
    } catch (_) {
      // Not there (yet: sync may still be fetching it). Try again shortly,
      // for a minute, then leave the placeholder.
      final tries = _imageTries[path] = (_imageTries[path] ?? 0) + 1;
      if (tries < 30 && mounted) {
        late final Timer retry;
        retry = Timer(const Duration(seconds: 2), () {
          _imageRetries.remove(retry);
          if (mounted) setState(() => _images.remove(path));
        });
        _imageRetries.add(retry);
      }
      return null;
    }
  }

  ui.Image? _imageFor(String path) {
    if (!_images.containsKey(path)) _load(path);
    return _images[path];
  }

  // Selection.

  List<CanvasElement> get _selectedElements => [
    for (final e in _canvas.elements)
      if (_selected.contains(e.id)) e,
  ];

  List<CanvasPoint> _boxCorners(CanvasRect box) => [
    CanvasPoint(box.left, box.top),
    CanvasPoint(box.right, box.top),
    CanvasPoint(box.right, box.bottom),
    CanvasPoint(box.left, box.bottom),
  ];

  /// The selection's frame: its four corners (canvas units, clockwise from
  /// top-left) and where its rotate handle is, or null when nothing (or
  /// only locked elements) can be transformed.
  ({List<CanvasPoint> corners, CanvasPoint rotate})? get _frame {
    final selected = _selectedElements;
    if (selected.isEmpty || selected.any((e) => e.locked)) return null;
    final List<CanvasPoint> corners;
    final double angle;
    if (selected.length == 1) {
      final e = selected.single;
      angle = e.angle;
      corners = [
        for (final c in _boxCorners(
          CanvasRect(e.x, e.y, e.x + e.width, e.y + e.height),
        ))
          rotatePoint(c, e.center, e.angle),
      ];
    } else {
      angle = 0;
      corners = _boxCorners(boundsOf(selected)!);
    }
    final topMiddle = (corners[0] + corners[1]) * 0.5;
    final up = CanvasPoint(math.sin(angle), -math.cos(angle));
    return (corners: corners, rotate: topMiddle + up * (28 / _zoom));
  }

  /// The handle under [local], if any: a corner (and where it is) to
  /// resize, or null with the rotate handle's position to rotate.
  (BoxCorner?, CanvasPoint)? _handleAt(Offset local) {
    final frame = _frame;
    if (frame == null) return null;
    bool near(CanvasPoint p) => (_toScreen(p) - local).distance < 22;
    if (near(frame.rotate)) return (null, frame.rotate);
    for (final corner in BoxCorner.values) {
      final p = frame.corners[corner.index];
      if (near(p)) return (corner, p);
    }
    return null;
  }

  void _duplicate() {
    final (next, ids) = _canvas.withDuplicates(
      _selected,
      offset: CanvasPoint(16 / _zoom, 16 / _zoom),
      newSeed: _controller.newSeed,
    );
    _controller.apply(next);
    setState(() => _selected = ids.toSet());
  }

  void _delete() {
    final removable = {
      for (final e in _selectedElements)
        if (!e.locked) e.id,
    };
    _controller.apply(_canvas.without(removable));
    setState(() => _selected = {});
  }

  void _toggleLock() {
    final selected = _selectedElements;
    final lock = !selected.every((e) => e.locked);
    _controller.apply(
      _canvas.withUpdated([for (final e in selected) e.copyWith(locked: lock)]),
    );
  }

  Future<void> _showStyle() async {
    final selected = _selectedElements;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: KairosColors.surface,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final current = [for (final e in selected) ?_canvas.byId(e.id)];
          final style = current.isEmpty
              ? _controller.style
              : CanvasStyle.of(current.first, _controller.style);
          return StylePanel(
            style: style,
            types: {for (final e in current) e.type},
            onChanged: (next) => _applyStyle(next, current),
          );
        },
      ),
    );
  }

  void _applyStyle(CanvasStyle style, List<CanvasElement> elements) {
    _controller.style = style;
    if (elements.isEmpty) return;
    _controller.apply(
      _canvas.withUpdated([
        for (final e in elements)
          if (!e.locked) _restyled(style.applyTo(e)),
      ]),
    );
  }

  /// Text re-measured for its (possibly new) size.
  CanvasElement _restyled(CanvasElement element) {
    if (element.type != ElementType.text) return element;
    final size = measureCanvasText(element.text, element.fontSize);
    return element.copyWith(width: size.width, height: size.height);
  }

  Future<void> _showMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: KairosColors.surface,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.fit_screen_outlined),
              title: const Text('Show everything'),
              onTap: () => Navigator.pop(context, 'fit'),
            ),
            ListTile(
              leading: const Icon(Icons.zoom_in_map),
              title: const Text('Zoom to 100%'),
              onTap: () => Navigator.pop(context, 'zoom'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('Clear canvas'),
              enabled: !_canvas.isBlank,
              onTap: () => Navigator.pop(context, 'clear'),
            ),
            if (widget.onClose != null)
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('Close'),
                onTap: () => Navigator.pop(context, 'close'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'fit':
        setState(fitToContent);
      case 'zoom':
        _resetZoom();
      case 'clear':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Clear this Daily Note?'),
            content: const Text('You can undo this.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Clear'),
              ),
            ],
          ),
        );
        if (confirmed == true) {
          _controller.apply(CanvasState.empty);
          setState(() => _selected = {});
        }
      case 'close':
        widget.onClose?.call();
    }
  }

  // Building.

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        if (!_viewportSet && _controller.loaded && !_size.isEmpty) {
          _viewportSet = true;
          fitToContent();
        }
        final editing = _editing == null ? null : _canvas.byId(_editing!);
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            Positioned.fill(
              child: Listener(
                onPointerDown: (event) {
                  if (_pointers++ == 0) _down = event.localPosition;
                  if (!_holdingTouch && _ownsTouch(event.localPosition)) {
                    _holdingTouch = true;
                    widget.onTouchHeld?.call(true);
                  }
                },
                onPointerUp: (_) => _pointerLifted(),
                onPointerCancel: (_) => _pointerLifted(),
                child: _gestureSettings(
                  context,
                  GestureDetector(
                    key: DailyNoteEditor.surfaceKey,
                    behavior: HitTestBehavior.opaque,
                    onTapUp: _onTapUp,
                    onScaleStart: _onScaleStart,
                    onScaleUpdate: _onScaleUpdate,
                    onScaleEnd: _onScaleEnd,
                    child: CustomPaint(
                      painter: _CanvasPainter(
                        canvas: _canvas,
                        scroll: _scroll,
                        zoom: _zoom,
                        // No selection marks while typing.
                        selected: _editing == null ? _selected : const {},
                        frame:
                            _editing == null &&
                                (_op == _Op.none || _op == _Op.marquee)
                            ? _frame
                            : null,
                        marquee: _marquee,
                        erasing: _erasing,
                        editing: _editing,
                        painter: ElementPainter(_imageFor),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (editing != null) _textEditor(editing),
            if (widget.compact) ..._compactChrome() else ..._fullChrome(),
          ],
        );
      },
    );
  }

  Widget _textEditor(CanvasElement element) {
    final topLeft = _toScreen(CanvasPoint(element.x, element.y));
    final style = canvasTextStyle(
      element.fontSize * _zoom,
      inkColor(element.strokeColor),
    );
    return Positioned(
      left: topLeft.dx,
      top: topLeft.dy,
      child: IntrinsicWidth(
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: element.fontSize * _zoom),
          child: TextField(
            key: DailyNoteEditor.textEditorKey,
            controller: _text,
            focusNode: _textFocus,
            maxLines: null,
            style: style,
            cursorColor: KairosColors.accent,
            textCapitalization: TextCapitalization.sentences,
            onChanged: _onTextChanged,
            decoration: const InputDecoration(
              isCollapsed: true,
              contentPadding: EdgeInsets.zero,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolButton(CanvasTool tool, {double size = 40}) => ToolButton(
    tooltip: tool.tooltip,
    selected: _tool == tool,
    size: size,
    onPressed: () => _chooseTool(tool),
    child: tool.icon(size: size * 0.55),
  );

  Widget _undoRedo() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ToolButton(
        tooltip: DailyNoteEditor.undoTooltip,
        onPressed: _controller.canUndo ? _undo : null,
        child: const Icon(Icons.undo),
      ),
      ToolButton(
        tooltip: DailyNoteEditor.redoTooltip,
        onPressed: _controller.canRedo ? _redo : null,
        child: const Icon(Icons.redo),
      ),
    ],
  );

  void _undo() {
    _finishEditing();
    _controller.undo();
  }

  void _redo() {
    _finishEditing();
    _controller.redo();
  }

  /// Duplicate, delete, stacking, and lock for the selection.
  Widget _selectionActions({required bool compact}) {
    final selected = _selectedElements;
    final locked = selected.every((e) => e.locked);
    final anyUnlocked = selected.any((e) => !e.locked);
    return FloatingBar(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact)
            ToolButton(
              tooltip: DailyNoteEditor.styleTooltip,
              onPressed: anyUnlocked ? _showStyle : null,
              child: const Icon(Icons.palette_outlined),
            ),
          ToolButton(
            tooltip: DailyNoteEditor.duplicateTooltip,
            onPressed: _duplicate,
            child: const Icon(Icons.content_copy, size: 20),
          ),
          if (!compact) ...[
            ToolButton(
              tooltip: DailyNoteEditor.frontTooltip,
              onPressed: () =>
                  _controller.apply(_canvas.broughtToFront(_selected)),
              child: const Icon(Icons.flip_to_front),
            ),
            ToolButton(
              tooltip: DailyNoteEditor.backTooltip,
              onPressed: () => _controller.apply(_canvas.sentToBack(_selected)),
              child: const Icon(Icons.flip_to_back),
            ),
            ToolButton(
              tooltip: locked
                  ? DailyNoteEditor.unlockTooltip
                  : DailyNoteEditor.lockTooltip,
              selected: locked,
              onPressed: _toggleLock,
              child: Icon(locked ? Icons.lock_outline : Icons.lock_open),
            ),
          ],
          ToolButton(
            tooltip: DailyNoteEditor.deleteTooltip,
            onPressed: anyUnlocked ? _delete : null,
            child: const Icon(Icons.delete_outline),
          ),
        ],
      ),
    );
  }

  List<Widget> _compactChrome() => [
    Positioned(
      left: 8,
      bottom: 8,
      child: FloatingBar(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final tool in DailyNoteEditor.compactTools)
              _toolButton(tool, size: 36),
            ToolButton(
              tooltip: DailyNoteEditor.undoTooltip,
              size: 36,
              onPressed: _controller.canUndo ? _undo : null,
              child: const Icon(Icons.undo, size: 20),
            ),
            ToolButton(
              tooltip: DailyNoteEditor.redoTooltip,
              size: 36,
              onPressed: _controller.canRedo ? _redo : null,
              child: const Icon(Icons.redo, size: 20),
            ),
          ],
        ),
      ),
    ),
    Positioned(
      right: 8,
      top: 8,
      child: _fade(
        _selected.isNotEmpty && _editing == null
            ? _selectionActions(compact: true)
            : null,
      ),
    ),
  ];

  /// [child] fading in and out as it comes and goes.
  Widget _fade(Widget? child) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 180),
    child: child ?? const SizedBox.shrink(),
  );

  List<Widget> _fullChrome() {
    final tools = [
      for (final tool in CanvasTool.values)
        if (tool != CanvasTool.image || widget.pickImage != null) tool,
    ];
    final drawingTool =
        _tool != null &&
        _tool != CanvasTool.select &&
        _tool != CanvasTool.eraser;
    return [
      // Tools, along the top. The bars slide in from their edges as the
      // page opens.
      Positioned(
        top: 8,
        left: 8,
        right: 8,
        child: RouteStagger(
          index: 1,
          offset: const Offset(0, -1),
          child: Center(
            child: FloatingBar(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final tool in tools) _toolButton(tool, size: 36),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      // Keeping a tool after drawing, on the right.
      Positioned(
        top: 72,
        right: 8,
        child: RouteStagger(
          index: 2,
          offset: const Offset(1, 0),
          child: FloatingBar(
            child: ToolButton(
              tooltip: DailyNoteEditor.keepToolTooltip,
              selected: _keepTool,
              onPressed: () => setState(() => _keepTool = !_keepTool),
              child: Icon(_keepTool ? Icons.lock_outline : Icons.lock_open),
            ),
          ),
        ),
      ),
      Positioned(
        left: 8,
        right: 8,
        bottom: 76,
        child: Center(
          child: _fade(
            _selected.isNotEmpty && _editing == null
                ? _selectionActions(compact: false)
                : null,
          ),
        ),
      ),
      // Menu, style, zoom, and undo / redo, along the bottom.
      Positioned(
        left: 8,
        right: 8,
        bottom: 8,
        child: RouteStagger(
          index: 2,
          offset: const Offset(0, 1),
          child: FloatingBar(
            child: Row(
              children: [
                ToolButton(
                  tooltip: DailyNoteEditor.menuTooltip,
                  onPressed: _showMenu,
                  child: const Icon(Icons.menu),
                ),
                if (drawingTool)
                  ToolButton(
                    tooltip: DailyNoteEditor.styleTooltip,
                    onPressed: _showStyle,
                    child: const Icon(Icons.palette_outlined),
                  ),
                const Spacer(),
                Tooltip(
                  message: DailyNoteEditor.zoomTooltip,
                  child: TextButton(
                    onPressed: _resetZoom,
                    child: Text(
                      '${(_zoom * 100).round()}%',
                      style: const TextStyle(color: KairosColors.textSecondary),
                    ),
                  ),
                ),
                const Spacer(),
                _undoRedo(),
              ],
            ),
          ),
        ),
      ),
    ];
  }
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.canvas,
    required this.scroll,
    required this.zoom,
    required this.selected,
    required this.frame,
    required this.marquee,
    required this.erasing,
    required this.editing,
    required this.painter,
  });

  final CanvasState canvas;
  final Offset scroll;
  final double zoom;
  final Set<String> selected;
  final ({List<CanvasPoint> corners, CanvasPoint rotate})? frame;
  final CanvasRect? marquee;
  final Set<String> erasing;
  final String? editing;
  final ElementPainter painter;

  /// Grid dots, every this many canvas units.
  static const _gridSpacing = 24.0;

  Offset _screen(CanvasPoint p) =>
      Offset((p.x - scroll.dx) * zoom, (p.y - scroll.dy) * zoom);

  @override
  void paint(Canvas screen, Size size) {
    screen.clipRect(Offset.zero & size);
    _paintGrid(screen, size);

    screen
      ..save()
      ..scale(zoom)
      ..translate(-scroll.dx, -scroll.dy);
    for (final element in canvas.elements) {
      painter.paint(
        screen,
        element,
        faded: erasing.contains(element.id),
        hideText: element.id == editing,
      );
    }
    screen.restore();

    _paintSelection(screen);
    final area = marquee;
    if (area != null) {
      final rect = Rect.fromPoints(
        _screen(CanvasPoint(area.left, area.top)),
        _screen(CanvasPoint(area.right, area.bottom)),
      );
      screen
        ..drawRect(
          rect,
          Paint()..color = KairosColors.accent.withValues(alpha: 0.15),
        )
        ..drawRect(
          rect,
          Paint()
            ..color = KairosColors.accent.withValues(alpha: 0.7)
            ..style = PaintingStyle.stroke,
        );
    }
  }

  void _paintGrid(Canvas screen, Size size) {
    // Zoomed out, the dots space out (every 4th, 16th…) rather than
    // crowding together or disappearing.
    var step = _gridSpacing;
    while (step * zoom < 14) {
      step *= 4;
    }
    final spacing = step * zoom;
    final paint = Paint()
      ..color = KairosColors.textMuted.withValues(alpha: 0.45);
    final startX = (scroll.dx / step).ceil() * step;
    final startY = (scroll.dy / step).ceil() * step;
    for (var x = (startX - scroll.dx) * zoom; x < size.width; x += spacing) {
      for (var y = (startY - scroll.dy) * zoom; y < size.height; y += spacing) {
        screen.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  void _paintSelection(Canvas screen) {
    final outline = Paint()
      ..color = KairosColors.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    // Each selected element's own box.
    for (final element in canvas.elements) {
      if (!selected.contains(element.id)) continue;
      final corners = [
        CanvasPoint(element.x, element.y),
        CanvasPoint(element.x + element.width, element.y),
        CanvasPoint(element.x + element.width, element.y + element.height),
        CanvasPoint(element.x, element.y + element.height),
      ].map((c) => _screen(rotatePoint(c, element.center, element.angle)));
      screen.drawPath(Path()..addPolygon(corners.toList(), true), outline);
      if (element.locked) {
        final top = corners.first;
        screen.drawCircle(top, 5, Paint()..color = KairosColors.textSecondary);
      }
    }
    final frame = this.frame;
    if (frame == null) return;
    final corners = [for (final c in frame.corners) _screen(c)];
    if (selected.length > 1) {
      screen.drawPath(Path()..addPolygon(corners, true), outline);
    }
    final handleFill = Paint()..color = KairosColors.surface;
    for (final corner in corners) {
      final rect = Rect.fromCenter(center: corner, width: 11, height: 11);
      screen
        ..drawRect(rect, handleFill)
        ..drawRect(rect, outline);
    }
    final rotate = _screen(frame.rotate);
    screen
      ..drawLine((corners[0] + corners[1]) / 2, rotate, outline)
      ..drawCircle(rotate, 6, handleFill)
      ..drawCircle(rotate, 6, outline);
  }

  // Images arrive while loading, without the canvas changing, so always
  // repaint; painting is cheap next to working out each element's outline,
  // which ElementPainter caches.
  @override
  bool shouldRepaint(_CanvasPainter old) => true;
}
