import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/command_result.dart';
import '../providers/voice_assistant_provider.dart';
import '../widgets/voice_waveform.dart';

/// Dedicated press-to-talk screen for Personal Assistant – Kutty.
///
/// Responsibilities:
/// - Starts/stops the existing VoiceAssistantProvider speech-recognition flow.
/// - Displays live/final speech text and assistant responses.
/// - Sends typed follow-up information through the same command pipeline.
/// - Shows explicit confirmation controls when a command requires approval.
///
/// This screen does not access the microphone directly, recognize intents,
/// execute commands, or call an AI API. Those responsibilities stay in the
/// provider, command processor and Android native bridge.
class PressToTalkScreen extends StatefulWidget {
  const PressToTalkScreen({
    super.key,
    this.onOpenConversationHistory,
    this.onOpenSettings,
  });

  final VoidCallback? onOpenConversationHistory;
  final VoidCallback? onOpenSettings;

  @override
  State<PressToTalkScreen> createState() => _PressToTalkScreenState();
}

class _PressToTalkScreenState extends State<PressToTalkScreen> {
  final TextEditingController _textController = TextEditingController();
  final FocusNode _textFocusNode = FocusNode();

  VoiceAssistantProvider? _assistant;
  bool _initializationStarted = false;
  bool _isInitializing = true;
  bool _initializationFailed = false;
  bool _isSubmitting = false;
  bool _isStartingRecognition = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _assistant ??= context.read<VoiceAssistantProvider>();

    if (!_initializationStarted) {
      _initializationStarted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _initializeAssistant();
      });
    }
  }

  Future<void> _initializeAssistant() async {
    final assistant = _assistant;
    if (!mounted || assistant == null) return;

    if (assistant.isInitialized) {
      setState(() {
        _isInitializing = false;
        _initializationFailed = false;
      });
      return;
    }

    try {
      final initialized = await assistant.initialize();
      if (!mounted) return;

      setState(() {
        _isInitializing = false;
        _initializationFailed = !initialized && !assistant.isInitialized;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _initializationFailed = !assistant.isInitialized;
      });
    }
  }

  @override
  void dispose() {
    final assistant = _assistant;
    if (assistant?.isListening == true) {
      unawaited(assistant!.stopListening());
    }
    _textController.dispose();
    _textFocusNode.dispose();
    super.dispose();
  }

  Future<void> _toggleListening(VoiceAssistantProvider assistant) async {
    if (_isInitializing ||
        _isSubmitting ||
        _isStartingRecognition ||
        assistant.isProcessing) {
      return;
    }

    try {
      if (assistant.isListening) {
        await assistant.stopListening();
        return;
      }

      _textFocusNode.unfocus();
      setState(() => _isStartingRecognition = true);

      final started = await assistant.startListening(
        inputSource: CommandInputSource.voice,
      );

      if (!mounted) return;

      if (!started) {
        setState(() => _isStartingRecognition = false);
        _showRecognitionError(
          assistant,
          fallback:
          'Unable to start voice input. Check microphone permission and speech-recognition availability.',
        );
        return;
      }

      // A successful startListening() result can mean that the native start
      // request was queued. Wait for the provider's actual listening state;
      // do not show "Listening" merely because the request was accepted.
      for (var attempt = 0; attempt < 20; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (!mounted) return;

        if (assistant.isListening) {
          setState(() => _isStartingRecognition = false);
          return;
        }

        if (assistant.state.hasError) {
          setState(() => _isStartingRecognition = false);
          _showRecognitionError(
            assistant,
            fallback:
            'Speech recognition could not start. Check microphone permission and your Android speech-recognition settings.',
          );
          return;
        }
      }

      if (!mounted) return;
      setState(() => _isStartingRecognition = false);

      if (!assistant.isListening) {
        _showRecognitionError(
          assistant,
          fallback:
          'Android accepted the voice-input request, but microphone listening was not confirmed. Please try again.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isStartingRecognition = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to control voice input: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showRecognitionError(
      VoiceAssistantProvider assistant, {
        required String fallback,
      }) {
    final message = assistant.state.errorMessage?.trim();
    final displayMessage =
    message != null && message.isNotEmpty ? message : fallback;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(displayMessage),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _submitText(VoiceAssistantProvider assistant) async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSubmitting || assistant.isProcessing) return;

    setState(() => _isSubmitting = true);
    _textFocusNode.unfocus();

    try {
      if (assistant.isListening) {
        await assistant.stopListening();
      }

      if (assistant.state.isWaitingForUserInput) {
        await assistant.continueCurrentCommand(text);
      } else {
        await assistant.submitText(text);
      }

      if (mounted) {
        _textController.clear();
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to send your message: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _confirmCommand(VoiceAssistantProvider assistant) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      await assistant.confirmCurrentCommand();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to confirm this action: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _rejectCommand(VoiceAssistantProvider assistant) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);

    try {
      await assistant.rejectCurrentCommand();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to cancel this action: $error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _retryInitialization() async {
    if (!mounted) return;
    setState(() {
      _isInitializing = true;
      _initializationFailed = false;
    });
    await _initializeAssistant();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<VoiceAssistantProvider>(
      builder: (context, assistant, _) {
        return Scaffold(
          backgroundColor: AppColors.scaffoldBackground,
          appBar: _buildAppBar(assistant),
          body: SafeArea(
            child: _isInitializing
                ? _buildLoading()
                : _initializationFailed
                ? _buildInitializationError()
                : _buildContent(assistant),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(VoiceAssistantProvider assistant) {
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
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              gradient: AppColors.assistantGradient,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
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
                _buildHeaderStatus(assistant),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (widget.onOpenConversationHistory != null)
          IconButton(
            tooltip: 'Conversation history',
            onPressed: widget.onOpenConversationHistory,
            icon: const Icon(
              Icons.history_rounded,
              color: AppColors.textSecondary,
            ),
          ),
        if (widget.onOpenSettings != null)
          IconButton(
            tooltip: 'Assistant settings',
            onPressed: widget.onOpenSettings,
            icon: const Icon(
              Icons.settings_outlined,
              color: AppColors.textSecondary,
            ),
          ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildHeaderStatus(VoiceAssistantProvider assistant) {
    final state = assistant.state;
    final Color color;
    final String label;

    if (assistant.isListening) {
      color = AppColors.listening;
      label = 'Listening';
    } else if (assistant.isProcessing) {
      color = AppColors.processing;
      label = 'Processing';
    } else if (assistant.isSpeaking) {
      color = AppColors.speaking;
      label = 'Speaking';
    } else if (state.hasError) {
      color = AppColors.error;
      label = 'Needs attention';
    } else {
      color = AppColors.success;
      label = 'Ready';
    }

    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(color: color),
        ),
      ],
    );
  }

  Widget _buildLoading() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              gradient: AppColors.assistantGradient,
              borderRadius: BorderRadius.circular(25),
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
              size: 40,
            ),
          ),
          const SizedBox(height: 20),
          const CircularProgressIndicator(color: AppColors.primary),
          const SizedBox(height: 14),
          Text('Preparing Kutty...', style: AppTextStyles.titleMedium),
          const SizedBox(height: 5),
          Text(
            'Setting up local voice controls',
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInitializationError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.mic_off_rounded,
              size: 54,
              color: AppColors.error,
            ),
            const SizedBox(height: 16),
            Text(
              'Kutty could not start',
              style: AppTextStyles.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Check the local assistant setup and permissions, then try again.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _retryInitialization,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(VoiceAssistantProvider assistant) {
    final state = assistant.state;
    final isBusy =
        assistant.isProcessing || _isSubmitting || _isStartingRecognition;
    final isListening = assistant.isListening;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
            child: Column(
              children: [
                _buildAssistantIntro(assistant),
                const SizedBox(height: 26),
                _buildVoicePanel(assistant),
                const SizedBox(height: 22),
                if (state.recognizedText.trim().isNotEmpty)
                  _buildTranscriptCard(state.recognizedText),
                if (state.currentResponse.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildResponseCard(
                    assistant.assistantName,
                    state.currentResponse,
                  ),
                ],
                if (state.hasError && state.errorMessage != null) ...[
                  const SizedBox(height: 12),
                  _buildErrorCard(state.errorMessage!),
                ],
                if (state.isWaitingForConfirmation) ...[
                  const SizedBox(height: 16),
                  _buildConfirmationCard(assistant),
                ],
                if (state.isWaitingForUserInput) ...[
                  const SizedBox(height: 12),
                  _buildInfoCard(
                    icon: Icons.edit_note_rounded,
                    title: 'More information needed',
                    message: state.currentResponse.isNotEmpty
                        ? state.currentResponse
                        : 'Please enter the missing information below.',
                    color: AppColors.info,
                  ),
                ],
                if (state.isWaitingForPermission) ...[
                  const SizedBox(height: 12),
                  _buildInfoCard(
                    icon: Icons.security_rounded,
                    title: 'Permission required',
                    message: state.currentResponse.isNotEmpty
                        ? state.currentResponse
                        : 'Grant the requested Android permission before continuing.',
                    color: AppColors.warning,
                  ),
                ],
                if (state.isWaitingForAppApproval) ...[
                  const SizedBox(height: 12),
                  _buildInfoCard(
                    icon: Icons.apps_rounded,
                    title: 'App approval required',
                    message: state.currentResponse.isNotEmpty
                        ? state.currentResponse
                        : 'Open App Access Manager and explicitly approve the requested app and capability.',
                    color: AppColors.warning,
                  ),
                ],
              ],
            ),
          ),
        ),
        _buildTextComposer(assistant, isBusy, isListening),
      ],
    );
  }

  Widget _buildAssistantIntro(VoiceAssistantProvider assistant) {
    return Column(
      children: [
        Container(
          width: 82,
          height: 82,
          decoration: BoxDecoration(
            gradient: AppColors.assistantGradient,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.18),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(
            Icons.smart_toy_rounded,
            color: Colors.white,
            size: 43,
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Talk to ${assistant.assistantName}',
          style: AppTextStyles.headlineSmall.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 7),
        Text(
          'Tap the microphone, speak your command, and release by tapping again.',
          style: AppTextStyles.bodyMedium.copyWith(
            color: AppColors.textSecondary,
            height: 1.45,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildVoicePanel(VoiceAssistantProvider assistant) {
    final state = assistant.state;
    final listening = assistant.isListening;
    final processing = assistant.isProcessing;
    final speaking = assistant.isSpeaking;

    final String status;
    final String hint;

    if (listening) {
      status = 'Listening...';
      hint = 'Speak clearly. Tap the button to stop listening.';
    } else if (processing) {
      status = 'Understanding your command...';
      hint = 'Your command is being checked before any action is performed.';
    } else if (speaking) {
      status = '${assistant.assistantName} is speaking...';
      hint = 'Please wait for the response to finish.';
    } else if (state.isWaitingForConfirmation) {
      status = 'Confirmation needed';
      hint = 'Review the requested action before approving it.';
    } else if (state.isWaitingForUserInput) {
      status = 'Waiting for your reply';
      hint = 'Enter the missing information below.';
    } else {
      status = 'Ready when you are';
      hint = 'Press the microphone to start a voice command.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(25),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            status,
            style: AppTextStyles.titleMedium.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w800,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 5),
          Text(
            hint,
            style: AppTextStyles.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 22),
          VoiceWaveform(
            isListening: listening,
            isSpeaking: speaking,
            isProcessing: processing,
            barCount: 27,
            height: 48,
            barWidth: 4,
            barSpacing: 4,
            maxBarHeight: 38,
            showBackground: false,
            animate: true,
          ),
          const SizedBox(height: 22),
          _buildMicrophoneButton(assistant),
          const SizedBox(height: 12),
          Text(
            listening
                ? 'TAP TO STOP'
                : _isStartingRecognition
                ? 'STARTING...'
                : 'TAP TO TALK',
            style: AppTextStyles.labelSmall.copyWith(
              color: listening ? AppColors.listening : AppColors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMicrophoneButton(VoiceAssistantProvider assistant) {
    final listening = assistant.isListening;
    final disabled = assistant.isProcessing ||
        _isSubmitting ||
        _isStartingRecognition;

    return Semantics(
      button: true,
      label: listening
          ? 'Stop listening'
          : _isStartingRecognition
          ? 'Starting voice input'
          : 'Start voice input',
      child: SizedBox(
        width: 94,
        height: 94,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (listening)
              Container(
                width: 94,
                height: 94,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.listening.withValues(alpha: 0.30),
                    width: 2,
                  ),
                ),
              ),
            Material(
              color: disabled
                  ? AppColors.textDisabled
                  : listening
                  ? AppColors.error
                  : AppColors.primary,
              shape: const CircleBorder(),
              elevation: disabled ? 0 : 5,
              shadowColor: AppColors.primary.withValues(alpha: 0.28),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: disabled ? null : () => _toggleListening(assistant),
                child: SizedBox(
                  width: 76,
                  height: 76,
                  child: Icon(
                    listening ? Icons.stop_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTranscriptCard(String transcript) {
    return _surfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.graphic_eq_rounded,
            color: AppColors.listening,
            size: 22,
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'You said',
                  style: AppTextStyles.labelSmall.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  transcript,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResponseCard(String assistantName, String response) {
    return _surfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              gradient: AppColors.assistantGradient,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
              size: 19,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  assistantName,
                  style: AppTextStyles.labelSmall.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  response,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String message) {
    return _surfaceCard(
      background: AppColors.errorLight,
      borderColor: AppColors.error.withValues(alpha: 0.18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: AppColors.error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.errorDark,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfirmationCard(VoiceAssistantProvider assistant) {
    final commandText = assistant.currentCommand?.originalText;

    return _surfaceCard(
      background: AppColors.warningLight,
      borderColor: AppColors.warning.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                color: AppColors.warningDark,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Confirm this action',
                  style: AppTextStyles.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (commandText != null && commandText.trim().isNotEmpty) ...[
            const SizedBox(height: 9),
            Text(
              commandText,
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => _rejectCommand(assistant),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => _confirmCommand(assistant),
                  child: const Text('Confirm'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String message,
    required Color color,
  }) {
    return _surfaceCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 23),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.titleSmall.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  message,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _surfaceCard({
    required Widget child,
    Color background = AppColors.surface,
    Color borderColor = AppColors.border,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }

  Widget _buildTextComposer(
      VoiceAssistantProvider assistant,
      bool isBusy,
      bool isListening,
      ) {
    final canSend = _textController.text.trim().isNotEmpty &&
        !isBusy &&
        !isListening;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(color: AppColors.border),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _textController,
              focusNode: _textFocusNode,
              enabled: !isBusy && !isListening,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submitText(assistant),
              decoration: InputDecoration(
                hintText: assistant.state.isWaitingForUserInput
                    ? 'Enter the missing information...'
                    : 'Or type a command...',
                hintStyle: AppTextStyles.bodyMedium.copyWith(
                  color: AppColors.textHint,
                ),
                filled: true,
                fillColor: AppColors.inputBackground,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(17),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(17),
                  borderSide: BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(17),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.4,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 9),
          SizedBox(
            width: 48,
            height: 48,
            child: FilledButton(
              onPressed: canSend ? () => _submitText(assistant) : null,
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: AppColors.primary,
                disabledBackgroundColor: AppColors.textDisabled,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.send_rounded, size: 20),
            ),
          ),
        ],
      ),
    );
  }
}
