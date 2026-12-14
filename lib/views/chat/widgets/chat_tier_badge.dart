part of '../chat_view.dart';

/// Maps a [ChatEngine] to its compact status pill translation key.
String badgeKeyForEngine(ChatEngine engine) => switch (engine) {
  ChatEngine.onDevice => 'chat.tier.free_badge',
  ChatEngine.byokCloud => 'chat.tier.byok_badge',
  ChatEngine.premiumCloud => 'chat.tier.pro_badge',
};

/// Compact (28–30px) tappable status pill shown in the chat app bar for the
/// active [ChatEngine], opening the Pro paywall / tier info on tap.
class _ChatTierBadge extends StatelessWidget {
  const _ChatTierBadge({required this.engine});

  final ChatEngine engine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isPro = engine == ChatEngine.premiumCloud;
    final background = isPro ? colors.primaryContainer : colors.surfaceContainerHighest;
    final foreground = isPro ? colors.onPrimaryContainer : colors.onSurfaceVariant;
    final icon = switch (engine) {
      ChatEngine.onDevice => LucideIcons.cpu,
      ChatEngine.byokCloud => LucideIcons.keyRound,
      ChatEngine.premiumCloud => LucideIcons.sparkles,
    };

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const ValueKey('chat-tier-pill'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push('/pro/paywall'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28, maxHeight: 30),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 13, color: foreground),
                const SizedBox(width: 5),
                Text(
                  tr(badgeKeyForEngine(engine)),
                  style: theme.textTheme.labelSmall?.copyWith(color: foreground, fontWeight: FontWeight.w600),
                ),
                if (!isPro) ...[const SizedBox(width: 4), Icon(LucideIcons.chevronRight, size: 12, color: foreground)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
