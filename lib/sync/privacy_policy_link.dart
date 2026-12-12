import 'package:flutter/material.dart';

import '../ui/deck_components.dart';
import 'sync_owner.dart';

class PrivacyPolicyLink extends StatefulWidget {
  const PrivacyPolicyLink({
    super.key,
    required this.owner,
    required this.origin,
  });

  final SyncOwner owner;
  final String origin;

  @override
  State<PrivacyPolicyLink> createState() => _PrivacyPolicyLinkState();
}

class _PrivacyPolicyLinkState extends State<PrivacyPolicyLink> {
  bool _failed = false;

  Future<void> _open() async {
    final origin = Uri.parse(widget.origin);
    if (_failed) setState(() => _failed = false);
    try {
      await widget.owner.browser.openServicePage(
        serviceOrigin: origin,
        page: origin.resolve('/privacy'),
      );
    } catch (_) {
      if (mounted && widget.origin == origin.toString()) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      DeckButton(
        onPressed: _open,
        child: const Text('Политика конфиденциальности'),
      ),
      if (_failed)
        const DeckNotice(
          message:
              'Не удалось открыть политику. Нажмите ещё раз, чтобы повторить.',
          tone: DeckTone.error,
        ),
    ],
  );
}
