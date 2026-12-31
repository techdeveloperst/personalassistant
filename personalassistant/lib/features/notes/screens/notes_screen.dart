import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/note_model.dart';
import '../providers/notes_provider.dart';
import 'add_note_screen.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  static const Color _primary = Color(0xFF7254D8);
  static const Color _background = Color(0xFFF7F6FC);
  static const Color _text = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  final TextEditingController _searchController =
  TextEditingController();

  bool _initialized = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _initializeNotes();
    });
  }

  Future<void> _initializeNotes() async {
    if (!mounted || _initialized) return;

    _initialized = true;

    try {
      final provider = context.read<NotesProvider>();

      // Keep the search field consistent with provider state if this screen
      // is reopened while a search/filter is still active.
      if (_searchController.text != provider.searchQuery) {
        _searchController.text = provider.searchQuery;
      }

      await provider.initialize();

      if (!mounted) return;

      // The provider reports load failures through its state. Avoid showing
      // a duplicate snackbar when the inline error panel is already visible.
      if (provider.hasError && !provider.isInitialized) {
        _showMessage(provider.errorMessage ?? 'Unable to load notes.');
      }
    } catch (e) {
      if (mounted) {
        _showMessage('Unable to load notes: $e');
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
  // ADD / EDIT
  // ------------------------------------------------------------

  Future<void> _openAddNote() async {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const AddNoteScreen(),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      _showMessage('Note saved successfully.');
    }
  }

  Future<void> _editNote(NoteModel note) async {
    if (note.isDeleted) {
      _showMessage('Restore this note before editing it.');
      return;
    }

    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AddNoteScreen(note: note),
      ),
    );

    if (!mounted) return;

    if (result == true) {
      _showMessage('Note updated successfully.');
    }
  }

  // ------------------------------------------------------------
  // PROVIDER ACTIONS
  // ------------------------------------------------------------

  Future<void> _togglePin(NoteModel note) async {
    final provider = context.read<NotesProvider>();

    final success = await provider.togglePin(note.id);

    if (!mounted) return;

    _showMessage(
      success
          ? (note.isPinned ? 'Note unpinned.' : 'Note pinned.')
          : provider.errorMessage ?? 'Unable to update pin.',
    );
  }

  Future<void> _toggleFavorite(NoteModel note) async {
    final provider = context.read<NotesProvider>();

    final success = await provider.toggleFavorite(note.id);

    if (!mounted) return;

    _showMessage(
      success
          ? (note.isFavorite
          ? 'Removed from favourites.'
          : 'Added to favourites.')
          : provider.errorMessage ?? 'Unable to update favourite.',
    );
  }

  Future<void> _archiveNote(NoteModel note) async {
    final provider = context.read<NotesProvider>();

    final success = await provider.archiveNote(note.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Note archived successfully.'
          : provider.errorMessage ?? 'Unable to archive note.',
    );
  }

  Future<void> _restoreArchived(NoteModel note) async {
    final provider = context.read<NotesProvider>();

    final success = await provider.restoreArchivedNote(note.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Note restored successfully.'
          : provider.errorMessage ?? 'Unable to restore note.',
    );
  }

  Future<void> _moveToTrash(NoteModel note) async {
    final confirmed = await _showConfirmation(
      title: 'Move to trash?',
      message: ' "${note.displayTitle}" will be moved to the trash.',
      confirmText: 'Move to trash',
    );

    if (!confirmed || !mounted) return;

    final provider = context.read<NotesProvider>();
    final success = await provider.moveToTrash(note.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Note moved to trash.'
          : provider.errorMessage ?? 'Unable to move note to trash.',
    );
  }

  Future<void> _restoreFromTrash(NoteModel note) async {
    final provider = context.read<NotesProvider>();

    final success = await provider.restoreFromTrash(note.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Note restored from trash.'
          : provider.errorMessage ?? 'Unable to restore note.',
    );
  }

  Future<void> _permanentlyDelete(NoteModel note) async {
    final confirmed = await _showConfirmation(
      title: 'Delete permanently?',
      message:
      '"${note.displayTitle}" will be permanently deleted. This cannot be undone.',
      confirmText: 'Delete permanently',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    final provider = context.read<NotesProvider>();

    final success =
    await provider.permanentlyDeleteNote(note.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Note permanently deleted.'
          : provider.errorMessage ?? 'Unable to delete note.',
    );
  }

  Future<void> _emptyTrash() async {
    final provider = context.read<NotesProvider>();

    if (provider.deletedCount == 0) return;

    final confirmed = await _showConfirmation(
      title: 'Empty trash?',
      message:
      'All ${provider.deletedCount} deleted notes will be permanently removed.',
      confirmText: 'Empty trash',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    final success = await provider.emptyTrash();

    if (!mounted) return;

    _showMessage(
      success
          ? 'Trash emptied successfully.'
          : provider.errorMessage ?? 'Unable to empty trash.',
    );
  }

  Future<bool> _showConfirmation({
    required String title,
    required String message,
    required String confirmText,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              child: Text(
                confirmText,
                style: TextStyle(
                  color: destructive ? Colors.red : _primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );

    return result == true;
  }

  // ------------------------------------------------------------
  // SEARCH
  // ------------------------------------------------------------

  void _onSearchChanged(String value) {
    context.read<NotesProvider>().searchNotes(value);
  }

  void _clearSearch() {
    _searchController.clear();
    context.read<NotesProvider>().clearSearch();
  }

  // ------------------------------------------------------------
  // FILTERS
  // ------------------------------------------------------------

  String _filterLabel(NotesFilter filter) {
    switch (filter) {
      case NotesFilter.all:
        return 'All';
      case NotesFilter.active:
        return 'Active';
      case NotesFilter.pinned:
        return 'Pinned';
      case NotesFilter.favorites:
        return 'Favourites';
      case NotesFilter.archived:
        return 'Archived';
      case NotesFilter.trash:
        return 'Trash';
      case NotesFilter.text:
        return 'Text';
      case NotesFilter.checklist:
        return 'Checklist';
      case NotesFilter.voice:
        return 'Voice';
      case NotesFilter.lowPriority:
        return 'Low priority';
      case NotesFilter.normalPriority:
        return 'Normal priority';
      case NotesFilter.highPriority:
        return 'High priority';
      case NotesFilter.urgentPriority:
        return 'Urgent';
    }
    return 'All';
  }

  IconData _filterIcon(NotesFilter filter) {
    switch (filter) {
      case NotesFilter.all:
      case NotesFilter.active:
        return Icons.notes_rounded;
      case NotesFilter.pinned:
        return Icons.push_pin_rounded;
      case NotesFilter.favorites:
        return Icons.favorite_rounded;
      case NotesFilter.archived:
        return Icons.archive_rounded;
      case NotesFilter.trash:
        return Icons.delete_outline_rounded;
      case NotesFilter.text:
        return Icons.text_snippet_outlined;
      case NotesFilter.checklist:
        return Icons.checklist_rounded;
      case NotesFilter.voice:
        return Icons.mic_none_rounded;
      case NotesFilter.lowPriority:
        return Icons.flag_outlined;
      case NotesFilter.normalPriority:
        return Icons.flag_rounded;
      case NotesFilter.highPriority:
        return Icons.keyboard_double_arrow_up_rounded;
      case NotesFilter.urgentPriority:
        return Icons.priority_high_rounded;
    }
    return Icons.notes_rounded;
  }

  Future<void> _refresh() async {
    await context.read<NotesProvider>().refreshNotes();
  }

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<NotesProvider>(
      builder: (context, provider, child) {
        final notes = provider.filteredNotes;
        final selectedFilter = provider.selectedFilter;

        return Scaffold(
          backgroundColor: _background,
          appBar: _buildAppBar(provider),
          floatingActionButton: selectedFilter == NotesFilter.trash
              ? null
              : FloatingActionButton.extended(
            onPressed: provider.isLoading && !provider.isInitialized
                ? null
                : _openAddNote,
            backgroundColor: _primary,
            foregroundColor: Colors.white,
            elevation: 3,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'New note',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          body: SafeArea(
            child: RefreshIndicator(
              color: _primary,
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 100),
                children: [
                  _buildHeader(provider),
                  const SizedBox(height: 18),
                  _buildSearch(),
                  const SizedBox(height: 17),
                  _buildFilters(selectedFilter),
                  const SizedBox(height: 20),
                  _buildListHeading(provider, notes),
                  const SizedBox(height: 12),
                  if (provider.hasError && provider.isInitialized)
                    _buildRefreshError(provider),
                  if (provider.isLoading &&
                      !provider.isInitialized)
                    _buildLoading()
                  else if (provider.hasError &&
                      !provider.isInitialized)
                    _buildError(provider)
                  else if (notes.isEmpty)
                      _buildEmptyState(selectedFilter, provider)
                    else
                      ...notes.map(
                            (note) => _buildNoteCard(note, provider),
                      ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // APP BAR
  // ------------------------------------------------------------

  PreferredSizeWidget _buildAppBar(NotesProvider provider) {
    return AppBar(
      backgroundColor: _background,
      elevation: 0,
      centerTitle: false,
      title: const Text(
        'My Notes',
        style: TextStyle(
          color: _text,
          fontSize: 21,
          fontWeight: FontWeight.w800,
        ),
      ),
      actions: [
        if (provider.selectedFilter == NotesFilter.trash &&
            provider.deletedCount > 0)
          TextButton.icon(
            onPressed: _emptyTrash,
            icon: const Icon(
              Icons.delete_sweep_outlined,
              color: Colors.red,
              size: 19,
            ),
            label: const Text(
              'Empty',
              style: TextStyle(color: Colors.red),
            ),
          ),
        IconButton(
          tooltip: 'Refresh notes',
          onPressed: _refresh,
          icon: const Icon(
            Icons.refresh_rounded,
            color: _text,
          ),
        ),
        const SizedBox(width: 5),
      ],
    );
  }

  // ------------------------------------------------------------
  // HEADER
  // ------------------------------------------------------------

  Widget _buildHeader(NotesProvider provider) {
    return Container(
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
        borderRadius: BorderRadius.circular(23),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your thoughts, organised.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Save ideas, plans and important things.',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.sticky_note_2_rounded,
                color: Colors.white,
                size: 43,
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              _headerCount(
                '${provider.activeCount}',
                'Active',
                Icons.notes_rounded,
              ),
              _headerDivider(),
              _headerCount(
                '${provider.pinnedCount}',
                'Pinned',
                Icons.push_pin_rounded,
              ),
              _headerDivider(),
              _headerCount(
                '${provider.favoriteCount}',
                'Favourites',
                Icons.favorite_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _headerCount(
      String count,
      String label,
      IconData icon,
      ) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: Colors.white70),
              const SizedBox(width: 5),
              Text(
                count,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerDivider() {
    return Container(
      width: 1,
      height: 35,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: Colors.white30,
    );
  }

  // ------------------------------------------------------------
  // SEARCH FIELD
  // ------------------------------------------------------------

  Widget _buildSearch() {
    return TextField(
      controller: _searchController,
      onChanged: _onSearchChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search title, content, category or tag...',
        hintStyle: const TextStyle(
          color: _muted,
          fontSize: 12,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: _primary,
        ),
        suffixIcon: _searchController.text.isEmpty
            ? null
            : IconButton(
          onPressed: _clearSearch,
          icon: const Icon(Icons.close_rounded),
        ),
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          vertical: 15,
          horizontal: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Color(0xFFECEAF3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: _primary),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // FILTER CHIPS
  // ------------------------------------------------------------

  Widget _buildFilters(NotesFilter selectedFilter) {
    const filters = [
      NotesFilter.all,
      NotesFilter.pinned,
      NotesFilter.favorites,
      NotesFilter.archived,
      NotesFilter.trash,
      NotesFilter.text,
      NotesFilter.checklist,
      NotesFilter.voice,
      NotesFilter.lowPriority,
      NotesFilter.normalPriority,
      NotesFilter.highPriority,
      NotesFilter.urgentPriority,
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((filter) {
          final selected = selectedFilter == filter;

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: Icon(
                _filterIcon(filter),
                size: 15,
                color: selected ? Colors.white : _muted,
              ),
              label: Text(_filterLabel(filter)),
              selected: selected,
              showCheckmark: false,
              selectedColor: _primary,
              backgroundColor: Colors.white,
              labelStyle: TextStyle(
                color: selected ? Colors.white : _text,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
              side: BorderSide(
                color: selected
                    ? _primary
                    : const Color(0xFFECEAF3),
              ),
              onSelected: (_) {
                context.read<NotesProvider>().setFilter(filter);
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  // ------------------------------------------------------------
  // LIST HEADING
  // ------------------------------------------------------------

  Widget _buildListHeading(
      NotesProvider provider,
      List<NoteModel> notes,
      ) {
    final filter = provider.selectedFilter;

    return Row(
      children: [
        Expanded(
          child: Text(
            filter == NotesFilter.trash
                ? 'Trash'
                : filter == NotesFilter.archived
                ? 'Archived notes'
                : filter == NotesFilter.pinned
                ? 'Pinned notes'
                : filter == NotesFilter.favorites
                ? 'Favourite notes'
                : 'Your notes',
            style: const TextStyle(
              color: _text,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          '${notes.length} ${notes.length == 1 ? 'note' : 'notes'}',
          style: const TextStyle(
            color: _muted,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // NOTE CARD
  // ------------------------------------------------------------

  Widget _buildNoteCard(
      NoteModel note,
      NotesProvider provider,
      ) {
    final isTrash = note.status == NoteStatus.deleted;
    final isArchived = note.status == NoteStatus.archived;
    final isUpdating = provider.isNoteUpdating(note.id);

    return Opacity(
      opacity: isUpdating ? 0.65 : 1,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(19),
          border: Border.all(
            color: note.isPinned && !isTrash
                ? _primary.withValues(alpha: 0.35)
                : const Color(0xFFECEAF3),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.025),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 14, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _typeIcon(note.type),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      note.isSensitive
                          ? '${note.displayCategory} • Sensitive'
                          : note.displayCategory,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (note.isPinned && !isTrash)
                    const Padding(
                      padding: EdgeInsets.only(right: 5),
                      child: Icon(
                        Icons.push_pin_rounded,
                        color: _primary,
                        size: 17,
                      ),
                    ),
                  if (note.isFavorite && !isTrash)
                    const Padding(
                      padding: EdgeInsets.only(right: 5),
                      child: Icon(
                        Icons.favorite_rounded,
                        color: Colors.pink,
                        size: 17,
                      ),
                    ),
                  _noteMenu(note, isUpdating),
                ],
              ),
              const SizedBox(height: 10),
              InkWell(
                onTap: (isTrash || isUpdating) ? null : () => _editNote(note),
                borderRadius: BorderRadius.circular(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.displayTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      note.previewContent,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                  ],
                ),
              ),
              if (note.isChecklist &&
                  note.checklistItems.isNotEmpty) ...[
                const SizedBox(height: 12),
                _checklistProgress(note),
              ],
              if (note.tags.isNotEmpty) ...[
                const SizedBox(height: 11),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: note.tags.take(4).map((tag) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1EEFC),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '#$tag',
                        style: const TextStyle(
                          color: _primary,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              if (note.hasReminder || note.isCompleted || note.isVoiceNote) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 7,
                  runSpacing: 6,
                  children: [
                    if (note.hasReminder && note.reminderAt != null)
                      _metadataChip(
                        icon: note.isReminderCompleted
                            ? Icons.notifications_off_outlined
                            : Icons.notifications_active_outlined,
                        label: _formatReminder(note.reminderAt!),
                        color: note.isReminderCompleted
                            ? _muted
                            : const Color(0xFF8B62C8),
                      ),
                    if (note.isCompleted)
                      _metadataChip(
                        icon: Icons.check_circle_rounded,
                        label: 'Completed',
                        color: const Color(0xFF279B78),
                      ),
                    if (note.isVoiceNote)
                      _metadataChip(
                        icon: Icons.mic_none_rounded,
                        label: note.audioDurationSeconds == null
                            ? 'Voice note'
                            : _formatAudioDuration(
                          note.audioDurationSeconds!,
                        ),
                        color: const Color(0xFFDB8A35),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0xFFF0EEF5)),
              const SizedBox(height: 9),
              Row(
                children: [
                  _priorityLabel(note.priority),
                  const Spacer(),
                  Text(
                    _formatDate(note.updatedAt),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
              if (isArchived || isTrash) ...[
                const SizedBox(height: 10),
                _statusAction(note),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _typeIcon(NoteType type) {
    late final IconData icon;
    late final Color color;
    late final Color background;

    switch (type) {
      case NoteType.text:
        icon = Icons.description_outlined;
        color = const Color(0xFF5878D8);
        background = const Color(0xFFEEF2FF);
        break;
      case NoteType.checklist:
        icon = Icons.checklist_rounded;
        color = const Color(0xFF279B78);
        background = const Color(0xFFE8F7F1);
        break;
      case NoteType.voice:
        icon = Icons.mic_none_rounded;
        color = const Color(0xFFDB8A35);
        background = const Color(0xFFFFF3E5);
        break;
    }

    return Container(
      width: 31,
      height: 31,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 17, color: color),
    );
  }

  Widget _checklistProgress(NoteModel note) {
    final total = note.checklistTotalCount;
    final completed = note.checklistCompletedCount;
    final progress = note.checklistProgress;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              Icons.check_circle_outline_rounded,
              size: 14,
              color: _primary,
            ),
            const SizedBox(width: 6),
            Text(
              '$completed of $total completed',
              style: const TextStyle(
                color: _muted,
                fontSize: 11,
              ),
            ),
            const Spacer(),
            Text(
              '${(progress * 100).round()}%',
              style: const TextStyle(
                color: _primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 5,
            backgroundColor: const Color(0xFFECEAF3),
            color: _primary,
          ),
        ),
      ],
    );
  }

  Widget _metadataChip({
    required IconData icon,
    required String label,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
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

  String _formatReminder(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    final date = _formatDate(local);
    return '$date, $hour:$minute $period';
  }

  String _formatAudioDuration(int seconds) {
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    return '${minutes}m ${remainingSeconds.toString().padLeft(2, '0')}s';
  }

  Widget _priorityLabel(NotePriority priority) {
    late final String label;
    late final Color color;
    late final Color background;

    switch (priority) {
      case NotePriority.low:
        label = 'Low';
        color = Colors.blueGrey;
        background = const Color(0xFFF0F2F4);
        break;
      case NotePriority.normal:
        label = 'Normal';
        color = Colors.blue;
        background = const Color(0xFFEEF3FF);
        break;
      case NotePriority.high:
        label = 'High';
        color = Colors.deepOrange;
        background = const Color(0xFFFFF0E8);
        break;
      case NotePriority.urgent:
        label = 'Urgent';
        color = Colors.red;
        background = const Color(0xFFFFEEEE);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // NOTE MENU
  // ------------------------------------------------------------

  Widget _noteMenu(NoteModel note, bool isUpdating) {
    final isTrash = note.status == NoteStatus.deleted;
    final isArchived = note.status == NoteStatus.archived;

    return PopupMenuButton<String>(
      enabled: !isUpdating,
      tooltip: 'Note options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: _muted,
      ),
      onSelected: (value) {
        switch (value) {
          case 'edit':
            _editNote(note);
            break;
          case 'pin':
            _togglePin(note);
            break;
          case 'favorite':
            _toggleFavorite(note);
            break;
          case 'archive':
            _archiveNote(note);
            break;
          case 'restore_archive':
            _restoreArchived(note);
            break;
          case 'trash':
            _moveToTrash(note);
            break;
          case 'restore_trash':
            _restoreFromTrash(note);
            break;
          case 'permanent':
            _permanentlyDelete(note);
            break;
        }
      },
      itemBuilder: (context) {
        if (isTrash) {
          return [
            const PopupMenuItem(
              value: 'restore_trash',
              child: _MenuLabel(
                icon: Icons.restore_rounded,
                title: 'Restore',
              ),
            ),
            const PopupMenuItem(
              value: 'permanent',
              child: _MenuLabel(
                icon: Icons.delete_forever_outlined,
                title: 'Delete permanently',
                destructive: true,
              ),
            ),
          ];
        }

        if (isArchived) {
          return [
            const PopupMenuItem(
              value: 'restore_archive',
              child: _MenuLabel(
                icon: Icons.unarchive_outlined,
                title: 'Restore from archive',
              ),
            ),
            const PopupMenuItem(
              value: 'trash',
              child: _MenuLabel(
                icon: Icons.delete_outline_rounded,
                title: 'Move to trash',
                destructive: true,
              ),
            ),
          ];
        }

        return [
          const PopupMenuItem(
            value: 'edit',
            child: _MenuLabel(
              icon: Icons.edit_outlined,
              title: 'Edit',
            ),
          ),
          PopupMenuItem(
            value: 'pin',
            child: _MenuLabel(
              icon: Icons.push_pin_outlined,
              title: note.isPinned ? 'Unpin' : 'Pin',
            ),
          ),
          PopupMenuItem(
            value: 'favorite',
            child: _MenuLabel(
              icon: Icons.favorite_border_rounded,
              title: note.isFavorite
                  ? 'Remove favourite'
                  : 'Add to favourites',
            ),
          ),
          const PopupMenuItem(
            value: 'archive',
            child: _MenuLabel(
              icon: Icons.archive_outlined,
              title: 'Archive',
            ),
          ),
          const PopupMenuItem(
            value: 'trash',
            child: _MenuLabel(
              icon: Icons.delete_outline_rounded,
              title: 'Move to trash',
              destructive: true,
            ),
          ),
        ];
      },
    );
  }

  Widget _statusAction(NoteModel note) {
    if (note.status == NoteStatus.archived) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => _restoreArchived(note),
          icon: const Icon(Icons.unarchive_outlined, size: 17),
          label: const Text('Restore note'),
          style: OutlinedButton.styleFrom(
            foregroundColor: _primary,
            side: const BorderSide(color: _primary),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _restoreFromTrash(note),
            icon: const Icon(Icons.restore_rounded, size: 17),
            label: const Text('Restore'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _primary,
              side: const BorderSide(color: _primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _permanentlyDelete(note),
            icon: const Icon(
              Icons.delete_forever_outlined,
              size: 17,
            ),
            label: const Text('Delete'),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.red,
              side: const BorderSide(color: Colors.red),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ------------------------------------------------------------
  // EMPTY / LOADING / ERROR
  // ------------------------------------------------------------

  Widget _buildLoading() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 60),
      child: Center(
        child: CircularProgressIndicator(color: _primary),
      ),
    );
  }

  Widget _buildRefreshError(NotesProvider provider) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFD8B0)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Color(0xFFB66A19),
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              provider.errorMessage ?? 'Unable to refresh notes.',
              style: const TextStyle(
                color: Color(0xFF8C5318),
                fontSize: 11,
              ),
            ),
          ),
          TextButton(
            onPressed: _refresh,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildError(NotesProvider provider) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 42,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 10),
          Text(
            provider.errorMessage ?? 'Unable to load notes.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
      NotesFilter filter,
      NotesProvider provider,
      ) {
    final isTrash = filter == NotesFilter.trash;
    final isArchived = filter == NotesFilter.archived;
    final hasSearch = provider.hasSearchQuery;

    String title;
    String description;
    IconData icon;

    if (hasSearch) {
      title = 'No matching notes';
      description = 'Try another title, keyword, category or tag.';
      icon = Icons.search_off_rounded;
    } else if (isTrash) {
      title = 'Trash is empty';
      description = 'Deleted notes will appear here.';
      icon = Icons.delete_outline_rounded;
    } else if (isArchived) {
      title = 'No archived notes';
      description = 'Notes you archive will appear here.';
      icon = Icons.archive_outlined;
    } else if (filter == NotesFilter.pinned) {
      title = 'No pinned notes';
      description = 'Pin important notes to find them quickly.';
      icon = Icons.push_pin_outlined;
    } else if (filter == NotesFilter.favorites) {
      title = 'No favourite notes';
      description = 'Mark notes as favourites to see them here.';
      icon = Icons.favorite_border_rounded;
    } else {
      title = 'No notes yet';
      description = 'Create your first note and keep your thoughts organised.';
      icon = Icons.sticky_note_2_outlined;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 25,
        vertical: 35,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.09),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 37,
              color: _primary,
            ),
          ),
          const SizedBox(height: 17),
          Text(
            title,
            style: const TextStyle(
              color: _text,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            description,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          if (!isTrash && !isArchived && !hasSearch) ...[
            const SizedBox(height: 17),
            ElevatedButton.icon(
              onPressed: _openAddNote,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Create note'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // DATE
  // ------------------------------------------------------------

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final localDate = date.toLocal();

    final today = DateTime(now.year, now.month, now.day);
    final noteDay = DateTime(
      localDate.year,
      localDate.month,
      localDate.day,
    );

    if (noteDay == today) {
      return 'Today';
    }

    if (noteDay == today.subtract(const Duration(days: 1))) {
      return 'Yesterday';
    }

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return '${localDate.day} ${months[localDate.month - 1]} ${localDate.year}';
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({
    required this.icon,
    required this.title,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? Colors.red : const Color(0xFF25213A);

    return Row(
      children: [
        Icon(icon, size: 19, color: color),
        const SizedBox(width: 11),
        Text(
          title,
          style: TextStyle(
            color: color,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}
