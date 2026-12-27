import 'package:flutter/material.dart';

import '../theme/brand_assets.dart';
import '../theme/brand_theme.dart';
import '../ui/deck_components.dart';

enum ReadinessState { ready, unavailable }

/// C17: the host supplies server navigation and the current workspace.
class FoundationShell extends StatelessWidget {
  const FoundationShell({
    super.key,
    required this.state,
    required this.sidebar,
    required this.child,
    this.singlePane = false,
    this.navigationDrawer,
    this.status,
    this.recoveryAction,
    this.onRetry,
    this.retryInProgress = false,
  });
  final ReadinessState state;
  final Widget sidebar, child;
  final Widget? status, recoveryAction;

  /// Optional navigation for the ready single-pane root only.
  final Widget? navigationDrawer;
  final VoidCallback? onRetry;
  final bool retryInProgress;

  /// The owner provides one complete page in child, including its scrollable
  /// status. Never mount an inactive sidebar or expose private slots on failure.
  final bool singlePane;

  @override
  Widget build(BuildContext context) => Scaffold(
    drawer: singlePane && state == ReadinessState.ready
        ? navigationDrawer
        : null,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (singlePane) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: state == ReadinessState.ready
                  ? child
                  : ListView(
                      children: [
                        DeckCollectionState(
                          state: DeckDataState.unavailable,
                          onRetry: retryInProgress ? null : onRetry,
                        ),
                        ?status,
                        ?recoveryAction,
                      ],
                    ),
            );
          }
          final colors = Theme.of(context).extension<BrandColors>()!;
          final width = constraints.maxWidth < 700
              ? constraints.maxWidth * .34
              : 244.0;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: const ValueKey('foundation-sidebar'),
                width: width,
                child: ColoredBox(
                  color: colors['surface'],
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Image.asset(
                            BrandAssets.logo(Theme.of(context).brightness),
                            height: 32,
                            semanticLabel: 'ServerDeck',
                          ),
                        ),
                        Expanded(
                          child: state == ReadinessState.ready
                              ? sidebar
                              : const SizedBox.shrink(),
                        ),
                        if (status != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: status!,
                          ),
                        if (recoveryAction != null) recoveryAction!,
                      ],
                    ),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                key: const ValueKey('foundation-feature-slot'),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: state == ReadinessState.ready
                      ? child
                      : DeckCollectionState(
                          state: DeckDataState.unavailable,
                          onRetry: retryInProgress ? null : onRetry,
                        ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}
