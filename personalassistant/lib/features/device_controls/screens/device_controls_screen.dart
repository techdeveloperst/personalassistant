
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/device_controls_provider.dart';

class DeviceControlsScreen extends StatefulWidget {
  final VoidCallback? onBack;
  final VoidCallback? onOpenPermissionCenter;

  const DeviceControlsScreen({
    super.key,
    this.onBack,
    this.onOpenPermissionCenter,
  });

  @override
  State<DeviceControlsScreen> createState() =>
      _DeviceControlsScreenState();
}

class _DeviceControlsScreenState extends State<DeviceControlsScreen> {
  double? _volumeDraft;
  double? _brightnessDraft;

  bool _initialized = false;

  static const Color _purple = Color(0xFF8065D8);
  static const Color _blue = Color(0xFF6489E8);
  static const Color _green = Color(0xFF32A879);
  static const Color _orange = Color(0xFFE3A044);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (!_initialized) {
      _initialized = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        context.read<DeviceControlsProvider>().initialize();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<DeviceControlsProvider>(
      builder: (context, provider, child) {
        return Scaffold(
          backgroundColor: const Color(0xFFF8F7FC),
          body: SafeArea(
            child: RefreshIndicator(
              color: _purple,
              onRefresh: provider.refreshDeviceControls,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverToBoxAdapter(
                    child: _buildHeader(context, provider),
                  ),
                  if (provider.isLoading && !provider.hasSnapshot)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: CircularProgressIndicator(
                          color: _purple,
                        ),
                      ),
                    )
                  else if (provider.hasError && !provider.hasSnapshot)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildInitialError(provider),
                    )
                  else ...[
                      SliverToBoxAdapter(
                        child: _buildDeviceOverview(provider),
                      ),
                      SliverToBoxAdapter(
                        child: _buildSectionTitle(
                          'Connectivity',
                          'Manage wireless connections',
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildConnectivitySection(
                          context,
                          provider,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildSectionTitle(
                          'Device controls',
                          'Control supported device features',
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildDeviceControlSection(
                          context,
                          provider,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildSectionTitle(
                          'Sound',
                          'Adjust your device volume',
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildVolumeCard(
                          context,
                          provider,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildSectionTitle(
                          'Display',
                          'Adjust screen brightness',
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildBrightnessCard(
                          context,
                          provider,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildPermissionInfo(
                          context,
                          provider,
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildBottomNote(context),
                      ),
                    ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ===========================================================================
  // HEADER
  // ===========================================================================

  Widget _buildHeader(
      BuildContext context,
      DeviceControlsProvider provider,
      ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
      child: Row(
        children: [
          _roundIconButton(
            icon: Icons.arrow_back_rounded,
            onTap: widget.onBack ?? () => Navigator.maybePop(context),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Device Controls',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF29243A),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Manage your device with Kutty',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
          _roundIconButton(
            icon: Icons.refresh_rounded,
            isLoading: provider.isRefreshing,
            onTap: provider.isRefreshing
                ? null
                : provider.refreshDeviceControls,
          ),
        ],
      ),
    );
  }

  Widget _roundIconButton({
    required IconData icon,
    required VoidCallback? onTap,
    bool isLoading = false,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color(0xFFECE9F4),
            ),
          ),
          child: Center(
            child: isLoading
                ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _purple,
              ),
            )
                : Icon(
              icon,
              color: const Color(0xFF51486B),
              size: 21,
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // DEVICE OVERVIEW
  // ===========================================================================

  Widget _buildDeviceOverview(
      DeviceControlsProvider provider,
      ) {
    final battery = provider.actualBatteryLevel;
    final charging = provider.isCharging;

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_purple, _blue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(23),
        boxShadow: [
          BoxShadow(
            color: _purple.withValues(alpha: 0.20),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 43,
                height: 43,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.smartphone_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Your device',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Device status overview',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.verified_user_outlined,
                color: Colors.white,
                size: 22,
              ),
            ],
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: _overviewItem(
                  icon: Icons.battery_charging_full_rounded,
                  title: battery == null ? '--' : '$battery%',
                  subtitle: charging ? 'Charging' : 'Battery',
                ),
              ),
              Expanded(
                child: _overviewItem(
                  icon: Icons.bluetooth_rounded,
                  title: _enabledText(provider.snapshot.bluetoothEnabled),
                  subtitle: 'Bluetooth',
                ),
              ),
              Expanded(
                child: _overviewItem(
                  icon: Icons.wifi_rounded,
                  title: _enabledText(provider.snapshot.wifiEnabled),
                  subtitle: 'Wi-Fi',
                ),
              ),
            ],
          ),
          if (provider.isRefreshing) ...[
            const SizedBox(height: 15),
            const LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Colors.white24,
              color: Colors.white,
            ),
          ],
        ],
      ),
    );
  }

  Widget _overviewItem({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          color: Colors.white70,
          size: 19,
        ),
        const SizedBox(height: 8),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 17,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  String _enabledText(bool? value) {
    if (value == null) return '--';
    return value ? 'On' : 'Off';
  }

  // ===========================================================================
  // SECTION TITLE
  // ===========================================================================

  Widget _buildSectionTitle(
      String title,
      String subtitle,
      ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 17, 20, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF29243A),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // CONNECTIVITY
  // ===========================================================================

  Widget _buildConnectivitySection(
      BuildContext context,
      DeviceControlsProvider provider,
      ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(
        children: [
          _buildToggleCard(
            context: context,
            provider: provider,
            type: DeviceControlType.bluetooth,
            title: 'Bluetooth',
            subtitle: 'Connect wireless accessories',
            icon: Icons.bluetooth_rounded,
            color: _blue,
            value: provider.snapshot.bluetoothEnabled,
            onChanged: provider.setBluetooth,
          ),
          const SizedBox(height: 11),
          _buildToggleCard(
            context: context,
            provider: provider,
            type: DeviceControlType.wifi,
            title: 'Wi-Fi',
            subtitle: 'Manage wireless network settings',
            icon: Icons.wifi_rounded,
            color: _green,
            value: provider.snapshot.wifiEnabled,
            onChanged: provider.setWifi,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // DEVICE CONTROL CARDS
  // ===========================================================================

  Widget _buildDeviceControlSection(
      BuildContext context,
      DeviceControlsProvider provider,
      ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(
        children: [
          _buildToggleCard(
            context: context,
            provider: provider,
            type: DeviceControlType.flashlight,
            title: 'Flashlight',
            subtitle: 'Turn your device torch on or off',
            icon: Icons.flashlight_on_rounded,
            color: _orange,
            value: provider.snapshot.flashlightEnabled,
            onChanged: provider.setFlashlight,
          ),
          const SizedBox(height: 11),
          _buildToggleCard(
            context: context,
            provider: provider,
            type: DeviceControlType.doNotDisturb,
            title: 'Do Not Disturb',
            subtitle: 'Manage interruption settings',
            icon: Icons.do_not_disturb_on_rounded,
            color: _purple,
            value: provider.snapshot.doNotDisturbEnabled,
            onChanged: provider.setDoNotDisturb,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // COMMON TOGGLE CARD
  // ===========================================================================

  Widget _buildToggleCard({
    required BuildContext context,
    required DeviceControlsProvider provider,
    required DeviceControlType type,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool? value,
    required Future<DeviceControlResult> Function(bool) onChanged,
  }) {
    final isLoading = provider.isOperationLoading(type);
    final permission = provider.permissionStatus(type);

    final permissionBlocked =
        permission == DeviceControlPermissionStatus.denied ||
            permission ==
                DeviceControlPermissionStatus.permanentlyDenied ||
            permission == DeviceControlPermissionStatus.restricted;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 13,
      ),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          _iconBox(icon, color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: Color(0xFF302B40),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value == null
                      ? 'Status unavailable'
                      : subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                  ),
                ),
                if (permissionBlocked) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Permission required',
                    style: TextStyle(
                      color: Colors.orange.shade800,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (isLoading)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _purple,
              ),
            )
          else if (permissionBlocked)
            TextButton(
              onPressed: () => _requestPermission(
                context,
                provider,
                type,
              ),
              child: const Text('Allow'),
            )
          else
            Switch.adaptive(
              value: value ?? false,
              onChanged: value == null
                  ? null
                  : (newValue) => _runToggle(
                context,
                onChanged,
                newValue,
              ),
              activeTrackColor: _purple,
            ),
        ],
      ),
    );
  }

  Future<void> _runToggle(
      BuildContext context,
      Future<DeviceControlResult> Function(bool) operation,
      bool value,
      ) async {
    final result = await operation(value);

    if (!mounted || !context.mounted) return;

    _showMessage(
      context,
      result.message,
      isError: !result.isSuccess,
    );
  }

  Future<void> _requestPermission(
      BuildContext context,
      DeviceControlsProvider provider,
      DeviceControlType type,
      ) async {
    final result = await provider.requestControlPermission(type);

    if (!mounted || !context.mounted) return;

    final message = switch (result) {
      DeviceControlPermissionStatus.granted =>
      'Permission granted. Try the control again.',
      DeviceControlPermissionStatus.permanentlyDenied =>
      'Permission is permanently denied. Open system settings.',
      DeviceControlPermissionStatus.denied =>
      'Permission was not granted.',
      DeviceControlPermissionStatus.restricted =>
      'This device restricts this permission.',
      DeviceControlPermissionStatus.unavailable =>
      'This permission is unavailable on this device.',
      DeviceControlPermissionStatus.unknown =>
      'Permission status could not be determined.',
    };

    _showMessage(
      context,
      message,
      isError: result != DeviceControlPermissionStatus.granted,
    );
  }

  // ===========================================================================
  // VOLUME CARD
  // ===========================================================================

  Widget _buildVolumeCard(
      BuildContext context,
      DeviceControlsProvider provider,
      ) {
    final actualValue = provider.actualVolume;
    final value = _volumeDraft ??
        (actualValue ?? 0).toDouble();

    return _buildSliderCard(
      title: 'Media volume',
      subtitle: 'Adjust the device audio level',
      icon: Icons.volume_up_rounded,
      color: _blue,
      value: value,
      enabled: actualValue != null &&
          !provider.isOperationLoading(DeviceControlType.volume),
      onChanged: (newValue) {
        setState(() {
          _volumeDraft = newValue;
        });
      },
      onChangeEnd: (newValue) async {
        final result = await provider.setVolume(newValue.round());

        if (!mounted) return;

        setState(() {
          _volumeDraft = null;
        });

        _showMessage(
          context,
          result.message,
          isError: !result.isSuccess,
        );
      },
    );
  }

  // ===========================================================================
  // BRIGHTNESS CARD
  // ===========================================================================

  Widget _buildBrightnessCard(
      BuildContext context,
      DeviceControlsProvider provider,
      ) {
    final actualValue = provider.actualBrightness;
    final value = _brightnessDraft ??
        (actualValue ?? 0).toDouble();

    return _buildSliderCard(
      title: 'Screen brightness',
      subtitle: 'Adjust the display brightness',
      icon: Icons.brightness_6_rounded,
      color: _orange,
      value: value,
      enabled: actualValue != null &&
          !provider.isOperationLoading(DeviceControlType.brightness),
      onChanged: (newValue) {
        setState(() {
          _brightnessDraft = newValue;
        });
      },
      onChangeEnd: (newValue) async {
        final result =
        await provider.setBrightness(newValue.round());

        if (!mounted) return;

        setState(() {
          _brightnessDraft = null;
        });

        _showMessage(
          context,
          result.message,
          isError: !result.isSuccess,
        );
      },
    );
  }

  // ===========================================================================
  // COMMON SLIDER CARD
  // ===========================================================================

  Widget _buildSliderCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required double value,
    required bool enabled,
    required ValueChanged<double> onChanged,
    required ValueChanged<double> onChangeEnd,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.fromLTRB(15, 15, 15, 12),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          Row(
            children: [
              _iconBox(icon, color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                        color: Color(0xFF302B40),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${value.round()}%',
                style: const TextStyle(
                  color: _purple,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: color,
              inactiveTrackColor: color.withValues(alpha: 0.15),
              thumbColor: color,
              overlayColor: color.withValues(alpha: 0.12),
              trackHeight: 5,
              thumbShape: const RoundSliderThumbShape(
                enabledThumbRadius: 8,
              ),
            ),
            child: Slider(
              value: value.clamp(0, 100),
              min: 0,
              max: 100,
              divisions: 100,
              onChanged: enabled ? onChanged : null,
              onChangeEnd: enabled ? onChangeEnd : null,
            ),
          ),
          if (!enabled)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Device value unavailable or operation in progress.',
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 10,
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // PERMISSION INFORMATION
  // ===========================================================================

  Widget _buildPermissionInfo(
      BuildContext context,
      DeviceControlsProvider provider,
      ) {
    final permissions = DeviceControlType.values.where((type) {
      final status = provider.permissionStatus(type);

      return status == DeviceControlPermissionStatus.denied ||
          status ==
              DeviceControlPermissionStatus.permanentlyDenied ||
          status == DeviceControlPermissionStatus.restricted;
    }).toList();

    return Container(
      margin: const EdgeInsets.fromLTRB(18, 22, 18, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0EDFA),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _purple.withValues(alpha: 0.12),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.security_rounded,
            color: _purple,
            size: 23,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Permission Centre',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: Color(0xFF302B40),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  permissions.isEmpty
                      ? 'Manage the permissions Kutty needs to control supported device features.'
                      : '${permissions.length} device control permission(s) need attention.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: Colors.grey.shade700,
                  ),
                ),
                const SizedBox(height: 9),
                TextButton(
                  onPressed: widget.onOpenPermissionCenter,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Manage permissions',
                    style: TextStyle(
                      color: _purple,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // INITIAL ERROR
  // ===========================================================================

  Widget _buildInitialError(DeviceControlsProvider provider) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.device_unknown_rounded,
                size: 34,
                color: Colors.redAccent,
              ),
            ),
            const SizedBox(height: 17),
            const Text(
              'Unable to load device controls',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              provider.errorMessage ??
                  'Something went wrong while loading device information.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: provider.loadDeviceControls,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // BOTTOM NOTE
  // ===========================================================================

  Widget _buildBottomNote(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 15,
            color: Colors.grey.shade500,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'Some controls depend on Android version, device hardware and system permissions. Kutty will show the actual device status when the system provides it.',
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 10,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // SHARED UI HELPERS
  // ===========================================================================

  Widget _iconBox(IconData icon, Color color) {
    return Container(
      width: 43,
      height: 43,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(
        icon,
        color: color,
        size: 22,
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(19),
      border: Border.all(
        color: const Color(0xFFECE9F4),
        width: 0.8,
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.025),
          blurRadius: 10,
          offset: const Offset(0, 3),
        ),
      ],
    );
  }

  void _showMessage(
      BuildContext context,
      String message, {
        bool isError = false,
      }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor:
          isError ? Colors.red.shade700 : const Color(0xFF39334D),
          duration: const Duration(seconds: 3),
        ),
      );
  }
}
