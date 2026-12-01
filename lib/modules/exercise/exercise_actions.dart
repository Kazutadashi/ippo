// SPDX-License-Identifier: GPL-3.0-or-later

/// Saving changes in the exercise module, as events.
///
/// Every change the exercise screens make goes through this class, so
/// the event types and fields written are all in one place. They follow
/// `docs/data-format.md`, section "Module: exercise".
library;

import '../../core/app_state.dart';
import '../../core/events/event.dart';
import '../../core/number_input.dart';
import 'exercise.dart';
import 'exercise_goal.dart';
import 'exercise_log.dart';
import 'exercise_set.dart';
import 'step_count.dart';

/// One row of the log screen: a set as the user left it. [existing] is
/// the saved set it shows, or null for a new row. A null [value] means
/// the row was left empty: a new row is then skipped, and a saved set is
/// deleted.
typedef SetRow = ({ExerciseSet? existing, int? value, double? weightKg});

/// Writes the exercise module's events through [appState].
///
/// Every method throws `DataFolderException` if the event cannot be
/// saved; nothing more is saved then.
class ExerciseActions {
  /// Creates the actions for [appState].
  ExerciseActions(this.appState);

  /// The app state that writes the events.
  final AppState appState;

  /// Creates an exercise. Returns the event, whose id is the exercise's.
  Future<Event> createExercise({
    required String name,
    required MeasuredIn measuredIn,
    String? description,
  }) {
    final trimmed = description?.trim() ?? '';
    return _write('exercise_created', {
      'name': name.trim(),
      'measured_in': measuredIn.name,
      if (trimmed.isNotEmpty) 'description': trimmed,
    });
  }

  /// Changes an exercise's name, unit and description. An empty
  /// [description] removes it.
  ///
  /// Only what changed is written. Returns null if nothing changed
  /// (nothing is written then). Changing the unit never changes past
  /// sets: each set keeps the unit it was saved in.
  Future<Event?> changeExercise(
    Exercise exercise, {
    required String name,
    required MeasuredIn measuredIn,
    required String description,
  }) async {
    final newDescription = description.trim().isEmpty
        ? null
        : description.trim();
    final changes = <String, Object?>{
      if (name.trim() != exercise.name) 'name': name.trim(),
      if (measuredIn != exercise.measuredIn) 'measured_in': measuredIn.name,
      if (newDescription != exercise.description) 'description': newDescription,
    };
    if (changes.isEmpty) {
      return null;
    }
    return _write('exercise_changed', {
      'target_id': exercise.id,
      'changes': changes,
    });
  }

  /// Deletes an exercise. Its past sets stay.
  Future<Event> deleteExercise(String exerciseId) =>
      _write('exercise_deleted', {'target_id': exerciseId});

  /// Undoes [deleteExercise].
  Future<Event> restoreExercise(String exerciseId) =>
      _write('exercise_restored', {'target_id': exerciseId});

  /// Sets the goal of [exerciseId] from [date] on; a null [goal] removes
  /// it. Days before [date] keep the goal they had.
  Future<Event> setGoal({
    required String exerciseId,
    required String date,
    required ExerciseGoal? goal,
  }) {
    return _write('goal_recorded', {
      'exercise_id': exerciseId,
      'date': date,
      ...?goal?.toJson(),
    });
  }

  /// Records one set of [exercise] on [date], in the exercise's unit.
  ///
  /// [value] is reps or seconds. [setNumber] counts the sets of this
  /// exercise on this day, from 1. [weightKg] is added weight, if any.
  Future<Event> recordSet({
    required String date,
    required Exercise exercise,
    required int setNumber,
    required int value,
    double? weightKg,
  }) {
    return _write('set_recorded', {
      'exercise_id': exercise.id,
      'date': date,
      'set_number': setNumber,
      _valueField(exercise.measuredIn): value,
      if (weightKg != null) 'weight_kg': jsonNumber(weightKg),
    });
  }

  /// Records [setCount] sets of [value] reps (or seconds) of [exercise]
  /// on [date], numbered after the sets already logged that day.
  ///
  /// [log] must be the current exercise log, used to count those sets.
  Future<void> recordSets({
    required String date,
    required Exercise exercise,
    required int value,
    required int setCount,
    required ExerciseLog log,
  }) async {
    final setsSoFar = log.setsOn(date, exercise.id).length;
    for (var count = 1; count <= setCount; count++) {
      await recordSet(
        date: date,
        exercise: exercise,
        setNumber: setsSoFar + count,
        value: value,
      );
    }
  }

  /// Saves the day's sets of [exercise] on [date] as the log screen
  /// shows them in [rows], writing only what changed:
  ///
  /// - a saved set whose numbers changed gets `set_changed`;
  /// - a saved set left empty, or removed from [rows], gets
  ///   `set_deleted`;
  /// - a new row with a value gets `set_recorded`, numbered after the
  ///   day's highest set number so far.
  ///
  /// [savedSets] are the day's sets when the screen opened. Returns how
  /// many events were written.
  Future<int> saveDay({
    required Exercise exercise,
    required String date,
    required List<ExerciseSet> savedSets,
    required List<SetRow> rows,
  }) async {
    var written = 0;
    final keptIds = {
      for (final row in rows)
        if (row.existing != null && row.value != null) row.existing!.id,
    };
    for (final set in savedSets) {
      if (!keptIds.contains(set.id)) {
        await deleteSet(set.id);
        written++;
      }
    }
    var nextNumber = savedSets.fold(
      1,
      (next, set) => set.setNumber >= next ? set.setNumber + 1 : next,
    );
    for (final row in rows) {
      final existing = row.existing;
      final value = row.value;
      if (value == null) {
        continue;
      }
      if (existing == null) {
        await recordSet(
          date: date,
          exercise: exercise,
          setNumber: nextNumber,
          value: value,
          weightKg: row.weightKg,
        );
        nextNumber++;
        written++;
      } else if (existing.value != value || existing.weightKg != row.weightKg) {
        await changeSet(existing, value: value, weightKg: row.weightKg);
        written++;
      }
    }
    return written;
  }

  /// Changes the value and weight of a set, in the set's own unit. A
  /// null [weightKg] clears the weight. Other fields are left as they
  /// are.
  Future<Event> changeSet(
    ExerciseSet set, {
    required int value,
    required double? weightKg,
  }) {
    return _write('set_changed', {
      'target_id': set.id,
      'changes': {
        _valueField(set.measuredIn): value,
        'weight_kg': weightKg == null ? null : jsonNumber(weightKg),
      },
    });
  }

  /// Deletes a set.
  Future<Event> deleteSet(String setId) =>
      _write('set_deleted', {'target_id': setId});

  /// Undoes [deleteSet].
  Future<Event> restoreSet(String setId) =>
      _write('set_restored', {'target_id': setId});

  /// Saves the steps walked on [date]: a new count, or a change to the
  /// day's count if there is one ([existing]), so a day has one count.
  Future<Event> saveSteps({
    required String date,
    required int steps,
    required StepCount? existing,
  }) {
    if (existing == null) {
      return _write('steps_recorded', {'date': date, 'steps': steps});
    }
    return _write('steps_changed', {
      'target_id': existing.id,
      'changes': {'steps': steps},
    });
  }

  Future<Event> _write(String type, Map<String, Object?> data) {
    return appState.writeEvent(
      module: exerciseModuleName,
      type: type,
      data: data,
    );
  }
}

/// The field a set's value is stored in: `reps` or `seconds`.
String _valueField(MeasuredIn measuredIn) =>
    measuredIn == MeasuredIn.reps ? 'reps' : 'seconds';
