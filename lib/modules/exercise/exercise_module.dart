// SPDX-License-Identifier: GPL-3.0-or-later

/// The exercise module: exercises and the sets done each day.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../core/dates.dart';
import '../../core/module.dart';
import '../../core/number_input.dart';
import '../../core/widgets/dumbbell_icon.dart';
import 'day_goals.dart';
import 'exercise_log.dart';
import 'screens/day_goal_fields.dart';
import 'screens/exercise_home_screen.dart';
import 'exercise_charts.dart';
import 'exercise_demo.dart';

/// The exercise module, as seen by the core app.
class ExerciseModule extends IppoModule {
  /// Creates the module.
  const ExerciseModule();

  @override
  String get moduleName => exerciseModuleName;

  @override
  String get title => 'Exercise';

  @override
  IconData get icon => Icons.fitness_center;

  /// A dumbbell with thick plates, drawn by hand: Material's has thin
  /// ones and stands at an angle.
  @override
  Widget buildIcon() => const DumbbellIcon();

  /// How the day's exercise went, at a glance: the sets done of the
  /// sets planned ("4 of 6 sets"), a bar with a segment per planned set
  /// (filled once logged, grouped by exercise), then how many planned
  /// exercises are complete and the day's steps.
  ///
  /// Without a plan for the day, the value is the sets logged; with
  /// nothing at all, the first row says when the last workout was.
  @override
  HomeTile homeTile(AppState appState, DateTime day, DateTime now) {
    final log = ExerciseLog.of(appState);
    final date = formatDate(day);
    final isToday = day == currentDay(now);
    final progress = dayProgress(log, day);
    final planned = progress.where((item) => item.planned > 0).toList();
    final plannedSets = planned.fold(0, (sum, item) => sum + item.planned);
    final doneOfPlan = planned.fold(
      0,
      (sum, item) => sum + math.min(item.done, item.planned),
    );
    final setsToday = progress.fold(0, (sum, item) => sum + item.done);
    final complete = planned.where((item) => item.done >= item.planned);
    final steps = log.stepsOn(date);
    final stepsRow = TileRow(
      'Steps',
      steps == null ? HomeTile.unknownValue : formatThousands(steps.steps),
    );

    if (planned.isNotEmpty) {
      return HomeTile(
        value: '$doneOfPlan of $plannedSets',
        valueNote: 'sets',
        mark: DayProgressBar(items: progress),
        rows: [
          TileRow('Exercises done', '${complete.length} of ${planned.length}'),
          stepsRow,
        ],
      );
    }
    if (setsToday > 0) {
      final exercisesDone = progress.where((item) => item.done > 0).length;
      return HomeTile(
        value: '$setsToday',
        valueNote: setsToday == 1 ? 'set' : 'sets',
        mark: DayProgressBar(items: progress),
        rows: [TileRow('Exercises done', '$exercisesDone'), stepsRow],
      );
    }
    return HomeTile(
      value: HomeTile.unknownValue,
      valueNote: 'No sets yet',
      note: isToday ? 'Nothing planned today' : 'Nothing planned',
      rows: [
        TileRow('Last workout', _lastWorkout(log, day, isToday: isToday)),
        stepsRow,
      ],
    );
  }

  /// Two goals of a full day: the exercise (every planned set at its
  /// reps or seconds, or at least some sets of anything, or neither;
  /// see [ExerciseDayRule]), and the steps goal, when one is set.
  @override
  List<DayGoal> dayGoals(AppState appState, DateTime day) {
    final log = ExerciseLog.of(appState);
    final date = formatDate(day);
    final stepsGoal = log.stepsGoalOn(date);
    final steps = log.stepsOn(date)?.steps ?? 0;
    return [
      _exerciseGoal(appState, log, day),
      DayGoal(
        title: 'Steps',
        icon: const Icon(Icons.directions_walk),
        progress: stepsGoal == null ? null : progressOf(steps, stepsGoal),
        status: stepsGoal == null
            ? null
            : '${formatThousands(steps)} of ${formatThousands(stepsGoal)}',
        editor: StepsGoalField(appState: appState),
      ),
    ];
  }

  /// The exercise goal of [day], under the rule in effect that day.
  DayGoal _exerciseGoal(AppState appState, ExerciseLog log, DateTime day) {
    final date = formatDate(day);
    final rule = log.dayGoalOn(date);
    final editor = ExerciseDayGoalFields(appState: appState);
    const title = 'Exercise';
    final icon = buildIcon();
    switch (rule.rule) {
      case null:
        return DayGoal(title: title, icon: icon, editor: editor);
      case ExerciseDayRule.atLeast:
        final needed = rule.sets ?? 1;
        final done = [
          for (final exercise in log.activeExercises)
            ...log.setsOn(date, exercise.id),
        ].length;
        return DayGoal(
          title: title,
          icon: icon,
          progress: progressOf(done, needed),
          status: '$done of $needed ${needed == 1 ? 'set' : 'sets'}',
          editor: editor,
        );
      case ExerciseDayRule.allPlanned:
        // Only sets that reach the goal count: 3 × 50 is not met by
        // sets of 40, as on the Exercise page's goals.
        var planned = 0;
        var reached = 0;
        for (final exercise in log.activeExercises) {
          final goal = log.goalOn(exercise.id, date);
          // A goal left in the old unit after the exercise's unit was
          // changed is not planned, as on the Exercise page.
          if (goal == null ||
              !goal.isPlannedOn(day) ||
              goal.measuredIn != exercise.measuredIn) {
            continue;
          }
          planned += goal.sets;
          reached += math.min(
            goal.setsReached(log.setsOn(date, exercise.id)),
            goal.sets,
          );
        }
        return DayGoal(
          title: title,
          icon: icon,
          progress: planned == 0 ? null : progressOf(reached, planned),
          status: planned == 0
              ? 'Nothing planned'
              : '$reached of $planned sets',
          editor: editor,
        );
    }
  }

  /// Two rows: how many exercises were done each day, and the steps
  /// walked, in thousands to fit ("8.4").
  @override
  List<WeekRow> weekRows(AppState appState, DateTime day) {
    final log = ExerciseLog.of(appState);
    final columns = weekEndingOn(day);
    return [
      if (log.activeExercises.isNotEmpty)
        WeekRow(
          label: 'Exercises',
          cells: [
            for (final column in columns)
              _exercisesDone(log, formatDate(column)),
          ],
          description: 'Exercises done each day',
        ),
      if (log.steps.any((count) => !count.isDeleted))
        WeekRow(
          label: 'Steps (k)',
          cells: [
            for (final column in columns)
              _thousands(log.stepsOn(formatDate(column))?.steps),
          ],
          description: 'Steps walked each day, in thousands',
        ),
    ];
  }

  /// Days with any set or steps logged.
  @override
  Set<String> datesLogged(AppState appState) {
    final log = ExerciseLog.of(appState);
    return {
      for (final set in log.sets)
        if (!set.isDeleted) set.date,
      for (final count in log.steps)
        if (!count.isDeleted) count.date,
    };
  }

  @override
  Widget buildScreen(AppState appState) =>
      ExerciseHomeScreen(appState: appState);

  /// Workout days a week (from the first day with a set) and steps, on
  /// days with steps typed in.
  @override
  List<TrendMeasure> trendMeasures(AppState appState) {
    final log = ExerciseLog.of(appState);
    final workoutDates = {
      for (final set in log.sets)
        if (!set.isDeleted) set.date,
    };
    // Before the first workout ever, a day without one says nothing.
    final firstWorkout = workoutDates.isEmpty
        ? null
        : workoutDates.reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    return [
      if (firstWorkout != null)
        TrendMeasure(
          label: 'Workouts',
          valueOn: (date) => date.compareTo(firstWorkout) < 0
              ? null
              : (workoutDates.contains(date) ? 1 : 0),
          format: (days) {
            final shown = roundToTenth(days);
            return '${formatAmount(shown)} ${shown == 1 ? 'day' : 'days'}';
          },
          isPerWeek: true,
        ),
      if (log.steps.any((count) => !count.isDeleted))
        TrendMeasure(
          label: 'Steps',
          valueOn: (date) => log.stepsOn(date)?.steps.toDouble(),
          format: (steps) => formatThousands(steps.round()),
        ),
    ];
  }

  @override
  List<ChartSpec> charts(AppState appState) => exerciseCharts(appState);

  @override
  List<DemoEvent> demoEvents(DemoPlan plan) => exerciseDemoEvents(plan);
}

/// When the last workout before [day] was: "yesterday" (or "the day
/// before" looking back), "3 days ago", or "none yet".
String _lastWorkout(ExerciseLog log, DateTime day, {required bool isToday}) {
  DateTime? last;
  for (final set in log.sets) {
    final setDay = parseDate(set.date);
    if (set.isDeleted || setDay == null || !setDay.isBefore(day)) {
      continue;
    }
    if (last == null || setDay.isAfter(last)) {
      last = setDay;
    }
  }
  if (last == null) {
    return 'none yet';
  }
  final days = day.difference(last).inDays;
  if (days == 1) {
    return isToday ? 'yesterday' : 'the day before';
  }
  return '$days days ${isToday ? 'ago' : 'before'}';
}

/// How many exercises have sets on [date], or null for none.
String? _exercisesDone(ExerciseLog log, String date) {
  final done = log.activeExercises
      .where((exercise) => log.setsOn(date, exercise.id).isNotEmpty)
      .length;
  return done == 0 ? null : '$done';
}

/// [steps] in thousands to one decimal, `8.4`, or null for none.
String? _thousands(int? steps) =>
    steps == null ? null : (steps / 1000).toStringAsFixed(1);

/// One exercise's part of a day: its name, the sets planned for the day
/// (0 if it is not planned), and the sets logged.
typedef ExerciseProgress = ({String name, int planned, int done});

/// The day's exercises that are planned for [day] or have sets on it,
/// planned ones first, each in the order they were created.
List<ExerciseProgress> dayProgress(ExerciseLog log, DateTime day) {
  final date = formatDate(day);
  final planned = <ExerciseProgress>[];
  final unplanned = <ExerciseProgress>[];
  for (final exercise in log.activeExercises) {
    final goal = log.goalOn(exercise.id, date);
    final isPlanned =
        goal != null &&
        goal.measuredIn == exercise.measuredIn &&
        goal.isPlannedOn(day);
    final done = log.setsOn(date, exercise.id).length;
    if (isPlanned) {
      planned.add((name: exercise.name, planned: goal.sets, done: done));
    } else if (done > 0) {
      unplanned.add((name: exercise.name, planned: 0, done: done));
    }
  }
  return [...planned, ...unplanned];
}

/// The day's sets as one bar: a segment per set, grouped by exercise,
/// with a wider gap between exercises. A planned set is an empty segment
/// until a set is logged; sets beyond the plan (or without one) are
/// filled segments. So the bar shows at a glance how much of the plan is
/// done, and which exercise is still open, without any names to cut off.
class DayProgressBar extends StatelessWidget {
  /// Creates the bar.
  const DayProgressBar({super.key, required this.items});

  /// The exercises, in order.
  final List<ExerciseProgress> items;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = [
      for (final item in items)
        item.planned > 0
            ? '${item.name}: ${item.done} of ${item.planned} sets'
            : '${item.name}: ${item.done} '
                  '${item.done == 1 ? 'set' : 'sets'}',
    ].join(', ');
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: SizedBox(
          height: 12,
          child: Row(
            // Stretched, so each segment fills the bar's height.
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, item) in items.indexed) ...[
                if (index > 0) const SizedBox(width: 8),
                Expanded(
                  flex: math.max(item.planned, item.done),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (
                        var set = 0;
                        set < math.max(item.planned, item.done);
                        set++
                      ) ...[
                        if (set > 0) const SizedBox(width: 2),
                        Expanded(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: set < item.done
                                  ? colors.primary
                                  : colors.primary.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
