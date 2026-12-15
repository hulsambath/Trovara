part of 'chat_view.dart';

class _ChatContent extends StatefulWidget {
  const _ChatContent(this.viewModel, {this.embedded = false});

  final ChatViewModel viewModel;
  final bool embedded;

  @override
  State<_ChatContent> createState() => _ChatContentState();
}

class _ChatContentState extends State<_ChatContent> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  int _lastMessageCount = 0;
  int _lastMessageLength = 0;

  ChatViewModel get viewModel => widget.viewModel;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  bool _isNearBottom() {
    if (!_scrollController.hasClients) return true;
    final maxScroll = _scrollController.position.maxScrollExtent;
    return (maxScroll - _scrollController.offset) <= 120;
  }

  void _scrollToBottom() {
    if (!mounted || !_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentCount = viewModel.messages.length;
    final currentLastLen = currentCount > 0 ? viewModel.messages.last.content.length : 0;
    final messageAdded = currentCount > _lastMessageCount;
    final streamAppended =
        viewModel.isProcessing && currentCount == _lastMessageCount && currentLastLen > _lastMessageLength;
    _lastMessageCount = currentCount;
    _lastMessageLength = currentLastLen;

    if (viewModel.hasMessages && (messageAdded || (streamAppended && _isNearBottom()))) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }

    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: colors.surface,
      appBar: _buildAppBar(context, colors),
      drawer: _ChatDrawer(
        currentThreadId: viewModel.currentThread?.id,
        onThreadSelected: (thread) {
          _chatUiLogger.d('Chat action: select thread ${thread.id} (${thread.title ?? 'New conversation'})');
          _scaffoldKey.currentState?.closeDrawer();
          viewModel.loadThread(thread);
        },
        onNewChat: () {
          _chatUiLogger.d('Chat action: new chat (drawer)');
          _scaffoldKey.currentState?.closeDrawer();
          viewModel.startNewChat();
        },
        onDeleteThread: (threadId) async {
          _chatUiLogger.d('Chat action: delete thread request $threadId');
          await viewModel.deleteThread(threadId);
        },
      ),
      body: Column(
        children: [
          Expanded(child: _buildMessageArea(context, colors)),
          _ChatInputField(onSubmit: viewModel.sendMessage, isEnabled: !viewModel.isProcessing),
          if (widget.embedded)
            const SizedBox(key: ValueKey('chat-embedded-bottom-spacer'), height: kBottomNavigationBarHeight / 2),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, ColorScheme colors) => AppBar(
    elevation: 0,
    scrolledUnderElevation: 0,
    backgroundColor: colors.surface,
    leading: IconButton(
      icon: Icon(LucideIcons.menu, color: colors.onSurface),
      onPressed: () {
        _chatUiLogger.d('Chat action: open drawer');
        _scaffoldKey.currentState?.openDrawer();
      },
      tooltip: 'Chat history',
    ),
    centerTitle: true,
    title: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(LucideIcons.sparkles, size: 18, color: colors.primary),
        const SizedBox(width: 6),
        Text('Trovara', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      ],
    ),
    actions: [
      IconButton(
        icon: Icon(LucideIcons.squarePen, size: 22, color: colors.onSurfaceVariant),
        onPressed: () {
          _chatUiLogger.d('Chat action: new chat (app bar)');
          viewModel.startNewChat();
        },
        tooltip: 'New chat',
      ),
    ],
    bottom: PreferredSize(
      preferredSize: const Size.fromHeight(36),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: _ChatTierBadge(engine: viewModel.chatEngine),
      ),
    ),
  );

  Widget _buildMessageArea(BuildContext context, ColorScheme colors) {
    if (!viewModel.isAvailable) {
      return _buildUnavailableState(context, colors);
    }

    if (!viewModel.hasMessages) {
      return _SuggestedQuestions(questions: ChatViewModel.suggestedQuestions, onTap: viewModel.sendMessage);
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: viewModel.messages.length,
      itemBuilder: (context, index) {
        final message = viewModel.messages[index];
        final isLast = index == viewModel.messages.length - 1;
        return Padding(
          padding: EdgeInsets.only(bottom: isLast ? 8 : 20),
          child: _ChatBubble(message: message),
        );
      },
    );
  }

  Widget _buildUnavailableState(BuildContext context, ColorScheme colors) {
    final engine = viewModel.chatEngine;
    final textTheme = Theme.of(context).textTheme;

    late final String title;
    late final String body;
    late final Widget action;

    switch (engine) {
      case ChatEngine.onDevice:
        title = tr('chat.unavailable.on_device_title');
        body = tr('chat.unavailable.on_device_body', namedArgs: {'size': viewModel.onDeviceModelSizeLabel});
        action = viewModel.isDownloadingModel
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 200,
                    child: LinearProgressIndicator(
                      value: viewModel.modelDownloadProgress > 0 ? viewModel.modelDownloadProgress : null,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'settings.ai.model_downloading_pct',
                      namedArgs: {'pct': '${(viewModel.modelDownloadProgress * 100).round()}'},
                    ),
                    style: textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              )
            : FilledButton.icon(
                key: const ValueKey('chat-download-model-button'),
                onPressed: viewModel.downloadOnDeviceModel,
                icon: const Icon(LucideIcons.download, size: 16),
                label: Text(tr('chat.unavailable.download_button')),
              );
      case ChatEngine.byokCloud when !viewModel.hasByokKey:
        title = tr('chat.unavailable.byok_title');
        body = tr('chat.unavailable.byok_body');
        action = FilledButton.icon(
          key: const ValueKey('chat-open-ai-settings-button'),
          onPressed: () => context.push('/settings/ai'),
          icon: const Icon(LucideIcons.settings, size: 16),
          label: Text(tr('chat.unavailable.open_ai_settings')),
        );
      case ChatEngine.byokCloud:
      case ChatEngine.premiumCloud:
        title = tr('chat.unavailable.cloud_title');
        body = tr('chat.unavailable.cloud_body');
        action = Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('chat-switch-on-device-button'),
              onPressed: viewModel.switchToOnDevice,
              icon: const Icon(LucideIcons.cpu, size: 16),
              label: Text(tr('chat.unavailable.switch_on_device')),
            ),
            FilledButton.icon(
              key: const ValueKey('chat-open-ai-settings-button'),
              onPressed: () => context.push('/settings/ai'),
              icon: const Icon(LucideIcons.settings, size: 16),
              label: Text(tr('chat.unavailable.open_ai_settings')),
            ),
          ],
        );
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: colors.primaryContainer.withValues(alpha: 0.3), shape: BoxShape.circle),
              child: Icon(LucideIcons.sparkles, size: 32, color: colors.primary),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              key: const ValueKey('chat-unavailable-title'),
              style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: colors.onSurface),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              body,
              key: const ValueKey('chat-unavailable-body'),
              style: textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            action,
            if (viewModel.modelDownloadError != null) ...[
              const SizedBox(height: 12),
              Text(
                viewModel.modelDownloadError!,
                style: textTheme.bodySmall?.copyWith(color: colors.error),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
