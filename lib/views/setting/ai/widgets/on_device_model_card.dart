part of '../ai_settings_view.dart';

class _OnDeviceModelCard extends StatelessWidget {
  const _OnDeviceModelCard({required this.viewModel});

  final AiSettingsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return TrovaraCard(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      viewModel.isModelReady ? LucideIcons.circleCheck : LucideIcons.download,
                      color: viewModel.isModelReady ? colors.primary : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('settings.ai.model_title'),
                            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            viewModel.isModelReady
                                ? tr('settings.ai.model_status_ready', namedArgs: {'size': viewModel.modelSizeLabel})
                                : tr(
                                    'settings.ai.model_status_not_downloaded',
                                    namedArgs: {'size': viewModel.modelSizeLabel},
                                  ),
                            style: textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (viewModel.isDownloading) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: viewModel.downloadProgress > 0 ? viewModel.downloadProgress : null),
                  const SizedBox(height: 4),
                  Text(
                    tr(
                      'settings.ai.model_downloading_pct',
                      namedArgs: {'pct': '${(viewModel.downloadProgress * 100).round()}'},
                    ),
                    style: textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (!viewModel.isModelReady)
                      FilledButton.icon(
                        key: const ValueKey('ai-model-download-button'),
                        onPressed: viewModel.isDownloading ? null : viewModel.downloadModel,
                        icon: const Icon(LucideIcons.download, size: 16),
                        label: Text(tr('settings.ai.model_download')),
                      )
                    else
                      OutlinedButton.icon(
                        key: const ValueKey('ai-model-delete-button'),
                        onPressed: viewModel.isDownloading ? null : viewModel.deleteModel,
                        icon: Icon(LucideIcons.trash2, size: 16, color: colors.error),
                        label: Text(tr('settings.ai.model_delete'), style: TextStyle(color: colors.error)),
                      ),
                  ],
                ),
                if (viewModel.modelStatusMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(viewModel.modelStatusMessage!, style: textTheme.bodySmall?.copyWith(color: colors.primary)),
                ],
                if (viewModel.modelErrorMessage != null) ...[
                  const SizedBox(height: 8),
                  Text(viewModel.modelErrorMessage!, style: textTheme.bodySmall?.copyWith(color: colors.error)),
                ],
              ],
            ),
          ),
          const Divider(height: 1, indent: 56),
          ListTile(
            key: const ValueKey('ai-reindex-tile'),
            leading: viewModel.isReindexing
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(LucideIcons.refreshCw, color: colors.primary),
            title: Text(tr('settings.ai.reindex_title')),
            subtitle: Text(
              tr(
                'settings.ai.reindex_subtitle',
                namedArgs: {'indexed': '${viewModel.indexedNotesCount}', 'total': '${viewModel.totalNotesCount}'},
              ),
            ),
            trailing: const Icon(LucideIcons.chevronRight),
            onTap: viewModel.isReindexing ? null : viewModel.reindexAllNotes,
          ),
        ],
      ),
    );
  }
}
