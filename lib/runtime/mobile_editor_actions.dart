import 'package:flutter/material.dart';

import '../ui/deck_components.dart';

/// Both actions stay outside the scrolling editor and share its available width.
class MobileEditorActions extends StatelessWidget {
  const MobileEditorActions({
    super.key,
    required this.onCancel,
    required this.onSave,
    required this.saveLabel,
    this.cancelLabel = 'Отмена',
    this.pending = false,
  });
  final Future<void> Function()? onCancel, onSave;
  final String cancelLabel, saveLabel;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    const style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size.fromHeight(52)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            flex: 2,
            child: DeckButton(
              style: style,
              onPressed: pending ? null : onCancel,
              child: Text(cancelLabel, textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: DeckButton(
              style: style,
              kind: DeckButtonKind.primary,
              pending: pending,
              onPressed: onSave,
              child: Text(saveLabel, textAlign: TextAlign.center),
            ),
          ),
        ],
      ),
    );
  }
}
