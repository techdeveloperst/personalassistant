
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/assistant_message.dart';

/// Reusable conversation message widget for Personal Assistant – Kutty.
///
/// Responsibilities:
/// - Display user and assistant messages.
/// - Show voice transcript indicators.
/// - Display message status and timestamps.
/// - Show command, confirmation, and error message styles.
/// - Provide optional copy, retry, and speech actions.
///
/// This widget does not execute commands or modify message storage.
/// Those responsibilities remain with the providers and services.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    this.assistantName = 'Kutty',
    this.onRetry,
    this.onSpeak,
    this.onCopy,
    this.onFeedback,
    this.showTimestamp = true,
    this.showActions = true,
    this.compact = false,
    this.maxWidth,
  });

  final AssistantMessage message;
  final String assistantName;

  final VoidCallback? onRetry;
  final VoidCallback? onSpeak;
  final VoidCallback? onCopy;

  final ValueChanged<AssistantMessageFeedback>? onFeedback;

  final bool showTimestamp;
  final bool showActions;
  final bool compact;

  final double? maxWidth;

  // ===========================================================================
  // MESSAGE ROLE
  // ===========================================================================

  bool get _isUser =>
      message.role == AssistantMessageRole.user;

  bool get _isAssistant =>
      message.role == AssistantMessageRole.assistant;

  bool get _isSystem =>
      message.role == AssistantMessageRole.system;

  // ===========================================================================
  // MESSAGE STATUS
  // ===========================================================================

  bool get _isProcessing =>
      message.status == AssistantMessageStatus.processing ||
          message.status == AssistantMessageStatus.pending;

  bool get _hasFailed =>
      message.status == AssistantMessageStatus.failed;

  bool get _isCancelled =>
      message.status == AssistantMessageStatus.cancelled;

  bool get _isCompleted =>
      message.status == AssistantMessageStatus.completed;

  // ===========================================================================
  // MESSAGE TYPE
  // ===========================================================================

  bool get _isCommandResult =>
      message.type == AssistantMessageType.commandResult;

  bool get _isConfirmation =>
      message.type == AssistantMessageType.confirmation;

  bool get _isPermissionRequest =>
      message.type == AssistantMessageType.permissionRequest;

  bool get _isAppApprovalRequest =>
      message.type == AssistantMessageType.appApprovalRequest;

  bool get _isError =>
      message.type == AssistantMessageType.error;

  bool get _isVoiceTranscript =>
      message.type == AssistantMessageType.voiceTranscript;

  // ===========================================================================
  // BUILD
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    final alignment = _isUser
        ? Alignment.centerRight
        : Alignment.centerLeft;

    final width = maxWidth ??
        MediaQuery.sizeOf(context).width * 0.84;

    return Padding(
      padding: EdgeInsets.only(
        left: _isUser ? 42 : 0,
        right: _isUser ? 0 : 42,
        bottom: compact ? 9 : 14,
      ),
      child: Align(
        alignment: alignment,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: width,
            minWidth: 80,
          ),
          child: Column(
            crossAxisAlignment: _isUser
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              _buildMessageContainer(context),
              if (showActions && _shouldShowActions)
                _buildMessageActions(context),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // MESSAGE CONTAINER
  // ===========================================================================

  Widget _buildMessageContainer(BuildContext context) {
    final background = _backgroundColor;
    final foreground = _foregroundColor;

    return Container(
      padding: EdgeInsets.all(compact ? 11 : 14),
      decoration: BoxDecoration(
        color: background,
        gradient: _isUser
            ? AppColors.assistantGradient
            : null,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(compact ? 14 : 19),
          topRight: Radius.circular(compact ? 14 : 19),
          bottomLeft: Radius.circular(_isUser ? 19 : 5),
          bottomRight: Radius.circular(_isUser ? 5 : 19),
        ),
        border: _isUser
            ? null
            : Border.all(
          color: _borderColor,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: _isUser ? 0.04 : 0.025,
            ),
            blurRadius: 9,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildMessageHeader(foreground),
          if (_shouldShowHeader) const SizedBox(height: 9),
          _buildMessageContent(foreground),
          if (_isProcessing || _hasFailed || _isCancelled)
            const SizedBox(height: 8),
          if (_isProcessing) _buildProcessingIndicator(),
          if (_hasFailed) _buildFailureInformation(),
          if (_isCancelled) _buildCancelledInformation(),
          if (_isConfirmation ||
              _isPermissionRequest ||
              _isAppApprovalRequest)
            _buildActionInformation(),
          if (showTimestamp) ...[
            const SizedBox(height: 9),
            _buildFooter(foreground),
          ],
        ],
      ),
    );
  }

  // ===========================================================================
  // COLORS
  // ===========================================================================

  Color get _backgroundColor {
    if (_isUser) {
      return AppColors.primary;
    }

    if (_isError || _hasFailed) {
      return AppColors.errorLight;
    }

    if (_isConfirmation || _isPermissionRequest ||
        _isAppApprovalRequest) {
      return AppColors.warningLight;
    }

    if (_isSystem) {
      return AppColors.blueBackground;
    }

    return AppColors.surface;
  }

  Color get _foregroundColor {
    if (_isUser) {
      return Colors.white;
    }

    return AppColors.textPrimary;
  }

  Color get _borderColor {
    if (_isError || _hasFailed) {
      return AppColors.error.withValues(alpha: 0.25);
    }

    if (_isConfirmation ||
        _isPermissionRequest ||
        _isAppApprovalRequest) {
      return AppColors.warning.withValues(alpha: 0.3);
    }

    if (_isSystem) {
      return AppColors.info.withValues(alpha: 0.2);
    }

    return AppColors.borderLight;
  }

  Color get _secondaryTextColor {
    if (_isUser) return Colors.white70;
    return AppColors.textSecondary;
  }

  // ===========================================================================
  // HEADER
  // ===========================================================================

  bool get _shouldShowHeader => !_isUser;

  Widget _buildMessageHeader(Color foreground) {
    if (_isUser) {
      return const SizedBox.shrink();
    }

    final title = _isSystem
        ? 'SYSTEM'
        : _isAssistant
        ? assistantName
        : 'MESSAGE';

    final icon = _isSystem
        ? Icons.info_outline_rounded
        : _isError
        ? Icons.error_outline_rounded
        : _isCommandResult
        ? Icons.check_circle_outline_rounded
        : _isConfirmation
        ? Icons.verified_user_outlined
        : Icons.smart_toy_rounded;

    final color = _isError || _hasFailed
        ? AppColors.error
        : _isConfirmation ||
        _isPermissionRequest ||
        _isAppApprovalRequest
        ? AppColors.warningDark
        : _isSystem
        ? AppColors.info
        : AppColors.primary;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 15,
          color: color,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.labelSmall.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
        if (_isVoiceResponse) ...[
          const SizedBox(width: 6),
          Icon(
            Icons.volume_up_rounded,
            size: 13,
            color: color,
          ),
        ],
      ],
    );
  }

  // ===========================================================================
  // MESSAGE CONTENT
  // ===========================================================================

  Widget _buildMessageContent(Color foreground) {
    return SelectableText(
      message.content,
      style: AppTextStyles.bodyMedium.copyWith(
        color: foreground,
        fontSize: compact ? 13 : 14,
        height: 1.5,
      ),
    );
  }

  // ===========================================================================
  // VOICE INFORMATION
  // ===========================================================================

  bool get _isVoiceResponse => message.isVoiceResponse;

  bool get _isVoiceInput => message.isVoiceInput;

  Widget _buildVoiceIndicator() {
    if (!_isVoiceInput && !_isVoiceResponse && !_isVoiceTranscript) {
      return const SizedBox.shrink();
    }

    final label = _isVoiceResponse
        ? 'Voice response'
        : 'Voice input';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          _isVoiceResponse
              ? Icons.volume_up_rounded
              : Icons.mic_none_rounded,
          size: 13,
          color: _secondaryTextColor,
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(
            color: _secondaryTextColor,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // FOOTER
  // ===========================================================================

  Widget _buildFooter(Color foreground) {
    return Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 7,
      runSpacing: 4,
      children: [
        if (_isVoiceInput || _isVoiceResponse || _isVoiceTranscript)
          _buildVoiceIndicator(),
        Text(
          _formatTime(message.createdAt),
          style: AppTextStyles.labelSmall.copyWith(
            color: _secondaryTextColor,
          ),
        ),
        if (_isCompleted && !_isUser)
          Icon(
            Icons.done_all_rounded,
            size: 13,
            color: AppColors.success,
          ),
        if (_isUser && _isCompleted)
          const Icon(
            Icons.done_rounded,
            size: 13,
            color: Colors.white70,
          ),
      ],
    );
  }

  String _formatTime(DateTime dateTime) {
    final local = dateTime.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  // ===========================================================================
  // PROCESSING INDICATOR
  // ===========================================================================

  Widget _buildProcessingIndicator() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 1.7,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Processing...',
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // FAILURE INFORMATION
  // ===========================================================================

  Widget _buildFailureInformation() {
    final error = message.errorMessage;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.error,
            size: 16,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              error?.trim().isNotEmpty == true
                  ? error!
                  : 'This message could not be processed.',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.errorDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // CANCELLED INFORMATION
  // ===========================================================================

  Widget _buildCancelledInformation() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.cancel_outlined,
          size: 14,
          color: AppColors.textTertiary,
        ),
        const SizedBox(width: 6),
        Text(
          'Cancelled',
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // COMMAND INFORMATION
  // ===========================================================================

  Widget _buildActionInformation() {
    final information = _isConfirmation
        ? 'This action needs your confirmation.'
        : _isPermissionRequest
        ? 'Android permission is required.'
        : 'Application approval is required.';

    final icon = _isConfirmation
        ? Icons.verified_user_outlined
        : _isPermissionRequest
        ? Icons.security_rounded
        : Icons.apps_rounded;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            color: AppColors.warningDark,
            size: 16,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              information,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.warningDark,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // MESSAGE ACTIONS
  // ===========================================================================

  bool get _shouldShowActions {
    if (_isSystem) return false;

    return onRetry != null ||
        onSpeak != null ||
        onCopy != null ||
        onFeedback != null;
  }

  Widget _buildMessageActions(BuildContext context) {
    final actions = <Widget>[];

    if (onCopy != null) {
      actions.add(
        _buildActionButton(
          icon: Icons.copy_rounded,
          tooltip: 'Copy message',
          onPressed: onCopy!,
        ),
      );
    }

    if (onSpeak != null && !_isUser) {
      actions.add(
        _buildActionButton(
          icon: Icons.volume_up_outlined,
          tooltip: 'Read aloud',
          onPressed: onSpeak!,
        ),
      );
    }

    if (onRetry != null && _hasFailed) {
      actions.add(
        _buildActionButton(
          icon: Icons.refresh_rounded,
          tooltip: 'Try again',
          onPressed: onRetry!,
        ),
      );
    }

    if (onFeedback != null && _isAssistant && _isCompleted) {
      actions.add(
        _buildFeedbackButton(
          icon: Icons.thumb_up_alt_outlined,
          tooltip: 'Helpful',
          value: AssistantMessageFeedback.positive,
        ),
      );

      actions.add(
        _buildFeedbackButton(
          icon: Icons.thumb_down_alt_outlined,
          tooltip: 'Not helpful',
          value: AssistantMessageFeedback.negative,
        ),
      );
    }

    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(
        top: 5,
        left: 5,
        right: 5,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: actions,
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(
        minWidth: 34,
        minHeight: 32,
      ),
      padding: const EdgeInsets.all(6),
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(
        icon,
        size: 16,
        color: AppColors.textSecondary,
      ),
    );
  }

  Widget _buildFeedbackButton({
    required IconData icon,
    required String tooltip,
    required AssistantMessageFeedback value,
  }) {
    final selected = message.feedback == value;

    return IconButton(
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(
        minWidth: 34,
        minHeight: 32,
      ),
      padding: const EdgeInsets.all(6),
      tooltip: tooltip,
      onPressed: () => onFeedback?.call(
        selected
            ? AssistantMessageFeedback.none
            : value,
      ),
      icon: Icon(
        icon,
        size: 16,
        color: selected
            ? AppColors.primary
            : AppColors.textSecondary,
      ),
    );
  }

  // ===========================================================================
  // COPY HELPER
  // ===========================================================================

  static Future<void> copyMessage(
      BuildContext context,
      AssistantMessage message,
      ) async {
    await Clipboard.setData(
      ClipboardData(text: message.content),
    );

    if (!context.mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Message copied'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }
}
