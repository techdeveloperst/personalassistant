import 'package:flutter/material.dart';

import '../models/voice_enrollment_model.dart';
import '../services/voice_enrollment_service.dart';

/// Screen for enrolling a local speaker profile using native Android capture.
///
/// The supplied VoiceEnrollmentService should be the same instance managed by
/// the voice-assistant provider. This screen does not create a microphone
/// recorder and does not dispose the shared service.
class VoiceEnrollmentScreen extends StatefulWidget {
  const VoiceEnrollmentScreen({
    super.key,
    required this.enrollmentService,
  });

  final VoiceEnrollmentService enrollmentService;

  @override
  State<VoiceEnrollmentScreen> createState() => _VoiceEnrollmentScreenState();
}

class _VoiceEnrollmentScreenState extends State<VoiceEnrollmentScreen> {
  static const int _minimumRecordings = 3;
  static const int _maximumRecordings = 5;

  bool _isLoadingInitialStatus = true;
  String? _statusLoadError;
  int _statusLoadGeneration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadSavedProfileStatus();
      }
    });
  }

  @override
  void didUpdateWidget(covariant VoiceEnrollmentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enrollmentService != widget.enrollmentService) {
      _isLoadingInitialStatus = true;
      _loadSavedProfileStatus();
    }
  }

  @override
  void dispose() {
    // Invalidate any status request that is still awaiting the native bridge.
    _statusLoadGeneration++;
    super.dispose();
  }

  Future<void> _loadSavedProfileStatus() async {
    final generation = ++_statusLoadGeneration;
    final service = widget.enrollmentService;

    if (mounted) {
      setState(() => _isLoadingInitialStatus = true);
    }

    try {
      // initialize() subscribes to native enrollment events. Refresh explicitly
      // so the saved-profile flag comes from native encrypted-storage status.
      await service.initialize();
      if (!mounted || generation != _statusLoadGeneration) return;

      await service.refreshStatus();
      if (!mounted || generation != _statusLoadGeneration) return;
      setState(() => _statusLoadError = null);
    } catch (error) {
      // Keep the screen usable, but never imply that a profile is absent when
      // the native status could not be read.
      debugPrint('Voice enrollment status load failed: $error');
      if (mounted && generation == _statusLoadGeneration) {
        setState(() {
          _statusLoadError =
          'Could not verify the saved voice profile. Refresh to try again.';
        });
      }
    } finally {
      if (mounted && generation == _statusLoadGeneration) {
        setState(() => _isLoadingInitialStatus = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.enrollmentService,
      builder: (context, _) {
        final service = widget.enrollmentService;
        final enrollment = service.state;
        final busy = service.isBusy;
        // Enforce the same 3–5 sample policy at the presentation layer. The
        // service and native Android layer must enforce it independently too.
        final minimum = enrollment.minimumRecordings
            .clamp(_minimumRecordings, _maximumRecordings)
            .toInt();
        final maximum = enrollment.maximumRecordings
            .clamp(minimum, _maximumRecordings)
            .toInt();
        final count = enrollment.completedRecordings.clamp(0, maximum).toInt();
        final progress = (count / maximum).clamp(0.0, 1.0).toDouble();

        final isCompleted =
            enrollment.status == VoiceEnrollmentStatus.completed;
        final isCapturingFlow =
            enrollment.status == VoiceEnrollmentStatus.ready ||
                enrollment.status == VoiceEnrollmentStatus.recording ||
                enrollment.status == VoiceEnrollmentStatus.processing;
        // Only the native saved-profile flag proves persistence. A completed
        // UI/session status alone must not be presented as a saved profile.
        final hasSavedProfile = enrollment.hasEnrolledProfile;
        // Keep the existing saved profile visible in the status message while
        // a replacement enrollment is in progress.
        final isEnrolled = hasSavedProfile && !isCapturingFlow;
        final canCapture = enrollment.canCaptureMore &&
            count < maximum &&
            !busy;
        final canComplete = enrollment.canComplete &&
            count >= minimum &&
            count <= maximum &&
            !busy;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Voice Enrollment'),
            actions: [
              IconButton(
                tooltip: 'Refresh status',
                onPressed: busy ? null : service.refreshStatus,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: _isLoadingInitialStatus && !isEnrolled
                ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text('Checking saved voice profile...'),
                  ],
                ),
              ),
            )
                : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _buildIntroduction(context),
                const SizedBox(height: 20),
                _buildStatusCard(
                  context,
                  status: enrollment.status.name,
                  message: isEnrolled
                      ? 'Your encrypted speaker profile is saved on this device. '
                      'You do not need to enroll again.'
                      : hasSavedProfile && isCapturingFlow
                      ? 'Your previous encrypted voice profile is still saved '
                      'while the new samples are being recorded.'
                      : _statusLoadError ?? enrollment.message,
                  isEnrolled: isEnrolled,
                ),
                if (isEnrolled) ...[
                  const SizedBox(height: 18),
                  _buildSavedProfileCard(context),
                  const SizedBox(height: 22),
                  _buildEnrolledActions(
                    context,
                    busy: busy,
                    onDelete: () => _deleteProfile(context),
                    onStartAgain: () => _startEnrollment(
                      context,
                      confirmReplacement: true,
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 18),
                  _buildProgressCard(
                    context,
                    count: count,
                    minimum: minimum,
                    maximum: maximum,
                    progress: progress,
                    busy: busy,
                  ),
                  const SizedBox(height: 18),
                  _buildRecordingInstructions(context),
                  const SizedBox(height: 22),
                  _buildEnrollmentActions(
                    context,
                    busy: busy || _isLoadingInitialStatus,
                    canCapture: canCapture,
                    canComplete: canComplete,
                    count: count,
                    onStart: () => _startEnrollment(context),
                    onCapture: () => _captureSample(context),
                    onComplete: () => _completeEnrollment(context),
                    onCancel: () => _cancelEnrollment(context),
                  ),
                ],
                if (_statusLoadError != null) ...[
                  const SizedBox(height: 16),
                  _buildErrorCard(context, _statusLoadError!),
                ],
                if (service.lastError?.trim().isNotEmpty == true) ...[
                  const SizedBox(height: 16),
                  _buildErrorCard(context, service.lastError!.trim()),
                ],
                const SizedBox(height: 18),
                _buildPrivacyNote(context),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildIntroduction(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.record_voice_over_rounded,
          size: 42,
          color: theme.colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          'Enroll your voice',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Record 3 to 5 short samples so Kutty can create a local voice profile '
              'for speaker verification. You can save after the third sample.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusCard(
      BuildContext context, {
        required String status,
        required String? message,
        required bool isEnrolled,
      }) {
    final theme = Theme.of(context);
    final color = isEnrolled
        ? Colors.green
        : status == 'failed'
        ? theme.colorScheme.error
        : theme.colorScheme.primary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.12),
              child: Icon(
                isEnrolled
                    ? Icons.verified_user_rounded
                    : status == 'failed'
                    ? Icons.error_outline_rounded
                    : Icons.mic_none_rounded,
                color: color,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isEnrolled
                        ? 'Voice profile saved'
                        : status == 'completed'
                        ? 'Enrollment completed; checking saved profile'
                        : _humanize(status),
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    message ??
                        (isEnrolled
                            ? 'Your voice profile is stored on this device.'
                            : 'Complete the recordings to create your profile.'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedProfileCard(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.verified_user_rounded,
              size: 30,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Saved voice profile found',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Kutty can use this profile for local speaker verification. '
                        'Your saved profile is retained when you leave this screen '
                        'or reopen the app.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressCard(
      BuildContext context, {
        required int count,
        required int minimum,
        required int maximum,
        required double progress,
        required bool busy,
      }) {
    final theme = Theme.of(context);
    final safeMaximum = maximum < 1 ? _maximumRecordings : maximum;
    final safeMinimum = minimum < 1 ? _minimumRecordings : minimum;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Recording progress',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '$count / $safeMaximum',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            LinearProgressIndicator(
              value: progress,
              minHeight: 9,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 12),
            Row(
              children: List.generate(
                safeMaximum,
                    (index) {
                  final sampleNumber = index + 1;
                  final isRecorded = sampleNumber <= count;
                  final isRequired = sampleNumber <= safeMinimum;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: index == safeMaximum - 1 ? 0 : 6,
                      ),
                      child: Column(
                        children: [
                          Icon(
                            isRecorded
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 21,
                            color: isRecorded
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Sample $sampleNumber',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isRecorded
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                              fontWeight: isRequired
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(
              count >= safeMinimum
                  ? 'Minimum reached. You can save your voice profile now.'
                  : '${safeMinimum - count} more recording(s) required before you can save.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: count >= safeMinimum
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
                fontWeight: count >= safeMinimum ? FontWeight.w600 : null,
              ),
            ),
            if (count >= safeMinimum && count < safeMaximum) ...[
              const SizedBox(height: 6),
              Text(
                'You may record up to ${safeMaximum - count} additional sample(s), '
                    'but this is optional.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (count >= safeMaximum) ...[
              const SizedBox(height: 6),
              Text(
                'Maximum reached. Save your profile to continue.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            if (busy) ...[
              const SizedBox(height: 14),
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              Text(
                widget.enrollmentService.state.status ==
                    VoiceEnrollmentStatus.processing
                    ? 'Combining the recorded samples and saving your encrypted speaker profile...'
                    : widget.enrollmentService.state.status ==
                    VoiceEnrollmentStatus.recording
                    ? 'Recording your voice. Please speak naturally and keep the phone steady...'
                    : 'Processing the voice sample. Please wait...',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRecordingInstructions(BuildContext context) {
    final theme = Theme.of(context);
    final instructions = [
      'Move to a quiet place and allow microphone access.',
      'Keep the phone at a comfortable speaking distance.',
      'Speak naturally and use your normal voice.',
      'Record each sample separately; avoid background speech.',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Before recording',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < instructions.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${i + 1}. ',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        instructions[i],
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEnrollmentActions(
      BuildContext context, {
        required bool busy,
        required bool canCapture,
        required bool canComplete,
        required int count,
        required VoidCallback onStart,
        required VoidCallback onCapture,
        required VoidCallback onComplete,
        required VoidCallback onCancel,
      }) {
    final isIdle = widget.enrollmentService.state.status ==
        VoiceEnrollmentStatus.idle ||
        widget.enrollmentService.state.status ==
            VoiceEnrollmentStatus.cancelled ||
        widget.enrollmentService.state.status ==
            VoiceEnrollmentStatus.failed;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isIdle)
          FilledButton.icon(
            onPressed: busy ? null : onStart,
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('Start enrollment'),
          )
        else ...[
          FilledButton.icon(
            onPressed: canCapture ? onCapture : null,
            icon: const Icon(Icons.fiber_manual_record_rounded),
            label: Text(count == 0 ? 'Record first sample' : 'Record next sample'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: canComplete ? onComplete : null,
            icon: const Icon(Icons.check_circle_outline_rounded),
            label: const Text('Confirm and save voice profile'),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: busy ? null : onCancel,
            icon: const Icon(Icons.close_rounded),
            label: const Text('Cancel enrollment'),
          ),
        ],
      ],
    );
  }

  Widget _buildEnrolledActions(
      BuildContext context, {
        required bool busy,
        required VoidCallback onDelete,
        required VoidCallback onStartAgain,
      }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: busy ? null : onStartAgain,
          icon: const Icon(Icons.replay_rounded),
          label: const Text('Record voice profile again'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: busy ? null : onDelete,
          icon: const Icon(Icons.delete_outline_rounded),
          label: const Text('Delete saved voice profile'),
        ),
      ],
    );
  }

  Widget _buildErrorCard(BuildContext context, String message) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              color: theme.colorScheme.onErrorContainer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyNote(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.lock_outline_rounded,
          size: 18,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            'Voice samples are processed by the native enrollment workflow. '
                'The intended design stores an encrypted voice profile locally '
                'and does not retain the raw recordings.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _startEnrollment(
      BuildContext context, {
        bool confirmReplacement = false,
      }) async {
    if (widget.enrollmentService.isBusy) return;

    if (confirmReplacement) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Record your voice again?'),
          content: const Text(
            'Kutty will collect 3 to 5 new voice samples. Your current saved '
                'voice profile will be kept while you record and will be replaced '
                'only after the new enrollment is completed successfully.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Keep current profile'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Start re-enrollment'),
            ),
          ],
        ),
      );

      if (confirmed != true || !mounted) return;
    }

    try {
      final success = await widget.enrollmentService.startEnrollment(
        minimumRecordings: _minimumRecordings,
        maximumRecordings: _maximumRecordings,
      );

      if (!mounted) return;
      _showResult(
        context,
        success
            ? 'Enrollment started. Record at least 3 and no more than 5 samples.'
            : _serviceError('Could not start enrollment.'),
      );
    } catch (error, stackTrace) {
      debugPrint('Starting voice enrollment failed: $error\n$stackTrace');
      if (mounted) {
        _showResult(context, 'Could not start enrollment. Please try again.');
      }
    }
  }

  Future<void> _captureSample(BuildContext context) async {
    if (widget.enrollmentService.isBusy) return;

    try {
      final success = await widget.enrollmentService.captureSample();
      if (!mounted) return;
      _showResult(
        context,
        success
            ? 'Voice sample captured.'
            : _serviceError('Voice sample could not be captured.'),
      );
    } catch (error, stackTrace) {
      debugPrint('Capturing voice sample failed: $error\n$stackTrace');
      if (mounted) {
        _showResult(context, 'Voice sample could not be captured. Please try again.');
      }
    }
  }

  Future<void> _completeEnrollment(BuildContext context) async {
    if (widget.enrollmentService.isBusy) return;

    try {
      final success = await widget.enrollmentService.completeEnrollment();
      if (!mounted) return;
      _showResult(
        context,
        success
            ? 'Your voice profile has been saved.'
            : _serviceError('Voice enrollment could not be completed.'),
      );
    } catch (error, stackTrace) {
      debugPrint('Completing voice enrollment failed: $error\n$stackTrace');
      if (mounted) {
        _showResult(context, 'Voice enrollment could not be completed. Please try again.');
      }
    }
  }

  Future<void> _cancelEnrollment(BuildContext context) async {
    if (widget.enrollmentService.isBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel enrollment?'),
        content: const Text(
          'The recordings collected in this enrollment session will not be used to complete the profile.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Continue enrollment'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Cancel enrollment'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final success = await widget.enrollmentService.cancelEnrollment();
      if (!mounted) return;
      _showResult(
        context,
        success
            ? 'Enrollment cancelled.'
            : _serviceError('Could not cancel enrollment.'),
      );
    } catch (error, stackTrace) {
      debugPrint('Cancelling voice enrollment failed: $error\n$stackTrace');
      if (mounted) {
        _showResult(context, 'Could not cancel enrollment. Please try again.');
      }
    }
  }

  Future<void> _deleteProfile(BuildContext context) async {
    if (widget.enrollmentService.isBusy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete voice profile?'),
        content: const Text(
          'This deletes the saved local speaker profile. It does not delete your app settings or other data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep profile'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete profile'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final success = await widget.enrollmentService.deleteVoiceProfile();
      if (!mounted) return;
      _showResult(
        context,
        success
            ? 'Voice profile deleted.'
            : _serviceError('Could not delete voice profile.'),
      );
    } catch (error, stackTrace) {
      debugPrint('Deleting voice profile failed: $error\n$stackTrace');
      if (mounted) {
        _showResult(context, 'Could not delete voice profile. Please try again.');
      }
    }
  }

  String _serviceError(String fallback) {
    final error = widget.enrollmentService.lastError?.trim();
    return error == null || error.isEmpty ? fallback : error;
  }

  void _showResult(BuildContext context, String message) {
    if (!mounted) return;
    final safeMessage = message.trim().isEmpty
        ? 'The operation could not be completed.'
        : message.trim();

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(safeMessage)));
  }

  String _humanize(String value) {
    if (value.isEmpty) return 'Enrollment status';
    final words = value
        .replaceAllMapped(
      RegExp(r'([a-z])([A-Z])'),
          (match) => '${match[1]} ${match[2]}',
    )
        .replaceAll('_', ' ')
        .split(' ');
    return words
        .map((word) => word.isEmpty
        ? word
        : '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }
}