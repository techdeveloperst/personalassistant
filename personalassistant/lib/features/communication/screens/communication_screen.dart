
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/contact_model.dart';
import '../models/message_model.dart';
import '../providers/communication_provider.dart';

class CommunicationScreen extends StatefulWidget {
  const CommunicationScreen({
    super.key,
    this.onOpenSettings,
  });

  final VoidCallback? onOpenSettings;

  @override
  State<CommunicationScreen> createState() =>
      _CommunicationScreenState();
}

class _CommunicationScreenState extends State<CommunicationScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  final TextEditingController _contactSearchController =
  TextEditingController();

  final TextEditingController _messageSearchController =
  TextEditingController();

  bool _initialized = false;

  @override
  void initState() {
    super.initState();

    _tabController = TabController(length: 2, vsync: this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _initialized) return;

      _initialized = true;

      context.read<CommunicationProvider>().initialize();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    _contactSearchController.dispose();
    _messageSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Communication',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              'Stay connected with Kutty',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: colors.primary,
          unselectedLabelColor: colors.onSurfaceVariant,
          indicatorColor: colors.primary,
          indicatorWeight: 3,
          tabs: const [
            Tab(
              icon: Icon(Icons.contacts_rounded),
              text: 'Contacts',
            ),
            Tab(
              icon: Icon(Icons.message_rounded),
              text: 'Messages',
            ),
          ],
        ),
      ),
      body: Consumer<CommunicationProvider>(
        builder: (context, provider, child) {
          return TabBarView(
            controller: _tabController,
            children: [
              _buildContactsTab(provider),
              _buildMessagesTab(provider),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openComposeSheet,
        icon: const Icon(Icons.edit_rounded),
        label: const Text('New message'),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Contacts tab
  // ---------------------------------------------------------------------------

  Widget _buildContactsTab(CommunicationProvider provider) {
    final colors = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            sliver: SliverToBoxAdapter(
              child: _buildContactSummary(provider),
            ),
          ),

          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: TextField(
                controller: _contactSearchController,
                onChanged: provider.searchContacts,
                decoration: InputDecoration(
                  hintText: 'Search contacts...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _contactSearchController.text.isNotEmpty
                      ? IconButton(
                    onPressed: () {
                      _contactSearchController.clear();
                      provider.clearContactSearch();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close_rounded),
                  )
                      : null,
                  filled: true,
                  fillColor: colors.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),

          const SliverToBoxAdapter(
            child: SizedBox(height: 16),
          ),

          if (provider.contactStatus ==
              ContactLoadingStatus.permissionDenied)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildPermissionState(provider),
            )
          else if (provider.contactStatus ==
              ContactLoadingStatus.loading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )
          else if (provider.contactStatus ==
                ContactLoadingStatus.error)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _buildErrorState(
                  provider.contactError ??
                      'Unable to load contacts.',
                  provider.loadContacts,
                ),
              )
            else if (provider.filteredContacts.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(
                    icon: Icons.contacts_outlined,
                    title: provider.hasContacts
                        ? 'No contacts found'
                        : 'No contacts available',
                    description: provider.hasContacts
                        ? 'Try searching with another name or number.'
                        : 'Your contacts will appear here after access is granted.',
                  ),
                )
              else ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    sliver: SliverToBoxAdapter(
                      child: Row(
                        children: [
                          Text(
                            'Your contacts',
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const Spacer(),
                          Text(
                            '${provider.filteredContacts.length} contacts',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                    sliver: SliverList.builder(
                      itemCount: provider.filteredContacts.length,
                      itemBuilder: (context, index) {
                        final contact = provider.filteredContacts[index];

                        return _buildContactCard(contact, provider);
                      },
                    ),
                  ),
                ],
        ],
      ),
    );
  }

  Widget _buildContactSummary(CommunicationProvider provider) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            colors.primary,
            colors.tertiary,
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
                  'Your connections',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: colors.onPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${provider.contacts.length} contacts available',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onPrimary.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Choose a contact to prepare a message.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onPrimary.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.people_alt_rounded,
            size: 48,
            color: colors.onPrimary.withValues(alpha: 0.9),
          ),
        ],
      ),
    );
  }

  Widget _buildContactCard(
      ContactModel contact,
      CommunicationProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    final isSelected =
        provider.selectedContact?.id == contact.id &&
            contact.id > 0;

    final phone = contact.primaryPhoneNumber;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: isSelected
          ? colors.primaryContainer.withValues(alpha: 0.5)
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isSelected
              ? colors.primary
              : colors.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 7,
        ),
        leading: CircleAvatar(
          radius: 24,
          backgroundColor: colors.primaryContainer,
          backgroundImage: contact.photoUri != null
              ? NetworkImage(contact.photoUri!)
              : null,
          child: contact.photoUri == null
              ? Text(
            contact.firstDisplayName.isEmpty
                ? '?'
                : contact.firstDisplayName[0].toUpperCase(),
            style: TextStyle(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
          )
              : null,
        ),
        title: Text(
          contact.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          phone.isNotEmpty ? phone : contact.primaryEmail,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (contact.isFavorite)
              Icon(
                Icons.star_rounded,
                color: colors.tertiary,
                size: 20,
              ),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.chevron_right_rounded,
              color: colors.primary,
            ),
          ],
        ),
        onTap: contact.isBlocked
            ? null
            : () {
          provider.selectContact(contact);
          _openComposeSheet();
        },
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Permission and error states
  // ---------------------------------------------------------------------------

  Widget _buildPermissionState(
      CommunicationProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    final permission = provider.contactPermissionStatus;

    final permanentlyDenied =
        permission == ContactPermissionStatus.permanentlyDenied;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.contacts_rounded,
              size: 60,
              color: colors.primary,
            ),
            const SizedBox(height: 18),
            Text(
              'Contact permission needed',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            Text(
              'Allow Kutty to access your contacts so you can select recipients for calls and messages.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: permanentlyDenied
                  ? widget.onOpenSettings
                  : () async {
                await provider.requestContactPermission();
              },
              icon: Icon(
                permanentlyDenied
                    ? Icons.settings_rounded
                    : Icons.lock_open_rounded,
              ),
              label: Text(
                permanentlyDenied
                    ? 'Open app settings'
                    : 'Allow contacts',
              ),
            ),
            TextButton(
              onPressed: () {
                _openComposeSheet();
              },
              child: const Text('Enter recipient manually'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(
      String message,
      Future<void> Function() retry,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline_rounded,
              size: 52,
              color: colors.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: retry,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String description,
  }) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 60,
              color: colors.onSurfaceVariant.withValues(alpha: 0.55),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Messages tab
  // ---------------------------------------------------------------------------

  Widget _buildMessagesTab(CommunicationProvider provider) {
    final colors = Theme.of(context).colorScheme;

    return RefreshIndicator(
      onRefresh: provider.loadMessages,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            sliver: SliverToBoxAdapter(
              child: _buildMessageStatistics(provider),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(
              child: TextField(
                controller: _messageSearchController,
                onChanged: provider.searchMessages,
                decoration: InputDecoration(
                  hintText: 'Search message history...',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _messageSearchController.text.isNotEmpty
                      ? IconButton(
                    onPressed: () {
                      _messageSearchController.clear();
                      provider.clearMessageSearch();
                      setState(() {});
                    },
                    icon: const Icon(Icons.close_rounded),
                  )
                      : null,
                  filled: true,
                  fillColor: colors.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: _buildChannelFilters(provider),
          ),
          if (provider.filteredMessages.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _buildEmptyState(
                icon: Icons.mark_chat_unread_outlined,
                title: 'No messages yet',
                description:
                'Messages you prepare with Kutty will appear here.',
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              sliver: SliverList.builder(
                itemCount: provider.filteredMessages.length,
                itemBuilder: (context, index) {
                  final message = provider.filteredMessages[index];

                  return _buildMessageCard(message, provider);
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMessageStatistics(
      CommunicationProvider provider,
      ) {
    return Row(
      children: [
        Expanded(
          child: _statCard(
            'Total',
            provider.totalMessages.toString(),
            Icons.message_rounded,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            'Sent',
            provider.sentMessages.toString(),
            Icons.check_circle_rounded,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _statCard(
            'Pending',
            provider.pendingMessages.toString(),
            Icons.schedule_rounded,
          ),
        ),
      ],
    );
  }

  Widget _statCard(
      String label,
      String value,
      IconData icon,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        vertical: 15,
        horizontal: 10,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Column(
        children: [
          Icon(icon, color: colors.primary, size: 21),
          const SizedBox(height: 7),
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChannelFilters(
      CommunicationProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      child: Row(
        children: [
          _filterChip(
            'All',
            provider.selectedChannel == null,
                () => provider.filterMessagesByChannel(null),
          ),
          const SizedBox(width: 8),
          _filterChip(
            'SMS',
            provider.selectedChannel == MessageChannel.sms,
                () => provider.filterMessagesByChannel(
              MessageChannel.sms,
            ),
          ),
          const SizedBox(width: 8),
          _filterChip(
            'WhatsApp',
            provider.selectedChannel == MessageChannel.whatsapp,
                () => provider.filterMessagesByChannel(
              MessageChannel.whatsapp,
            ),
          ),
          const SizedBox(width: 8),
          _filterChip(
            'Email',
            provider.selectedChannel == MessageChannel.email,
                () => provider.filterMessagesByChannel(
              MessageChannel.email,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(
      String label,
      bool selected,
      VoidCallback onTap,
      ) {
    final colors = Theme.of(context).colorScheme;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: colors.primaryContainer,
      labelStyle: TextStyle(
        color: selected
            ? colors.onPrimaryContainer
            : colors.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(
        color: selected
            ? colors.primary
            : colors.outlineVariant,
      ),
    );
  }

  Widget _buildMessageCard(
      MessageModel message,
      CommunicationProvider provider,
      ) {
    final colors = Theme.of(context).colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      elevation: 0,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showMessageDetails(message, provider),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      _channelIcon(message.channel),
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.recipientName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          message.recipientAddress,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  _statusBadge(message.status),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                message.content,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.access_time_rounded,
                    size: 15,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    _formatDate(message.createdAt),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  if (message.needsConfirmation)
                    Text(
                      'Confirmation needed',
                      style: TextStyle(
                        color: colors.error,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusBadge(MessageStatus status) {
    final colors = Theme.of(context).colorScheme;

    final Color color;
    final String label;

    switch (status) {
      case MessageStatus.draft:
        color = colors.onSurfaceVariant;
        label = 'Draft';
        break;
      case MessageStatus.awaitingConfirmation:
        color = colors.tertiary;
        label = 'Awaiting';
        break;
      case MessageStatus.confirmed:
        color = colors.primary;
        label = 'Confirmed';
        break;
      case MessageStatus.scheduled:
        color = colors.primary;
        label = 'Scheduled';
        break;
      case MessageStatus.sending:
        color = colors.primary;
        label = 'Sending';
        break;
      case MessageStatus.sent:
        color = Colors.green;
        label = 'Sent';
        break;
      case MessageStatus.delivered:
        color = Colors.green;
        label = 'Delivered';
        break;
      case MessageStatus.failed:
        color = colors.error;
        label = 'Failed';
        break;
      case MessageStatus.cancelled:
        color = colors.onSurfaceVariant;
        label = 'Cancelled';
        break;
      case MessageStatus.unknown:
        color = colors.onSurfaceVariant;
        label = 'Unknown';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Compose message sheet
  // ---------------------------------------------------------------------------

  Future<void> _openComposeSheet() async {
    final provider = context.read<CommunicationProvider>();

    final recipientController = TextEditingController(
      text: provider.selectedContact?.displayName ?? '',
    );

    final contentController = TextEditingController();

    final subjectController = TextEditingController();

    ContactModel? selectedContact = provider.selectedContact;

    MessageChannel selectedChannel = MessageChannel.sms;

    bool isSaving = false;

    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(26),
          ),
        ),
        builder: (sheetContext) {
          final colors = Theme.of(sheetContext).colorScheme;

          return StatefulBuilder(
            builder: (context, setSheetState) {
              Future<void> createDraft() async {
                if (isSaving) return;

                final recipientName =
                recipientController.text.trim();

                final content = contentController.text.trim();

                if (content.isEmpty) {
                  _showSnack('Please enter a message.');
                  return;
                }

                if (selectedContact == null &&
                    recipientName.isEmpty) {
                  _showSnack('Please select or enter a recipient.');
                  return;
                }

                setSheetState(() {
                  isSaving = true;
                });

                if (selectedContact != null) {
                  provider.selectContact(selectedContact);
                } else {
                  // Manual recipient entry is handled below through
                  // a locally constructed temporary contact.
                  provider.selectContact(
                    _createManualContact(
                      recipientName,
                      selectedChannel,
                    ),
                  );
                }

                final result = await provider.createMessageDraft(
                  content: content,
                  channel: selectedChannel,
                  subject: selectedChannel == MessageChannel.email
                      ? subjectController.text.trim()
                      : null,
                  source: MessageSource.manual,
                  requiresConfirmation: true,
                );

                if (!mounted || !sheetContext.mounted) return;

                setSheetState(() {
                  isSaving = false;
                });

                if (!result.success) {
                  _showSnack(
                    result.message ?? 'Unable to create message.',
                  );
                  return;
                }

                Navigator.of(sheetContext).pop();

                _showConfirmationDialog(result.data!);
              }

              return Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 12,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 5,
                          decoration: BoxDecoration(
                            color: colors.outlineVariant,
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'New message',
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Message type',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 9),
                      DropdownButtonFormField<MessageChannel>(
                        initialValue: selectedChannel,
                        decoration: _inputDecoration(
                          'Select channel',
                          Icons.send_rounded,
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: MessageChannel.sms,
                            child: Text('SMS'),
                          ),
                          DropdownMenuItem(
                            value: MessageChannel.whatsapp,
                            child: Text('WhatsApp'),
                          ),
                          DropdownMenuItem(
                            value: MessageChannel.email,
                            child: Text('Email'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value == null) return;

                          setSheetState(() {
                            selectedChannel = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Recipient',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: recipientController,
                        decoration: _inputDecoration(
                          'Contact name or recipient address',
                          Icons.person_outline_rounded,
                          suffixIcon: IconButton(
                            tooltip: 'Choose contact',
                            onPressed: () async {
                              final contact =
                              await _showContactPicker(provider);

                              if (contact == null ||
                                  !sheetContext.mounted) {
                                return;
                              }

                              setSheetState(() {
                                selectedContact = contact;
                                recipientController.text =
                                    contact.displayName;
                              });
                            },
                            icon: const Icon(Icons.contacts_rounded),
                          ),
                        ),
                        onChanged: (_) {
                          if (selectedContact != null) {
                            setSheetState(() {
                              selectedContact = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        selectedChannel == MessageChannel.email
                            ? 'For manual entry, enter an email address.'
                            : 'For manual entry, enter a phone number with country code.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (selectedChannel == MessageChannel.email) ...[
                        const SizedBox(height: 16),
                        TextField(
                          controller: subjectController,
                          decoration: _inputDecoration(
                            'Email subject',
                            Icons.subject_rounded,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text(
                        'Message',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 9),
                      TextField(
                        controller: contentController,
                        minLines: 4,
                        maxLines: 7,
                        maxLength: 10000,
                        decoration: _inputDecoration(
                          'Write your message...',
                          Icons.edit_note_rounded,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer
                              .withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.verified_user_outlined,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Kutty will ask you to confirm the message before any sending action.',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: isSaving ? null : createDraft,
                          icon: isSaving
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                            ),
                          )
                              : const Icon(Icons.arrow_forward_rounded),
                          label: Text(
                            isSaving
                                ? 'Preparing...'
                                : 'Review message',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
    } finally {
      recipientController.dispose();
      contentController.dispose();
      subjectController.dispose();
    }
  }

  ContactModel _createManualContact(
      String recipient,
      MessageChannel channel,
      ) {
    if (channel == MessageChannel.email) {
      return ContactModel(
        displayName: recipient,
        emails: [
          ContactEmail(
            address: recipient,
            isPrimary: true,
            label: 'Other',
          ),
        ],
        isDeviceContact: false,
      );
    }

    return ContactModel(
      displayName: recipient,
      phoneNumbers: [
        ContactPhoneNumber(
          number: recipient,
          isPrimary: true,
          label: 'Other',
        ),
      ],
      isDeviceContact: false,
    );
  }

  Future<ContactModel?> _showContactPicker(
      CommunicationProvider provider,
      ) async {
    if (provider.contacts.isEmpty) {
      await provider.loadContacts();
    }

    if (!mounted) return null;

    return showModalBottomSheet<ContactModel>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final searchController = TextEditingController();

        return StatefulBuilder(
          builder: (context, setState) {
            final query = searchController.text.toLowerCase();

            final contacts = provider.contacts.where((contact) {
              return !contact.isBlocked &&
                  contact.displayName.toLowerCase().contains(query);
            }).toList();

            return Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.65,
                child: Column(
                  children: [
                    Text(
                      'Choose a contact',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Search contacts',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: contacts.isEmpty
                          ? const Center(
                        child: Text('No matching contacts.'),
                      )
                          : ListView.builder(
                        itemCount: contacts.length,
                        itemBuilder: (context, index) {
                          final contact = contacts[index];

                          return ListTile(
                            leading: const CircleAvatar(
                              child: Icon(Icons.person_rounded),
                            ),
                            title: Text(contact.displayName),
                            subtitle: Text(
                              contact.primaryPhoneNumber.isNotEmpty
                                  ? contact.primaryPhoneNumber
                                  : contact.primaryEmail,
                            ),
                            onTap: () {
                              Navigator.of(context).pop(contact);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Confirmation dialog
  // ---------------------------------------------------------------------------

  Future<void> _showConfirmationDialog(
      MessageModel message,
      ) async {
    final provider = context.read<CommunicationProvider>();

    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final colors = Theme.of(dialogContext).colorScheme;

        return AlertDialog(
          icon: Icon(
            Icons.mark_chat_read_rounded,
            color: colors.primary,
            size: 36,
          ),
          title: const Text('Review your message'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'To: ${message.recipientName}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 5),
              Text(message.recipientAddress),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(message.content),
              ),
              const SizedBox(height: 12),
              Text(
                'Channel: ${message.channel.name.toUpperCase()}',
                style: Theme.of(dialogContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Confirming approves this message for the next sending step. It does not by itself prove that the message has been sent.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Confirm message'),
            ),
          ],
        );
      },
    );

    if (!mounted || confirmed != true) return;

    final result = await provider.confirmMessage(message.id);

    if (!mounted) return;

    if (!result.success) {
      _showSnack(result.message ?? 'Confirmation failed.');
      return;
    }

    _showSnack(
      'Message confirmed. Choose the next sending action.',
    );

    _showSendActionDialog(result.data!);
  }

  Future<void> _showSendActionDialog(
      MessageModel message,
      ) async {
    final provider = context.read<CommunicationProvider>();

    final openComposer = message.channel == MessageChannel.whatsapp ||
        message.channel == MessageChannel.email;

    final action = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Message ready'),
          content: Text(
            openComposer
                ? 'Open the messaging application with your prepared message, or use the configured send integration if available.'
                : 'Send this confirmed SMS using the configured Android messaging integration?',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(false);
              },
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(true);
              },
              child: Text(
                openComposer ? 'Open app' : 'Send SMS',
              ),
            ),
          ],
        );
      },
    );

    if (!mounted || action != true) return;

    if (openComposer) {
      final result =
      await provider.openMessagingApp(message.id);

      if (!mounted) return;

      _showSnack(
        result.success
            ? 'Messaging app opened.'
            : result.message ?? 'Unable to open messaging app.',
      );

      return;
    }

    final result = await provider.sendMessage(message.id);

    if (!mounted) return;

    _showSnack(
      result.success
          ? 'Message sending completed.'
          : result.message ?? 'Message sending failed.',
    );
  }

  // ---------------------------------------------------------------------------
  // Message details
  // ---------------------------------------------------------------------------

  Future<void> _showMessageDetails(
      MessageModel message,
      CommunicationProvider provider,
      ) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Message details',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
                _detailRow('Recipient', message.recipientName),
                _detailRow('Address', message.recipientAddress),
                _detailRow('Channel', message.channel.name),
                _detailRow('Status', message.status.name),
                _detailRow('Source', message.source.name),
                _detailRow('Created', _formatDate(message.createdAt)),
                _detailRow('Content', message.content),
                if (message.failureReason != null)
                  _detailRow('Failure', message.failureReason!),
                const SizedBox(height: 20),
                if (message.needsConfirmation)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();
                        await _showConfirmationDialog(message);
                      },
                      child: const Text('Review and confirm'),
                    ),
                  ),
                if (message.status != MessageStatus.sending)
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: () async {
                        Navigator.of(sheetContext).pop();

                        final result =
                        await provider.deleteMessage(message.id);

                        if (!mounted) return;

                        _showSnack(
                          result.message ?? 'Operation completed.',
                        );
                      },
                      icon: const Icon(Icons.delete_outline_rounded),
                      label: const Text('Delete from history'),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(String label, String value) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 95,
            child: Text(
              label,
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Utilities
  // ---------------------------------------------------------------------------

  InputDecoration _inputDecoration(
      String hint,
      IconData icon, {
        Widget? suffixIcon,
      }) {
    final colors = Theme.of(context).colorScheme;

    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: colors.surfaceContainerHighest.withValues(alpha: 0.35),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
    );
  }

  IconData _channelIcon(MessageChannel channel) {
    switch (channel) {
      case MessageChannel.sms:
        return Icons.sms_rounded;
      case MessageChannel.whatsapp:
        return Icons.chat_rounded;
      case MessageChannel.email:
        return Icons.email_rounded;
      case MessageChannel.other:
        return Icons.message_rounded;
    }
  }

  String _formatDate(DateTime? date) {
    if (date == null) return 'Date unavailable';

    final local = date.toLocal();

    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';

    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.year}  $hour:$minute $period';
  }

  Future<void> _refresh() async {
    await context.read<CommunicationProvider>().initialize();
  }

  void _showSnack(String message) {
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
}
