/// Compatibility export for the canonical Kutty command engine.
///
/// The single source of truth is:
/// `features/voice_assistant/services/command_engine.dart`
///
/// Keep this file while older imports are being migrated. Do not add another
/// CommandEngine implementation here; doing so can create conflicting command
/// processing and confirmation flows.
export '../services/command_engine.dart';
