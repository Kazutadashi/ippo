// SPDX-License-Identifier: GPL-3.0-or-later

/// Deleting an exercise, with Undo, the same from every screen.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/save_or_show_error.dart';
import '../../../core/undo_message.dart';
import '../exercise.dart';
import '../exercise_actions.dart';

/// Deletes [exercise] and offers Undo. Returns whether it was deleted.
///
/// Only the exercise goes: its sets and goals stay in the data, so they
/// can still be charted and analyzed (see "Module: exercise" in
/// `docs/data-format.md`).
Future<bool> deleteExerciseWithUndo(
  BuildContext context,
  AppState appState,
  Exercise exercise,
) async {
  final actions = ExerciseActions(appState);
  final messenger = ScaffoldMessenger.of(context);
  final deleted = await saveOrShowError(
    context,
    () => actions.deleteExercise(exercise.id),
  );
  if (deleted) {
    showUndoMessage(
      messenger,
      message: 'Deleted ${exercise.name}.',
      onUndo: () => actions.restoreExercise(exercise.id),
    );
  }
  return deleted;
}
