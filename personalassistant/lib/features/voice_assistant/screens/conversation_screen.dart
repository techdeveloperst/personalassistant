
import 'package:flutter/material.dart';

import '../models/assistant_message.dart';
import '../providers/conversation_provider.dart';
import '../providers/voice_assistant_provider.dart';

/// Main chat interface for Personal Assistant – Kutty.
///
/// The screen deliberately delegates command handling, voice lifecycle,
/// confirmation and message persistence to the existing providers. It does
/// not create a second command pipeline or write duplicate chat messages.
class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.conversationProvider,
    required this.voiceAssistantProvider,
  });

  final ConversationProvider conversationProvider;
  final VoiceAssistantProvider voiceAssistantProvider;

  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSending = false;
  bool _isPreparingConversation = false;
  String? _screenError;

  ConversationProvider get _conversation => widget.conversationProvider;
  VoiceAssistantProvider get _assistant => widget.voiceAssistantProvider;

  @override
  void initState() {
    super.initState();
    _conversation.addListener(_handleConversationChanged);
    _assistant.addListener(_handleAssistantChanged);
  }

  @override
  void dispose() {
    _conversation.removeListener(_handleConversationChanged);
    _assistant.removeListener(_handleAssistantChanged);
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleConversationChanged() {
    if (!mounted) return;
    setState(() {});
    _scrollToLatest();
  }

  void _handleAssistantChanged() {
    if (!mounted) return;
    setState(() {});
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<bool> _ensureConversation() async {
    if (_conversation.hasCurrentConversation) return true;
    if (_isPreparingConversation) return false;

    setState(() {
      _isPreparingConversation = true;
      _screenError = null;
    });

    try {
      // The provider initializes the local Drift schema and loads history.
      final initialized = await _conversation.initialize();
      if (!mounted) return false;
      if (initialized.isFailure) {
        setState(() {
          _screenError = initialized.message ??
              'Could not open local conversation storage.';
        });
        return false;
      }

      if (!_conversation.hasCurrentConversation) {
        final id = 'conversation_${DateTime.now().microsecondsSinceEpoch}';
        final created = await _conversation.createConversation(
          conversationId: id,
        );
        if (!mounted) return false;
        if (created.isFailure) {
          setState(() {
            _screenError = created.message ?? 'Could not start a conversation.';
          });
          return false;
        }
      }
      return _conversation.hasCurrentConversation;
    } catch (error) {
      if (mounted) {
        setState(() {
          _screenError = 'Unable to prepare the conversation: $error';
        });
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isPreparingConversation = false);
      }
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending || _assistant.isProcessing) return;

    setState(() {
      _isSending = true;
      _screenError = null;
    });

    try {
      final ready = await _ensureConversation();
      if (!mounted || !ready) return;

      _messageController.clear();
      // submitText handles typed wake phrase activation and normal commands.
      // The provider also records user/assistant messages in ConversationProvider.
      await _assistant.submitText(text);
      if (mounted) _scrollToLatest();
    } catch (error) {
      if (mounted) {
        setState(() => _screenError = 'Could not send your message: $error');
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<void> _toggleMicrophone() async {
    if (_assistant.isListening) {
      await _assistant.stopListening();
      return;
    }

    final ready = await _ensureConversation();
    if (!mounted || !ready) return;

    final started = await _assistant.startListening();
    if (!mounted) return;
    if (!started) {
      final statusMessage = _assistant.state.statusMessage;
      setState(() {
        _screenError = statusMessage?.isNotEmpty == true
            ? statusMessage
            : 'Could not start microphone listening. Check microphone permission.';
      });
    } else {
      setState(() => _screenError = null);
    }
  }

  Future<void> _confirmCommand() async {
    setState(() => _screenError = null);
    await _assistant.confirmCurrentCommand();
    if (mounted) setState(() {});
  }

  Future<void> _rejectCommand() async {
    setState(() => _screenError = null);
    await _assistant.rejectCurrentCommand();
    if (mounted) setState(() {});
  }

  String _activityLabel() {
    if (_assistant.isListening) return '${_assistant.assistantName} is listening…';
    if (_assistant.isProcessing) return '${_assistant.assistantName} is thinking…';
    if (_assistant.isSpeaking) return '${_assistant.assistantName} is speaking…';
    if (_assistant.isAssistantActivated) return '${_assistant.assistantName} is ready for your command';
    return 'Ready when you are';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messages = _conversation.messages
        .where((message) => !message.isHidden)
        .toList(growable: false);
    final waitingForConfirmation = _assistant.state.isWaitingForConfirmation;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Icon(Icons.auto_awesome, color: theme.colorScheme.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_assistant.assistantName),
                  Text(
                    _activityLabel(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Stop speaking',
            onPressed: _assistant.isSpeaking ? _assistant.stopSpeaking : null,
            icon: const Icon(Icons.volume_off_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_assistant.isListening || _assistant.isProcessing || _assistant.isSpeaking)
              _ActivityBanner(
                label: _activityLabel(),
                icon: _assistant.isListening
                    ? Icons.hearing
                    : _assistant.isSpeaking
                    ? Icons.volume_up
                    : Icons.psychology_alt,
              ),
            if (_screenError != null)
              _ErrorBanner(
                message: _screenError!,
                onClose: () => setState(() => _screenError = null),
              ),
            Expanded(
              child: messages.isEmpty
                  ? _EmptyConversation(
                assistantName: _assistant.assistantName,
                wakePhrase: _assistant.wakePhrase,
                onSuggestionTap: (value) {
                  _messageController.text = value;
                  _messageController.selection = TextSelection.collapsed(
                    offset: value.length,
                  );
                },
              )
                  : ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                itemCount: messages.length,
                itemBuilder: (context, index) => _MessageBubble(
                  message: messages[index],
                  assistantName: _assistant.assistantName,
                ),
              ),
            ),
            if (waitingForConfirmation)
              _ConfirmationPanel(
                onConfirm: _confirmCommand,
                onReject: _rejectCommand,
                isBusy: _assistant.isProcessing,
              ),
            _Composer(
              controller: _messageController,
              isSending: _isSending || _assistant.isProcessing || _isPreparingConversation,
              isListening: _assistant.isListening,
              assistantName: _assistant.assistantName,
              onSend: _sendMessage,
              onMicrophone: _toggleMicrophone,
            ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.assistantName,
  });

  final AssistantMessage message;
  final String assistantName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.role == AssistantMessageRole.user;
    final isSystem = message.role == AssistantMessageRole.system;
    final alignment = isSystem
        ? Alignment.center
        : isUser
        ? Alignment.centerRight
        : Alignment.centerLeft;
    final background = isSystem
        ? theme.colorScheme.surfaceContainerHighest
        : isUser
        ? theme.colorScheme.primaryContainer
        : theme.colorScheme.surfaceContainer;
    final foreground = isUser
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;

    return Align(
      alignment: alignment,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.82,
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isUser ? 18 : 5),
              bottomRight: Radius.circular(isUser ? 5 : 18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isSystem)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    isUser ? 'You' : assistantName,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: foreground.withValues(alpha: 0.7),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Text(
                message.content,
                style: theme.textTheme.bodyMedium?.copyWith(color: foreground),
              ),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.isVoiceInput) ...[
                    Icon(Icons.mic, size: 12, color: foreground.withValues(alpha: 0.65)),
                    const SizedBox(width: 3),
                  ],
                  Text(
                    _formatTime(message.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: foreground.withValues(alpha: 0.6),
                    ),
                  ),
                  if (message.hasFailed) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.error_outline, size: 13, color: theme.colorScheme.error),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $period';
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.isSending,
    required this.isListening,
    required this.assistantName,
    required this.onSend,
    required this.onMicrophone,
  });

  final TextEditingController controller;
  final bool isSending;
  final bool isListening;
  final String assistantName;
  final VoidCallback onSend;
  final VoidCallback onMicrophone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton.filledTonal(
              tooltip: isListening ? 'Stop listening' : 'Tap to speak',
              onPressed: isSending ? null : onMicrophone,
              icon: Icon(isListening ? Icons.stop : Icons.mic),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => isSending ? null : onSend(),
                decoration: InputDecoration(
                  hintText: 'Message $assistantName…',
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              tooltip: 'Send message',
              onPressed: isSending ? null : onSend,
              icon: isSending
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
                  : const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmationPanel extends StatelessWidget {
  const _ConfirmationPanel({
    required this.onConfirm,
    required this.onReject,
    required this.isBusy,
  });

  final VoidCallback onConfirm;
  final VoidCallback onReject;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline, color: theme.colorScheme.onTertiaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Kutty needs your confirmation',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: isBusy ? null : onReject,
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: isBusy ? null : onConfirm,
                  child: const Text('Confirm'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActivityBanner extends StatelessWidget {
  const _ActivityBanner({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      color: theme.colorScheme.secondaryContainer,
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.onSecondaryContainer),
          const SizedBox(width: 9),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onClose});

  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: theme.colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: theme.colorScheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: Icon(Icons.close, color: theme.colorScheme.onErrorContainer),
          ),
        ],
      ),
    );
  }
}

class _EmptyConversation extends StatelessWidget {
  const _EmptyConversation({
    required this.assistantName,
    required this.wakePhrase,
    required this.onSuggestionTap,
  });

  final String assistantName;
  final String wakePhrase;
  final ValueChanged<String> onSuggestionTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final suggestions = <String>[
      'What can you help me with?',
      'Set a reminder',
      'Open WhatsApp',
    ];

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.auto_awesome,
                size: 38,
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Hello! I’m $assistantName.',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'Type a message or say “$wakePhrase” to get started.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: suggestions
                  .map(
                    (suggestion) => ActionChip(
                  label: Text(suggestion),
                  onPressed: () => onSuggestionTap(suggestion),
                ),
              )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}
