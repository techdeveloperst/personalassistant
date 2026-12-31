import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../settings/screens/settings_screen.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

import '../models/assistant_message.dart';
import '../providers/conversation_provider.dart';
import '../providers/voice_assistant_provider.dart';

class VoiceAssistantScreen extends StatefulWidget {
  const VoiceAssistantScreen({
    super.key,
    this.onOpenConversationHistory,
    this.onOpenSettings,
  });

  final VoidCallback? onOpenConversationHistory;
  final VoidCallback? onOpenSettings;

  @override
  State<VoiceAssistantScreen> createState() =>
      _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState
    extends State<VoiceAssistantScreen> {
  final TextEditingController _messageController =
  TextEditingController();

  final ScrollController _scrollController =
  ScrollController();

  bool _isSubmitting = false;
  bool _isInitializing = true;
  bool _initializationFailed = false;
  bool _isMicrophoneActionRunning = false;
  bool? _microphoneActionIsStarting;
  String? _microphoneActionError;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(_handleMessageChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeAssistant();
    });
  }

  void _handleMessageChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _initializeAssistant() async {
    if (!mounted) return;

    final provider = context.read<VoiceAssistantProvider>();

    try {
      final success = await provider.initialize();

      if (!mounted) return;

      setState(() {
        _isInitializing = false;
        _initializationFailed = !success;
      });

      if (success) {
        _scrollToBottom();
      }
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _isInitializing = false;
        _initializationFailed = true;
      });
    }
  }

  @override
  void dispose() {
    _messageController.removeListener(_handleMessageChanged);
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ==========================================================================
  // MAIN BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    return Consumer2<VoiceAssistantProvider, ConversationProvider>(
      builder: (context, assistant, conversation, child) {
        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: _buildAppBar(context, assistant),
          body: SafeArea(
            child: _isInitializing
                ? _buildLoadingView()
                : _buildMainContent(
              context,
              assistant,
              conversation,
            ),
          ),
        );
      },
    );
  }

  // ==========================================================================
  // APP BAR
  // ==========================================================================

  PreferredSizeWidget _buildAppBar(
      BuildContext context,
      VoiceAssistantProvider assistant,
      ) {
    return AppBar(
      elevation: 0,
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(
          Icons.arrow_back_rounded,
          color: AppColors.textPrimary,
        ),
      ),
      titleSpacing: 0,
      title: Row(
        children: [
          Container(
            width: 39,
            height: 39,
            decoration: BoxDecoration(
              gradient: AppColors.assistantGradient,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
              size: 23,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  assistant.assistantName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleMedium.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                _buildConnectionLabel(assistant),
              ],
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Conversation history',
          onPressed: widget.onOpenConversationHistory,
          icon: const Icon(
            Icons.history_rounded,
            color: AppColors.textSecondary,
          ),
        ),
        IconButton(
          tooltip: 'Assistant settings',
          onPressed: () {
            // Always provide an active tap handler. The previous optional
            // callback could be null, disabling this IconButton in Flutter.
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
                settings: const RouteSettings(name: '/settings'),
              ),
            );
          },
          icon: const Icon(
            Icons.settings_outlined,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 5),
      ],
    );
  }

  Widget _buildConnectionLabel(
      VoiceAssistantProvider assistant,
      ) {
    final serviceRunning = assistant.state.isWakeWordServiceRunning;
    final wakeListening = assistant.state.isWakeWordListening;
    final wakeWordError = _hasWakeWordError(assistant);

    final String label;
    final Color indicatorColor;

    final statusMessage =
        assistant.state.statusMessage?.trim().toLowerCase() ?? '';

    if (statusMessage.contains('saying goodbye') ||
        statusMessage.contains('goodbye completed')) {
      label = 'Kutty is saying goodbye';
      indicatorColor = AppColors.speaking;
    } else if (_isMicrophoneActionRunning) {
      label = _microphoneActionIsStarting == true
          ? 'Starting microphone'
          : 'Stopping microphone';
      indicatorColor = AppColors.warning;
    } else if (assistant.isListening) {
      label = 'Listening for your command';
      indicatorColor = AppColors.listening;
    } else if (assistant.isSpeaking) {
      label = 'Kutty is speaking';
      indicatorColor = AppColors.speaking;
    } else if (assistant.isProcessing) {
      label = 'Processing your request';
      indicatorColor = AppColors.processing;
    } else if (wakeWordError && !wakeListening) {
      label = 'Wake-word service needs attention';
      indicatorColor = AppColors.error;
    } else if (wakeListening && serviceRunning) {
      label = 'Wake-word detection active';
      indicatorColor = AppColors.success;
    } else if (serviceRunning && !wakeListening) {
      label = 'Service running · detector paused';
      indicatorColor = AppColors.warning;
    } else if (assistant.isInitialized) {
      label = 'Assistant ready · microphone idle';
      indicatorColor = AppColors.textSecondary;
    } else {
      label = 'Not connected';
      indicatorColor = AppColors.error;
    }

    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: indicatorColor,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelSmall.copyWith(
              color: indicatorColor,
            ),
          ),
        ),
      ],
    );
  }

  bool _hasWakeWordError(VoiceAssistantProvider assistant) {
    final code = assistant.state.errorCode?.trim().toUpperCase() ?? '';
    return code.startsWith('WAKE_WORD') ||
        code == 'MICROPHONE_PERMISSION_REQUIRED';
  }

  // ==========================================================================
  // LOADING VIEW
  // ==========================================================================

  Widget _buildLoadingView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              gradient: AppColors.assistantGradient,
              borderRadius: BorderRadius.circular(27),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.2),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              size: 42,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 22),
          const CircularProgressIndicator(
            color: AppColors.primary,
          ),
          const SizedBox(height: 16),
          Text(
            'Preparing Kutty...',
            style: AppTextStyles.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Setting up your personal assistant',
            style: AppTextStyles.bodySmall,
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // MAIN CONTENT
  // ==========================================================================

  Widget _buildMainContent(
      BuildContext context,
      VoiceAssistantProvider assistant,
      ConversationProvider conversation,
      ) {
    if (_initializationFailed && !assistant.isInitialized) {
      return _buildInitializationError();
    }

    // Keep the microphone/input controls anchored at the bottom. The status,
    // enrollment panel, conversation and pending-action cards share one
    // scrollable area so short screens cannot overflow vertically.
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.zero,
            children: [
              _buildAssistantStatusCard(assistant),
              _buildWakeWordAndEnrollmentPanel(assistant),
              _buildConversationList(
                context,
                assistant,
                conversation,
              ),
              _buildPendingActionArea(context, assistant, conversation),
            ],
          ),
        ),
        _buildInputArea(assistant),
      ],
    );
  }

  // ==========================================================================
  // INITIALIZATION ERROR
  // ==========================================================================

  Widget _buildInitializationError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: AppColors.errorLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.mic_off_rounded,
                color: AppColors.error,
                size: 36,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Unable to start Kutty',
              style: AppTextStyles.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 9),
            Text(
              'Please check the assistant settings and permissions, '
                  'then try again.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: () {
                setState(() {
                  _isInitializing = true;
                  _initializationFailed = false;
                });

                _initializeAssistant();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // ASSISTANT STATUS CARD
  // ==========================================================================

  Widget _buildAssistantStatusCard(
      VoiceAssistantProvider assistant,
      ) {
    final status = _getAssistantStatus(assistant);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: AppColors.softGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        children: [
          _buildAssistantAvatar(assistant),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.title,
                  style: AppTextStyles.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  status.subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _buildStatusIcon(status),
        ],
      ),
    );
  }

  Widget _buildAssistantAvatar(
      VoiceAssistantProvider assistant,
      ) {
    final color = assistant.isListening
        ? AppColors.listening
        : assistant.isSpeaking
        ? AppColors.speaking
        : assistant.isProcessing
        ? AppColors.processing
        : AppColors.primary;

    return Container(
      width: 53,
      height: 53,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Icon(
        assistant.isListening
            ? Icons.graphic_eq_rounded
            : assistant.isSpeaking
            ? Icons.volume_up_rounded
            : assistant.isProcessing
            ? Icons.psychology_alt_rounded
            : Icons.smart_toy_rounded,
        color: color,
        size: 29,
      ),
    );
  }

  Widget _buildStatusIcon(_AssistantDisplayStatus status) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(
        status.icon,
        size: 18,
        color: status.color,
      ),
    );
  }

  _AssistantDisplayStatus _getAssistantStatus(
      VoiceAssistantProvider assistant,
      ) {
    final statusMessage =
        assistant.state.statusMessage?.trim().toLowerCase() ?? '';

    // Reflect the manual microphone transition while the provider/native
    // bridge is completing the start or stop request.
    if (_isMicrophoneActionRunning) {
      final isStarting = _microphoneActionIsStarting == true;
      return _AssistantDisplayStatus(
        title: isStarting ? 'Starting microphone...' : 'Stopping microphone...',
        subtitle: isStarting
            ? 'Preparing the microphone and handing audio to command recognition.'
            : 'Kutty is safely stopping command listening.',
        icon: isStarting ? Icons.mic_rounded : Icons.mic_off_rounded,
        color: AppColors.warning,
      );
    }

    // Goodbye is a short transition state while TTS finishes and the native
    // wake-word listener is restored.
    if (statusMessage.contains('saying goodbye') ||
        statusMessage.contains('goodbye completed')) {
      return const _AssistantDisplayStatus(
        title: 'Goodbye',
        subtitle: 'Kutty is finishing the goodbye message and returning to wake-word standby.',
        icon: Icons.waving_hand_rounded,
        color: AppColors.speaking,
      );
    }

    if (assistant.isListening) {
      return const _AssistantDisplayStatus(
        title: 'Listening for your command',
        subtitle: 'Kutty is active. Speak your command now.',
        icon: Icons.mic_rounded,
        color: AppColors.listening,
      );
    }

    if (assistant.isAssistantActivated) {
      return const _AssistantDisplayStatus(
        title: 'Kutty activated',
        subtitle: 'Wake phrase accepted. Kutty is ready for your command.',
        icon: Icons.check_circle_rounded,
        color: AppColors.success,
      );
    }

    if (assistant.isSpeaking) {
      return const _AssistantDisplayStatus(
        title: 'Responding...',
        subtitle: 'Kutty is speaking its reply.',
        icon: Icons.volume_up_rounded,
        color: AppColors.speaking,
      );
    }

    if (assistant.isProcessing) {
      return const _AssistantDisplayStatus(
        title: 'Thinking...',
        subtitle: 'Understanding your request.',
        icon: Icons.psychology_alt_rounded,
        color: AppColors.processing,
      );
    }

    if (assistant.state.isWaitingForConfirmation) {
      return const _AssistantDisplayStatus(
        title: 'Waiting for confirmation',
        subtitle: 'Please review the requested action below.',
        icon: Icons.verified_user_outlined,
        color: AppColors.warning,
      );
    }

    if (assistant.state.isWaitingForPermission) {
      return const _AssistantDisplayStatus(
        title: 'Permission required',
        subtitle: 'An Android permission is needed.',
        icon: Icons.security_rounded,
        color: AppColors.warning,
      );
    }

    if (assistant.state.isWaitingForUserInput) {
      return const _AssistantDisplayStatus(
        title: 'Need more information',
        subtitle: 'Please provide the missing details.',
        icon: Icons.chat_bubble_outline_rounded,
        color: AppColors.info,
      );
    }

    if (_hasWakeWordError(assistant) &&
        !assistant.state.isWakeWordListening) {
      final message = assistant.state.errorMessage?.trim() ?? '';
      return _AssistantDisplayStatus(
        title: 'Wake-word service needs attention',
        subtitle: message.isNotEmpty
            ? message
            : 'Wake-word detection could not be started. Check permissions and service settings.',
        icon: Icons.error_outline_rounded,
        color: AppColors.error,
      );
    }

    if (assistant.state.isWakeWordListening) {
      return _AssistantDisplayStatus(
        title: 'Standby · waiting for wake phrase',
        subtitle: 'Say "${assistant.wakePhrase}" to activate ${assistant.assistantName}.',
        icon: Icons.hearing_rounded,
        color: AppColors.success,
      );
    }

    if (assistant.state.isWakeWordServiceRunning) {
      return const _AssistantDisplayStatus(
        title: 'Wake-word service running',
        subtitle: 'The service is active, but wake-word listening is not confirmed.',
        icon: Icons.hearing_disabled_rounded,
        color: AppColors.warning,
      );
    }

    return const _AssistantDisplayStatus(
      title: 'Standby · microphone idle',
      subtitle: 'Wake-word detection is not active. Enable background listening in Settings or tap Speak to Kutty.',
      icon: Icons.check_circle_outline_rounded,
      color: AppColors.textSecondary,
    );
  }

  // ==========================================================================
  // WAKE-WORD STATUS
  // ==========================================================================

  Widget _buildWakeWordAndEnrollmentPanel(
      VoiceAssistantProvider assistant,
      ) {
    final detectorReady = assistant.isWakeWordDetectorInitialized;
    final wakeListening = assistant.state.isWakeWordListening;
    final serviceRunning = assistant.state.isWakeWordServiceRunning;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.hearing_rounded,
                color: AppColors.primary,
                size: 21,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Wake-word detection',
                  style: AppTextStyles.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _buildSmallStatusChip(
                detectorReady ? 'Detector ready' : 'Not initialized',
                detectorReady ? AppColors.success : AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _buildSmallStatusChip(
                serviceRunning
                    ? 'Foreground service running'
                    : 'Foreground service stopped',
                serviceRunning ? AppColors.success : AppColors.textSecondary,
              ),
              _buildSmallStatusChip(
                wakeListening ? 'Standby listening' : 'Detector paused',
                wakeListening ? AppColors.success : AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Say "${assistant.wakePhrase}" to activate ${assistant.assistantName}.',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Wake-word activation checks the custom phrase only. Voice matching is not required.',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            wakeListening && serviceRunning
                ? 'Standby is active. Say "${assistant.wakePhrase}" whenever you need Kutty.'
                : serviceRunning
                ? 'The foreground service is running, but wake-word detection is not confirmed.'
                : 'Enable background listening in Settings to keep wake-word detection active.',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (_hasWakeWordError(assistant) && !wakeListening) ...[
            const SizedBox(height: 10),
            _buildWakeWordErrorNotice(assistant),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                try {
                  final refreshed = await assistant.refreshWakeWordStatus();
                  if (!mounted) return;
                  if (!refreshed) {
                    _showSnackBar(
                      assistant.state.errorMessage ??
                          'Wake-word status could not be refreshed.',
                    );
                  }
                } catch (error) {
                  if (mounted) {
                    _showSnackBar('Unable to refresh wake-word status: $error');
                  }
                }
              },
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Refresh status'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWakeWordErrorNotice(VoiceAssistantProvider assistant) {
    final message = assistant.state.errorMessage?.trim() ?? '';
    final code = assistant.state.errorCode?.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.error.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.error,
            size: 19,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Wake-word service error${code == null || code.isEmpty ? '' : ' · $code'}',
                  style: AppTextStyles.labelMedium.copyWith(
                    color: AppColors.error,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message.isEmpty
                      ? 'The Android foreground service or microphone did not become ready.'
                      : message,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSmallStatusChip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: AppTextStyles.labelSmall.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ==========================================================================
  // CONVERSATION LIST
  // ==========================================================================

  Widget _buildConversationList(
      BuildContext context,
      VoiceAssistantProvider assistant,
      ConversationProvider conversation,
      ) {
    final messages = conversation.messages;

    if (messages.isEmpty) {
      return _buildEmptyConversation(assistant);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Column(
        children: [
          for (final message in messages)
            KeyedSubtree(
              key: ValueKey(message.id),
              child: _buildMessageBubble(message, assistant),
            ),
        ],
      ),
    );
  }

  // ==========================================================================
  // EMPTY CONVERSATION
  // ==========================================================================

  Widget _buildEmptyConversation(
      VoiceAssistantProvider assistant,
      ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: 28,
          vertical: 20,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 106,
              height: 106,
              decoration: BoxDecoration(
                gradient: AppColors.assistantGradient,
                borderRadius: BorderRadius.circular(35),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.2),
                    blurRadius: 30,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: const Icon(
                Icons.smart_toy_rounded,
                size: 58,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Hello! I am ${assistant.assistantName}',
              style: AppTextStyles.headlineSmall.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 9),
            Text(
              'Your personal assistant. What can I help you with today?',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 25),
            _buildSuggestionChip(
              'Set an alarm for 6 AM',
              Icons.alarm_rounded,
            ),
            const SizedBox(height: 9),
            _buildSuggestionChip(
              'Create a note',
              Icons.note_add_outlined,
            ),
            const SizedBox(height: 9),
            _buildSuggestionChip(
              'Open WhatsApp',
              Icons.chat_rounded,
            ),
            const SizedBox(height: 9),
            _buildSuggestionChip(
              'What can you do?',
              Icons.lightbulb_outline_rounded,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionChip(
      String text,
      IconData icon,
      ) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () {
          _messageController.text = text;
          _submitText();
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 12,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 19,
                color: AppColors.primary,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  text,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios_rounded,
                size: 13,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // MESSAGE BUBBLE
  // ==========================================================================

  Widget _buildMessageBubble(
      AssistantMessage message,
      VoiceAssistantProvider assistant,
      ) {
    final isUser = message.isUserMessage;
    final isSystem = message.isSystemMessage;

    final alignment = isUser
        ? Alignment.centerRight
        : Alignment.centerLeft;

    final backgroundColor = isUser
        ? AppColors.primary
        : isSystem
        ? AppColors.warningLight
        : AppColors.surface;

    final foregroundColor = isUser
        ? Colors.white
        : AppColors.textPrimary;

    return Align(
      alignment: alignment,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.84,
        ),
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(isUser ? 18 : 5),
            bottomRight: Radius.circular(isUser ? 5 : 18),
          ),
          border: isUser
              ? null
              : Border.all(color: AppColors.borderLight),
          boxShadow: isUser
              ? []
              : [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isUser) ...[
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSystem
                        ? Icons.info_outline_rounded
                        : Icons.smart_toy_rounded,
                    size: 14,
                    color: isSystem
                        ? AppColors.warningDark
                        : AppColors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isSystem ? 'SYSTEM' : assistant.assistantName,
                    style: AppTextStyles.labelSmall.copyWith(
                      color: isSystem
                          ? AppColors.warningDark
                          : AppColors.primary,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Text(
              message.content,
              style: AppTextStyles.bodyMedium.copyWith(
                color: foregroundColor,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatTime(message.createdAt),
                  style: AppTextStyles.labelSmall.copyWith(
                    color: isUser
                        ? Colors.white70
                        : AppColors.textTertiary,
                  ),
                ),
                if (message.isProcessing) ...[
                  const SizedBox(width: 7),
                  SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      color: isUser
                          ? Colors.white
                          : AppColors.primary,
                    ),
                  ),
                ],
                if (message.hasFailed) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppColors.error,
                    size: 14,
                  ),
                ],
                if (message.isVoiceInput) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.mic_none_rounded,
                    size: 13,
                    color: isUser
                        ? Colors.white70
                        : AppColors.textTertiary,
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  // ==========================================================================
  // PENDING ACTION AREA
  // ==========================================================================

  Widget _buildPendingActionArea(
      BuildContext context,
      VoiceAssistantProvider assistant,
      ConversationProvider conversation,
      ) {
    if (assistant.state.isWaitingForConfirmation) {
      return _buildConfirmationCard(assistant);
    }

    if (assistant.state.isWaitingForPermission) {
      return _buildPermissionCard(assistant);
    }

    if (assistant.state.isWaitingForAppApproval) {
      return _buildAppApprovalCard(assistant);
    }

    if (assistant.state.isWaitingForUserInput) {
      return _buildFollowUpHint();
    }

    return const SizedBox.shrink();
  }

  Widget _buildConfirmationCard(
      VoiceAssistantProvider assistant,
      ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppColors.warningLight,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: AppColors.warning.withValues(alpha: 0.35),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.verified_user_outlined,
                color: AppColors.warningDark,
              ),
              SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Confirmation required',
                  style: TextStyle(
                    color: AppColors.warningDark,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            assistant.state.currentResponse.isNotEmpty
                ? assistant.state.currentResponse
                : 'Do you want me to continue with this action?',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => _rejectCommand(assistant),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(
                      color: AppColors.error,
                    ),
                  ),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => _confirmCommand(assistant),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                  ),
                  child: const Text('Confirm'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionCard(
      VoiceAssistantProvider assistant,
      ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.infoLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.info.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.security_rounded,
            color: AppColors.info,
            size: 25,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              assistant.state.currentResponse.isNotEmpty
                  ? assistant.state.currentResponse
                  : 'This action requires an Android permission.',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppApprovalCard(
      VoiceAssistantProvider assistant,
      ) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warningLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.warning.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.apps_rounded,
            color: AppColors.warningDark,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              assistant.state.currentResponse.isNotEmpty
                  ? assistant.state.currentResponse
                  : 'Please approve this app before using it.',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFollowUpHint() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.blueBackground,
        borderRadius: BorderRadius.circular(13),
      ),
      child: const Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            color: AppColors.info,
            size: 19,
          ),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Please type or say the missing information.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // INPUT AREA
  // ==========================================================================

  Widget _buildInputArea(
      VoiceAssistantProvider assistant,
      ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(
            color: AppColors.border.withValues(alpha: 0.8),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_microphoneActionError != null &&
              _microphoneActionError!.trim().isNotEmpty) ...[
            _buildMicrophoneErrorNotice(),
            const SizedBox(height: 10),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: _buildTextInput(assistant),
              ),
              const SizedBox(width: 10),
              _buildSendButton(assistant),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _buildMicrophoneButton(assistant),
              ),
              const SizedBox(width: 12),
              _buildWakeWordIndicator(assistant),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTextInput(
      VoiceAssistantProvider assistant,
      ) {
    return Container(
      constraints: const BoxConstraints(
        minHeight: 48,
        maxHeight: 120,
      ),
      decoration: BoxDecoration(
        color: AppColors.inputBackground,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.border,
        ),
      ),
      child: TextField(
        controller: _messageController,
        minLines: 1,
        maxLines: 4,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => _submitText(),
        enabled: !_isSubmitting,
        decoration: InputDecoration(
          hintText: 'Message ${assistant.assistantName}...',
          hintStyle: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textHint,
          ),
          prefixIcon: const Icon(
            Icons.chat_bubble_outline_rounded,
            color: AppColors.textTertiary,
            size: 20,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 13,
          ),
        ),
        style: AppTextStyles.bodyMedium.copyWith(
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  Widget _buildSendButton(
      VoiceAssistantProvider assistant,
      ) {
    final canSend = _messageController.text.trim().isNotEmpty;

    return SizedBox(
      width: 49,
      height: 49,
      child: Material(
        color: canSend
            ? AppColors.primary
            : AppColors.primary.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: _isSubmitting || !canSend
              ? null
              : _submitText,
          borderRadius: BorderRadius.circular(15),
          child: _isSubmitting
              ? const Padding(
            padding: EdgeInsets.all(14),
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Icon(
            Icons.send_rounded,
            color: Colors.white,
            size: 21,
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // MICROPHONE BUTTON
  // ==========================================================================

  Widget _buildMicrophoneButton(
      VoiceAssistantProvider assistant,
      ) {
    // The button represents the manual command session only.
    // Background wake-word standby is independent and must not make this
    // button display Stop Kutty.
    final listening = assistant.isListening;
    final busy = _isSubmitting ||
        _isMicrophoneActionRunning ||
        (!listening && (assistant.isSpeaking || assistant.isProcessing));
    final Color buttonColor = listening ? AppColors.error : AppColors.primary;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: busy ? null : () => _toggleListening(assistant),
        borderRadius: BorderRadius.circular(17),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 53,
          decoration: BoxDecoration(
            gradient: listening
                ? const LinearGradient(
              colors: [AppColors.error, Color(0xFFEF7180)],
            )
                : AppColors.assistantGradient,
            borderRadius: BorderRadius.circular(17),
            boxShadow: [
              BoxShadow(
                color: buttonColor.withValues(alpha: 0.2),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isMicrophoneActionRunning)
                const SizedBox(
                  width: 19,
                  height: 19,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              else
                Icon(
                  listening ? Icons.stop_rounded : Icons.mic_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              const SizedBox(width: 9),
              Text(
                _isMicrophoneActionRunning
                    ? (_microphoneActionIsStarting == true
                    ? 'Starting...'
                    : 'Stopping...')
                    : listening
                    ? 'Stop Kutty'
                    : 'Speak to Kutty',
                style: AppTextStyles.labelLarge.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // WAKE WORD INDICATOR
  // ==========================================================================

  Widget _buildWakeWordIndicator(
      VoiceAssistantProvider assistant,
      ) {
    final enabled = assistant.state.isWakeWordListening;

    return Tooltip(
      message: enabled
          ? 'Wake-word detector is actively listening for ${assistant.wakePhrase}. Foreground service: ${assistant.state.isWakeWordServiceRunning ? 'running' : 'not confirmed'}.'
          : assistant.state.isWakeWordServiceRunning
          ? 'Foreground service is running, but wake-word detection is paused or not confirmed.'
          : 'Wake-word detector is idle and the foreground service is stopped.',
      child: Container(
        height: 53,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: enabled && assistant.state.isWakeWordServiceRunning
              ? AppColors.successLight
              : AppColors.inputBackground,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: enabled && assistant.state.isWakeWordServiceRunning
                ? AppColors.success.withValues(alpha: 0.25)
                : AppColors.border,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.hearing_rounded,
              size: 19,
              color: enabled && assistant.state.isWakeWordServiceRunning
                  ? AppColors.success
                  : AppColors.textTertiary,
            ),
            const SizedBox(height: 3),
            Text(
              enabled ? 'Detector on' : 'Detector idle',
              style: AppTextStyles.labelSmall.copyWith(
                color: enabled && assistant.state.isWakeWordServiceRunning
                    ? AppColors.success
                    : AppColors.textSecondary,
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================================================
  // SUBMIT TEXT
  // ==========================================================================

  Future<void> _submitText() async {
    if (_isSubmitting) return;

    final text = _messageController.text.trim();

    if (text.isEmpty) return;

    final assistant = context.read<VoiceAssistantProvider>();

    if (assistant.state.isWaitingForConfirmation) {
      _showSnackBar('Please confirm or cancel the pending action first.');
      return;
    }

    if (!assistant.isInitialized) {
      _showSnackBar('Kutty is not ready yet.');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    _messageController.clear();

    try {
      if (assistant.state.isWaitingForUserInput) {
        await assistant.continueCurrentCommand(text);
      } else {
        await assistant.submitText(text);
      }

      if (!mounted) return;

      _scrollToBottom();
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'Unable to send your message. Please try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // ==========================================================================
  // TOGGLE LISTENING
  // ==========================================================================

  Future<void> _toggleListening(
      VoiceAssistantProvider assistant,
      ) async {
    if (_isSubmitting || _isMicrophoneActionRunning) return;

    if (assistant.state.isWaitingForConfirmation ||
        assistant.state.isWaitingForPermission ||
        assistant.state.isWaitingForAppApproval) {
      _showSnackBar(
        'Please finish the pending action before starting voice input.',
      );
      return;
    }

    // Manual mode is command listening, not wake-word standby.
    // The background Sherpa detector has its own independent Settings toggle.
    final isStarting = !assistant.isListening;
    if (isStarting &&
        (assistant.isSpeaking || assistant.isProcessing)) {
      _showSnackBar('Please wait until Kutty finishes the current response.');
      return;
    }

    setState(() {
      _isMicrophoneActionRunning = true;
      _microphoneActionIsStarting = isStarting;
      _microphoneActionError = null;
    });

    try {
      if (!isStarting) {
        await assistant.stopListening();
        if (!mounted) return;

        if (assistant.isListening) {
          final message = assistant.state.errorMessage?.trim();
          _setMicrophoneActionError(
            message == null || message.isEmpty
                ? 'Kutty could not stop microphone listening. Please try again.'
                : message,
          );
        }
        return;
      }

      if (!assistant.isInitialized) {
        _setMicrophoneActionError('Please initialize Kutty first.');
        return;
      }

      final hasMicrophonePermission =
      await assistant.checkMicrophonePermission();

      if (!mounted) return;

      if (!hasMicrophonePermission) {
        final granted = await assistant.requestMicrophonePermission();

        if (!mounted) return;

        if (!granted) {
          _setMicrophoneActionError(
            assistant.state.errorMessage?.trim().isNotEmpty == true
                ? assistant.state.errorMessage!.trim()
                : 'Microphone permission is required. Please allow it to speak to Kutty.',
          );
          return;
        }
      }

      // Manual mode starts command recognition directly. It must not start
      // Sherpa wake-word detection or wait for the user to say "Hey Kutty".
      final success = await assistant.startListening();

      if (!mounted) return;

      if (!success || !assistant.isListening) {
        final message = assistant.state.errorMessage?.trim();
        _setMicrophoneActionError(
          message == null || message.isEmpty
              ? 'Kutty could not start microphone listening. Check microphone permission and try again.'
              : message,
        );
      } else {
        _scrollToBottom();
      }
    } catch (error) {
      if (mounted) {
        _setMicrophoneActionError('Unable to change microphone state: $error');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isMicrophoneActionRunning = false;
          _microphoneActionIsStarting = null;
        });
      }
    }
  }

  void _setMicrophoneActionError(String message) {
    if (!mounted) return;
    setState(() => _microphoneActionError = message);
    _showSnackBar(message);
  }

  Widget _buildMicrophoneErrorNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.error.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.mic_off_rounded,
            color: AppColors.error,
            size: 19,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _microphoneActionError!,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dismiss error',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: 28,
              minHeight: 28,
            ),
            onPressed: () {
              setState(() => _microphoneActionError = null);
            },
            icon: const Icon(
              Icons.close_rounded,
              size: 17,
              color: AppColors.error,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // CONFIRM COMMAND
  // ==========================================================================

  Future<void> _confirmCommand(
      VoiceAssistantProvider assistant,
      ) async {
    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final result =
      await assistant.confirmCurrentCommand();

      if (!mounted) return;

      if (result.isFailure) {
        _showSnackBar(result.responseMessage);
      }

      _scrollToBottom();
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'Unable to confirm this action.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // ==========================================================================
  // REJECT COMMAND
  // ==========================================================================

  Future<void> _rejectCommand(
      VoiceAssistantProvider assistant,
      ) async {
    if (_isSubmitting) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      await assistant.rejectCurrentCommand();

      if (!mounted) return;

      _scrollToBottom();
    } catch (_) {
      if (mounted) {
        _showSnackBar(
          'Unable to cancel this action.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // ==========================================================================
  // SCROLL
  // ==========================================================================

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;

      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  // ==========================================================================
  // SNACKBAR
  // ==========================================================================

  void _showSnackBar(String message) {
    if (!mounted || message.trim().isEmpty) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.textPrimary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
  }
}

// ============================================================================
// SCREEN-LOCAL STATUS MODEL
// ============================================================================

class _AssistantDisplayStatus {
  const _AssistantDisplayStatus({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
}

