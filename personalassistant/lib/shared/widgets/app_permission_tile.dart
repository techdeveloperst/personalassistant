
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Permission categories supported by Kutty.
enum AppPermissionType {
  runtime,
  specialAccess,
  notificationListener,
  exactAlarm,
  backgroundAccess,
  systemSetting,
}

/// Current permission state reported by Android.
enum AppPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  restricted,
  notApplicable,
  unavailable,
  checking,
}

/// Permission importance levels.
enum AppPermissionImportance {
  required,
  recommended,
  optional,
}

/// Actions that the parent Permission Centre can perform.
enum AppPermissionAction {
  request,
  openSettings,
  retry,
  none,
}

/// Immutable permission information displayed by the tile.
@immutable
class AppPermissionInfo {
  const AppPermissionInfo({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.status,
    this.importance = AppPermissionImportance.recommended,
    this.permissionName,
    this.reason,
    this.settingsLabel,
    this.isFeatureAvailable = true,
    this.isRequestable = true,
    this.requiresSettings = false,
    this.isRequiredForCurrentAction = false,
  });

  /// Stable permission identifier.
  ///
  /// Example: camera, microphone, exact_alarm.
  final String id;

  final String title;

  final String description;

  final AppPermissionType type;

  final AppPermissionStatus status;

  final AppPermissionImportance importance;

  /// Android permission or special-access identifier.
  final String? permissionName;

  /// Explanation of why Kutty needs this permission.
  final String? reason;

  /// Optional custom action label.
  final String? settingsLabel;

  /// Whether the associated feature is supported on this device.
  final bool isFeatureAvailable;

  /// Whether the permission can be requested from the app.
  final bool isRequestable;

  /// Whether Android settings must be opened instead of a runtime request.
  final bool requiresSettings;

  /// Whether this permission is necessary for the action currently requested.
  final bool isRequiredForCurrentAction;

  AppPermissionInfo copyWith({
    String? title,
    String? description,
    AppPermissionType? type,
    AppPermissionStatus? status,
    AppPermissionImportance? importance,
    String? permissionName,
    String? reason,
    String? settingsLabel,
    bool? isFeatureAvailable,
    bool? isRequestable,
    bool? requiresSettings,
    bool? isRequiredForCurrentAction,
  }) {
    return AppPermissionInfo(
      id: id,
      title: title ?? this.title,
      description: description ?? this.description,
      type: type ?? this.type,
      status: status ?? this.status,
      importance: importance ?? this.importance,
      permissionName: permissionName ?? this.permissionName,
      reason: reason ?? this.reason,
      settingsLabel: settingsLabel ?? this.settingsLabel,
      isFeatureAvailable:
      isFeatureAvailable ?? this.isFeatureAvailable,
      isRequestable: isRequestable ?? this.isRequestable,
      requiresSettings: requiresSettings ?? this.requiresSettings,
      isRequiredForCurrentAction:
      isRequiredForCurrentAction ??
          this.isRequiredForCurrentAction,
    );
  }
}

/// Reusable permission tile for the Kutty Permission Centre.
///
/// This widget only displays permission information and sends actions
/// to the parent screen. It does not request Android permissions itself.
///
/// The parent must:
/// 1. Check the actual Android permission state.
/// 2. Show an explanation where appropriate.
/// 3. Request runtime permissions or open special settings.
/// 4. Refresh the permission state after returning from Android settings.
class AppPermissionTile extends StatelessWidget {
  const AppPermissionTile({
    super.key,
    required this.permission,
    required this.onAction,
    this.isLoading = false,
    this.isExpanded = false,
    this.onExpansionChanged,
    this.onTap,
    this.showDescription = true,
    this.showReason = true,
    this.showImportance = true,
    this.compact = false,
    this.showExpansion = true,
    this.customActionLabel,
  });

  final AppPermissionInfo permission;

  /// Parent handles the actual Android operation.
  final ValueChanged<AppPermissionAction> onAction;

  final bool isLoading;

  final bool isExpanded;

  final ValueChanged<bool>? onExpansionChanged;

  final VoidCallback? onTap;

  final bool showDescription;

  final bool showReason;

  final bool showImportance;

  final bool compact;

  final bool showExpansion;

  final String? customActionLabel;

  bool get _isGranted =>
      permission.status == AppPermissionStatus.granted;

  bool get _isActionAvailable =>
      permission.isFeatureAvailable &&
          permission.status != AppPermissionStatus.notApplicable &&
          permission.status != AppPermissionStatus.unavailable;

  AppPermissionAction get _recommendedAction {
    if (!_isActionAvailable || _isGranted || isLoading) {
      return AppPermissionAction.none;
    }

    if (permission.status == AppPermissionStatus.checking) {
      return AppPermissionAction.none;
    }

    if (permission.status == AppPermissionStatus.permanentlyDenied ||
        permission.requiresSettings ||
        permission.type == AppPermissionType.specialAccess ||
        permission.type == AppPermissionType.notificationListener ||
        permission.type == AppPermissionType.exactAlarm ||
        permission.type == AppPermissionType.backgroundAccess ||
        permission.type == AppPermissionType.systemSetting) {
      return AppPermissionAction.openSettings;
    }

    if (permission.status == AppPermissionStatus.denied &&
        permission.isRequestable) {
      return AppPermissionAction.request;
    }

    return AppPermissionAction.none;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: EdgeInsets.only(
        bottom: compact ? 9 : 12,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isGranted
              ? AppColors.success.withValues(alpha: 0.22)
              : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 9,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: showExpansion
          ? _buildExpandableTile(context)
          : _buildSimpleTile(context),
    );
  }

  Widget _buildExpandableTile(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        dividerColor: Colors.transparent,
      ),
      child: ExpansionTile(
        key: PageStorageKey<String>(
          'permission-${permission.id}',
        ),
        initiallyExpanded: isExpanded,
        onExpansionChanged: onExpansionChanged,
        tilePadding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 15,
          vertical: 3,
        ),
        childrenPadding: EdgeInsets.fromLTRB(
          compact ? 12 : 15,
          0,
          compact ? 12 : 15,
          14,
        ),
        leading: _buildPermissionIcon(),
        title: _buildTitle(),
        subtitle: _buildSubtitle(),
        trailing: _buildTrailing(context),
        children: [
          _buildDetails(context),
        ],
      ),
    );
  }

  Widget _buildSimpleTile(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(compact ? 12 : 15),
      child: Row(
        children: [
          _buildPermissionIcon(),
          const SizedBox(width: 12),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTitle(),
                  if (showDescription) ...[
                    const SizedBox(height: 4),
                    _buildSubtitle(),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildTrailing(context),
        ],
      ),
    );
  }

  Widget _buildPermissionIcon() {
    final color = _statusColor;

    return Container(
      width: compact ? 40 : 46,
      height: compact ? 40 : 46,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Center(
        child: Icon(
          _permissionIcon,
          color: color,
          size: compact ? 20 : 23,
        ),
      ),
    );
  }

  Widget _buildTitle() {
    return Text(
      permission.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.titleSmall.copyWith(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _buildSubtitle() {
    return Text(
      permission.description,
      maxLines: compact ? 1 : 2,
      overflow: TextOverflow.ellipsis,
      style: AppTextStyles.bodySmall.copyWith(
        color: AppColors.textSecondary,
        height: 1.35,
      ),
    );
  }

  Widget _buildTrailing(BuildContext context) {
    if (isLoading ||
        permission.status == AppPermissionStatus.checking) {
      return const SizedBox(
        width: 27,
        height: 27,
        child: CircularProgressIndicator(
          strokeWidth: 2,
        ),
      );
    }

    if (permission.status == AppPermissionStatus.granted) {
      return _buildGrantedIndicator();
    }

    if (permission.status == AppPermissionStatus.notApplicable ||
        permission.status == AppPermissionStatus.unavailable ||
        !permission.isFeatureAvailable) {
      return _buildUnavailableIndicator();
    }

    return _buildActionButton(context);
  }

  Widget _buildGrantedIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_rounded,
            size: 14,
            color: AppColors.success,
          ),
          const SizedBox(width: 5),
          Text(
            'Granted',
            style: AppTextStyles.labelSmall.copyWith(
              color: AppColors.success,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnavailableIndicator() {
    return Icon(
      Icons.remove_circle_outline_rounded,
      size: 21,
      color: AppColors.textSecondary,
    );
  }

  Widget _buildActionButton(BuildContext context) {
    final action = _recommendedAction;

    if (action == AppPermissionAction.none) {
      return const SizedBox.shrink();
    }

    final label = customActionLabel ??
        permission.settingsLabel ??
        (action == AppPermissionAction.openSettings
            ? 'Settings'
            : 'Allow');

    return TextButton(
      onPressed: isLoading
          ? null
          : () => onAction(action),
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        padding: const EdgeInsets.symmetric(
          horizontal: 11,
          vertical: 7,
        ),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
        ),
      ),
      child: Text(
        label,
        style: AppTextStyles.labelMedium.copyWith(
          color: AppColors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildDetails(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showReason && permission.reason != null) ...[
          _buildInformationRow(
            icon: Icons.info_outline_rounded,
            title: 'Why Kutty needs this',
            description: permission.reason!,
          ),
          const SizedBox(height: 12),
        ],

        _buildInformationRow(
          icon: Icons.security_outlined,
          title: 'Permission type',
          description: _permissionTypeLabel,
        ),

        if (permission.permissionName != null) ...[
          const SizedBox(height: 12),
          _buildInformationRow(
            icon: Icons.code_rounded,
            title: 'Permission identifier',
            description: permission.permissionName!,
          ),
        ],

        if (showImportance) ...[
          const SizedBox(height: 12),
          _buildImportance(),
        ],

        if (permission.status ==
            AppPermissionStatus.permanentlyDenied) ...[
          const SizedBox(height: 12),
          _buildWarning(
            'Permission was permanently denied. '
                'Open Android settings to enable it.',
          ),
        ],

        if (permission.status == AppPermissionStatus.restricted) ...[
          const SizedBox(height: 12),
          _buildWarning(
            'This permission is restricted by Android, '
                'device policy or the device manufacturer.',
          ),
        ],

        if (!_isActionAvailable) ...[
          const SizedBox(height: 12),
          _buildWarning(
            'This permission or its related feature is not '
                'available on this device.',
          ),
        ],

        if (permission.status == AppPermissionStatus.denied &&
            !permission.isRequestable &&
            !permission.requiresSettings) ...[
          const SizedBox(height: 12),
          _buildWarning(
            'This permission cannot currently be requested '
                'from the application.',
          ),
        ],
      ],
    );
  }

  Widget _buildInformationRow({
    required IconData icon,
    required String title,
    required String description,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 17,
          color: AppColors.textSecondary,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppTextStyles.labelMedium.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: AppTextStyles.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildImportance() {
    final Color color;
    final String label;

    switch (permission.importance) {
      case AppPermissionImportance.required:
        color = AppColors.primary;
        label = 'Required for feature';

      case AppPermissionImportance.recommended:
        color = AppColors.warning;
        label = 'Recommended';

      case AppPermissionImportance.optional:
        color = AppColors.textSecondary;
        label = 'Optional';
    }

    return Row(
      children: [
        Icon(
          Icons.label_outline_rounded,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 7),
        Text(
          label,
          style: AppTextStyles.labelSmall.copyWith(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildWarning(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: 17,
            color: AppColors.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textPrimary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color get _statusColor {
    switch (permission.status) {
      case AppPermissionStatus.granted:
        return AppColors.success;

      case AppPermissionStatus.denied:
      case AppPermissionStatus.permanentlyDenied:
        return AppColors.warning;

      case AppPermissionStatus.restricted:
        return AppColors.error;

      case AppPermissionStatus.notApplicable:
      case AppPermissionStatus.unavailable:
        return AppColors.textSecondary;

      case AppPermissionStatus.checking:
        return AppColors.primary;
    }
  }

  IconData get _permissionIcon {
    switch (permission.type) {
      case AppPermissionType.runtime:
        return _runtimePermissionIcon;

      case AppPermissionType.specialAccess:
        return Icons.admin_panel_settings_outlined;

      case AppPermissionType.notificationListener:
        return Icons.notifications_active_outlined;

      case AppPermissionType.exactAlarm:
        return Icons.alarm_rounded;

      case AppPermissionType.backgroundAccess:
        return Icons.settings_backup_restore_rounded;

      case AppPermissionType.systemSetting:
        return Icons.settings_outlined;
    }
  }

  IconData get _runtimePermissionIcon {
    final id = permission.id.toLowerCase();

    if (id.contains('camera')) {
      return Icons.camera_alt_outlined;
    }

    if (id.contains('microphone') || id.contains('audio')) {
      return Icons.mic_none_rounded;
    }

    if (id.contains('contact')) {
      return Icons.contacts_outlined;
    }

    if (id.contains('phone') || id.contains('call')) {
      return Icons.call_outlined;
    }

    if (id.contains('location')) {
      return Icons.location_on_outlined;
    }

    if (id.contains('bluetooth')) {
      return Icons.bluetooth_rounded;
    }

    if (id.contains('notification')) {
      return Icons.notifications_outlined;
    }

    return Icons.security_outlined;
  }

  String get _permissionTypeLabel {
    switch (permission.type) {
      case AppPermissionType.runtime:
        return 'Android runtime permission';

      case AppPermissionType.specialAccess:
        return 'Android special access';

      case AppPermissionType.notificationListener:
        return 'Notification Listener special access';

      case AppPermissionType.exactAlarm:
        return 'Exact alarm special access';

      case AppPermissionType.backgroundAccess:
        return 'Background access';

      case AppPermissionType.systemSetting:
        return 'Android system setting';
    }
  }
}
