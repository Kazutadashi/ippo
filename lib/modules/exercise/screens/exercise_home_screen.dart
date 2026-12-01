// SPDX-License-Identifier: GPL-3.0-or-later

/// The exercise module's main screen, the tracker: the day's exercises
/// as a list, each opening a screen to log what was done.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/dates.dart';
import '../../../core/widgets/dumbbell_icon.dart';
import '../../../core/widgets/follows_today.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/tab_app_bar.dart';
import '../exercise.dart';
import '../exercise_goal.dart';
import '../exercise_log.dart';
import 'exercise_form_screen.dart';
import 'exercise_log_screen.dart';
import 'steps_card.dart';

/// The tracker: the day's steps, then one row per exercise.
///
/// Exercises are built in their own form (name, unit, goal); here they
/// are only used. Tapping one opens [ExerciseLogScreen], which stamps it
/// onto the day, filled in from its goal.
///
/// On a day some exercises are planned for, those come first, in a
/// "Planned" card, with any other exercise already done that day. The
/// rest are behind "Other exercises", one tap away. On a day without a
/// plan, every exercise is in one card.
class ExerciseHomeScreen extends StatefulWidget {
  /// Creates the screen.
  const ExerciseHomeScreen({super.key, required this.appState});

  /// The app-wide state, with the event log.
  final AppState appState;

  @override
  State<ExerciseHomeScreen> createState() => _ExerciseHomeScreenState();
}

class _ExerciseHomeScreenState extends State<ExerciseHomeScreen>
    with FollowsToday {
  @override
  AppState get dayState => widget.appState;

  /// Whether the exercises not planned for the day are shown.
  bool _isShowingOthers = false;

  void _open(Widget screen) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (context) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: tabAppBar(
        context,
        title: const Text('Exercise'),
        day: shownDay,
        onDayChanged: showDay,
      ),
      body: RefreshIndicator(
        // Pull down to read the data folder again, for example after a
        // sync.
        onRefresh: widget.appState.reloadEvents,
        child: ListenableBuilder(
          listenable: widget.appState,
          builder: (context, _) {
            final log = ExerciseLog.of(widget.appState);
            final date = formatDate(shownDay);
            return ListView(
              // Pull to refresh works even when the content is short.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (log.invalidCount > 0)
                  ProblemText(
                    '${log.invalidCount} items in the data could not be read '
                    'and are not shown.',
                  ),
                // The day's steps first: one number, typed in once a day.
                StepsCard(
                  appState: widget.appState,
                  date: date,
                  saved: log.stepsOn(date),
                ),
                // A new exercise, just above the exercises: in the right
                // half, where Add food is on the Food tab.
                const SizedBox(height: Spacing.small),
                Row(
                  children: [
                    const Spacer(),
                    const SizedBox(width: Spacing.small),
                    Expanded(
                      child: FilledButton.tonalIcon(
                        onPressed: () => _open(
                          ExerciseFormScreen(appState: widget.appState),
                        ),
                        icon: const Icon(Icons.add),
                        label: const Text('New exercise'),
                      ),
                    ),
                  ],
                ),
                if (log.activeExercises.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: NoteText(
                      'Tap "New exercise" to build one: its name, and a goal '
                      'if you like. Then tap it here to log what you did.',
                    ),
                  ),
                ..._exerciseCards(log, date),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The cards of exercises for the day shown.
  List<Widget> _exerciseCards(ExerciseLog log, String date) {
    final exercises = log.activeExercises;
    if (exercises.isEmpty) {
      return const [];
    }
    bool isPlanned(Exercise exercise) =>
        log.goalOn(exercise.id, date)?.isPlannedOn(shownDay) ?? false;
    if (!exercises.any(isPlanned)) {
      return [_card('Exercises', exercises, log, date)];
    }
    bool isForTheDay(Exercise exercise) =>
        isPlanned(exercise) || log.setsOn(date, exercise.id).isNotEmpty;
    final others = exercises.where((e) => !isForTheDay(e)).toList();
    return [
      _card('Planned', exercises.where(isForTheDay).toList(), log, date),
      if (others.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                setState(() => _isShowingOthers = !_isShowingOthers),
            icon: Icon(
              _isShowingOthers ? Icons.expand_less : Icons.expand_more,
            ),
            label: Text(
              _isShowingOthers
                  ? 'Hide other exercises'
                  : 'Other exercises (${others.length})',
            ),
          ),
        ),
      if (_isShowingOthers && others.isNotEmpty)
        _card('Other exercises', others, log, date),
    ];
  }

  /// A card titled [title] with a row per exercise.
  Widget _card(
    String title,
    List<Exercise> exercises,
    ExerciseLog log,
    String date,
  ) {
    return SectionCard(
      children: [
        CardHeader(iconWidget: const DumbbellIcon(), title: title),
        for (final exercise in exercises)
          _ExerciseRow(
            key: ValueKey(exercise.id),
            exercise: exercise,
            goal: log.goalOn(exercise.id, date),
            day: shownDay,
            setValues: [
              for (final set in log.setsOn(date, exercise.id)) set.value,
            ],
            setsReached:
                log
                    .goalOn(exercise.id, date)
                    ?.setsReached(log.setsOn(date, exercise.id)) ??
                0,
            onTap: () => _open(
              ExerciseLogScreen(
                appState: widget.appState,
                exercise: exercise,
                day: shownDay,
              ),
            ),
          ),
      ],
    );
  }
}

/// One exercise in the tracker: its name, what was done on the day (or
/// its goal), and how far the goal is, such as `2/3`. Tap it to log.
class _ExerciseRow extends StatelessWidget {
  const _ExerciseRow({
    super.key,
    required this.exercise,
    required this.goal,
    required this.day,
    required this.setValues,
    required this.setsReached,
    required this.onTap,
  });

  final Exercise exercise;
  final ExerciseGoal? goal;
  final DateTime day;
  final List<int> setValues;
  final int setsReached;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final goal = this.goal;
    final isPlanned = goal?.isPlannedOn(day) ?? false;
    final done = setValues.isEmpty
        ? null
        : '${setValues.join(' · ')} ${exercise.measuredIn.unit}';
    final goalText = goal == null
        ? null
        : isPlanned
        ? 'Goal ${goal.describe()}'
        : 'Goal ${goal.describeDays()} · ${goal.describe()}';
    final subtitle = [?done, ?goalText];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(exercise.name),
      subtitle: subtitle.isEmpty
          ? const Text('Tap to log')
          : Text(subtitle.join('\n')),
      isThreeLine: subtitle.length > 1,
      onTap: onTap,
      trailing: isPlanned
          ? _Progress(reached: setsReached, planned: goal!.sets)
          : Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
      titleTextStyle: textTheme.titleMedium,
    );
  }
}

/// How many of the goal's sets are done, `2/3`, with a check mark once
/// all are.
class _Progress extends StatelessWidget {
  const _Progress({required this.reached, required this.planned});

  final int reached;
  final int planned;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDone = reached >= planned;
    // Never more than planned: a fourth set is still "3/3".
    final shown = isDone ? planned : reached;
    return Semantics(
      label: '$shown of $planned sets done',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isDone) ...[
            Icon(Icons.check_circle, size: 20, color: colors.primary),
            const SizedBox(width: Spacing.tight),
          ],
          Text(
            '$shown/$planned',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: isDone ? colors.primary : colors.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
