
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/task_model.dart';
import '../providers/tasks_provider.dart';

/// Screen for creating and editing Organizer tasks.
///
/// If [task] is null, a new task is created.
/// If [task] is provided, the existing task is edited.
class AddTaskScreen extends StatefulWidget {
  const AddTaskScreen({
    super.key,
    this.task,
  });

  final TaskModel? task;

  bool get isEditing => task != null;

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  static const Color _primary = Color(0xFF7254D8);
  static const Color _background = Color(0xFFF7F6FC);
  static const Color _dark = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);
  static const Color _border = Color(0xFFEAE7F2);

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;

  late TaskPriority _priority;
  late TaskStatus _status;
  DateTime? _dueAt;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();

    final existingTask = widget.task;

    _titleController = TextEditingController(
      text: existingTask?.title ?? '',
    );

    _descriptionController = TextEditingController(
      text: existingTask?.description ?? '',
    );

    _priority = existingTask?.priority ?? TaskPriority.medium;
    _status = existingTask?.status ?? TaskStatus.pending;
    _dueAt = existingTask?.dueAt;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // DATE PICKER
  // ---------------------------------------------------------------------------

  Future<void> _selectDueDate() async {
    final now = DateTime.now();

    final initialDate = _dueAt ?? now;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _primary,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _dark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked == null || !mounted) return;

    setState(() {
      // Set the deadline to the end of the selected day.
      _dueAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        23,
        59,
        59,
      );
    });
  }

  void _clearDueDate() {
    setState(() {
      _dueAt = null;
    });
  }

  // ---------------------------------------------------------------------------
  // SAVE TASK
  // ---------------------------------------------------------------------------

  Future<void> _saveTask() async {
    if (_isSaving) return;

    if (!_formKey.currentState!.validate()) {
      return;
    }

    final provider = context.read<TasksProvider>();

    final title = _titleController.text.trim();

    final descriptionText = _descriptionController.text.trim();

    final description =
    descriptionText.isEmpty ? null : descriptionText;

    setState(() {
      _isSaving = true;
    });

    try {
      TaskModel? savedTask;

      if (widget.task == null) {
        // Create a new task.
        savedTask = await provider.addTask(
          title: title,
          description: description,
          priority: _priority,
          dueAt: _dueAt,
        );

        if (savedTask != null && _status != TaskStatus.pending) {
          bool statusUpdated = false;

          if (_status == TaskStatus.completed) {
            statusUpdated = await provider.completeTask(savedTask.id!);
          } else if (_status == TaskStatus.inProgress) {
            statusUpdated = await provider.startTask(savedTask.id!);
          }

          if (!statusUpdated) {
            savedTask = null;
          } else {
            savedTask = provider.getTaskById(savedTask.id!) ?? savedTask;
          }
        }
      } else {
        // Update an existing task while preserving its ID and user.
        final existingTask = widget.task!;

        final updatedTask = existingTask.copyWith(
          title: title,
          description: description,
          clearDescription: description == null,
          priority: _priority,
          dueAt: _dueAt,
          clearDueAt: _dueAt == null,
          status: _status,
          completedAt: _status == TaskStatus.completed
              ? existingTask.completedAt ?? DateTime.now()
              : null,
          clearCompletedAt: _status != TaskStatus.completed,
          updatedAt: DateTime.now(),
        );

        final success = await provider.updateTask(updatedTask);

        if (success) {
          savedTask = provider.getTaskById(existingTask.id!) ??
              updatedTask;
        }
      }

      if (!mounted) return;

      if (savedTask == null) {
        _showMessage(
          provider.errorMessage ?? 'Unable to save task.',
        );
        return;
      }

      Navigator.pop(context, savedTask);
    } catch (error) {
      if (!mounted) return;

      _showMessage('Something went wrong: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ---------------------------------------------------------------------------
  // MESSAGE
  // ---------------------------------------------------------------------------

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

  // ---------------------------------------------------------------------------
  // FORM DECORATION
  // ---------------------------------------------------------------------------

  InputDecoration _inputDecoration({
    required String hint,
    String? helperText,
    Widget? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      helperText: helperText,
      hintStyle: const TextStyle(
        color: _muted,
        fontSize: 13,
      ),
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 15,
        vertical: 15,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: _primary,
          width: 1.4,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: const BorderSide(
          color: Colors.redAccent,
          width: 1.3,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // DATE FORMATTING
  // ---------------------------------------------------------------------------

  String _formatDate(DateTime date) {
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  // ---------------------------------------------------------------------------
  // SCREEN
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.isEditing;

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: _dark),
        title: Text(
          isEditing ? 'Edit Task' : 'Add Task',
          style: const TextStyle(
            color: _dark,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 25),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildIntroduction(isEditing),
                const SizedBox(height: 25),
                _buildTitleField(),
                const SizedBox(height: 21),
                _buildDescriptionField(),
                const SizedBox(height: 21),
                _buildPriorityField(),
                const SizedBox(height: 21),
                _buildStatusField(),
                const SizedBox(height: 21),
                _buildDueDateField(),
                const SizedBox(height: 32),
                _buildSaveButton(isEditing),
                const SizedBox(height: 12),
                _buildCancelButton(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // INTRODUCTION
  // ---------------------------------------------------------------------------

  Widget _buildIntroduction(bool isEditing) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF7254D8),
            Color(0xFF9279E8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(19),
      ),
      child: Row(
        children: [
          Container(
            height: 48,
            width: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isEditing
                  ? Icons.edit_note_rounded
                  : Icons.add_task_rounded,
              color: Colors.white,
              size: 27,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isEditing ? 'Update your task' : 'Plan something new',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isEditing
                      ? 'Make changes to your existing task.'
                      : 'Add the details and stay organised.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TITLE
  // ---------------------------------------------------------------------------

  Widget _buildTitleField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('Task title', required: true),
        const SizedBox(height: 9),
        TextFormField(
          controller: _titleController,
          autofocus: !widget.isEditing,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          decoration: _inputDecoration(
            hint: 'What do you need to do?',
            prefixIcon: const Icon(
              Icons.task_alt_rounded,
              color: _primary,
              size: 21,
            ),
          ).copyWith(counterText: ''),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter a task title.';
            }

            if (value.trim().length > 200) {
              return 'Task title cannot exceed 200 characters.';
            }

            return null;
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // DESCRIPTION
  // ---------------------------------------------------------------------------

  Widget _buildDescriptionField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('Description'),
        const SizedBox(height: 9),
        TextFormField(
          controller: _descriptionController,
          maxLines: 4,
          minLines: 3,
          maxLength: 5000,
          textCapitalization: TextCapitalization.sentences,
          decoration: _inputDecoration(
            hint: 'Add more details about this task...',
          ).copyWith(
            alignLabelWithHint: true,
            counterText: '',
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Description is optional.',
          style: TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PRIORITY
  // ---------------------------------------------------------------------------

  Widget _buildPriorityField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('Priority'),
        const SizedBox(height: 10),
        Row(
          children: TaskPriority.values.map((priority) {
            final selected = _priority == priority;

            final color = _priorityColor(priority);

            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: priority == TaskPriority.high ? 0 : 9,
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () {
                    setState(() {
                      _priority = priority;
                    });
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                      color: selected
                          ? color.withValues(alpha: 0.11)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? color : _border,
                        width: selected ? 1.4 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          _priorityIcon(priority),
                          color: color,
                          size: 20,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _priorityLabel(priority),
                          style: TextStyle(
                            color: selected ? color : _dark,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // STATUS
  // ---------------------------------------------------------------------------

  Widget _buildStatusField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('Task status'),
        const SizedBox(height: 9),
        DropdownButtonFormField<TaskStatus>(
          value: _status,
          decoration: _inputDecoration(
            hint: 'Select status',
            prefixIcon: const Icon(
              Icons.flag_outlined,
              color: _primary,
              size: 20,
            ),
          ),
          items: TaskStatus.values.map((status) {
            return DropdownMenuItem<TaskStatus>(
              value: status,
              child: Text(_statusLabel(status)),
            );
          }).toList(),
          onChanged: (value) {
            if (value == null) return;

            setState(() {
              _status = value;
            });
          },
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // DUE DATE
  // ---------------------------------------------------------------------------

  Widget _buildDueDateField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel('Due date'),
        const SizedBox(height: 9),
        InkWell(
          onTap: _selectDueDate,
          borderRadius: BorderRadius.circular(13),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(
              horizontal: 15,
              vertical: 15,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  color: _primary,
                  size: 21,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _dueAt == null
                        ? 'Choose a due date'
                        : _formatDate(_dueAt!),
                    style: TextStyle(
                      color: _dueAt == null ? _muted : _dark,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                if (_dueAt != null)
                  IconButton(
                    tooltip: 'Clear due date',
                    visualDensity: VisualDensity.compact,
                    onPressed: _clearDueDate,
                    icon: const Icon(
                      Icons.close_rounded,
                      color: _muted,
                      size: 19,
                    ),
                  )
                else
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: _muted,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'You can leave this empty if the task has no deadline.',
          style: TextStyle(
            color: _muted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // SAVE BUTTON
  // ---------------------------------------------------------------------------

  Widget _buildSaveButton(bool isEditing) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: _isSaving ? null : _saveTask,
        style: ElevatedButton.styleFrom(
          backgroundColor: _primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _primary.withValues(alpha: 0.5),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: _isSaving
            ? const SizedBox(
          height: 21,
          width: 21,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Colors.white,
          ),
        )
            : Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isEditing
                  ? Icons.save_rounded
                  : Icons.add_task_rounded,
              size: 20,
            ),
            const SizedBox(width: 9),
            Text(
              isEditing ? 'Save changes' : 'Create task',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CANCEL BUTTON
  // ---------------------------------------------------------------------------

  Widget _buildCancelButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton(
        onPressed: _isSaving
            ? null
            : () => Navigator.pop(context),
        style: OutlinedButton.styleFrom(
          foregroundColor: _muted,
          side: const BorderSide(color: _border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: const Text(
          'Cancel',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // COMMON LABEL
  // ---------------------------------------------------------------------------

  Widget _buildLabel(
      String label, {
        bool required = false,
      }) {
    return Row(
      children: [
        Text(
          label,
          style: const TextStyle(
            color: _dark,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (required) ...[
          const SizedBox(width: 4),
          const Text(
            '*',
            style: TextStyle(
              color: Colors.redAccent,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // PRIORITY HELPERS
  // ---------------------------------------------------------------------------

  String _priorityLabel(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.low:
        return 'Low';
      case TaskPriority.medium:
        return 'Medium';
      case TaskPriority.high:
        return 'High';
    }
  }

  Color _priorityColor(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.low:
        return const Color(0xFF39866A);
      case TaskPriority.medium:
        return const Color(0xFFB27B22);
      case TaskPriority.high:
        return const Color(0xFFD65353);
    }
  }

  IconData _priorityIcon(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.low:
        return Icons.keyboard_arrow_down_rounded;
      case TaskPriority.medium:
        return Icons.remove_rounded;
      case TaskPriority.high:
        return Icons.keyboard_arrow_up_rounded;
    }
  }

  // ---------------------------------------------------------------------------
  // STATUS HELPERS
  // ---------------------------------------------------------------------------

  String _statusLabel(TaskStatus status) {
    switch (status) {
      case TaskStatus.pending:
        return 'Pending';
      case TaskStatus.inProgress:
        return 'In Progress';
      case TaskStatus.completed:
        return 'Completed';
    }
  }
}
