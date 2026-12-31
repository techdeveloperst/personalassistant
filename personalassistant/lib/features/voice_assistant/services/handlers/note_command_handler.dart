import '../../../organizer/models/note_model.dart';
import '../../../organizer/services/notes_service.dart';
import '../command_execution_service.dart';

/// Creates and reads local notes. Update/delete require a note ID.
class NoteCommandHandler implements CommandActionHandler {
  NoteCommandHandler({required NotesService notes}) : _notes = notes;
  final NotesService _notes;

  @override
  Future<CommandExecutionResult> execute(CommandExecutionContext context) async {
    final operation = (context.arguments['operation'] ??
            context.arguments['intent'] ??
            'create').toString().toLowerCase();
    final userId = context.userId.toString();
    try {
      if (operation == 'read' || operation == 'list' || operation == 'search') {
        final all = await _notes.getNotes(userId: userId);
        final query = (context.arguments['query'] ?? '').toString().toLowerCase();
        final selected = query.isEmpty
            ? all
            : all.where((n) =>
                n.title.toLowerCase().contains(query) ||
                n.content.toLowerCase().contains(query)).toList();
        return CommandExecutionResult.success(
          actionId: context.actionId,
          executionId: context.executionId,
          message: selected.isEmpty
              ? 'You do not have any matching notes.'
              : selected.map((n) => '${n.title}: ${n.content}').join('\n'),
          data: {'notes': selected.map((n) => n.toJson()).toList()},
        );
      }
      if (operation == 'delete') {
        final id = (context.arguments['noteId'] ?? context.arguments['note_id'] ?? '').toString();
        if (id.isEmpty) return _invalid(context, 'Please provide the note ID.');
        await _notes.deleteNote(userId: userId, noteId: id);
        return CommandExecutionResult.success(
          actionId: context.actionId, executionId: context.executionId,
          message: 'Note deleted.', data: {'noteId': id},
        );
      }
      final title = (context.arguments['title'] ?? '').toString().trim();
      final content = (context.arguments['content'] ?? context.arguments['text'] ?? '').toString().trim();
      if (title.isEmpty && content.isEmpty) {
        return _invalid(context, 'Please tell me what to save in the note.');
      }
      final now = DateTime.now();
      final note = NoteModel(
        id: 'note_${context.executionId}',
        userId: userId,
        title: title,
        content: content,
        createdAt: now,
        updatedAt: now,
      );
      await _notes.insertNote(note);
      return CommandExecutionResult.success(
        actionId: context.actionId,
        executionId: context.executionId,
        message: 'Note saved.',
        data: {'noteId': note.id},
      );
    } catch (e) {
      return CommandExecutionResult.failure(
        status: CommandExecutionStatus.failed,
        message: 'Unable to complete the note operation: $e',
        actionId: context.actionId,
        errorCode: 'NOTE_OPERATION_FAILED',
      );
    }
  }

  CommandExecutionResult _invalid(CommandExecutionContext c, String message) =>
      CommandExecutionResult.failure(
        status: CommandExecutionStatus.invalidInput,
        message: message,
        actionId: c.actionId,
        errorCode: 'INVALID_NOTE_ARGUMENTS',
      );
}
