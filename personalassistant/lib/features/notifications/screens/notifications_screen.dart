
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/notification_model.dart';
import '../providers/notifications_provider.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() =>
      _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  final TextEditingController _searchController =
  TextEditingController();

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      context.read<NotificationProvider>().initialize();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await context
        .read<NotificationProvider>()
        .refreshNotifications();
  }

  void _search(String value) {
    context
        .read<NotificationProvider>()
        .searchNotifications(value);
  }

  void _clearSearch() {
    _searchController.clear();

    context
        .read<NotificationProvider>()
        .clearSearch();

    setState(() {});
  }

  Future<void> _markAsRead(
      NotificationProvider provider,
      NotificationModel notification,
      ) async {
    final success = await provider.markAsRead(notification.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Notification marked as read.'
          : 'Unable to update notification.',
    );
  }

  Future<void> _markAsUnread(
      NotificationProvider provider,
      NotificationModel notification,
      ) async {
    final success = await provider.markAsUnread(notification.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Notification marked as unread.'
          : 'Unable to update notification.',
    );
  }

  Future<void> _archive(
      NotificationProvider provider,
      NotificationModel notification,
      ) async {
    final success =
    await provider.archiveNotification(notification.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Notification archived.'
          : 'Unable to archive notification.',
    );
  }

  Future<void> _dismiss(
      NotificationProvider provider,
      NotificationModel notification,
      ) async {
    final success =
    await provider.dismissNotification(notification.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Notification dismissed.'
          : 'Unable to dismiss notification.',
    );
  }

  Future<void> _delete(
      NotificationProvider provider,
      NotificationModel notification,
      ) async {
    final confirmed = await _confirm(
      title: 'Delete notification?',
      message:
      'This notification will be permanently removed from your '
          'local Kutty notification history.',
      confirmText: 'Delete',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    final success =
    await provider.deleteNotification(notification.id);

    if (!mounted) return;

    _showMessage(
      success
          ? 'Notification deleted.'
          : 'Unable to delete notification.',
    );
  }

  Future<void> _markAllAsRead(
      NotificationProvider provider,
      ) async {
    if (!provider.hasUnreadNotifications) return;

    final confirmed = await _confirm(
      title: 'Mark all as read?',
      message: 'All unread notifications will be marked as read.',
      confirmText: 'Mark all',
    );

    if (!confirmed || !mounted) return;

    final success = await provider.markAllAsRead();

    if (!mounted) return;

    _showMessage(
      success
          ? 'All notifications marked as read.'
          : 'Unable to update notifications.',
    );
  }

  Future<void> _clearNotifications(
      NotificationProvider provider,
      ) async {
    final filter = provider.selectedFilter;

    final label = _filterLabel(filter);

    final confirmed = await _confirm(
      title: 'Clear $label notifications?',
      message:
      'The matching notifications will be permanently removed '
          'from your local notification history.',
      confirmText: 'Clear',
      destructive: true,
    );

    if (!confirmed || !mounted) return;

    final success = await provider.clearNotifications(
      filter: filter,
    );

    if (!mounted) return;

    _showMessage(
      success
          ? '$label notifications cleared.'
          : 'Unable to clear notifications.',
    );
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmText,
    bool destructive = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: destructive
                    ? const Color(0xFFC65F5F)
                    : const Color(0xFF7563D9),
              ),
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              child: Text(confirmText),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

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

  @override
  Widget build(BuildContext context) {
    return Consumer<NotificationProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          backgroundColor: const Color(0xFFF7F7FC),
          appBar: _buildAppBar(provider),
          body: _buildBody(provider),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
      NotificationProvider provider,
      ) {
    return AppBar(
      elevation: 0,
      backgroundColor: Colors.white,
      foregroundColor: const Color(0xFF29263D),
      title: Row(
        children: [
          const Text(
            'Notifications',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 20,
            ),
          ),
          if (provider.unreadCount > 0) ...[
            const SizedBox(width: 9),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 9,
                vertical: 4,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFECE7FF),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '${provider.unreadCount}',
                style: const TextStyle(
                  color: Color(0xFF6750A4),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: provider.isLoading || provider.isRefreshing
              ? null
              : _refresh,
          icon: const Icon(Icons.refresh_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'More options',
          onSelected: (value) {
            if (value == 'read') {
              _markAllAsRead(provider);
            } else if (value == 'clear') {
              _clearNotifications(provider);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'read',
              enabled: provider.hasUnreadNotifications,
              child: const _MenuOption(
                icon: Icons.done_all_rounded,
                label: 'Mark all as read',
              ),
            ),
            PopupMenuItem(
              value: 'clear',
              enabled: provider.hasFilteredNotifications,
              child: const _MenuOption(
                icon: Icons.delete_outline_rounded,
                label: 'Clear selected category',
                destructive: true,
              ),
            ),
          ],
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildBody(NotificationProvider provider) {
    if (provider.isLoading && !provider.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    if (provider.loadStatus == NotificationLoadStatus.error &&
        !provider.isInitialized) {
      return _buildInitialError(provider);
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: _buildSummary(provider),
          ),
          SliverToBoxAdapter(
            child: _buildSearch(),
          ),
          SliverToBoxAdapter(
            child: _buildFilters(provider),
          ),
          if (provider.hasError)
            SliverToBoxAdapter(
              child: _buildErrorBanner(provider),
            ),
          if (provider.isRefreshing)
            const SliverToBoxAdapter(
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (!provider.hasFilteredNotifications)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(provider),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 5, 16, 24),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                      (context, index) {
                    final notification =
                    provider.filteredNotifications[index];

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 11),
                      child: _buildNotificationCard(
                        provider,
                        notification,
                      ),
                    );
                  },
                  childCount:
                  provider.filteredNotifications.length,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSummary(NotificationProvider provider) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(21),
        gradient: const LinearGradient(
          colors: [
            Color(0xFF7563D9),
            Color(0xFF9279E8),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your notifications',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  provider.unreadCount == 0
                      ? 'You are all caught up!'
                      : 'You have ${provider.unreadCount} unread notifications.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 15),
                Text(
                  '${provider.totalNotifications} total notifications',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 59,
            width: 59,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.notifications_active_rounded,
              color: Colors.white,
              size: 31,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: TextField(
        controller: _searchController,
        onChanged: _search,
        decoration: InputDecoration(
          hintText: 'Search notifications...',
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
            onPressed: _clearSearch,
            icon: const Icon(Icons.close_rounded),
          ),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(15),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _buildFilters(NotificationProvider provider) {
    const filters = [
      _FilterOption('All', NotificationFilter.all),
      _FilterOption('Unread', NotificationFilter.unread),
      _FilterOption('Read', NotificationFilter.read),
      _FilterOption('Archived', NotificationFilter.archived),
      _FilterOption('Dismissed', NotificationFilter.dismissed),
    ];

    return SizedBox(
      height: 59,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 9,
        ),
        scrollDirection: Axis.horizontal,
        itemCount: filters.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = filters[index];
          final selected = provider.selectedFilter == item.filter;

          return ChoiceChip(
            label: Text(item.label),
            selected: selected,
            onSelected: (_) => provider.setFilter(item.filter),
            selectedColor: const Color(0xFFE9E4FF),
            backgroundColor: Colors.white,
            labelStyle: TextStyle(
              color: selected
                  ? const Color(0xFF6750A4)
                  : const Color(0xFF77758A),
              fontWeight:
              selected ? FontWeight.w700 : FontWeight.w500,
            ),
            side: BorderSide(
              color: selected
                  ? const Color(0xFFB9AAEF)
                  : const Color(0xFFEAE8F1),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNotificationCard(
      NotificationProvider provider,
      NotificationModel notification,
      ) {
    final unread = notification.isUnread;

    return Container(
      decoration: BoxDecoration(
        color: unread ? const Color(0xFFFCFBFF) : Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: unread
              ? const Color(0xFFDCD4FA)
              : const Color(0xFFECEAF3),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildNotificationIcon(notification.type),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        notification.displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: const Color(0xFF29263D),
                          fontSize: 14,
                          fontWeight:
                          unread ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        notification.displayAppName,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF89869A),
                        ),
                      ),
                    ],
                  ),
                ),
                if (unread)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(top: 5, right: 3),
                    decoration: const BoxDecoration(
                      color: Color(0xFF7563D9),
                      shape: BoxShape.circle,
                    ),
                  ),
                _buildNotificationMenu(provider, notification),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              notification.displayContent,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Color(0xFF686579),
                fontSize: 12,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.access_time_rounded,
                  size: 14,
                  color: Color(0xFF9692A5),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    _formatDate(notification.receivedAt),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFF9692A5),
                    ),
                  ),
                ),
                if (unread)
                  TextButton(
                    onPressed: () =>
                        _markAsRead(provider, notification),
                    child: const Text('Mark read'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationIcon(NotificationType type) {
    IconData icon;
    Color background;
    Color foreground;

    switch (type) {
      case NotificationType.message:
        icon = Icons.chat_bubble_outline_rounded;
        background = const Color(0xFFE6F5EC);
        foreground = const Color(0xFF25865C);
        break;
      case NotificationType.call:
        icon = Icons.call_outlined;
        background = const Color(0xFFE8F0FF);
        foreground = const Color(0xFF4775C8);
        break;
      case NotificationType.reminder:
        icon = Icons.event_note_rounded;
        background = const Color(0xFFFFF1E3);
        foreground = const Color(0xFFC27B35);
        break;
      case NotificationType.alarm:
        icon = Icons.alarm_rounded;
        background = const Color(0xFFFFE9E9);
        foreground = const Color(0xFFC65F5F);
        break;
      case NotificationType.system:
        icon = Icons.settings_outlined;
        background = const Color(0xFFEDEBFA);
        foreground = const Color(0xFF6750A4);
        break;
      case NotificationType.security:
        icon = Icons.shield_outlined;
        background = const Color(0xFFFFF0E8);
        foreground = const Color(0xFFB85B2C);
        break;
      case NotificationType.assistant:
        icon = Icons.smart_toy_outlined;
        background = const Color(0xFFEDE9FC);
        foreground = const Color(0xFF7563D9);
        break;
      case NotificationType.appNotification:
        icon = Icons.apps_rounded;
        background = const Color(0xFFE9F1F5);
        foreground = const Color(0xFF527B91);
        break;
      case NotificationType.general:
        icon = Icons.notifications_none_rounded;
        background = const Color(0xFFF0EFF5);
        foreground = const Color(0xFF77758A);
        break;
    }

    return Container(
      height: 43,
      width: 43,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Icon(
        icon,
        color: foreground,
        size: 22,
      ),
    );
  }

  Widget _buildNotificationMenu(
      NotificationProvider provider,
      NotificationModel notification,
      ) {
    return PopupMenuButton<String>(
      tooltip: 'Notification options',
      icon: const Icon(
        Icons.more_vert_rounded,
        color: Color(0xFF89869A),
      ),
      onSelected: (value) {
        switch (value) {
          case 'read':
            _markAsRead(provider, notification);
            break;
          case 'unread':
            _markAsUnread(provider, notification);
            break;
          case 'archive':
            _archive(provider, notification);
            break;
          case 'dismiss':
            _dismiss(provider, notification);
            break;
          case 'delete':
            _delete(provider, notification);
            break;
        }
      },
      itemBuilder: (_) => [
        if (notification.isUnread)
          const PopupMenuItem(
            value: 'read',
            child: _MenuOption(
              icon: Icons.mark_email_read_outlined,
              label: 'Mark as read',
            ),
          ),
        if (notification.isRead)
          const PopupMenuItem(
            value: 'unread',
            child: _MenuOption(
              icon: Icons.mark_email_unread_outlined,
              label: 'Mark as unread',
            ),
          ),
        if (!notification.isArchived)
          const PopupMenuItem(
            value: 'archive',
            child: _MenuOption(
              icon: Icons.archive_outlined,
              label: 'Archive',
            ),
          ),
        if (!notification.isDismissed)
          const PopupMenuItem(
            value: 'dismiss',
            child: _MenuOption(
              icon: Icons.notifications_off_outlined,
              label: 'Dismiss',
            ),
          ),
        const PopupMenuItem(
          value: 'delete',
          child: _MenuOption(
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
            destructive: true,
          ),
        ),
      ],
    );
  }

  Widget _buildInitialError(NotificationProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 52,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 14),
            const Text(
              'Unable to load notifications',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.errorMessage ?? 'Please try again.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF77758A),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: provider.loadNotifications,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(NotificationProvider provider) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 5, 16, 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0EE),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: Colors.redAccent,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              provider.errorMessage ?? 'Something went wrong.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          IconButton(
            onPressed: provider.clearError,
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(NotificationProvider provider) {
    final isSearching = provider.searchQuery.isNotEmpty;

    String title;
    String subtitle;
    IconData icon;

    if (isSearching) {
      title = 'No matching notifications';
      subtitle = 'Try another search term.';
      icon = Icons.search_off_rounded;
    } else if (provider.selectedFilter == NotificationFilter.unread) {
      title = 'All caught up!';
      subtitle = 'You do not have any unread notifications.';
      icon = Icons.done_all_rounded;
    } else {
      title = 'No notifications';
      subtitle = 'Your notifications will appear here.';
      icon = Icons.notifications_none_rounded;
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 60,
              color: const Color(0xFFAAA4C6),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF77758A),
                height: 1.4,
              ),
            ),
            if (isSearching) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _clearSearch,
                child: const Text('Clear search'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.isNegative) {
      return _fullDate(date);
    }

    if (difference.inSeconds < 60) {
      return 'Just now';
    }

    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} min ago';
    }

    if (difference.inHours < 24 && now.day == date.day) {
      return '${difference.inHours} hr ago';
    }

    if (difference.inDays == 1 ||
        (now.year == date.year &&
            now.month == date.month &&
            now.day - date.day == 1)) {
      return 'Yesterday, ${_time(date)}';
    }

    return _fullDate(date);
  }

  String _time(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String _fullDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];

    return '${date.day} ${months[date.month - 1]} '
        '${date.year}, ${_time(date)}';
  }

  String _filterLabel(NotificationFilter filter) {
    switch (filter) {
      case NotificationFilter.all:
        return 'active';
      case NotificationFilter.unread:
        return 'unread';
      case NotificationFilter.read:
        return 'read';
      case NotificationFilter.archived:
        return 'archived';
      case NotificationFilter.dismissed:
        return 'dismissed';
    }

    return 'notifications';
  }
}

class _FilterOption {
  final String label;
  final NotificationFilter filter;

  const _FilterOption(this.label, this.filter);
}

class _MenuOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool destructive;

  const _MenuOption({
    required this.icon,
    required this.label,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? const Color(0xFFC35F5F)
        : const Color(0xFF555168);

    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(
          label,
          style: TextStyle(color: color),
        ),
      ],
    );
  }
}
