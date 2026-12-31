
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/task_model.dart';
import '../providers/tasks_provider.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  static const Color _primary = Color(0xFF7254D8);
  static const Color _background = Color(0xFFF7F6FC);
  static const Color _dark = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);
  static const Color _border = Color(0xFFEAE7F2);

  final TextEditingController _searchController =
  TextEditingController();

  bool _initializationStarted = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initializeTasks();
      }
    });
  }

  Future<void> _initializeTasks() async {
    if (_initializationStarted || !mounted) return;

    _initializationStarted = true;

    try {
      final provider = context.read<TasksProvider>();

      if (!provider.isInitialized) {
        await provider.initialize();
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Unable to load tasks: $error');
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // MESSAGES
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
  // ADD TASK
  // ---------------------------------------------------------------------------

  Future<void> _addTask() async {
    final result = await _showTaskDialog();

    if (!mounted || result == null) return;

    final provider = context.read<TasksProvider>();

    final task = await provider.addTask(
      title: result.title,
      description: result.description,
      priority: result.priority,
      dueAt: result.dueAt,
    );

    if (!mounted) return;

    _showMessage(
      task != null
          ? 'Task created successfully.'
          : provider.errorMessage ?? 'Unable to create task.',
    );
  }

  // ---------------------------------------------------------------------------
  // EDIT TASK
  // ---------------------------------------------------------------------------

  Future<void> _editTask(TaskModel task) async {
    if (task.id == null) return;

    final result = await _showTaskDialog(task: task);

    if (!mounted || result == null) return;

    final updatedTask = task.copyWith(
      title: result.title,
      description: result.description,
      clearDescription: result.description == null,
      priority: result.priority,
      dueAt: result.dueAt,
      clearDueAt: result.dueAt == null,
      updatedAt: DateTime.now(),
    );

    final provider = context.read<TasksProvider>();
    final success = await provider.updateTask(updatedTask);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Task updated successfully.'
          : provider.errorMessage ?? 'Unable to update task.',
    );
  }

  // ---------------------------------------------------------------------------
  // TASK FORM DIALOG
  // ---------------------------------------------------------------------------

  Future<_TaskFormResult?> _showTaskDialog({
    TaskModel? task,
  }) async {
    final titleController = TextEditingController(
      text: task?.title ?? '',
    );

    final descriptionController = TextEditingController(
      text: task?.description ?? '',
    );

    TaskPriority selectedPriority =
        task?.priority ?? TaskPriority.medium;

    DateTime? selectedDueDate = task?.dueAt;

    final formKey = GlobalKey<FormState>();

    final result = await showDialog<_TaskFormResult>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              title: Text(
                task == null ? 'Create task' : 'Edit task',
                style: const TextStyle(
                  color: _dark,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Task title',
                        style: TextStyle(
                          color: _dark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: titleController,
                        autofocus: true,
                        maxLength: 200,
                        textCapitalization:
                        TextCapitalization.sentences,
                        decoration: _inputDecoration(
                          hint: 'Enter task title',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter a task title.';
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Description',
                        style: TextStyle(
                          color: _dark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: descriptionController,
                        maxLines: 3,
                        maxLength: 5000,
                        textCapitalization:
                        TextCapitalization.sentences,
                        decoration: _inputDecoration(
                          hint: 'Add a description (optional)',
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Priority',
                        style: TextStyle(
                          color: _dark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<TaskPriority>(
                        value: selectedPriority,
                        decoration: _inputDecoration(
                          hint: 'Select priority',
                        ),
                        items: TaskPriority.values.map((priority) {
                          return DropdownMenuItem<TaskPriority>(
                            value: priority,
                            child: Text(_priorityLabel(priority)),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value == null) return;

                          setDialogState(() {
                            selectedPriority = value;
                          });
                        },
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Due date',
                        style: TextStyle(
                          color: _dark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final now = DateTime.now();

                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate: selectedDueDate ?? now,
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

                          if (picked == null) return;

                          setDialogState(() {
                            selectedDueDate = DateTime(
                              picked.year,
                              picked.month,
                              picked.day,
                              23,
                              59,
                            );
                          });
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: _border),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 18,
                                color: _primary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  selectedDueDate == null
                                      ? 'Choose due date'
                                      : _formatDate(selectedDueDate!),
                                  style: TextStyle(
                                    color: selectedDueDate == null
                                        ? _muted
                                        : _dark,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              if (selectedDueDate != null)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Clear due date',
                                  onPressed: () {
                                    setDialogState(() {
                                      selectedDueDate = null;
                                    });
                                  },
                                  icon: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: _muted,
                                  ),
                                )
                              else
                                const Icon(
                                  Icons.keyboard_arrow_down,
                                  color: _muted,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(color: _muted),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primary,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;

                    Navigator.pop(
                      dialogContext,
                      _TaskFormResult(
                        title: titleController.text.trim(),
                        description:
                        descriptionController.text.trim().isEmpty
                            ? null
                            : descriptionController.text.trim(),
                        priority: selectedPriority,
                        dueAt: selectedDueDate,
                      ),
                    );
                  },
                  child: Text(task == null ? 'Create task' : 'Save changes'),
                ),
              ],
            );
          },
        );
      },
    );

    titleController.dispose();
    descriptionController.dispose();

    return result;
  }

  InputDecoration _inputDecoration({required String hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        color: _muted,
        fontSize: 13,
      ),
      filled: true,
      fillColor: _background,
      counterText: '',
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
          color: _primary,
          width: 1.4,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Colors.redAccent),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // COMPLETE / REOPEN
  // ---------------------------------------------------------------------------

  Future<void> _toggleCompletion(TaskModel task) async {
    final taskId = task.id;

    if (taskId == null) return;

    final provider = context.read<TasksProvider>();

    final success = task.isCompleted
        ? await provider.reopenTask(taskId)
        : await provider.completeTask(taskId);

    if (!mounted) return;

    _showMessage(
      success
          ? (task.isCompleted
          ? 'Task moved back to pending.'
          : 'Task completed successfully.')
          : provider.errorMessage ?? 'Unable to update task.',
    );
  }

  // ---------------------------------------------------------------------------
  // DELETE TASK
  // ---------------------------------------------------------------------------

  Future<void> _deleteTask(TaskModel task) async {
    final taskId = task.id;

    if (taskId == null) return;

    final confirmed = await _confirmDelete(task);

    if (!confirmed || !mounted) return;

    final provider = context.read<TasksProvider>();
    final success = await provider.deleteTask(taskId);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Task deleted successfully.'
          : provider.errorMessage ?? 'Unable to delete task.',
    );
  }

  Future<bool> _confirmDelete(TaskModel task) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Delete task?',
            style: TextStyle(
              color: _dark,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            '"${task.displayTitle}" will be moved out of your active tasks.',
            style: const TextStyle(
              color: _muted,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(
                'Keep task',
                style: TextStyle(color: _muted),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                foregroundColor: Colors.white,
                elevation: 0,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  // ---------------------------------------------------------------------------
  // SEARCH
  // ---------------------------------------------------------------------------

  void _onSearchChanged(String value) {
    context.read<TasksProvider>().setSearchQuery(value);
  }

  // ---------------------------------------------------------------------------
  // FILTER
  // ---------------------------------------------------------------------------

  void _selectFilter(TasksFilter filter) {
    context.read<TasksProvider>().setFilter(filter);
  }

  // ---------------------------------------------------------------------------
  // REFRESH
  // ---------------------------------------------------------------------------

  Future<void> _refreshTasks() async {
    await context.read<TasksProvider>().refreshTasks();
  }

  // ---------------------------------------------------------------------------
  // FORMATTING
  // ---------------------------------------------------------------------------

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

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

  // ---------------------------------------------------------------------------
  // SCREEN
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'My Tasks',
          style: TextStyle(
            color: _dark,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        iconTheme: const IconThemeData(color: _dark),
        actions: [
          IconButton(
            tooltip: 'Refresh tasks',
            onPressed: _refreshTasks,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 5),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addTask,
        backgroundColor: _primary,
        foregroundColor: Colors.white,
        elevation: 3,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add task',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      body: Consumer<TasksProvider>(
        builder: (context, provider, child) {
          if (provider.isLoading && !provider.isInitialized) {
            return const Center(
              child: CircularProgressIndicator(color: _primary),
            );
          }

          if (provider.loadStatus == TasksLoadStatus.error &&
              !provider.isInitialized) {
            return _buildErrorState(provider);
          }

          return RefreshIndicator(
            color: _primary,
            onRefresh: _refreshTasks,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: _buildSummary(provider),
                ),
                SliverToBoxAdapter(
                  child: _buildSearchField(),
                ),
                SliverToBoxAdapter(
                  child: _buildFilters(provider),
                ),
                SliverToBoxAdapter(
                  child: _buildSectionHeader(provider),
                ),
                _buildTaskList(provider),
                const SliverToBoxAdapter(
                  child: SizedBox(height: 100),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SUMMARY
  // ---------------------------------------------------------------------------

  Widget _buildSummary(TasksProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
      child: Container(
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
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: _primary.withValues(alpha: 0.17),
              blurRadius: 15,
              offset: const Offset(0, 7),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Stay on top of your day',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${provider.pendingCount + provider.inProgressCount} active tasks to focus on',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                _summaryItem(
                  value: provider.totalTasks.toString(),
                  label: 'Total',
                  icon: Icons.checklist_rounded,
                ),
                _summaryDivider(),
                _summaryItem(
                  value: provider.pendingCount.toString(),
                  label: 'Pending',
                  icon: Icons.pending_actions_rounded,
                ),
                _summaryDivider(),
                _summaryItem(
                  value: provider.completedCount.toString(),
                  label: 'Completed',
                  icon: Icons.task_alt_rounded,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryItem({
    required String value,
    required String label,
    required IconData icon,
  }) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                color: Colors.white.withValues(alpha: 0.9),
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryDivider() {
    return Container(
      height: 38,
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: Colors.white.withValues(alpha: 0.25),
    );
  }

  // ---------------------------------------------------------------------------
  // SEARCH FIELD
  // ---------------------------------------------------------------------------

  Widget _buildSearchField() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'Search tasks...',
          hintStyle: const TextStyle(
            color: _muted,
            fontSize: 13,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: _muted,
            size: 21,
          ),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
            tooltip: 'Clear search',
            onPressed: () {
              _searchController.clear();
              _onSearchChanged('');
              setState(() {});
            },
            icon: const Icon(
              Icons.close_rounded,
              color: _muted,
              size: 19,
            ),
          ),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: _border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: _primary,
              width: 1.3,
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // FILTER CHIPS
  // ---------------------------------------------------------------------------

  Widget _buildFilters(TasksProvider provider) {
    final filters = <_FilterItem>[
      _FilterItem('All', TasksFilter.all),
      _FilterItem('Pending', TasksFilter.pending),
      _FilterItem('In Progress', TasksFilter.inProgress),
      _FilterItem('Completed', TasksFilter.completed),
      _FilterItem('Overdue', TasksFilter.overdue),
      _FilterItem('Today', TasksFilter.today),
      _FilterItem('High Priority', TasksFilter.highPriority),
    ];

    return SizedBox(
      height: 42,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = filters[index];
          final selected = provider.selectedFilter == item.filter;

          return ChoiceChip(
            label: Text(item.label),
            selected: selected,
            onSelected: (_) => _selectFilter(item.filter),
            showCheckmark: false,
            selectedColor: _primary,
            backgroundColor: Colors.white,
            side: BorderSide(
              color: selected ? _primary : _border,
            ),
            labelStyle: TextStyle(
              color: selected ? Colors.white : _dark,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // SECTION HEADER
  // ---------------------------------------------------------------------------

  Widget _buildSectionHeader(TasksProvider provider) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Your tasks',
              style: TextStyle(
                color: _dark,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '${provider.filteredTasks.length} tasks',
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TASK LIST
  // ---------------------------------------------------------------------------

  Widget _buildTaskList(TasksProvider provider) {
    final tasks = provider.filteredTasks;

    if (tasks.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: _buildEmptyState(provider),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
              (context, index) {
            final task = tasks[index];

            return Padding(
              padding: const EdgeInsets.only(bottom: 11),
              child: _buildTaskCard(task, provider),
            );
          },
          childCount: tasks.length,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TASK CARD
  // ---------------------------------------------------------------------------

  Widget _buildTaskCard(
      TaskModel task,
      TasksProvider provider,
      ) {
    final completed = task.isCompleted;
    final updating = task.id != null &&
        provider.isTaskUpdating(task.id!);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: updating ? null : () => _toggleCompletion(task),
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.only(top: 1, right: 11),
              child: updating
                  ? const SizedBox(
                width: 23,
                height: 23,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _primary,
                ),
              )
                  : Icon(
                completed
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: completed ? Colors.green : _muted,
                size: 24,
              ),
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: completed ? null : () => _editTask(task),
              borderRadius: BorderRadius.circular(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.displayTitle,
                    style: TextStyle(
                      color: completed ? _muted : _dark,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      decoration: completed
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  if (task.hasDescription) ...[
                    const SizedBox(height: 5),
                    Text(
                      task.displayDescription,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                  const SizedBox(height: 11),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _priorityBadge(task.priority),
                      _statusBadge(task),
                      if (task.dueAt != null)
                        _dueDateBadge(task),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 5),
          PopupMenuButton<String>(
            tooltip: 'Task options',
            enabled: !updating,
            padding: EdgeInsets.zero,
            icon: const Icon(
              Icons.more_vert_rounded,
              color: _muted,
              size: 21,
            ),
            onSelected: (value) {
              switch (value) {
                case 'edit':
                  _editTask(task);
                  break;
                case 'complete':
                  _toggleCompletion(task);
                  break;
                case 'delete':
                  _deleteTask(task);
                  break;
              }
            },
            itemBuilder: (context) => [
              if (!completed)
                const PopupMenuItem(
                  value: 'edit',
                  child: _PopupMenuLabel(
                    icon: Icons.edit_outlined,
                    label: 'Edit task',
                  ),
                ),
              PopupMenuItem(
                value: 'complete',
                child: _PopupMenuLabel(
                  icon: completed
                      ? Icons.refresh_rounded
                      : Icons.check_circle_outline,
                  label: completed ? 'Reopen task' : 'Mark completed',
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: _PopupMenuLabel(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete task',
                  destructive: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // BADGES
  // ---------------------------------------------------------------------------

  Widget _priorityBadge(TaskPriority priority) {
    Color color;
    Color background;

    switch (priority) {
      case TaskPriority.low:
        color = const Color(0xFF39866A);
        background = const Color(0xFFEAF7F0);
        break;
      case TaskPriority.medium:
        color = const Color(0xFFB27B22);
        background = const Color(0xFFFFF5E4);
        break;
      case TaskPriority.high:
        color = const Color(0xFFD65353);
        background = const Color(0xFFFFEEEE);
        break;
    }

    return _smallBadge(
      label: '${_priorityLabel(priority)} priority',
      color: color,
      background: background,
    );
  }

  Widget _statusBadge(TaskModel task) {
    if (task.isCompleted) {
      return _smallBadge(
        label: 'Completed',
        color: const Color(0xFF39866A),
        background: const Color(0xFFEAF7F0),
      );
    }

    if (task.isInProgress) {
      return _smallBadge(
        label: 'In progress',
        color: _primary,
        background: const Color(0xFFF0ECFF),
      );
    }

    return _smallBadge(
      label: 'Pending',
      color: const Color(0xFF737083),
      background: const Color(0xFFF1F0F5),
    );
  }

  Widget _dueDateBadge(TaskModel task) {
    final overdue = task.isOverdue;

    return _smallBadge(
      label: overdue
          ? 'Overdue · ${_formatDate(task.dueAt!)}'
          : _formatDate(task.dueAt!),
      color: overdue ? Colors.redAccent : _muted,
      background: overdue
          ? const Color(0xFFFFEEEE)
          : const Color(0xFFF5F4F8),
      icon: Icons.calendar_today_outlined,
    );
  }

  Widget _smallBadge({
    required String label,
    required Color color,
    required Color background,
    IconData? icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // EMPTY STATE
  // ---------------------------------------------------------------------------

  Widget _buildEmptyState(TasksProvider provider) {
    final searching = provider.hasSearchQuery;
    final filtered = provider.selectedFilter != TasksFilter.all;

    String title;
    String message;
    IconData icon;

    if (searching) {
      title = 'No matching tasks';
      message = 'Try a different search word.';
      icon = Icons.search_off_rounded;
    } else if (filtered) {
      title = 'No tasks in this filter';
      message = 'Choose another filter to see your tasks.';
      icon = Icons.filter_alt_off_outlined;
    } else {
      title = 'No tasks yet';
      message = 'Create your first task and keep your day organised.';
      icon = Icons.checklist_rounded;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(35, 25, 35, 70),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 76,
              width: 76,
              decoration: BoxDecoration(
                color: const Color(0xFFF0ECFF),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Icon(
                icon,
                color: _primary,
                size: 36,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(
                color: _dark,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _muted,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            if (!searching && !filtered) ...[
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: _addTask,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create task'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _primary,
                  side: const BorderSide(color: _primary),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // ERROR STATE
  // ---------------------------------------------------------------------------

  Widget _buildErrorState(TasksProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.redAccent,
              size: 42,
            ),
            const SizedBox(height: 12),
            const Text(
              'Unable to load tasks',
              style: TextStyle(
                color: _dark,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              provider.errorMessage ?? 'Something went wrong.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _muted,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: _refreshTasks,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// FORM RESULT
// -----------------------------------------------------------------------------

class _TaskFormResult {
  const _TaskFormResult({
    required this.title,
    required this.description,
    required this.priority,
    required this.dueAt,
  });

  final String title;
  final String? description;
  final TaskPriority priority;
  final DateTime? dueAt;
}

// -----------------------------------------------------------------------------
// FILTER ITEM
// -----------------------------------------------------------------------------

class _FilterItem {
  const _FilterItem(this.label, this.filter);

  final String label;
  final TasksFilter filter;
}

// -----------------------------------------------------------------------------
// POPUP MENU LABEL
// -----------------------------------------------------------------------------

class _PopupMenuLabel extends StatelessWidget {
  const _PopupMenuLabel({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? Colors.redAccent
        : const Color(0xFF25213A);

    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
