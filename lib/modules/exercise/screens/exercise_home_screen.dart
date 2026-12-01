// SPDX-License-Identifier: GPL-3.0-or-later

/// The exercise module's main screen: one card per exercise, where the
/// day's sets are added. The exercises planned for the day come first;
/// the others are folded away below them.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/dates.dart';
import '../../../core/save_or_show_error.dart';
import '../../../core/undo_message.dart';
import '../../../core/widgets/follows_today.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/tab_app_bar.dart';
import '../exercise.dart';
import '../exercise_actions.dart';
import '../exercise_log.dart';
import '../exercise_set.dart';
import 'edit_set_screen.dart';
import 'exercise_cards.dart';
import 'exercise_form_screen.dart';
import 'steps_card.dart';

/// Shows the day's exercises with their sets and a quick way to add more.
///
/// On a day some exercises have a goal for (see `ExerciseGoal`), those
/// come first, with any other exercise already done that day; the rest
/// are behind "Other exercises", one tap away, so an unplanned set is
/// still quick to log. On a day without goals, every exercise is shown.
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

  ExerciseLog _currentLog() => ExerciseLog.of(widget.appState);

  void _open(Widget screen) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (context) => screen));
  }

  /// Adds one set, then offers to undo it, in case the tap was a
  /// mistake.
  Future<void> _addSet(Exercise exercise, int value) async {
    final actions = ExerciseActions(widget.appState);
    final messenger = ScaffoldMessenger.of(context);
    final date = formatDate(shownDay);
    String? setId;
    final saved = await saveOrShowError(context, () async {
      final event = await actions.recordSet(
        date: date,
        exercise: exercise,
        setNumber: _currentLog().setsOn(date, exercise.id).length + 1,
        value: value,
      );
      setId = event.id;
    });
    final addedId = setId;
    if (saved && addedId != null) {
      showUndoMessage(
        messenger,
        message: 'Set added to ${exercise.name}',
        onUndo: () => actions.deleteSet(addedId),
      );
    }
  }

  void _editSet(Exercise exercise, ExerciseSet set) {
    _open(
      EditSetScreen(
        appState: widget.appState,
        exercise: exercise,
        existingSet: set,
      ),
    );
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
            final log = _currentLog();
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
                if (log.activeExercises.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: NoteText(
                      'Tap "New exercise" to start. Each exercise gets a card '
                      'where you add the day\'s sets and reps.',
                    ),
                  ),
                // The day's steps first: one number, typed in once a day.
                StepsCard(
                  appState: widget.appState,
                  date: formatDate(shownDay),
                  saved: log.stepsOn(formatDate(shownDay)),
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
                // Says once how to fix a mistake, which is otherwise
                // hidden.
                if (log.activeExercises.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: Spacing.small),
                    child: NoteText('Tap a set to change or remove it.'),
                  ),
                ..._exerciseCards(log),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The cards for the day shown: the day's exercises (planned or
  /// already done), then the others behind a button. Without a plan for
  /// the day, simply every exercise.
  List<Widget> _exerciseCards(ExerciseLog log) {
    final date = formatDate(shownDay);
    final exercises = log.activeExercises;
    bool isPlanned(Exercise exercise) =>
        log.goalOn(exercise.id, date)?.isPlannedOn(shownDay) ?? false;
    if (!exercises.any(isPlanned)) {
      return [for (final exercise in exercises) _card(log, exercise)];
    }
    bool isForToday(Exercise exercise) =>
        isPlanned(exercise) || log.setsOn(date, exercise.id).isNotEmpty;
    final others = exercises.where((e) => !isForToday(e)).toList();
    return [
      for (final exercise in exercises.where(isForToday))
        _card(log, exercise),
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
      if (_isShowingOthers)
        for (final exercise in others) _card(log, exercise),
    ];
  }

  /// The card of [exercise] for the day shown.
  Widget _card(ExerciseLog log, Exercise exercise) {
    final date = formatDate(shownDay);
    final previous = log.previousSessionOf(exercise.id, date);
    // The goal as it was on the day shown, so looking back shows the
    // goal of that time.
    final goal = log.goalOn(exercise.id, date);
    final isPlanned = goal?.isPlannedOn(shownDay) ?? false;
    return ExerciseCard(
      // A key per exercise keeps each card's typed numbers with the
      // right card when the list changes.
      key: ValueKey(exercise.id),
      exercise: exercise,
      day: shownDay,
      daySets: log.setsOn(date, exercise.id),
      previousDate: previous == null ? null : parseDate(previous.date),
      previousSets: previous == null ? const [] : previous.sets,
      goal: goal,
      isPlanned: isPlanned,
      // On a planned day, start at the goal, so a set that meets it is
      // one tap; otherwise at the last set, as the next is often close.
      startValue: isPlanned
          ? goal!.value
          : log.lastSetOf(exercise.id)?.value ?? goal?.value,
      onAddSet: (value) => _addSet(exercise, value),
      onEditSet: (set) => _editSet(exercise, set),
      onEdit: () => _open(
        ExerciseFormScreen(appState: widget.appState, exercise: exercise),
      ),
    );
  }
}
