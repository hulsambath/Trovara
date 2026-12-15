part of '../ai_settings_view.dart';

class _ByokSectionCard extends StatefulWidget {
  const _ByokSectionCard({required this.viewModel});

  final AiSettingsViewModel viewModel;

  @override
  State<_ByokSectionCard> createState() => _ByokSectionCardState();
}

class _ByokSectionCardState extends State<_ByokSectionCard> {
  final TextEditingController _controller = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.viewModel;
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return TrovaraCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (vm.maskedByokKey != null) ...[
              Row(
                children: [
                  Icon(LucideIcons.shieldCheck, size: 16, color: colors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('settings.ai.byok_current', namedArgs: {'masked': vm.maskedByokKey!}),
                      style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const ValueKey('byok-key-input'),
              controller: _controller,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: tr('settings.ai.byok_input_label'),
                hintText: tr('settings.ai.byok_input_hint'),
                errorText: vm.byokValidationError,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? LucideIcons.eye : LucideIcons.eyeOff),
                  onPressed: () => setState(() => _obscure = !_obscure),
                  tooltip: tr(_obscure ? 'settings.ai.byok_show' : 'settings.ai.byok_hide'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                FilledButton.icon(
                  key: const ValueKey('byok-save-button'),
                  onPressed: vm.isValidatingKey
                      ? null
                      : () async {
                          final ok = await vm.saveByokKey(_controller.text);
                          if (ok) _controller.clear();
                        },
                  icon: const Icon(LucideIcons.check, size: 16),
                  label: Text(tr('settings.ai.byok_save')),
                ),
                const SizedBox(width: 8),
                if (vm.hasByokKey)
                  OutlinedButton.icon(
                    key: const ValueKey('byok-clear-button'),
                    onPressed: vm.clearByokKey,
                    icon: Icon(LucideIcons.trash2, size: 16, color: colors.error),
                    label: Text(tr('settings.ai.byok_clear'), style: TextStyle(color: colors.error)),
                  ),
              ],
            ),
            if (vm.byokStatusMessage != null) ...[
              const SizedBox(height: 8),
              Text(vm.byokStatusMessage!, style: textTheme.bodySmall?.copyWith(color: colors.primary)),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(LucideIcons.lock, size: 14, color: colors.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    tr('settings.ai.byok_privacy_note'),
                    style: textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
