
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Reusable text and voice input component for Personal Assistant – Kutty.
///
/// This widget only collects user input and forwards callbacks.
/// It does not recognize intents or execute commands.
///
/// Responsibilities:
/// - Typed command input.
/// - Send button.
/// - Microphone start/stop callback.
/// - Listening and processing states.
/// - Keyboard and accessibility support.
class SpeechTextInput extends StatefulWidget {
  const SpeechTextInput({
    super.key,
    required this.onSend,
    this.onStartListening,
    this.onStopListening,
    this.controller,
    this.focusNode,
    this.hintText = 'Message Kutty...',
    this.assistantName = 'Kutty',
    this.isListening = false,
    this.isProcessing = false,
    this.isEnabled = true,
    this.showMicrophone = true,
    this.showClearButton = true,
    this.showCharacterCount = false,
    this.maxLength = 1000,
    this.minLines = 1,
    this.maxLines = 5,
    this.maxInputHeight = 130,
    this.autoFocus = false,
    this.sendOnEnter = true,
    this.enabledBorderColor,
    this.onChanged,
    this.onSubmitted,
    this.onInputError,
  });

  /// Called when the user presses Send.
  ///
  /// The submitted text is trimmed and guaranteed to be non-empty.
  final ValueChanged<String> onSend;

  /// Called when the microphone button is pressed while idle.
  final VoidCallback? onStartListening;

  /// Called when the microphone button is pressed while listening.
  final VoidCallback? onStopListening;

  /// Optional externally managed controller.
  ///
  /// If omitted, this widget manages its own controller.
  final TextEditingController? controller;

  /// Optional externally managed focus node.
  ///
  /// If omitted, this widget manages its own focus node.
  final FocusNode? focusNode;

  final String hintText;
  final String assistantName;

  final bool isListening;
  final bool isProcessing;
  final bool isEnabled;

  final bool showMicrophone;
  final bool showClearButton;
  final bool showCharacterCount;

  final int maxLength;
  final int minLines;
  final int maxLines;

  final double maxInputHeight;

  final bool autoFocus;

  /// On mobile, the keyboard action sends the message.
  /// On desktop, Enter sends and Shift+Enter inserts a new line.
  final bool sendOnEnter;

  final Color? enabledBorderColor;

  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onInputError;

  @override
  State<SpeechTextInput> createState() =>
      _SpeechTextInputState();
}

class _SpeechTextInputState extends State<SpeechTextInput> {
  late TextEditingController _controller;
  late FocusNode _focusNode;

  bool _ownsController = false;
  bool _ownsFocusNode = false;

  bool _isSending = false;

  int _currentLength = 0;

  // ===========================================================================
  // INITIALIZATION
  // ===========================================================================

  @override
  void initState() {
    super.initState();

    _initializeController();
    _initializeFocusNode();

    _currentLength = _controller.text.length;

    _controller.addListener(_handleTextChanged);
  }

  void _initializeController() {
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = TextEditingController();
      _ownsController = true;
    }
  }

  void _initializeFocusNode() {
    if (widget.focusNode != null) {
      _focusNode = widget.focusNode!;
      _ownsFocusNode = false;
    } else {
      _focusNode = FocusNode();
      _ownsFocusNode = true;
    }
  }

  // ===========================================================================
  // WIDGET UPDATES
  // ===========================================================================

  @override
  void didUpdateWidget(covariant SpeechTextInput oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.controller != widget.controller) {
      _controller.removeListener(_handleTextChanged);

      if (_ownsController) {
        _controller.dispose();
      }

      _initializeController();

      _controller.addListener(_handleTextChanged);
      _currentLength = _controller.text.length;
    }

    if (oldWidget.focusNode != widget.focusNode) {
      if (_ownsFocusNode) {
        _focusNode.dispose();
      }

      _initializeFocusNode();
    }

    if (oldWidget.maxLength != widget.maxLength &&
        _controller.text.length > widget.maxLength) {
      _controller.text = _controller.text.substring(
        0,
        widget.maxLength,
      );
    }
  }

  // ===========================================================================
  // TEXT LISTENER
  // ===========================================================================

  void _handleTextChanged() {
    if (!mounted) return;

    final length = _controller.text.length;

    if (_currentLength != length) {
      setState(() {
        _currentLength = length;
      });
    }

    widget.onChanged?.call(_controller.text);
  }

  // ===========================================================================
  // GETTERS
  // ===========================================================================

  bool get _hasText =>
      _controller.text.trim().isNotEmpty;

  bool get _canSend =>
      widget.isEnabled &&
          !widget.isProcessing &&
          !_isSending &&
          _hasText;

  bool get _isBusy =>
      widget.isProcessing || _isSending;

  // ===========================================================================
  // BUILD
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${widget.assistantName} message input',
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          14,
          11,
          14,
          12,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(
              color: AppColors.border.withValues(alpha: 0.8),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildInputRow(),
            if (widget.showCharacterCount) ...[
              const SizedBox(height: 6),
              _buildCharacterCount(),
            ],
            if (widget.isListening) ...[
              const SizedBox(height: 9),
              _buildListeningStatus(),
            ],
            if (widget.isProcessing) ...[
              const SizedBox(height: 9),
              _buildProcessingStatus(),
            ],
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // INPUT ROW
  // ===========================================================================

  Widget _buildInputRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: _buildTextFieldContainer(),
        ),
        const SizedBox(width: 9),
        if (widget.showMicrophone) ...[
          _buildMicrophoneButton(),
          const SizedBox(width: 8),
        ],
        _buildSendButton(),
      ],
    );
  }

  // ===========================================================================
  // TEXT FIELD CONTAINER
  // ===========================================================================

  Widget _buildTextFieldContainer() {
    final borderColor = _focusNode.hasFocus
        ? (widget.enabledBorderColor ?? AppColors.focusedBorder)
        : AppColors.border;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      constraints: BoxConstraints(
        minHeight: 49,
        maxHeight: widget.maxInputHeight,
      ),
      decoration: BoxDecoration(
        color: widget.isEnabled
            ? AppColors.inputBackground
            : AppColors.surfaceVariant,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: borderColor,
          width: _focusNode.hasFocus ? 1.4 : 1,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: _buildTextField(),
          ),
          if (widget.showClearButton && _hasText)
            _buildClearButton(),
        ],
      ),
    );
  }

  // ===========================================================================
  // TEXT FIELD
  // ===========================================================================

  Widget _buildTextField() {
    return TextField(
      controller: _controller,
      focusNode: _focusNode,
      enabled: widget.isEnabled && !_isBusy,
      autofocus: widget.autoFocus,
      minLines: widget.minLines,
      maxLines: widget.maxLines,
      maxLength: widget.maxLength,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: widget.maxLines == 1
          ? TextInputAction.send
          : TextInputAction.newline,
      textAlignVertical: TextAlignVertical.center,
      enableSuggestions: true,
      autocorrect: true,
      onSubmitted: _handleSubmitted,
      onChanged: (_) {
        // The controller listener handles UI updates and onChanged.
      },
      inputFormatters: [
        LengthLimitingTextInputFormatter(widget.maxLength),
      ],
      buildCounter: (
          context, {
            required currentLength,
            required isFocused,
            maxLength,
          }) {
        return null;
      },
      decoration: InputDecoration(
        hintText: widget.hintText,
        hintStyle: AppTextStyles.bodyMedium.copyWith(
          color: AppColors.textHint,
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        isDense: true,
      ),
      style: AppTextStyles.bodyMedium.copyWith(
        color: AppColors.textPrimary,
        fontSize: 14,
        height: 1.45,
      ),
    );
  }

  // ===========================================================================
  // CLEAR BUTTON
  // ===========================================================================

  Widget _buildClearButton() {
    return Padding(
      padding: const EdgeInsets.only(
        right: 5,
        bottom: 5,
      ),
      child: IconButton(
        onPressed: widget.isEnabled && !_isBusy
            ? _clearText
            : null,
        tooltip: 'Clear text',
        visualDensity: VisualDensity.compact,
        icon: const Icon(
          Icons.close_rounded,
          color: AppColors.textTertiary,
          size: 19,
        ),
      ),
    );
  }

  void _clearText() {
    _controller.clear();
    _focusNode.requestFocus();
  }

  // ===========================================================================
  // MICROPHONE BUTTON
  // ===========================================================================

  Widget _buildMicrophoneButton() {
    final listening = widget.isListening;

    final background = listening
        ? AppColors.errorLight
        : AppColors.microphoneBackground;

    final foreground = listening
        ? AppColors.error
        : AppColors.primary;

    return Tooltip(
      message: listening
          ? 'Stop listening'
          : 'Start voice input',
      child: SizedBox(
        width: 48,
        height: 49,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(15),
          child: InkWell(
            onTap: !widget.isEnabled || _isBusy
                ? null
                : _handleMicrophoneTap,
            borderRadius: BorderRadius.circular(15),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  listening
                      ? Icons.stop_rounded
                      : Icons.mic_none_rounded,
                  key: ValueKey<bool>(listening),
                  color: foreground,
                  size: 23,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _handleMicrophoneTap() {
    if (widget.isListening) {
      widget.onStopListening?.call();
    } else {
      widget.onStartListening?.call();
    }
  }

  // ===========================================================================
  // SEND BUTTON
  // ===========================================================================

  Widget _buildSendButton() {
    return Tooltip(
      message: 'Send message',
      child: SizedBox(
        width: 49,
        height: 49,
        child: Material(
          color: _canSend
              ? AppColors.primary
              : AppColors.primary.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(15),
          child: InkWell(
            onTap: _canSend ? _sendMessage : null,
            borderRadius: BorderRadius.circular(15),
            child: Center(
              child: _isBusy
                  ? const SizedBox(
                width: 19,
                height: 19,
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
        ),
      ),
    );
  }

  // ===========================================================================
  // SEND MESSAGE
  // ===========================================================================

  Future<void> _sendMessage() async {
    if (!_canSend) return;

    final text = _controller.text.trim();

    if (text.isEmpty) return;

    if (text.length > widget.maxLength) {
      widget.onInputError?.call(
        'Message cannot exceed ${widget.maxLength} characters.',
      );
      return;
    }

    // Avoid duplicate sends while the callback is running.
    setState(() {
      _isSending = true;
    });

    try {
      widget.onSend(text);

      // Clear only after the callback has been invoked.
      // The parent is responsible for displaying processing state.
      _controller.clear();

      _focusNode.unfocus();
    } catch (_) {
      widget.onInputError?.call(
        'Unable to send the message. Please try again.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSending = false;
        });
      }
    }
  }

  // ===========================================================================
  // KEYBOARD SUBMISSION
  // ===========================================================================

  void _handleSubmitted(String value) {
    if (!widget.sendOnEnter) {
      widget.onSubmitted?.call(value);
      return;
    }

    if (widget.maxLines == 1) {
      _sendMessage();
      return;
    }

    widget.onSubmitted?.call(value);
  }

  // ===========================================================================
  // CHARACTER COUNT
  // ===========================================================================

  Widget _buildCharacterCount() {
    final remaining = widget.maxLength - _currentLength;

    final color = remaining <= 50
        ? AppColors.warningDark
        : AppColors.textTertiary;

    return Align(
      alignment: Alignment.centerRight,
      child: Text(
        '$_currentLength / ${widget.maxLength}',
        style: AppTextStyles.labelSmall.copyWith(
          color: color,
        ),
      ),
    );
  }

  // ===========================================================================
  // LISTENING STATUS
  // ===========================================================================

  Widget _buildListeningStatus() {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            color: AppColors.listening,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Listening... Speak now.',
            style: AppTextStyles.labelSmall.copyWith(
              color: AppColors.listening,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        TextButton(
          onPressed: widget.onStopListening,
          style: TextButton.styleFrom(
            foregroundColor: AppColors.error,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 2,
            ),
          ),
          child: const Text('Stop'),
        ),
      ],
    );
  }

  // ===========================================================================
  // PROCESSING STATUS
  // ===========================================================================

  Widget _buildProcessingStatus() {
    return Row(
      children: [
        const SizedBox(
          width: 13,
          height: 13,
          child: CircularProgressIndicator(
            strokeWidth: 1.7,
            color: AppColors.processing,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          'Processing your message...',
          style: AppTextStyles.labelSmall.copyWith(
            color: AppColors.processing,
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // DISPOSE
  // ===========================================================================

  @override
  void dispose() {
    _controller.removeListener(_handleTextChanged);

    if (_ownsController) {
      _controller.dispose();
    }

    if (_ownsFocusNode) {
      _focusNode.dispose();
    }

    super.dispose();
  }
}
