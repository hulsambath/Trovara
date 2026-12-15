part of 'ai_settings_view.dart';

class _AiSettingsContent extends StatelessWidget {
  const _AiSettingsContent(this.viewModel);

  final AiSettingsViewModel viewModel;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(tr('settings.ai_models.title')), surfaceTintColor: Colors.transparent),
    body: ListView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      children: [
        _buildSectionLabel(context, tr('settings.ai.engine_section')),
        const SizedBox(height: 8),
        _EngineSelectorCard(viewModel: viewModel),
        const SizedBox(height: 16),
        _buildSectionLabel(context, tr('settings.ai.byok_section')),
        const SizedBox(height: 8),
        _ByokSectionCard(viewModel: viewModel),
        const SizedBox(height: 16),
        _buildSectionLabel(context, tr('settings.ai.on_device_section')),
        const SizedBox(height: 8),
        _OnDeviceModelCard(viewModel: viewModel),
        const SizedBox(height: kToolbarHeight),
      ],
    ),
  );

  Widget _buildSectionLabel(BuildContext context, String label) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 2),
    child: Text(
      label,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.primary,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.5,
      ),
    ),
  );
}
