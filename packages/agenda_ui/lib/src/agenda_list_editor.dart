import 'package:flutter/material.dart';
import 'package:kairos_core/kairos_core.dart';

import 'list_colors.dart';

/// Asks for a named list's name and colour: a new list, or [list] to edit.
/// Returns it (not yet saved), or null when cancelled.
Future<AgendaList?> showAgendaListEditor(
  BuildContext context, {
  AgendaList? list,
}) => showDialog<AgendaList>(
  context: context,
  builder: (_) => AgendaListEditor(list: list),
);

class AgendaListEditor extends StatefulWidget {
  const AgendaListEditor({super.key, this.list});

  final AgendaList? list;

  static const nameKey = ValueKey('agenda-list-name');

  /// Tooltip of the colour swatch for [colorIndex].
  static String colorTooltip(int colorIndex) => 'Colour ${colorIndex + 1}';

  @override
  State<AgendaListEditor> createState() => _AgendaListEditorState();
}

class _AgendaListEditorState extends State<AgendaListEditor> {
  late final _name = TextEditingController(text: widget.list?.name ?? '');
  late int _colorIndex = widget.list?.colorIndex ?? 0;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.pop(
      context,
      (widget.list ?? const AgendaList(name: '')).copyWith(
        name: name,
        colorIndex: _colorIndex,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.list == null;
    return AlertDialog(
      title: Text(isNew ? 'New list' : 'Edit list'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: AgendaListEditor.nameKey,
            controller: _name,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'List name'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _done(),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (index, color) in agendaListColors.indexed)
                Tooltip(
                  message: AgendaListEditor.colorTooltip(index),
                  child: InkResponse(
                    onTap: () => setState(() => _colorIndex = index),
                    radius: 20,
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: color,
                      child: index == _colorIndex
                          ? const Icon(
                              Icons.check,
                              size: 18,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  ),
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
          onPressed: _name.text.trim().isEmpty ? null : _done,
          child: Text(isNew ? 'Create' : 'Save'),
        ),
      ],
    );
  }
}
