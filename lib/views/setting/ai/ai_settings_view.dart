import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trovara/core/base/view_model_provider.dart';
import 'package:trovara/core/services/ai/_providers/on_device_llm_provider.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';
import 'package:trovara/views/setting/ai/ai_settings_view_model.dart';
import 'package:trovara/widgets/trovara_card.dart';

part 'ai_settings_content.dart';
part 'widgets/byok_section_card.dart';
part 'widgets/engine_selector_card.dart';
part 'widgets/on_device_model_card.dart';

class AiSettingsView extends StatelessWidget {
  const AiSettingsView({super.key});

  @override
  Widget build(BuildContext context) => ViewModelProvider<AiSettingsViewModel>(
    create: (_) => AiSettingsViewModel(),
    root: false,
    builder: (context, viewModel, child) => _AiSettingsContent(viewModel),
  );
}
