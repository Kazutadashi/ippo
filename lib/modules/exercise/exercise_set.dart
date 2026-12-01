// SPDX-License-Identifier: GPL-3.0-or-later

/// One set of one exercise.
library;

import '../../core/clock_time.dart';
import '../../core/dates.dart';
import '../../core/events/things.dart';
import 'exercise.dart';

/// A set. Created by `set_recorded`; see "Module: exercise" in
/// `docs/data-format.md`.
class ExerciseSet {
  /// Creates a set.
  const ExerciseSet({
    required this.id,
    required this.exerciseId,
    required this.date,
    required this.setNumber,
    required this.value,
    required this.measuredIn,
    required this.time,
    required this.weightKg,
    required this.repsInReserve,
    required this.note,
    required this.isDeleted,
    required this.loggedAtUtc,
  });

  /// Reads a set from its collected events. Returns null if the data is
  /// not a valid set.
  static ExerciseSet? fromRecord(ThingRecord record) {
    final fields = record.fields;
    final exerciseId = fields['exercise_id'];
    final date = fields['date'];
    final setNumber = fields['set_number'];
    // A set holds reps or seconds: its own unit, which stays right even
    // if the exercise's unit is changed later.
    final value = fields['reps'] ?? fields['seconds'];
    final measuredIn = fields['reps'] != null
        ? MeasuredIn.reps
        : MeasuredIn.seconds;
    if (exerciseId is! String || date is! String || !isValidDate(date)) {
      return null;
    }
    if (setNumber is! int || value is! int || value < 0) {
      return null;
    }

    final weightKg = fields['weight_kg'];
    final repsInReserve = fields['reps_in_reserve'];
    final note = fields['note'];
    return ExerciseSet(
      id: record.id,
      exerciseId: exerciseId,
      date: date,
      setNumber: setNumber,
      value: value,
      measuredIn: measuredIn,
      time: ClockTime.tryParse(fields['time']),
      // Optional fields with the wrong type are treated as missing.
      weightKg: weightKg is num && weightKg >= 0 ? weightKg.toDouble() : null,
      repsInReserve: repsInReserve is int && repsInReserve >= 0
          ? repsInReserve
          : null,
      note: note is String ? note : null,
      isDeleted: record.isDeleted,
      loggedAtUtc: record.createdAtUtc,
    );
  }

  /// The set's id.
  final String id;

  /// The exercise done.
  final String exerciseId;

  /// The day of the workout, `YYYY-MM-DD`.
  final String date;

  /// 1 for the first set of this exercise that day, 2 for the next, ...
  final int setNumber;

  /// Reps done, or seconds held: see [measuredIn].
  final int value;

  /// Whether [value] is reps or seconds, as stored with the set.
  final MeasuredIn measuredIn;

  /// When the set was done on the clock, if the user typed it in. Null
  /// means "when it was logged" (see [doneAt]).
  final ClockTime? time;

  /// When the set was done, as shown: [time] if typed in, else the
  /// local time it was logged.
  ClockTime get doneAt {
    final logged = loggedAtUtc.toLocal();
    return time ?? ClockTime(logged.hour, logged.minute);
  }

  /// Added weight in kilograms, or null for body weight only.
  final double? weightKg;

  /// How many more reps could have been done, if recorded.
  final int? repsInReserve;

  /// A note, if any.
  final String? note;

  /// Whether the set was deleted.
  final bool isDeleted;

  /// When the set was logged, in UTC.
  final DateTime loggedAtUtc;
}
