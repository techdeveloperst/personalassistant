
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/contact_model.dart';
import '../providers/communication_provider.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({
    super.key,
    this.onContactSelected,
    this.onMessage,
    this.onCall,
  });

  final ValueChanged<ContactModel>? onContactSelected;
  final ValueChanged<ContactModel>? onMessage;
  final ValueChanged<ContactModel>? onCall;

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  final TextEditingController _searchController = TextEditingController();

  bool _showFavoritesOnly = false;

  static const Color _primary = Color(0xFF7557D9);
  static const Color _background = Color(0xFFF8F7FC);

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<CommunicationProvider>().loadContacts();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _searchContacts(String value) {
    final provider = context.read<CommunicationProvider>();

    if (value.trim().isEmpty) {
      provider.clearContactSearch();
    } else {
      provider.searchContacts(value.trim());
    }
  }

  Future<void> _refreshContacts() async {
    await context.read<CommunicationProvider>().loadContacts();
  }

  Future<void> _requestPermission() async {
    await context.read<CommunicationProvider>().requestContactPermission();

    if (!mounted) return;

    await context.read<CommunicationProvider>().loadContacts();
  }

  List<ContactModel> _getVisibleContacts(
      CommunicationProvider provider,
      ) {
    final contacts = provider.filteredContacts;

    if (!_showFavoritesOnly) {
      return contacts;
    }

    return contacts.where((contact) => contact.isFavorite).toList();
  }

  void _selectContact(ContactModel contact) {
    context.read<CommunicationProvider>().selectContact(contact);
    widget.onContactSelected?.call(contact);
  }

  void _showContactActions(ContactModel contact) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(26),
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                const SizedBox(height: 22),
                _ContactAvatar(contact: contact, radius: 34),
                const SizedBox(height: 12),
                Text(
                  contact.firstDisplayName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (contact.primaryPhoneNumber != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    contact.primaryPhoneNumber!,
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 13,
                    ),
                  ),
                ],
                if (contact.primaryEmail != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    contact.primaryEmail!,
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                _ActionTile(
                  icon: Icons.person_outline_rounded,
                  title: 'View contact',
                  subtitle: 'Select this contact',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _selectContact(contact);
                  },
                ),
                _ActionTile(
                  icon: Icons.message_outlined,
                  title: 'Send message',
                  subtitle: 'Continue to messaging',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _selectContact(contact);
                    widget.onMessage?.call(contact);
                  },
                ),
                _ActionTile(
                  icon: Icons.call_outlined,
                  title: 'Call contact',
                  subtitle: 'Continue to calling',
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _selectContact(contact);
                    widget.onCall?.call(contact);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CommunicationProvider>();

    final contacts = _getVisibleContacts(provider);

    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildSearchBar(),
            _buildFilterRow(contacts.length),
            Expanded(
              child: _buildContactContent(provider, contacts),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      child: Row(
        children: [
          Container(
            height: 46,
            width: 46,
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(
              Icons.contacts_rounded,
              color: _primary,
              size: 23,
            ),
          ),
          const SizedBox(width: 13),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Contacts',
                  style: TextStyle(
                    fontSize: 23,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF25213A),
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Find and connect with people',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF89849B),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Refresh contacts',
            onPressed: _refreshContacts,
            icon: const Icon(
              Icons.refresh_rounded,
              color: _primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TextField(
        controller: _searchController,
        onChanged: _searchContacts,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search name, phone or email...',
          hintStyle: TextStyle(
            color: Colors.grey.shade500,
            fontSize: 13,
          ),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: _primary,
          ),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
            onPressed: () {
              _searchController.clear();
              _searchContacts('');
              setState(() {});
            },
            icon: const Icon(Icons.close_rounded),
          )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: BorderSide(
              color: Colors.grey.shade200,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: const BorderSide(
              color: _primary,
              width: 1.3,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFilterRow(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
      child: Row(
        children: [
          Text(
            _showFavoritesOnly ? 'Favourites' : 'All contacts',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF302B43),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 9,
              vertical: 4,
            ),
            decoration: BoxDecoration(
              color: _primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: _primary,
              ),
            ),
          ),
          const Spacer(),
          _FilterChip(
            label: 'All',
            selected: !_showFavoritesOnly,
            onTap: () {
              setState(() => _showFavoritesOnly = false);
            },
          ),
          const SizedBox(width: 7),
          _FilterChip(
            label: 'Favourites',
            icon: Icons.star_rounded,
            selected: _showFavoritesOnly,
            onTap: () {
              setState(() => _showFavoritesOnly = true);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildContactContent(
      CommunicationProvider provider,
      List<ContactModel> contacts,
      ) {
    if (provider.contactStatus == ContactLoadingStatus.loading) {
      return const Center(
        child: CircularProgressIndicator(color: _primary),
      );
    }

    if (provider.contactStatus == ContactLoadingStatus.permissionDenied) {
      return _buildPermissionState(provider);
    }

    if (provider.contactStatus == ContactLoadingStatus.error) {
      return _buildErrorState(provider);
    }

    if (contacts.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      color: _primary,
      onRefresh: _refreshContacts,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: contacts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final contact = contacts[index];

          return _ContactCard(
            contact: contact,
            onTap: () => _showContactActions(contact),
          );
        },
      ),
    );
  }

  Widget _buildPermissionState(CommunicationProvider provider) {
    final permanentlyDenied =
        provider.contactPermissionStatus ==
            ContactPermissionStatus.permanentlyDenied;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StateIllustration(
              icon: Icons.contacts_outlined,
              background: const Color(0xFFEDE8FF),
              foreground: _primary,
            ),
            const SizedBox(height: 22),
            const Text(
              'Contact permission needed',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Color(0xFF302B43),
              ),
            ),
            const SizedBox(height: 9),
            Text(
              permanentlyDenied
                  ? 'Contact access is disabled in your phone settings. Enable it to view your contacts.'
                  : 'Allow Kutty to access your contacts so you can find people and communicate with them.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _requestPermission,
                icon: const Icon(Icons.lock_open_rounded),
                label: Text(
                  permanentlyDenied
                      ? 'Try permission again'
                      : 'Allow contacts',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(CommunicationProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StateIllustration(
              icon: Icons.error_outline_rounded,
              background: const Color(0xFFFFEEEE),
              foreground: Colors.redAccent,
            ),
            const SizedBox(height: 20),
            const Text(
              'Unable to load contacts',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              provider.contactError ?? 'Something went wrong. Please try again.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _refreshContacts,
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

  Widget _buildEmptyState() {
    final hasSearch = _searchController.text.trim().isNotEmpty;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _StateIllustration(
              icon: hasSearch
                  ? Icons.search_off_rounded
                  : Icons.people_outline_rounded,
              background: const Color(0xFFEDE8FF),
              foreground: _primary,
            ),
            const SizedBox(height: 20),
            Text(
              hasSearch
                  ? 'No contacts found'
                  : _showFavoritesOnly
                  ? 'No favourite contacts'
                  : 'No contacts available',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Color(0xFF302B43),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              hasSearch
                  ? 'Try searching with a different name or number.'
                  : _showFavoritesOnly
                  ? 'Your favourite contacts will appear here.'
                  : 'Your device contacts will appear here once they are available.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: Colors.grey.shade600,
              ),
            ),
            if (_showFavoritesOnly) ...[
              const SizedBox(height: 18),
              TextButton(
                onPressed: () {
                  setState(() => _showFavoritesOnly = false);
                },
                child: const Text('Show all contacts'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.contact,
    required this.onTap,
  });

  final ContactModel contact;
  final VoidCallback onTap;

  static const Color _primary = Color(0xFF7557D9);

  @override
  Widget build(BuildContext context) {
    final phone = contact.primaryPhoneNumber;
    final email = contact.primaryEmail;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _ContactAvatar(contact: contact),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            contact.firstDisplayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF302B43),
                            ),
                          ),
                        ),
                        if (contact.isFavorite) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.star_rounded,
                            color: Color(0xFFFFB547),
                            size: 16,
                          ),
                        ],
                        if (contact.isBlocked) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.block_rounded,
                            color: Colors.redAccent,
                            size: 15,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    if (phone != null && phone.isNotEmpty)
                      _ContactDetail(
                        icon: Icons.phone_outlined,
                        text: phone,
                      )
                    else if (email != null && email.isNotEmpty)
                      _ContactDetail(
                        icon: Icons.email_outlined,
                        text: email,
                      )
                    else
                      Text(
                        'No contact details',
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 11,
                        ),
                      ),
                    if (phone != null &&
                        phone.isNotEmpty &&
                        email != null &&
                        email.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      _ContactDetail(
                        icon: Icons.email_outlined,
                        text: email,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: 35,
                width: 35,
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: _primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ContactAvatar extends StatelessWidget {
  const _ContactAvatar({
    required this.contact,
    this.radius = 25,
  });

  final ContactModel contact;
  final double radius;

  static const List<Color> _colors = [
    Color(0xFFE9E1FF),
    Color(0xFFFFE8E9),
    Color(0xFFE0F2F1),
    Color(0xFFFFF0D9),
    Color(0xFFE2ECFF),
  ];

  @override
  Widget build(BuildContext context) {
    final name = contact.firstDisplayName.trim();
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();

    final colorIndex = name.isEmpty
        ? 0
        : name.codeUnitAt(0) % _colors.length;

    return CircleAvatar(
      radius: radius,
      backgroundColor: _colors[colorIndex],
      child: Text(
        initial,
        style: TextStyle(
          color: const Color(0xFF6550A8),
          fontSize: radius * 0.75,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ContactDetail extends StatelessWidget {
  const _ContactDetail({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 12,
          color: Colors.grey.shade500,
        ),
        const SizedBox(width: 5),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 11,
            ),
          ),
        ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  static const Color _primary = Color(0xFF7557D9);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: selected ? _primary : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? _primary : Colors.grey.shade200,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: selected ? Colors.white : Colors.grey.shade600,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : Colors.grey.shade700,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 5,
        vertical: 3,
      ),
      leading: Container(
        height: 43,
        width: 43,
        decoration: BoxDecoration(
          color: const Color(0xFF7557D9).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(
          icon,
          color: const Color(0xFF7557D9),
        ),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11),
      ),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: Colors.grey,
      ),
    );
  }
}

class _StateIllustration extends StatelessWidget {
  const _StateIllustration({
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 86,
      width: 86,
      decoration: BoxDecoration(
        color: background,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        color: foreground,
        size: 39,
      ),
    );
  }
}
