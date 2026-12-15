part of '../ai_settings_view.dart';

class _EngineSelectorCard extends StatelessWidget {
  const _EngineSelectorCard({required this.viewModel});

  final AiSettingsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final active = viewModel.activeEngine;
    return TrovaraCard(
      child: Column(
        children: [
          _buildOption(
            context,
            engine: ChatEngine.onDevice,
            title: tr('settings.ai.engine_on_device'),
            subtitle: OnDeviceLlmProvider.isInferenceSupported
                ? tr('settings.ai.engine_on_device_desc')
                : tr('settings.ai.engine_on_device_search_only'),
            icon: LucideIcons.cpu,
            selected: active == ChatEngine.onDevice,
          ),
          const Divider(height: 1, indent: 56),
          _buildOption(
            context,
            engine: ChatEngine.byokCloud,
            title: tr('settings.ai.engine_byok'),
            subtitle: viewModel.hasByokKey
                ? tr('settings.ai.engine_byok_ready')
                : tr('settings.ai.engine_byok_needs_key'),
            icon: LucideIcons.keyRound,
            selected: active == ChatEngine.byokCloud,
          ),
          const Divider(height: 1, indent: 56),
          _buildOption(
            context,
            engine: ChatEngine.premiumCloud,
            title: tr('settings.ai.engine_pro'),
            subtitle: viewModel.isProUnlocked
                ? tr('settings.ai.engine_pro_ready')
                : tr('settings.ai.engine_pro_locked'),
            icon: LucideIcons.sparkles,
            selected: active == ChatEngine.premiumCloud,
            trailingOverride: !viewModel.isProUnlocked
                ? Icon(LucideIcons.lock, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildOption(
    BuildContext context, {
    required ChatEngine engine,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool selected,
    Widget? trailingOverride,
  }) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      key: ValueKey('ai-engine-${engine.name}'),
      leading: Icon(icon, color: selected ? colors.primary : colors.onSurfaceVariant),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing:
          trailingOverride ??
          (selected ? Icon(LucideIcons.circleCheck, color: colors.primary) : const SizedBox.shrink()),
      onTap: () async {
        final allowed = await viewModel.selectEngine(engine);
        if (!allowed && context.mounted) {
          context.push('/pro/paywall');
        }
      },
    );
  }
}
