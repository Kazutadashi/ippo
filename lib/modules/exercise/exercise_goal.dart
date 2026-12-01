// SPDX-License-Identifier: GPL-3.0-or-later

/// An exercise's goal: how many sets of how many reps (or seconds), and
/// which days of the week it is planned for (possibly none).
library;

import 'exercise.dart';
import 'exercise_set.dart';

/// The most sets a goal can ask for. Far more than anyone plans; it only
/// stops typing mistakes such as 300 sets.
const int maximumGoalSets = 50;

/// A goal such as "Saturdays, 3 sets of 20 reps" or "Mon, Wed, Fri,
/// 3 sets of 60 seconds".
///
/// Stored by `goal_recorded`, from a day on; see "Module: exercise" in
/// `docs/data-format.md`. The goal is a plan, never a judgment: whether
/// a day met it is worked out from the sets when shown, and never stored.
class ExerciseGoal {
  /// Creates a goal. [days] are ISO 8601 weekday numbers, 1 for Monday
  /// to 7 for Sunday (the same numbers as Dart's `DateTime.weekday`).
  ExerciseGoal({
    required Iterable<int> days,
    required this.sets,
    required this.value,
    required this.measuredIn,
  }) : days = (days.toSet().toList()..sort());

  /// Reads the goal in a `goal_recorded` event's [json] data. Returns
  /// null if it is not a valid goal. (Whether it removes the goal, with
  /// no `sets`, is checked before.) Missing `days` means no day.
  ///
  /// The reps or seconds are read from `reps` or `seconds`, whichever is
  /// present: the goal keeps its own unit, even if the exercise's unit
  /// is changed later.
  static ExerciseGoal? fromJson(Map<String, Object?> json) {
    final days = json['days'] ?? const <int>[];
    final sets = json['sets'];
    final value = json['reps'] ?? json['seconds'];
    if (days is! List || sets is! int || value is! int) {
      return null;
    }
    final isEachDayValid = days.every(
      (day) => day is int && day >= 1 && day <= 7,
    );
    if (!isEachDayValid || sets < 1 || sets > maximumGoalSets || value < 1) {
      return null;
    }
    return ExerciseGoal(
      days: days.cast<int>(),
      sets: sets,
      value: value,
      measuredIn: json['reps'] != null ? MeasuredIn.reps : MeasuredIn.seconds,
    );
  }

  /// The days of the week the goal is planned for, 1 (Monday) to 7
  /// (Sunday), in order, each once. Empty: planned on no day; the goal
  /// still says how much a session is.
  final List<int> days;

  /// How many sets to do.
  final int sets;

  /// The reps (or seconds) of each set: see [measuredIn].
  final int value;

  /// Whether [value] is reps or seconds.
  final MeasuredIn measuredIn;

  /// The goal's fields as stored in `goal_recorded`.
  Map<String, Object> toJson() => {
    'days': days,
    'sets': sets,
    goalValueField(measuredIn): value,
  };

  /// Whether the goal is planned for [day].
  bool isPlannedOn(DateTime day) => days.contains(day.weekday);

  /// How many of [daySets] reached the goal's reps (or seconds). Only
  /// these count toward the goal: two sets of 30 are not three of 20.
  /// Sets in another unit (from before the exercise's unit changed)
  /// never count.
  int setsReached(List<ExerciseSet> daySets) => daySets
      .where((set) => set.measuredIn == measuredIn && set.value >= value)
      .length;

  /// The goal in short, such as `3 × 20 reps` or `3 × 60 s`.
  String describe() => '$sets × $value ${measuredIn.unit}';

  /// The days in short: `Every day`, `Weekdays`, `Weekends`, the day
  /// names, such as `Mon` or `Mon, Wed, Fri`, or empty for no day.
  String describeDays() {
    if (days.isEmpty) {
      return '';
    }
    if (days.length == 7) {
      return 'Every day';
    }
    if (_sameDays(const [1, 2, 3, 4, 5])) {
      return 'Weekdays';
    }
    if (_sameDays(const [6, 7])) {
      return 'Weekends';
    }
    return days.map((day) => shortWeekdayNames[day - 1]).join(', ');
  }

  bool _sameDays(List<int> other) =>
      days.length == other.length &&
      days.indexed.every((pair) => pair.$2 == other[pair.$1]);

  @override
  bool operator ==(Object other) =>
      other is ExerciseGoal &&
      other.sets == sets &&
      other.value == value &&
      other.measuredIn == measuredIn &&
      other.days.join(',') == days.join(',');

  @override
  int get hashCode => Object.hash(sets, value, measuredIn, days.join(','));
}

/// One `goal_recorded` event: the goal of an exercise from [date] on.
class GoalRecord {
  /// Creates the record.
  const GoalRecord({
    required this.exerciseId,
    required this.date,
    required this.goal,
  });

  /// The exercise.
  final String exerciseId;

  /// The first day it applies to, `YYYY-MM-DD`.
  final String date;

  /// The goal, or null if the goal was removed from this day on.
  final ExerciseGoal? goal;
}

/// The weekdays in short, Monday first, as ISO 8601 numbers them.
const List<String> shortWeekdayNames = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// The field of a goal that holds each set's value: `reps` or `seconds`,
/// like a set's own field, so the unit is in the name.
String goalValueField(MeasuredIn measuredIn) =>
    measuredIn == MeasuredIn.reps ? 'reps' : 'seconds';
