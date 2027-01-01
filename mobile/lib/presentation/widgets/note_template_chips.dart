import 'package:flutter/material.dart';

/// Deretan chip template catatan cepat yang dapat diketuk untuk mengisi
/// kolom catatan/alasan secara instan tanpa mengetik dari awal.
class NoteTemplateChips extends StatelessWidget {
  const NoteTemplateChips({
    super.key,
    required this.controller,
    required this.templates,
    this.label = 'Template cepat:',
    this.onSelected,
  });

  final TextEditingController controller;
  final List<String> templates;
  final String label;
  final ValueChanged<String>? onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: templates.map((text) {
              return ActionChip(
                label: Text(
                  text,
                  style: const TextStyle(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                side: BorderSide(color: scheme.outlineVariant),
                backgroundColor: scheme.surfaceContainerLow,
                onPressed: () {
                  controller.text = text;
                  controller.selection = TextSelection.fromPosition(
                    TextPosition(offset: controller.text.length),
                  );
                  onSelected?.call(text);
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
