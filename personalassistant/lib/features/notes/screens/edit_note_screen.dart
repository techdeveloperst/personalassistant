import 'package:flutter/material.dart';

import '../models/note_model.dart';
import 'add_note_screen.dart';

/// Dedicated edit route for an existing Kutty note.
///
/// The actual form and save logic are intentionally shared with
/// [AddNoteScreen]. This prevents the add and edit flows from drifting apart:
/// validation, privacy rules, checklist editing, reminders, and provider
/// persistence are all handled by the same implementation.
///
/// The caller receives `true` from Navigator when the note was updated, or
/// `null`/`false` when the user leaves without saving.
class EditNoteScreen extends StatelessWidget {
  const EditNoteScreen({
    super.key,
    required this.note,
  });

  final NoteModel note;

  @override
  Widget build(BuildContext context) {
    if (note.isDeleted) {
      return const _CannotEditDeletedNoteScreen();
    }

    return AddNoteScreen(note: note);
  }
}

class _CannotEditDeletedNoteScreen extends StatelessWidget {
  const _CannotEditDeletedNoteScreen();

  static const Color _background = Color(0xFFF7F6FC);
  static const Color _primary = Color(0xFF7254D8);
  static const Color _text = Color(0xFF25213A);
  static const Color _muted = Color(0xFF89869A);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Go back',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: _text,
          ),
        ),
        title: const Text(
          'Edit Note',
          style: TextStyle(
            color: _text,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: _primary.withValues(alpha: 0.10),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.delete_outline_rounded,
                  color: _primary,
                  size: 36,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'This note is in Trash',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _text,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Restore the note before editing it.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _muted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primary,
                    side: const BorderSide(color: _primary),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  child: const Text('Go Back'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
