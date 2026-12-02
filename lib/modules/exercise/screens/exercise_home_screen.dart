// SPDX-License-Identifier: GPL-3.0-or-later

/// The exercise module's main screen, the tracker: the day's exercises,
/// each with a number field per set to type what was done.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/dates.dart';
import '../../../core/widgets/follows_today.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/tab_app_bar.dart';
import '../exercise.dart';
import '../exercise_log.dart';
import 'exercise_form_screen.dart';
import 'exercise_list_screen.dart';
import 'set_fields.dart';
import 'steps_card.dart';

/// The tracker. Exercises are built in their own form (see
/// [ExerciseFormScreen]) and listed on [ExerciseListScreen]; here they
/// are only used.
///
/// The exercises planned for the day shown come first, in a "Planned"
/// card, each with a field per planned set. The others follow in "Other
/// exercises", hidden until "Show" is pressed (except any with sets on
/// the day), each with one field. Typing a number into a field logs a
/// set of exactly that.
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

  /// On a day with a plan, whether the exercises not planned are all
  /// shown. They start hidden, so the page is the day's plan. (A day
  /// without a plan shows every exercise.)
  bool _showsOthers = false;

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
        actions: [
          TextButton(
            onPressed: () =>
                _open(ExerciseListScreen(appState: widget.appState)),
            child: const Text('Exercises'),
          ),
        ],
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
            bool isPlanned(Exercise exercise) =>
                log.goalOn(exercise.id, date)?.isPlannedOn(shownDay) ?? false;
            final planned = log.activeExercises.where(isPlanned).toList();
            final others = log.activeExercises
                .where((exercise) => !isPlanned(exercise))
                .toList();
            final newExercise = TextButton(
              onPressed: () =>
                  _open(ExerciseFormScreen(appState: widget.appState)),
              child: const Text('New exercise'),
            );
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
                if (planned.isEmpty)
                  // No plan for the day: one list of every exercise,
                  // saying so at the top.
                  SectionCard(
                    children: [
                      CardHeader(title: 'Exercises', action: newExercise),
                      NoteText(
                        log.activeExercises.isEmpty
                            ? 'No exercises yet.'
                            : 'Nothing planned for '
                                  '${fullWeekdayNames[shownDay.weekday - 1]}.',
                      ),
                      for (final exercise in others)
                        _row(log, exercise, date, isPlanned: false),
                    ],
                  )
                else ...[
                  // The day's plan first.
                  SectionCard(
                    children: [
                      CardHeader(title: 'Planned', action: newExercise),
                      for (final (index, exercise) in planned.indexed)
                        _row(
                          log,
                          exercise,
                          date,
                          isPlanned: true,
                          isFirst: index == 0,
                        ),
                    ],
                  ),
                  // The rest, hidden unless asked for: only those with
                  // sets on the day stay in view, so nothing logged hides.
                  if (others.isNotEmpty)
                    SectionCard(
                      children: [
                        CardHeader(
                          title: 'Other exercises',
                          action: TextButton.icon(
                            onPressed: () =>
                                setState(() => _showsOthers = !_showsOthers),
                            icon: Icon(
                              _showsOthers
                                  ? Icons.expand_less
                                  : Icons.expand_more,
                            ),
                            label: Text(
                              _showsOthers ? 'Hide' : 'Show ${others.length}',
                            ),
                          ),
                        ),
                        for (final (index, exercise) in [
                          for (final exercise in others)
                            if (_showsOthers ||
                                log.setsOn(date, exercise.id).isNotEmpty)
                              exercise,
                        ].indexed)
                          _row(
                            log,
                            exercise,
                            date,
                            isPlanned: false,
                            isFirst: index == 0,
                          ),
                      ],
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  /// One exercise: its name, its goal (or its unit) and a chevron, which
  /// together open the exercise's form; then the set fields. A hairline
  /// above it unless it is [isFirst] in its card.
  Widget _row(
    ExerciseLog log,
    Exercise exercise,
    String date, {
    required bool isPlanned,
    bool isFirst = false,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final goal = log.goalOn(exercise.id, date);
    final sameUnit = goal != null && goal.measuredIn == exercise.measuredIn;
    return Column(
      // A key per exercise and day, so typed numbers stay with the right
      // exercise and a new day starts clean.
      key: ValueKey('${exercise.id}/$date'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A hairline between exercises, so each reads as one row.
        if (!isFirst) const Divider(height: Spacing.medium),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The name and its goal open the exercise itself, as the
              // chevron says: one press, one level.
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _open(
                  ExerciseFormScreen(
                    appState: widget.appState,
                    exercise: exercise,
                  ),
                ),
                child: Row(
                  children: [
                    // The name, then the goal (or the unit) right after it.
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              exercise.name,
                              style: textTheme.titleMedium,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: Spacing.small),
                          // With large text the goal gives way first.
                          Flexible(
                            child: Text(
                              sameUnit
                                  ? goal.describe()
                                  : (exercise.measuredIn == MeasuredIn.reps
                                        ? 'reps'
                                        : 'seconds'),
                              style: textTheme.bodyMedium?.copyWith(
                                color: muted,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: 'Edit ${exercise.name}',
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(Icons.chevron_right, color: muted),
                      ),
                    ),
                  ],
                ),
              ),
              SetFields(
                appState: widget.appState,
                exercise: exercise,
                date: date,
                sets: log.setsOn(date, exercise.id),
                slots: isPlanned && sameUnit ? goal.sets : 1,
                hint: sameUnit ? goal.value : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
