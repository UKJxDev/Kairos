import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:kairos_core/kairos_core.dart';
import 'package:kairos_widgets/kairos_widgets.dart';
import 'package:latlong2/latlong.dart';

import 'agenda_attachments.dart';

/// What the location picker chose: a place, or (with a null [name]) to
/// remove the item's location.
final class LocationChoice {
  const LocationChoice(this.name, this.point);

  const LocationChoice.remove() : name = null, point = null;

  final String? name;
  final GeoPoint? point;
}

/// Opens the full-screen map for choosing a place, centered on [initial]
/// (or, without one, on where the phone is). Returns null when cancelled.
Future<LocationChoice?> showLocationPicker({
  required BuildContext context,
  required AgendaAttachments attachments,
  GeoPoint? initial,
  bool canRemove = false,
}) => Navigator.of(context).push(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => LocationPicker(
      attachments: attachments,
      initial: initial,
      canRemove: canRemove,
    ),
  ),
);

/// A map with a pin fixed at its center: pan to a place (or search for one,
/// or jump to the current location), then set it. Saved places ("Home",
/// "Office") are one tap away, and the pinned place can be saved as one.
class LocationPicker extends StatefulWidget {
  const LocationPicker({
    super.key,
    required this.attachments,
    this.initial,
    this.canRemove = false,
  });

  final AgendaAttachments attachments;
  final GeoPoint? initial;

  /// Whether to offer removing the item's current location.
  final bool canRemove;

  static const searchKey = ValueKey('location-search');
  static const setKey = ValueKey('location-set');
  static const savePlaceKey = ValueKey('location-save-place');
  static const currentLocationTooltip = 'Use current location';
  static const removeText = 'Remove';
  static const findingText = 'Finding address…';
  static const pickPrompt = 'Move the map to choose a place';

  /// How close the map zooms in on a place.
  static const placeZoom = 16.0;

  @override
  State<LocationPicker> createState() => _LocationPickerState();
}

class _LocationPickerState extends State<LocationPicker> {
  final _map = MapController();
  final _search = TextEditingController();
  late final _savedPlaces = widget.attachments.savedPlaces.watchAll();

  late GeoPoint _center = widget.initial ?? const GeoPoint(20, 0);

  /// Whether the pin is on a chosen place yet, rather than the world view
  /// shown while the current location is found.
  late bool _placed = widget.initial != null;

  String? _address;
  bool _resolving = false;
  Timer? _resolveTimer;

  /// Counts address lookups, so a slow answer for an old pin position is
  /// ignored.
  var _lookup = 0;

  bool _locating = false;
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) {
      _locating = true;
      _findCurrent(quiet: true);
    } else {
      _resolving = true;
      _resolveAddress();
    }
  }

  @override
  void dispose() {
    _resolveTimer?.cancel();
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  void _show(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Whether the map can be moved yet: it can't before its first layout.
  bool _mapReady = false;

  void _moveTo(GeoPoint point) {
    // A place was found: any earlier "not found" message no longer applies.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    if (_mapReady) _moveMap(point);
    _onCenterChanged(point);
  }

  void _moveMap(GeoPoint point) => _map.move(
    LatLng(point.latitude, point.longitude),
    LocationPicker.placeZoom,
  );

  void _onMapReady() {
    _mapReady = true;
    // A place found before the map was ready.
    if (_placed && widget.initial == null) _moveMap(_center);
  }

  /// Notes a new pin position (from dragging the map, or [_moveTo]).
  void _onCenterChanged(GeoPoint center) {
    _center = center;
    setState(() {
      _placed = true;
      _resolving = true;
    });
    // Look the address up once the map settles, not on every frame.
    _resolveTimer?.cancel();
    _resolveTimer = Timer(const Duration(milliseconds: 400), _resolveAddress);
  }

  /// Looks up the pin's address ([_resolving] is already set).
  Future<void> _resolveAddress() async {
    final lookup = ++_lookup;
    final address = await widget.attachments.addressAt(_center);
    if (!mounted || lookup != _lookup) return;
    setState(() {
      _address = address;
      _resolving = false;
    });
  }

  /// Centers the map on the phone's location.
  Future<void> _goToCurrent() async {
    setState(() => _locating = true);
    await _findCurrent();
  }

  /// [_goToCurrent], with [_locating] already set. When [quiet] (on
  /// opening), failures aren't reported: the map just stays where it is.
  Future<void> _findCurrent({bool quiet = false}) async {
    try {
      final point = await widget.attachments.currentPosition();
      if (mounted) _moveTo(point);
    } catch (error) {
      if (mounted && !quiet) _show(error.toString());
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _searchFor(String query) async {
    query = query.trim();
    if (query.isEmpty) return;
    setState(() => _searching = true);
    final point = await widget.attachments.findPlace(query);
    if (!mounted) return;
    setState(() => _searching = false);
    if (point == null) {
      _show('No place found for "$query".');
    } else {
      _moveTo(point);
    }
  }

  /// The pinned place's name: its address, or its coordinates without one.
  String get _pinnedName =>
      _address ??
      '${_center.latitude.toStringAsFixed(5)}, '
          '${_center.longitude.toStringAsFixed(5)}';

  void _setPinned() =>
      Navigator.pop(context, LocationChoice(_pinnedName, _center));

  Future<void> _savePinned() async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => const _SavePlaceDialog(),
    );
    if (label == null || !mounted) return;
    await widget.attachments.savedPlaces.add(
      SavedPlace(label: label, address: _pinnedName, point: _center),
    );
    if (mounted) _show('Saved as $label.');
  }

  Future<void> _deleteSaved(SavedPlace place) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Forget ${place.label}?'),
        content: Text(place.address),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Forget'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.attachments.savedPlaces.delete(place.id!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: KairosColors.background,
      appBar: AppBar(
        backgroundColor: KairosColors.background,
        title: const Text('Choose location'),
        actions: [
          if (widget.canRemove)
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, const LocationChoice.remove()),
              child: const Text(LocationPicker.removeText),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              key: LocationPicker.searchKey,
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: _searchFor,
              decoration: InputDecoration(
                hintText: 'Search for a place or address',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: LatLng(_center.latitude, _center.longitude),
                    initialZoom: widget.initial == null
                        ? 2
                        : LocationPicker.placeZoom,
                    onMapReady: _onMapReady,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                    // Moves made in code go through _moveTo.
                    onPositionChanged: (camera, hasGesture) {
                      if (!hasGesture) return;
                      _onCenterChanged(
                        GeoPoint(
                          camera.center.latitude,
                          camera.center.longitude,
                        ),
                      );
                    },
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.kairos.kairos',
                    ),
                    const SimpleAttributionWidget(
                      source: Text('OpenStreetMap contributors'),
                    ),
                  ],
                ),
                // The pin's tip marks the map's center.
                const IgnorePointer(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 44),
                      child: Icon(
                        Icons.location_on,
                        size: 44,
                        color: KairosColors.accent,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 16,
                  bottom: 36,
                  child: FloatingActionButton.small(
                    tooltip: LocationPicker.currentLocationTooltip,
                    heroTag: null,
                    backgroundColor: KairosColors.surfaceRaised,
                    foregroundColor: KairosColors.textPrimary,
                    onPressed: _locating ? null : _goToCurrent,
                    child: _locating
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.my_location),
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: KairosColors.surface,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StreamBuilder<List<SavedPlace>>(
                      stream: _savedPlaces,
                      builder: (context, snapshot) {
                        final places = snapshot.data ?? const [];
                        if (places.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final place in places)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: InputChip(
                                      avatar: Icon(_iconFor(place.label)),
                                      label: Text(place.label),
                                      tooltip: place.address,
                                      onPressed: () => Navigator.pop(
                                        context,
                                        LocationChoice(
                                          place.label,
                                          place.point,
                                        ),
                                      ),
                                      deleteButtonTooltipMessage:
                                          'Forget ${place.label}',
                                      onDeleted: () => _deleteSaved(place),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          size: 20,
                          color: KairosColors.textSecondary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            !_placed
                                ? LocationPicker.pickPrompt
                                : _resolving
                                ? LocationPicker.findingText
                                : _pinnedName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyLarge?.copyWith(
                              color: KairosColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        TextButton.icon(
                          key: LocationPicker.savePlaceKey,
                          onPressed: _placed ? _savePinned : null,
                          icon: const Icon(Icons.bookmark_add_outlined),
                          label: const Text('Save place'),
                        ),
                        const Spacer(),
                        FilledButton(
                          key: LocationPicker.setKey,
                          onPressed: _placed && !_resolving ? _setPinned : null,
                          style: FilledButton.styleFrom(
                            backgroundColor: KairosColors.accent,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: KairosColors.surfaceRaised,
                            disabledForegroundColor: KairosColors.textMuted,
                          ),
                          child: const Text('Set location'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

IconData _iconFor(String label) => switch (label.trim().toLowerCase()) {
  'home' => Icons.home_outlined,
  'office' || 'work' => Icons.work_outline,
  _ => Icons.bookmark_outline,
};

/// Asks what to call a place being saved, with Home and Office one tap away.
class _SavePlaceDialog extends StatefulWidget {
  const _SavePlaceDialog();

  @override
  State<_SavePlaceDialog> createState() => _SavePlaceDialogState();
}

class _SavePlaceDialogState extends State<_SavePlaceDialog> {
  final _label = TextEditingController();

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _label.text.trim();
    return AlertDialog(
      title: const Text('Save place'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _label,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Name, e.g. Gym'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final suggestion in ['Home', 'Office'])
                ActionChip(
                  avatar: Icon(_iconFor(suggestion)),
                  label: Text(suggestion),
                  onPressed: () => Navigator.pop(context, suggestion),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: label.isEmpty ? null : () => Navigator.pop(context, label),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
