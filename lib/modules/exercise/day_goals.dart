// SPDX-License-Identifier: GPL-3.0-or-later

/// The exercise module's part of a full day: how much exercise counts,
/// and the steps goal. Both apply from a day on; see `day_goal_recorded`
/// and `steps_goal_recorded` in `docs/data-format.md`.
library;

import '../../core/dates.dart';

/// What exercise counts as done for a full day.
enum ExerciseDayRule {
  /// Every set planned for the day, at the goal's reps or seconds.
  allPlanned('all_planned'),

  /// At least a number of sets of any exercise, such as 1 for "no zero
  /// days".
  atLeast('at_least');

  const ExerciseDayRule(this.jsonName);

  /// The rule's name in event files. Never change it.
  final String jsonName;

  /// The rule named [name] in an event, or null for none or unknown.
  static ExerciseDayRule? fromJson(Object? name) {
    for (final rule in values) {
      if (rule.jsonName == name) {
        return rule;
      }
    }
    return null;
  }
}

/// The most sets a day an "at least" rule can ask for: only stops
/// typing mistakes.
const int maximumDaySets = 500;

/// How much exercise counts for a full day, from [date] on. Recorded by
/// `day_goal_recorded`.
class ExerciseDayGoal {
  /// Creates a goal.
  const ExerciseDayGoal({required this.date, this.rule, this.sets});

  /// Reads one from a `day_goal_recorded` event's [data]; null if it is
  /// not valid.
  static ExerciseDayGoal? fromJson(Map<String, Object?> data) {
    final date = data['date'];
    if (date is! String || !isValidDate(date)) {
      return null;
    }
    final name = data['rule'];
    final rule = ExerciseDayRule.fromJson(name);
    if (name != null && rule == null) {
      return null;
    }
    final sets = data['sets'];
    if (rule == ExerciseDayRule.atLeast &&
        (sets is! int || sets < 1 || sets > maximumDaySets)) {
      return null;
    }
    return ExerciseDayGoal(
      date: date,
      rule: rule,
      sets: rule == ExerciseDayRule.atLeast ? sets as int : null,
    );
  }

  /// The first day it applies to, `YYYY-MM-DD`.
  final String date;

  /// What counts, or null when exercise is not part of a full day.
  final ExerciseDayRule? rule;

  /// The sets needed, for [ExerciseDayRule.atLeast]; null otherwise.
  final int? sets;
}

/// The rule before any is set: every set planned for the day.
const ExerciseDayGoal defaultExerciseDayGoal = ExerciseDayGoal(
  date: '0000-01-01',
  rule: ExerciseDayRule.allPlanned,
);

/// The most steps a day a goal can be.
const int maximumStepsGoal = 200000;

/// A daily steps goal, from [date] on. Recorded by
/// `steps_goal_recorded`.
class StepsGoal {
  /// Creates a goal.
  const StepsGoal({required this.date, this.steps});

  /// Reads one from a `steps_goal_recorded` event's [data]; null if it
  /// is not valid.
  static StepsGoal? fromJson(Map<String, Object?> data) {
    final date = data['date'];
    final steps = data['steps'];
    if (date is! String || !isValidDate(date)) {
      return null;
    }
    if (steps != null &&
        (steps is! int || steps < 1 || steps > maximumStepsGoal)) {
      return null;
    }
    return StepsGoal(date: date, steps: steps as int?);
  }

  /// The first day it applies to, `YYYY-MM-DD`.
  final String date;

  /// The steps a day, or null for no goal (it was removed).
  final int? steps;
}
