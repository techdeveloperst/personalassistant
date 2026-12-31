
import 'package:flutter/material.dart';

class CommandPhraseEditor extends StatefulWidget {
  /// Existing primary phrase.
  final String initialPhrase;

  /// Existing alternative phrases.
  final List<String> initialAlternativePhrases;

  /// Called whenever the phrases are updated.
  final ValueChanged<CommandPhraseEditorValue> onChanged;

  /// Optional validation callback.
  final ValueChanged<bool>? onValidationChanged;

  /// Whether the editor is enabled.
  final bool enabled;

  /// Whether to show the preview section.
  final bool showPreview;

  const CommandPhraseEditor({
    super.key,
    this.initialPhrase = '',
    this.initialAlternativePhrases = const [],
    required this.onChanged,
    this.onValidationChanged,
    this.enabled = true,
    this.showPreview = true,
  });

  @override
  State<CommandPhraseEditor> createState() =>
      _CommandPhraseEditorState();
}

/// Value returned by CommandPhraseEditor.
class CommandPhraseEditorValue {
  final String primaryPhrase;
  final List<String> alternativePhrases;

  const CommandPhraseEditorValue({
    required this.primaryPhrase,
    required this.alternativePhrases,
  });

  List<String> get allPhrases => [
    primaryPhrase,
    ...alternativePhrases,
  ];

  bool get isValid {
    if (primaryPhrase.trim().isEmpty) return false;

    final normalized = allPhrases
        .map(_normalize)
        .where((phrase) => phrase.isNotEmpty)
        .toList();

    return normalized.length == allPhrases.length &&
        normalized.toSet().length == normalized.length;
  }

  static String _normalize(String value) {
    return value.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
  }
}

class _CommandPhraseEditorState
    extends State<CommandPhraseEditor> {
  static const Color _purple = Color(0xFF7655D9);
  static const Color _lightPurple = Color(0xFFF1EDFF);
  static const Color _textPrimary = Color(0xFF252238);
  static const Color _textSecondary = Color(0xFF77748A);
  static const Color _border = Color(0xFFECEAF2);
  static const Color _error = Color(0xFFD9534F);

  late final TextEditingController _primaryController;
  late final FocusNode _primaryFocusNode;

  final List<TextEditingController> _alternativeControllers = [];
  final List<FocusNode> _alternativeFocusNodes = [];

  String? _primaryError;
  bool _hasInteracted = false;

  @override
  void initState() {
    super.initState();

    _primaryController = TextEditingController(
      text: widget.initialPhrase,
    );

    _primaryFocusNode = FocusNode();

    for (final phrase in widget.initialAlternativePhrases) {
      _addAlternativeController(phrase);
    }

    _primaryController.addListener(_handleChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _notifyChanged();
      }
    });
  }

  @override
  void didUpdateWidget(covariant CommandPhraseEditor oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Do not overwrite active user edits when the parent rebuilds.
    // To load another command, give this widget a new Key.
  }

  @override
  void dispose() {
    _primaryController
      ..removeListener(_handleChanged)
      ..dispose();

    _primaryFocusNode.dispose();

    for (final controller in _alternativeControllers) {
      controller.dispose();
    }

    for (final focusNode in _alternativeFocusNodes) {
      focusNode.dispose();
    }

    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // CONTROLLER MANAGEMENT
  // ---------------------------------------------------------------------------

  void _addAlternativeController([String initialValue = '']) {
    final controller = TextEditingController(text: initialValue);
    final focusNode = FocusNode();

    controller.addListener(_handleChanged);

    _alternativeControllers.add(controller);
    _alternativeFocusNodes.add(focusNode);
  }

  void _removeAlternative(int index) {
    if (!widget.enabled) return;

    if (index < 0 || index >= _alternativeControllers.length) {
      return;
    }

    setState(() {
      final controller = _alternativeControllers.removeAt(index);
      final focusNode = _alternativeFocusNodes.removeAt(index);

      controller
        ..removeListener(_handleChanged)
        ..dispose();

      focusNode.dispose();

      _hasInteracted = true;
      _validateAndNotify();
    });
  }

  void _addAlternative() {
    if (!widget.enabled) return;

    if (_alternativeControllers.length >= 10) {
      _showMessage('You can add up to 10 alternative phrases.');
      return;
    }

    setState(() {
      _addAlternativeController();
      _hasInteracted = true;
    });

    _validateAndNotify();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      if (_alternativeFocusNodes.isNotEmpty) {
        _alternativeFocusNodes.last.requestFocus();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // CHANGE HANDLING
  // ---------------------------------------------------------------------------

  void _handleChanged() {
    if (!mounted) return;

    _hasInteracted = true;
    _validateAndNotify();
  }

  void _validateAndNotify() {
    final value = _currentValue();

    setState(() {
      _primaryError = _validatePrimaryPhrase(value.primaryPhrase);
    });

    final valid = value.isValid &&
        _primaryError == null &&
        _validateAlternativePhrases() == null;

    widget.onValidationChanged?.call(valid);
    widget.onChanged(value);
  }

  void _notifyChanged() {
    if (!mounted) return;

    final value = _currentValue();
    final valid = value.isValid &&
        _validatePrimaryPhrase(value.primaryPhrase) == null &&
        _validateAlternativePhrases() == null;

    widget.onValidationChanged?.call(valid);
    widget.onChanged(value);
  }

  CommandPhraseEditorValue _currentValue() {
    return CommandPhraseEditorValue(
      primaryPhrase: _primaryController.text.trim(),
      alternativePhrases: _alternativeControllers
          .map((controller) => controller.text.trim())
          .where((phrase) => phrase.isNotEmpty)
          .toList(),
    );
  }

  // ---------------------------------------------------------------------------
  // VALIDATION
  // ---------------------------------------------------------------------------

  String? _validatePrimaryPhrase(String phrase) {
    final value = phrase.trim();

    if (value.isEmpty) {
      return 'Enter a primary voice phrase.';
    }

    if (value.length < 2) {
      return 'Phrase must contain at least 2 characters.';
    }

    if (value.length > 100) {
      return 'Phrase cannot exceed 100 characters.';
    }

    final duplicate = _findDuplicatePhrase(
      value,
      excludePrimary: true,
    );

    if (duplicate != null) {
      return 'This phrase is already used as an alternative phrase.';
    }

    return null;
  }

  String? _validateAlternativePhrases() {
    final seen = <String>{};

    final primary = _normalize(_primaryController.text);

    if (primary.isNotEmpty) {
      seen.add(primary);
    }

    for (var i = 0; i < _alternativeControllers.length; i++) {
      final phrase = _alternativeControllers[i].text.trim();

      if (phrase.isEmpty) {
        continue;
      }

      if (phrase.length < 2) {
        return 'Alternative phrase ${i + 1} must contain at least 2 characters.';
      }

      if (phrase.length > 100) {
        return 'Alternative phrase ${i + 1} cannot exceed 100 characters.';
      }

      final normalized = _normalize(phrase);

      if (!seen.add(normalized)) {
        return 'Duplicate phrase found: "$phrase".';
      }
    }

    return null;
  }

  String? _findDuplicatePhrase(
      String phrase, {
        bool excludePrimary = false,
      }) {
    final normalized = _normalize(phrase);

    if (normalized.isEmpty) return null;

    for (final controller in _alternativeControllers) {
      if (_normalize(controller.text) == normalized) {
        return controller.text;
      }
    }

    return null;
  }

  String _normalize(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  // ---------------------------------------------------------------------------
  // MESSAGE
  // ---------------------------------------------------------------------------

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // MAIN UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionHeader(),
        const SizedBox(height: 14),
        _buildPrimaryPhraseField(),
        const SizedBox(height: 20),
        _buildAlternativeHeader(),
        const SizedBox(height: 10),
        if (_alternativeControllers.isEmpty)
          _buildNoAlternatives()
        else
          _buildAlternativeList(),
        const SizedBox(height: 12),
        _buildAddButton(),
        if (widget.showPreview) ...[
          const SizedBox(height: 20),
          _buildPreview(),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION HEADER
  // ---------------------------------------------------------------------------

  Widget _buildSectionHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: _lightPurple,
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(
            Icons.record_voice_over_rounded,
            color: _purple,
            size: 21,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Command phrases',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _textPrimary,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Choose what you want to say to Kutty.',
                style: TextStyle(
                  fontSize: 11,
                  color: _textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PRIMARY PHRASE
  // ---------------------------------------------------------------------------

  Widget _buildPrimaryPhraseField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel(
          'Primary phrase',
          required: true,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _primaryController,
          focusNode: _primaryFocusNode,
          enabled: widget.enabled,
          maxLength: 100,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          decoration: _inputDecoration(
            hint: 'Example: Open WhatsApp',
            prefixIcon: Icons.mic_none_rounded,
            errorText: _hasInteracted ? _primaryError : null,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'This is the main phrase Kutty will recognize.',
          style: TextStyle(
            fontSize: 10,
            color: _textSecondary,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // ALTERNATIVE PHRASES
  // ---------------------------------------------------------------------------

  Widget _buildAlternativeHeader() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'Alternative phrases',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _textPrimary,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 9,
            vertical: 5,
          ),
          decoration: BoxDecoration(
            color: _lightPurple,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            '${_alternativeControllers.length}/10',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: _purple,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNoAlternatives() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F7FC),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _border),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.record_voice_over_outlined,
            color: _textSecondary,
            size: 24,
          ),
          SizedBox(height: 8),
          Text(
            'No alternative phrases yet',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Add other ways of saying the same command.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              color: _textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlternativeList() {
    return Column(
      children: List.generate(
        _alternativeControllers.length,
            (index) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _buildAlternativeField(index),
        ),
      ),
    );
  }

  Widget _buildAlternativeField(int index) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _alternativeControllers[index],
            focusNode: _alternativeFocusNodes[index],
            enabled: widget.enabled,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: _inputDecoration(
              hint: 'Alternative phrase ${index + 1}',
              prefixIcon: Icons.record_voice_over_outlined,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: IconButton(
            tooltip: 'Remove phrase',
            onPressed: widget.enabled
                ? () => _removeAlternative(index)
                : null,
            icon: const Icon(
              Icons.close_rounded,
              color: _error,
              size: 19,
            ),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFFFFF0EF),
              fixedSize: const Size(42, 42),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // ADD BUTTON
  // ---------------------------------------------------------------------------

  Widget _buildAddButton() {
    final canAdd = widget.enabled &&
        _alternativeControllers.length < 10;

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: canAdd ? _addAlternative : null,
        icon: const Icon(
          Icons.add_rounded,
          size: 18,
        ),
        label: const Text('Add alternative phrase'),
        style: OutlinedButton.styleFrom(
          foregroundColor: _purple,
          side: const BorderSide(color: Color(0xFFDCD3FA)),
          padding: const EdgeInsets.symmetric(vertical: 13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // PREVIEW
  // ---------------------------------------------------------------------------

  Widget _buildPreview() {
    final phrases = [
      if (_primaryController.text.trim().isNotEmpty)
        _primaryController.text.trim(),
      ..._alternativeControllers
          .map((controller) => controller.text.trim())
          .where((phrase) => phrase.isNotEmpty),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _lightPurple.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: const Color(0xFFE2DAFA),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.visibility_outlined,
                size: 16,
                color: _purple,
              ),
              SizedBox(width: 7),
              Text(
                'PHRASE PREVIEW',
                style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w800,
                  color: _purple,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (phrases.isEmpty)
            const Text(
              'Your phrases will appear here.',
              style: TextStyle(
                fontSize: 11,
                color: _textSecondary,
              ),
            )
          else
            ...List.generate(
              phrases.length,
                  (index) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      index == 0
                          ? Icons.star_rounded
                          : Icons.subdirectory_arrow_right_rounded,
                      size: 15,
                      color: _purple,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        phrases[index],
                        style: const TextStyle(
                          fontSize: 12,
                          color: _textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (index == 0)
                      const Text(
                        'PRIMARY',
                        style: TextStyle(
                          fontSize: 8,
                          color: _purple,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'All phrases will trigger the same configured command. '
                'Actual recognition depends on the speech engine.',
            style: TextStyle(
              fontSize: 10,
              height: 1.4,
              color: _textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // COMMON WIDGETS
  // ---------------------------------------------------------------------------

  Widget _buildFieldLabel(
      String label, {
        bool required = false,
      }) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: _textPrimary,
          ),
        ),
        if (required) ...[
          const SizedBox(width: 3),
          const Text(
            '*',
            style: TextStyle(
              color: _error,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ],
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData prefixIcon,
    String? errorText,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 12,
        color: Color(0xFFAAA7B5),
      ),
      errorText: errorText,
      errorMaxLines: 2,
      counterText: '',
      prefixIcon: Icon(
        prefixIcon,
        color: _purple,
        size: 19,
      ),
      filled: true,
      fillColor: widget.enabled
          ? Colors.white
          : const Color(0xFFF5F4F8),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 13,
        vertical: 13,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: _purple,
          width: 1.4,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(
          color: _error,
          width: 1.4,
        ),
      ),
    );
  }
}
