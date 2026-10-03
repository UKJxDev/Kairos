import 'package:flutter/material.dart';
import 'package:kairos_widgets/kairos_widgets.dart';

import 'daily_note_controller.dart';
import 'daily_note_editor.dart';

/// The Daily Note part of a day: its card, with a small canvas editor, and
/// an expand button that opens the full-screen [DailyNotePage].
class DailyNoteSection extends StatefulWidget {
  const DailyNoteSection({
    super.key,
    required this.controller,
    this.pickImage,
    this.onTouchHeld,
  });

  final DailyNoteController controller;

  /// Lets the user pick an image for the canvas; see
  /// [DailyNoteEditor.pickImage].
  final Future<String?> Function()? pickImage;

  /// See [DailyNoteEditor.onTouchHeld]; for the card's editor.
  final ValueChanged<bool>? onTouchHeld;

  static const expandTooltip = 'Expand Daily Note';

  @override
  State<DailyNoteSection> createState() => _DailyNoteSectionState();
}

class _DailyNoteSectionState extends State<DailyNoteSection> {
  final _editor = GlobalKey<DailyNoteEditorState>();

  Future<void> _expand() async {
    // The full-screen canvas grows out of this card.
    await Navigator.of(context).push(
      ExpandPageRoute<void>(
        from: globalRectOf(context),
        builder: (_) => DailyNotePage(
          controller: widget.controller,
          pickImage: widget.pickImage,
        ),
      ),
    );
    // Show what was drawn full screen.
    _editor.currentState?.refit();
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      icon: Icons.draw_outlined,
      title: 'Daily Note',
      expandChild: true,
      actions: [
        AccentIconButton(
          tooltip: DailyNoteSection.expandTooltip,
          icon: const FullscreenToggleIcon(expanded: false),
          onPressed: _expand,
        ),
      ],
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ColoredBox(
          color: KairosColors.background,
          child: DailyNoteEditor(
            key: _editor,
            controller: widget.controller,
            compact: true,
            onTouchHeld: widget.onTouchHeld,
          ),
        ),
      ),
    );
  }
}

/// A day's Daily Note full screen: an endless canvas with every tool.
class DailyNotePage extends StatelessWidget {
  const DailyNotePage({super.key, required this.controller, this.pickImage});

  final DailyNoteController controller;
  final Future<String?> Function()? pickImage;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: KairosColors.background,
      // The keyboard covers the canvas rather than squashing it.
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        child: DailyNoteEditor(
          controller: controller,
          pickImage: pickImage,
          onClose: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}
