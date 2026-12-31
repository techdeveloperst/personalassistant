import 'package:flutter/material.dart';

import '../models/custom_command_model.dart';
import 'add_command_screen.dart';

/// Screen for editing an existing custom command.
///
/// The shared [AddCommandScreen] owns the command form and handles:
/// - Loading the existing command values.
/// - Validating the command name, trigger phrases, action and arguments.
/// - Preserving existing command metadata during an update.
/// - Applying risk and confirmation requirements.
/// - Saving the changes through [CustomCommandsProvider].
///
/// Keeping this screen as a wrapper avoids maintaining separate add and edit
/// forms that could drift apart.
class EditCommandScreen extends StatelessWidget {
  /// The command whose details should be edited.
  final CustomCommandModel command;

  const EditCommandScreen({
    super.key,
    required this.command,
  });

  @override
  Widget build(BuildContext context) {
    return AddCommandScreen(
      command: command,
    );
  }
}
