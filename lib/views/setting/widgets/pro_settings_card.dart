part of '../setting_view.dart';

class _ProSettingsCard extends StatelessWidget {
  const _ProSettingsCard({required this.isProUnlocked, required this.onTap});

  final bool isProUnlocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return TrovaraCard(
      child: ListTile(
        key: const ValueKey('settings-pro-tile'),
        leading: Icon(LucideIcons.sparkles, color: colors.primary),
        title: Text(tr('pro.settings.title')),
        subtitle: Text(tr(isProUnlocked ? 'pro.settings.unlocked_subtitle' : 'pro.settings.locked_subtitle')),
        trailing: isProUnlocked
            ? Icon(LucideIcons.circleCheck, color: colors.primary)
            : const Icon(LucideIcons.chevronRight),
        onTap: onTap,
      ),
    );
  }
}
