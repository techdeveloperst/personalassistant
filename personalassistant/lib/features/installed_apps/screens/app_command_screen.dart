
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_command_model.dart';
import '../models/installed_app_model.dart';
import '../providers/installed_apps_provider.dart';

class AppCommandScreen extends StatefulWidget {
  /// Existing commands loaded for the currently logged-in local user.
  final List<AppCommandModel> commands;

  /// Save a new or edited command to local storage.
  final Future<bool> Function(AppCommandModel command) onSave;

  /// Delete a command from local storage.
  final Future<bool> Function(String commandId) onDelete;

  const AppCommandScreen({
    super.key,
    required this.commands,
    required this.onSave,
    required this.onDelete,
  });

  @override
  State<AppCommandScreen> createState() => _AppCommandScreenState();
}

class _AppCommandScreenState extends State<AppCommandScreen> {
  final TextEditingController _searchController =
  TextEditingController();

  String _searchQuery = '';
  String? _selectedPackage;
  bool _showOnlyActive = false;
  bool _isSaving = false;

  AppCommandModel? _editingCommand;

  static const Color _primary = Color(0xFF7357D9);
  static const Color _background = Color(0xFFF7F6FC);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------
  // INSTALLED APPS
  // ------------------------------------------------------------

  List<InstalledAppModel> _getAvailableApps(
      InstalledAppsProvider provider,
      ) {
    return provider.installedApps
        .where((app) => app.isValid)
        .toList()
      ..sort(
            (a, b) => a.appName.toLowerCase().compareTo(
          b.appName.toLowerCase(),
        ),
      );
  }

  // ------------------------------------------------------------
  // FILTER COMMANDS
  // ------------------------------------------------------------

  List<AppCommandModel> _filteredCommands() {
    Iterable<AppCommandModel> result = widget.commands;

    if (_selectedPackage != null) {
      result = result.where(
            (command) => command.packageName == _selectedPackage,
      );
    }

    if (_showOnlyActive) {
      result = result.where(
            (command) =>
        command.status == AppCommandStatus.active &&
            command.isApproved &&
            command.isAppAllowed,
      );
    }

    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();

      result = result.where((command) {
        return command.commandName.toLowerCase().contains(query) ||
            command.primaryPhrase.toLowerCase().contains(query) ||
            command.appName.toLowerCase().contains(query) ||
            command.packageName.toLowerCase().contains(query) ||
            command.alternativePhrases.any(
                  (phrase) => phrase.toLowerCase().contains(query),
            );
      });
    }

    return result.toList()
      ..sort(
            (a, b) => b.updatedAt.compareTo(a.updatedAt),
      );
  }

  // ------------------------------------------------------------
  // CREATE / EDIT COMMAND
  // ------------------------------------------------------------

  Future<void> _openCommandEditor({
    InstalledAppModel? initialApp,
    AppCommandModel? command,
  }) async {
    final installedProvider = context.read<InstalledAppsProvider>();
    final availableApps = _getAvailableApps(installedProvider);

    if (availableApps.isEmpty) {
      _showMessage(
        'No installed applications found. Refresh your app list first.',
      );
      return;
    }

    String selectedPackage =
        command?.packageName ??
            initialApp?.packageName ??
            availableApps.first.packageName;

    if (!availableApps.any(
          (app) => app.packageName == selectedPackage,
    )) {
      selectedPackage = availableApps.first.packageName;
    }

    final nameController = TextEditingController(
      text: command?.commandName ?? '',
    );

    final phraseController = TextEditingController(
      text: command?.primaryPhrase ?? '',
    );

    final alternativesController = TextEditingController(
      text: command?.alternativePhrases.join(', ') ?? '',
    );

    final descriptionController = TextEditingController(
      text: command?.description ?? '',
    );

    AppCommandActionType selectedAction =
        command?.actionType ?? AppCommandActionType.launchApp;

    bool isDialogSaving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final selectedApp = availableApps.firstWhere(
                  (app) => app.packageName == selectedPackage,
            );

            return AlertDialog(
              title: Text(
                command == null ? 'Create App Command' : 'Edit Command',
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('Select application'),
                      DropdownButtonFormField<String>(
                        value: selectedPackage,
                        isExpanded: true,
                        decoration: _inputDecoration(
                          hint: 'Choose an application',
                        ),
                        items: availableApps.map((app) {
                          return DropdownMenuItem(
                            value: app.packageName,
                            child: Text(
                              app.appName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: command != null
                            ? null
                            : (value) {
                          if (value == null) return;

                          setDialogState(() {
                            selectedPackage = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),

                      _fieldLabel('Command name'),
                      TextField(
                        controller: nameController,
                        textCapitalization: TextCapitalization.words,
                        decoration: _inputDecoration(
                          hint: 'Example: Open WhatsApp',
                        ),
                      ),
                      const SizedBox(height: 16),

                      _fieldLabel('Primary voice phrase'),
                      TextField(
                        controller: phraseController,
                        decoration: _inputDecoration(
                          hint: 'Example: Hey Kutty, open WhatsApp',
                        ),
                      ),
                      const SizedBox(height: 16),

                      _fieldLabel('Alternative phrases'),
                      TextField(
                        controller: alternativesController,
                        maxLines: 3,
                        decoration: _inputDecoration(
                          hint: 'Separate phrases with commas',
                        ),
                      ),
                      const SizedBox(height: 16),

                      _fieldLabel('Action type'),
                      DropdownButtonFormField<AppCommandActionType>(
                        value: selectedAction,
                        isExpanded: true,
                        decoration: _inputDecoration(
                          hint: 'Select action',
                        ),
                        items: AppCommandActionType.values.map((action) {
                          return DropdownMenuItem(
                            value: action,
                            child: Text(_actionLabel(action)),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value == null) return;

                          setDialogState(() {
                            selectedAction = value;
                          });
                        },
                      ),
                      const SizedBox(height: 16),

                      _fieldLabel('Description (optional)'),
                      TextField(
                        controller: descriptionController,
                        maxLines: 2,
                        decoration: _inputDecoration(
                          hint: 'Describe what this command does',
                        ),
                      ),
                      const SizedBox(height: 12),

                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _background,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.security_outlined,
                              color: _primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                selectedApp.isAllowed
                                    ? 'This app has been approved for Kutty access. '
                                    'The command still requires its own approval.'
                                    : 'This app has not been approved for Kutty access. '
                                    'You must grant app access separately before execution.',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isDialogSaving
                      ? null
                      : () => Navigator.pop(dialogContext),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _primary,
                  ),
                  onPressed: isDialogSaving
                      ? null
                      : () async {
                    final commandName =
                    nameController.text.trim();
                    final primaryPhrase =
                    phraseController.text.trim();

                    if (commandName.isEmpty ||
                        primaryPhrase.isEmpty) {
                      _showMessage(
                        'Enter a command name and primary phrase.',
                      );
                      return;
                    }

                    if (selectedAction ==
                        AppCommandActionType.unsupported) {
                      _showMessage(
                        'This action type cannot be executed.',
                      );
                      return;
                    }

                    final app = availableApps.firstWhere(
                          (item) =>
                      item.packageName == selectedPackage,
                    );

                    final alternatives = alternativesController
                        .text
                        .split(',')
                        .map((phrase) => phrase.trim())
                        .where((phrase) => phrase.isNotEmpty)
                        .toSet()
                        .where(
                          (phrase) =>
                      phrase.toLowerCase() !=
                          primaryPhrase.toLowerCase(),
                    )
                        .toList();

                    final now = DateTime.now();

                    final newCommand = AppCommandModel(
                      id: command?.id ??
                          'app_command_${now.microsecondsSinceEpoch}',
                      userId: command?.userId ??
                          installedProvider.userId,
                      packageName: app.packageName,
                      appName: app.appName,
                      commandName: commandName,
                      primaryPhrase: primaryPhrase,
                      alternativePhrases: alternatives,
                      actionType: selectedAction,
                      actionId: selectedAction ==
                          AppCommandActionType.launchApp
                          ? 'launch_app'
                          : command?.actionId,
                      arguments: command?.arguments ?? const {},
                      isApproved: command?.isApproved ?? false,
                      isAppAllowed: app.isAllowed,
                      status: command?.isApproved == true
                          ? AppCommandStatus.active
                          : AppCommandStatus.pendingApproval,
                      lastExecutionStatus:
                      command?.lastExecutionStatus ??
                          AppCommandExecutionStatus.pending,
                      createdAt: command?.createdAt ?? now,
                      updatedAt: now,
                      lastExecutedAt: command?.lastExecutedAt,
                      executionCount:
                      command?.executionCount ?? 0,
                      description:
                      descriptionController.text.trim().isEmpty
                          ? null
                          : descriptionController.text.trim(),
                      lastError: command?.lastError,
                    );

                    if (!newCommand.isValid) {
                      _showMessage('Invalid command details.');
                      return;
                    }

                    setDialogState(() {
                      isDialogSaving = true;
                    });

                    final success =
                    await _saveCommand(newCommand);

                    if (!dialogContext.mounted) return;

                    if (success) {
                      Navigator.pop(dialogContext);
                      _showMessage(
                        command == null
                            ? 'Command created. Approval is required before execution.'
                            : 'Command updated successfully.',
                      );
                    } else {
                      setDialogState(() {
                        isDialogSaving = false;
                      });
                    }
                  },
                  child: isDialogSaving
                      ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : Text(command == null ? 'Create' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();
    phraseController.dispose();
    alternativesController.dispose();
    descriptionController.dispose();
  }

  // ------------------------------------------------------------
  // SAVE
  // ------------------------------------------------------------

  Future<bool> _saveCommand(AppCommandModel command) async {
    if (_isSaving) return false;

    setState(() {
      _isSaving = true;
    });

    try {
      final success = await widget.onSave(command);

      if (!success) {
        _showMessage('Unable to save command. Please try again.');
      }

      return success;
    } catch (error) {
      _showMessage('Save failed: $error');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ------------------------------------------------------------
  // APPROVE COMMAND
  // ------------------------------------------------------------

  Future<void> _approveCommand(AppCommandModel command) async {
    final appProvider = context.read<InstalledAppsProvider>();

    final app = appProvider.getAppByPackageName(
      command.packageName,
    );

    if (app == null) {
      _showMessage(
        'This application is no longer installed. Refresh the app list.',
      );
      return;
    }

    if (!app.isAllowed) {
      final grantAppAccess = await _showConfirmation(
        title: 'App access required',
        message:
        'Kutty does not currently have access to ${app.appName}. '
            'Would you like to grant access first?',
        confirmText: 'Grant access',
      );

      if (!grantAppAccess) return;

      final success = await appProvider.allowAppAccess(
        command.packageName,
      );

      if (!success) {
        _showMessage('Unable to grant application access.');
        return;
      }
    }

    final updatedCommand = command.copyWith(
      isApproved: true,
      isAppAllowed: true,
      status: AppCommandStatus.active,
      updatedAt: DateTime.now(),
    );

    final success = await _saveCommand(updatedCommand);

    if (success) {
      _showMessage('Command approved successfully.');
    }
  }

  // ------------------------------------------------------------
  // REVOKE COMMAND APPROVAL
  // ------------------------------------------------------------

  Future<void> _revokeCommand(AppCommandModel command) async {
    final confirmed = await _showConfirmation(
      title: 'Revoke command approval?',
      message:
      'Kutty will no longer execute this command until it is approved again.',
      confirmText: 'Revoke',
    );

    if (!confirmed) return;

    final updatedCommand = command.copyWith(
      isApproved: false,
      status: AppCommandStatus.revoked,
      updatedAt: DateTime.now(),
    );

    final success = await _saveCommand(updatedCommand);

    if (success) {
      _showMessage('Command approval revoked.');
    }
  }

  // ------------------------------------------------------------
  // ENABLE / DISABLE COMMAND
  // ------------------------------------------------------------

  Future<void> _toggleCommand(AppCommandModel command) async {
    if (!command.isApproved) {
      _showMessage('Approve this command before enabling it.');
      return;
    }

    final appProvider = context.read<InstalledAppsProvider>();
    final app = appProvider.getAppByPackageName(
      command.packageName,
    );

    if (app == null || !app.isAllowed) {
      _showMessage('This app does not have access approval.');
      return;
    }

    final updatedCommand =
    command.status == AppCommandStatus.active
        ? command.copyWith(
      status: AppCommandStatus.disabled,
      updatedAt: DateTime.now(),
    )
        : command.copyWith(
      status: AppCommandStatus.active,
      isAppAllowed: true,
      updatedAt: DateTime.now(),
    );

    final success = await _saveCommand(updatedCommand);

    if (success) {
      _showMessage(
        updatedCommand.status == AppCommandStatus.active
            ? 'Command enabled.'
            : 'Command disabled.',
      );
    }
  }

  // ------------------------------------------------------------
  // DELETE COMMAND
  // ------------------------------------------------------------

  Future<void> _deleteCommand(AppCommandModel command) async {
    final confirmed = await _showConfirmation(
      title: 'Delete command?',
      message:
      'Are you sure you want to delete "${command.commandName}"? '
          'This cannot be undone.',
      confirmText: 'Delete',
    );

    if (!confirmed) return;

    try {
      final success = await widget.onDelete(command.id);

      if (!mounted) return;

      _showMessage(
        success
            ? 'Command deleted.'
            : 'Unable to delete command.',
      );
    } catch (error) {
      _showMessage('Delete failed: $error');
    }
  }

  // ------------------------------------------------------------
  // CONFIRMATION
  // ------------------------------------------------------------

  Future<bool> _showConfirmation({
    required String title,
    required String message,
    required String confirmText,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _primary,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(confirmText),
            ),
          ],
        );
      },
    );

    return result ?? false;
  }

  // ------------------------------------------------------------
  // UI HELPERS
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

  InputDecoration _inputDecoration({required String hint}) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: _background,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 14,
      ),
    );
  }

  Widget _fieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Text(
        label,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }

  String _actionLabel(AppCommandActionType action) {
    switch (action) {
      case AppCommandActionType.launchApp:
        return 'Launch application';
      case AppCommandActionType.openFeature:
        return 'Open application feature';
      case AppCommandActionType.openUrl:
        return 'Open URL';
      case AppCommandActionType.customIntent:
        return 'Custom Android intent';
      case AppCommandActionType.unsupported:
        return 'Unsupported action';
    }
  }

  Color _statusColor(AppCommandModel command) {
    if (!command.isApproved ||
        command.status == AppCommandStatus.pendingApproval) {
      return Colors.orange;
    }

    if (command.status == AppCommandStatus.revoked ||
        command.status == AppCommandStatus.disabled) {
      return Colors.grey;
    }

    if (!command.isAppAllowed) {
      return Colors.red;
    }

    return Colors.green;
  }

  String _statusText(AppCommandModel command) {
    if (!command.isApproved ||
        command.status == AppCommandStatus.pendingApproval) {
      return 'Pending approval';
    }

    if (command.status == AppCommandStatus.revoked) {
      return 'Revoked';
    }

    if (command.status == AppCommandStatus.disabled) {
      return 'Disabled';
    }

    if (!command.isAppAllowed) {
      return 'App access blocked';
    }

    return 'Active';
  }

  // ------------------------------------------------------------
  // BUILD
  // ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Consumer<InstalledAppsProvider>(
      builder: (context, appProvider, _) {
        final commands = _filteredCommands();
        final apps = _getAvailableApps(appProvider);

        return Scaffold(
          backgroundColor: _background,
          appBar: AppBar(
            title: const Text(
              'App Commands',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.white,
            foregroundColor: Colors.black87,
            elevation: 0,
            actions: [
              IconButton(
                tooltip: 'Refresh installed apps',
                onPressed: appProvider.isLoading ||
                    appProvider.isRefreshing
                    ? null
                    : appProvider.refreshInstalledApps,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: SafeArea(
            child: appProvider.isLoading && apps.isEmpty
                ? const Center(
              child: CircularProgressIndicator(),
            )
                : RefreshIndicator(
              onRefresh: appProvider.refreshInstalledApps,
              child: CustomScrollView(
                physics:
                const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: _buildOverview(apps),
                  ),
                  SliverToBoxAdapter(
                    child: _buildSearch(),
                  ),
                  SliverToBoxAdapter(
                    child: _buildFilters(),
                  ),
                  SliverToBoxAdapter(
                    child: _buildAppSelector(apps),
                  ),
                  SliverToBoxAdapter(
                    child: _buildSectionHeader(commands.length),
                  ),
                  if (commands.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        16,
                        4,
                        16,
                        100,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                              (context, index) {
                            final command = commands[index];

                            return _buildCommandCard(command);
                          },
                          childCount: commands.length,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: _primary,
            foregroundColor: Colors.white,
            onPressed: apps.isEmpty
                ? null
                : () => _openCommandEditor(),
            icon: const Icon(Icons.add),
            label: const Text('Create command'),
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------
  // OVERVIEW
  // ------------------------------------------------------------

  Widget _buildOverview(List<InstalledAppModel> apps) {
    final totalCommands = widget.commands.length;

    final activeCommands = widget.commands.where(
          (command) => command.canExecute,
    ).length;

    final pendingCommands = widget.commands.where(
          (command) => !command.isApproved,
    ).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Your voice. Your commands.',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Create custom voice commands for your installed applications.',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _statCard(
                  'Installed apps',
                  apps.length.toString(),
                  Icons.apps_rounded,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _statCard(
                  'Commands',
                  totalCommands.toString(),
                  Icons.record_voice_over_rounded,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _statCard(
                  'Active',
                  activeCommands.toString(),
                  Icons.check_circle_outline,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.pending_actions,
                color: Colors.orange,
                size: 17,
              ),
              const SizedBox(width: 6),
              Text(
                '$pendingCommands command(s) waiting for approval',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statCard(
      String title,
      String value,
      IconData icon,
      ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _primary, size: 21),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 20,
            ),
          ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // SEARCH
  // ------------------------------------------------------------

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: TextField(
        controller: _searchController,
        onChanged: (value) {
          setState(() {
            _searchQuery = value.trim();
          });
        },
        decoration: InputDecoration(
          hintText: 'Search commands or applications...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : IconButton(
            onPressed: () {
              _searchController.clear();

              setState(() {
                _searchQuery = '';
              });
            },
            icon: const Icon(Icons.close),
          ),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // FILTERS
  // ------------------------------------------------------------

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: FilterChip(
              label: const Text('All'),
              selected: !_showOnlyActive,
              onSelected: (selected) {
                setState(() {
                  _showOnlyActive = false;
                });
              },
              selectedColor: _primary.withValues(alpha: 0.15),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilterChip(
              label: const Text('Active'),
              selected: _showOnlyActive,
              onSelected: (selected) {
                setState(() {
                  _showOnlyActive = selected;
                });
              },
              selectedColor: _primary.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // APP SELECTOR
  // ------------------------------------------------------------

  Widget _buildAppSelector(List<InstalledAppModel> apps) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: DropdownButtonFormField<String?>(
        value: _selectedPackage,
        isExpanded: true,
        decoration: _inputDecoration(
          hint: 'Filter by application',
        ),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('All applications'),
          ),
          ...apps.map(
                (app) => DropdownMenuItem<String?>(
              value: app.packageName,
              child: Text(
                app.appName,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ],
        onChanged: (value) {
          setState(() {
            _selectedPackage = value;
          });
        },
      ),
    );
  }

  // ------------------------------------------------------------
  // SECTION HEADER
  // ------------------------------------------------------------

  Widget _buildSectionHeader(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Custom commands',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
          ),
          Text(
            '$count found',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // COMMAND CARD
  // ------------------------------------------------------------

  Widget _buildCommandCard(AppCommandModel command) {
    final color = _statusColor(command);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.apps_rounded,
                  color: _primary,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      command.commandName,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      command.appName,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  switch (value) {
                    case 'edit':
                      _openCommandEditor(command: command);
                      break;
                    case 'approve':
                      _approveCommand(command);
                      break;
                    case 'revoke':
                      _revokeCommand(command);
                      break;
                    case 'delete':
                      _deleteCommand(command);
                      break;
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('Edit'),
                  ),
                  if (!command.isApproved)
                    const PopupMenuItem(
                      value: 'approve',
                      child: Text('Approve'),
                    ),
                  if (command.isApproved)
                    const PopupMenuItem(
                      value: 'revoke',
                      child: Text('Revoke approval'),
                    ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('Delete'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(11),
            width: double.infinity,
            decoration: BoxDecoration(
              color: _background,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.mic_none_rounded,
                  color: _primary,
                  size: 19,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '"${command.primaryPhrase}"',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          if (command.alternativePhrases.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Alternative phrases: ${command.alternativePhrases.join(', ')}',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _statusChip(
                _statusText(command),
                color,
              ),
              _statusChip(
                _actionLabel(command.actionType),
                _primary,
              ),
              _statusChip(
                command.isAppAllowed
                    ? 'App access allowed'
                    : 'App access blocked',
                command.isAppAllowed ? Colors.green : Colors.red,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${command.executionCount} execution(s)',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
              if (command.isApproved)
                TextButton.icon(
                  onPressed: () => _toggleCommand(command),
                  icon: Icon(
                    command.status == AppCommandStatus.active
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    size: 18,
                  ),
                  label: Text(
                    command.status == AppCommandStatus.active
                        ? 'Disable'
                        : 'Enable',
                  ),
                )
              else
                TextButton.icon(
                  onPressed: () => _approveCommand(command),
                  icon: const Icon(
                    Icons.verified_outlined,
                    size: 18,
                  ),
                  label: const Text('Approve'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusChip(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 10,
        ),
      ),
    );
  }

  // ------------------------------------------------------------
  // EMPTY STATE
  // ------------------------------------------------------------

  Widget _buildEmptyState() {
    final hasFilters =
        _searchQuery.isNotEmpty ||
            _selectedPackage != null ||
            _showOnlyActive;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 85,
              width: 85,
              decoration: BoxDecoration(
                color: _primary.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.record_voice_over_outlined,
                size: 40,
                color: _primary,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              hasFilters
                  ? 'No matching commands'
                  : 'No custom commands yet',
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              hasFilters
                  ? 'Try changing your search or filters.'
                  : 'Create a custom voice command to control your installed applications with Kutty.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 13,
              ),
            ),
            if (hasFilters) ...[
              const SizedBox(height: 14),
              TextButton(
                onPressed: () {
                  _searchController.clear();

                  setState(() {
                    _searchQuery = '';
                    _selectedPackage = null;
                    _showOnlyActive = false;
                  });
                },
                child: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
