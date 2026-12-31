
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/note_model.dart';
import '../providers/notes_provider.dart';

class AddNoteScreen extends StatefulWidget {
  const AddNoteScreen({
    super.key,
    this.note,
  });

  /// If provided, the screen opens in edit mode.
  final NoteModel? note;

  @override
  State<AddNoteScreen> createState() => _AddNoteScreenState();
}

class _AddNoteScreenState extends State<AddNoteScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late final TextEditingController _categoryController;
  late final TextEditingController _tagController;

  final List<NoteChecklistItem> _checklistItems = [];

  NoteType _selectedType = NoteType.text;
  NotePriority _selectedPriority = NotePriority.normal;

  bool _isPinned = false;
  bool _isFavorite = false;
  bool _isSaving = false;

  bool get _isEditing => widget.note != null;

  @override
  void initState() {
    super.initState();

    final note = widget.note;

    _titleController = TextEditingController(
      text: note?.title ?? '',
    );

    _contentController = TextEditingController(
      text: note?.content ?? '',
    );

    _categoryController = TextEditingController(
      text: note?.category ?? '',
    );

    _tagController = TextEditingController();

    if (note != null) {
      _selectedType = note.type;
      _selectedPriority = note.priority;
      _isPinned = note.isPinned;
      _isFavorite = note.isFavorite;
      _checklistItems.addAll(note.checklistItems);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _categoryController.dispose();
    _tagController.dispose();

    super.dispose();
  }

  // ------------------------------------------------------------
  // THEME
  // ------------------------------------------------------------

  static const Color _primaryColor = Color(0xFF7254D8);
  static const Color _backgroundColor = Color(0xFFF7F6FC);
  static const Color _textColor = Color(0xFF25213A);
  static const Color _secondaryTextColor = Color(0xFF89869A);

  // ------------------------------------------------------------
  // CHECKLIST
  // ------------------------------------------------------------

  void _addChecklistItem() {
    final title = _tagController.text.trim();

    if (title.isEmpty) return;

    setState(() {
      _checklistItems.add(
        NoteChecklistItem(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          title: title,
          isCompleted: false,
          createdAt: DateTime.now(),
        ),
      );

      _tagController.clear();
    });
  }

  void _updateChecklistItem(int index, String value) {
    setState(() {
      _checklistItems[index] = _checklistItems[index].copyWith(
        title: value,
      );
    });
  }

  void _toggleChecklistItem(int index) {
    setState(() {
      _checklistItems[index] = _checklistItems[index].copyWith(
        isCompleted: !_checklistItems[index].isCompleted,
      );
    });
  }

  void _removeChecklistItem(int index) {
    setState(() {
      _checklistItems.removeAt(index);
    });
  }

  // ------------------------------------------------------------
  // TAGS
  // ------------------------------------------------------------

  List<String> _getTags() {
    final existingTags = widget.note?.tags ?? [];

    final newTags = _tagController.text
        .split(',')
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toList();

    final combined = <String>{...existingTags, ...newTags};

    return combined.toList();
  }

  // ------------------------------------------------------------
  // SAVE
  // ------------------------------------------------------------

  Future<void> _saveNote() async {
    if (_isSaving) return;

    if (!_formKey.currentState!.validate()) return;

    final provider = context.read<NotesProvider>();

    if (provider.userId.isEmpty) {
      _showMessage('Please log in to save your note.');
      return;
    }

    if (_selectedType == NoteType.checklist &&
        _checklistItems.isEmpty) {
      _showMessage('Please add at least one checklist item.');
      return;
    }

    setState(() => _isSaving = true);

    try {
      final now = DateTime.now();

      final existingNote = widget.note;

      final note = NoteModel(
        id: existingNote?.id ??
            now.microsecondsSinceEpoch.toString(),
        userId: provider.userId,
        title: _titleController.text.trim(),
        content: _contentController.text.trim(),
        type: _selectedType,
        status: existingNote?.status ?? NoteStatus.active,
        priority: _selectedPriority,
        category: _categoryController.text.trim().isEmpty
            ? null
            : _categoryController.text.trim(),
        tags: _getTags(),
        checklistItems: List<NoteChecklistItem>.from(
          _checklistItems,
        ),
        isPinned: _isPinned,
        isFavorite: _isFavorite,
        audioFilePath: existingNote?.audioFilePath,
        audioDurationSeconds:
        existingNote?.audioDurationSeconds,
        createdAt: existingNote?.createdAt ?? now,
        updatedAt: now,
        archivedAt: existingNote?.archivedAt,
        deletedAt: existingNote?.deletedAt,
        reminderAt: existingNote?.reminderAt,
        metadata: existingNote?.metadata ?? {},
      );

      final success = _isEditing
          ? await provider.updateNote(note)
          : await provider.addNote(note);

      if (!mounted) return;

      if (success) {
        Navigator.of(context).pop(true);
      } else {
        _showMessage(
          provider.errorMessage ?? 'Unable to save note.',
        );
      }
    } catch (e) {
      if (mounted) {
        _showMessage('Something went wrong: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  // ------------------------------------------------------------
  // MESSAGES
  // ------------------------------------------------------------

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: _buildAppBar(),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 24),
                _buildNoteTypeSelector(),
                const SizedBox(height: 22),
                _buildTitleField(),
                const SizedBox(height: 18),
                if (_selectedType == NoteType.checklist)
                  _buildChecklistSection()
                else
                  _buildContentField(),
                const SizedBox(height: 22),
                _buildCategoryField(),
                const SizedBox(height: 18),
                _buildTagField(),
                const SizedBox(height: 22),
                _buildPrioritySelector(),
                const SizedBox(height: 22),
                _buildAdditionalOptions(),
                const SizedBox(height: 30),
                _buildSaveButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // APP BAR
  // ------------------------------------------------------------

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: _backgroundColor,
      elevation: 0,
      leading: IconButton(
        onPressed: () => Navigator.of(context).maybePop(),
        icon: const Icon(
          Icons.arrow_back_rounded,
          color: _textColor,
        ),
      ),
      title: Text(
        _isEditing ? 'Edit Note' : 'Create Note',
        style: const TextStyle(
          color: _textColor,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
      ),
      centerTitle: true,
    );
  }

  // ------------------------------------------------------------
  // HEADER
  // ------------------------------------------------------------

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF7559D9),
            Color(0xFF9881EC),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isEditing
                      ? 'Update your thoughts'
                      : 'Capture your thoughts',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  _isEditing
                      ? 'Make changes to your saved note.'
                      : 'Your ideas, plans and reminders in one place.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(
            Icons.sticky_note_2_rounded,
            color: Colors.white,
            size: 43,
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // NOTE TYPE
  // ------------------------------------------------------------

  Widget _buildNoteTypeSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Note type'),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _typeCard(
                type: NoteType.text,
                title: 'Text',
                icon: Icons.notes_rounded,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _typeCard(
                type: NoteType.checklist,
                title: 'Checklist',
                icon: Icons.checklist_rounded,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _typeCard(
                type: NoteType.voice,
                title: 'Voice',
                icon: Icons.mic_rounded,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _typeCard({
    required NoteType type,
    required String title,
    required IconData icon,
  }) {
    final selected = _selectedType == type;

    return InkWell(
      borderRadius: BorderRadius.circular(15),
      onTap: () {
        setState(() {
          _selectedType = type;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(
          vertical: 15,
          horizontal: 5,
        ),
        decoration: BoxDecoration(
          color: selected
              ? _primaryColor.withValues(alpha: 0.10)
              : Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: selected
                ? _primaryColor
                : const Color(0xFFEAE7F2),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: selected ? _primaryColor : _secondaryTextColor,
              size: 23,
            ),
            const SizedBox(height: 7),
            Text(
              title,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: selected ? _primaryColor : _textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // TITLE
  // ------------------------------------------------------------

  Widget _buildTitleField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Title'),
        const SizedBox(height: 10),
        TextFormField(
          controller: _titleController,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 100,
          decoration: _inputDecoration(
            hint: 'Enter note title',
            icon: Icons.title_rounded,
          ).copyWith(counterText: ''),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter a note title.';
            }

            return null;
          },
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // CONTENT
  // ------------------------------------------------------------

  Widget _buildContentField() {
    if (_selectedType == NoteType.voice) {
      return _buildVoiceNotePlaceholder();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Content'),
        const SizedBox(height: 10),
        TextFormField(
          controller: _contentController,
          maxLines: 8,
          minLines: 5,
          maxLength: 10000,
          textCapitalization: TextCapitalization.sentences,
          decoration: _inputDecoration(
            hint: 'Write your note here...',
            icon: Icons.edit_note_rounded,
          ),
        ),
      ],
    );
  }

  Widget _buildVoiceNotePlaceholder() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.mic_none_rounded,
            size: 42,
            color: _primaryColor,
          ),
          const SizedBox(height: 10),
          const Text(
            'Voice note recording',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: _textColor,
            ),
          ),
          const SizedBox(height: 7),
          const Text(
            'Connect the local voice recording service to record and attach audio.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: _secondaryTextColor,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.mic_rounded),
            label: const Text('Recording integration pending'),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // CHECKLIST
  // ------------------------------------------------------------

  Widget _buildChecklistSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Checklist items'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _tagController,
                textCapitalization: TextCapitalization.sentences,
                decoration: _inputDecoration(
                  hint: 'Add checklist item',
                  icon: Icons.add_task_rounded,
                ),
                onSubmitted: (_) => _addChecklistItem(),
              ),
            ),
            const SizedBox(width: 9),
            SizedBox(
              height: 54,
              width: 54,
              child: ElevatedButton(
                onPressed: _addChecklistItem,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Icon(Icons.add_rounded),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_checklistItems.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: const Color(0xFFEAE7F2)),
            ),
            child: const Text(
              'No checklist items yet. Add your first item above.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _secondaryTextColor,
                fontSize: 12,
              ),
            ),
          )
        else
          ...List.generate(
            _checklistItems.length,
                (index) => _buildChecklistItem(index),
          ),
      ],
    );
  }

  Widget _buildChecklistItem(int index) {
    final item = _checklistItems[index];

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 7,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Row(
        children: [
          Checkbox(
            value: item.isCompleted,
            activeColor: _primaryColor,
            onChanged: (_) => _toggleChecklistItem(index),
          ),
          Expanded(
            child: TextFormField(
              key: ValueKey(item.id),
              initialValue: item.title,
              decoration: const InputDecoration(
                border: InputBorder.none,
                isDense: true,
              ),
              style: TextStyle(
                color: _textColor,
                decoration: item.isCompleted
                    ? TextDecoration.lineThrough
                    : TextDecoration.none,
              ),
              onChanged: (value) {
                _updateChecklistItem(index, value);
              },
            ),
          ),
          IconButton(
            onPressed: () => _removeChecklistItem(index),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Colors.redAccent,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // CATEGORY
  // ------------------------------------------------------------

  Widget _buildCategoryField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Category'),
        const SizedBox(height: 10),
        TextFormField(
          controller: _categoryController,
          textCapitalization: TextCapitalization.words,
          maxLength: 40,
          decoration: _inputDecoration(
            hint: 'e.g. Personal, Study, Work',
            icon: Icons.category_outlined,
          ).copyWith(counterText: ''),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // TAGS
  // ------------------------------------------------------------

  Widget _buildTagField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Tags'),
        const SizedBox(height: 10),
        TextFormField(
          controller: _tagController,
          decoration: _inputDecoration(
            hint: 'Enter comma-separated tags',
            icon: Icons.sell_outlined,
          ),
          onChanged: (_) {},
        ),
        const SizedBox(height: 5),
        const Text(
          'Example: project, important, ideas',
          style: TextStyle(
            fontSize: 11,
            color: _secondaryTextColor,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // PRIORITY
  // ------------------------------------------------------------

  Widget _buildPrioritySelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Priority'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 9,
          runSpacing: 9,
          children: NotePriority.values.map((priority) {
            final selected = _selectedPriority == priority;

            return ChoiceChip(
              label: Text(_priorityLabel(priority)),
              selected: selected,
              onSelected: (_) {
                setState(() {
                  _selectedPriority = priority;
                });
              },
              selectedColor: _primaryColor.withValues(alpha: 0.15),
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? _primaryColor : _textColor,
                fontWeight: selected
                    ? FontWeight.w700
                    : FontWeight.w500,
                fontSize: 12,
              ),
              side: BorderSide(
                color: selected
                    ? _primaryColor
                    : const Color(0xFFEAE7F2),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  String _priorityLabel(NotePriority priority) {
    switch (priority) {
      case NotePriority.low:
        return 'Low';
      case NotePriority.normal:
        return 'Normal';
      case NotePriority.high:
        return 'High';
      case NotePriority.urgent:
        return 'Urgent';
    }
  }

  // ------------------------------------------------------------
  // ADDITIONAL OPTIONS
  // ------------------------------------------------------------

  Widget _buildAdditionalOptions() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: const Color(0xFFEAE7F2)),
      ),
      child: Column(
        children: [
          SwitchListTile(
            value: _isPinned,
            activeThumbColor: _primaryColor,
            secondary: const Icon(
              Icons.push_pin_outlined,
              color: _primaryColor,
            ),
            title: const Text(
              'Pin note',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            subtitle: const Text(
              'Keep this note at the top',
              style: TextStyle(fontSize: 11),
            ),
            onChanged: (value) {
              setState(() => _isPinned = value);
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            value: _isFavorite,
            activeThumbColor: _primaryColor,
            secondary: const Icon(
              Icons.favorite_border_rounded,
              color: _primaryColor,
            ),
            title: const Text(
              'Favorite note',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            subtitle: const Text(
              'Add this note to your favorites',
              style: TextStyle(fontSize: 11),
            ),
            onChanged: (value) {
              setState(() => _isFavorite = value);
            },
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // SAVE BUTTON
  // ------------------------------------------------------------

  Widget _buildSaveButton() {
    return SizedBox(
      width: double.infinity,
      height: 55,
      child: ElevatedButton(
        onPressed: _isSaving ? null : _saveNote,
        style: ElevatedButton.styleFrom(
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
          _primaryColor.withValues(alpha: 0.5),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: _isSaving
            ? const SizedBox(
          height: 22,
          width: 22,
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2,
          ),
        )
            : Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.save_rounded, size: 20),
            const SizedBox(width: 9),
            Text(
              _isEditing ? 'Update Note' : 'Save Note',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // COMMON WIDGETS
  // ------------------------------------------------------------

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: _textColor,
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String hint,
    required IconData icon,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: _secondaryTextColor,
      ),
      prefixIcon: Icon(
        icon,
        color: _secondaryTextColor,
        size: 20,
      ),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFEAE7F2),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Color(0xFFEAE7F2),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: _primaryColor,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Colors.redAccent,
        ),
      ),
    );
  }
}