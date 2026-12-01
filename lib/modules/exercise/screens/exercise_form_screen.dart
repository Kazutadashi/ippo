// SPDX-License-Identifier: GPL-3.0-or-later

/// The exercise builder: everything about an exercise in one form.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/dates.dart';
import '../../../core/save_or_show_error.dart';
import '../../../core/undo_message.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/section_card.dart';
import '../../../core/widgets/time_fields.dart';
import '../exercise.dart';
import '../exercise_actions.dart';
import '../exercise_goal.dart';
import '../exercise_log.dart';

/// The form that builds an exercise: its name, whether it counts reps
/// or seconds, a description, and its goal (the days of the week it is
/// planned for, how many sets of how many reps or seconds, and the day
/// the goal starts).
///
/// The exercise and its goal are kept apart in the data: the exercise
/// is one thing with a stable id, and each goal is a dated record for
/// that id (`goal_recorded`), so changing a goal never changes the days
/// before it. What was done is logged on the Exercise tab, against the
/// same id.
class ExerciseFormScreen extends StatefulWidget {
  /// Creates the form for a new exercise, or for changing [exercise].
  const ExerciseFormScreen({super.key, required this.appState, this.exercise});

  /// The app-wide state.
  final AppState appState;

  /// The exercise being changed, or null for a new one.
  final Exercise? exercise;

  @override
  State<ExerciseFormScreen> createState() => _ExerciseFormScreenState();
}

class _ExerciseFormScreenState extends State<ExerciseFormScreen> {
  late final ExerciseLog _log = ExerciseLog.of(widget.appState);

  /// The goal in force today, which the form starts with.
  late final ExerciseGoal? _todaysGoal = widget.exercise == null
      ? null
      : _log.goalOn(widget.exercise!.id, formatDate(today()));

  late final TextEditingController _nameField = TextEditingController(
    text: widget.exercise?.name ?? '',
  );
  late final TextEditingController _descriptionField = TextEditingController(
    text: widget.exercise?.description ?? '',
  );
  late MeasuredIn _measuredIn = widget.exercise?.measuredIn ?? MeasuredIn.reps;

  /// The goal's days (1 is Monday, 7 Sunday). No days means no goal.
  late final Set<int> _goalDays = {...?_todaysGoal?.days};
  late final TextEditingController _setsField = TextEditingController(
    text: _todaysGoal == null ? '' : '${_todaysGoal.sets}',
  );
  late final TextEditingController _valueField = TextEditingController(
    text: _todaysGoal == null ? '' : '${_todaysGoal.value}',
  );

  /// The first day the goal as filled in applies to.
  DateTime _goalStart = today();

  String? _nameProblem;
  String? _goalProblem;

  @override
  void dispose() {
    _nameField.dispose();
    _descriptionField.dispose();
    _setsField.dispose();
    _valueField.dispose();
    super.dispose();
  }

  String _unitWord() => _measuredIn == MeasuredIn.reps ? 'reps' : 'seconds';

  /// The goal as filled in: null for no goal (no days picked), or a
  /// message saying what is missing.
  ({ExerciseGoal? goal, String? problem}) _readGoal() {
    if (_goalDays.isEmpty) {
      return (goal: null, problem: null);
    }
    final sets = int.tryParse(_setsField.text.trim());
    final value = int.tryParse(_valueField.text.trim());
    if (sets == null || sets < 1 || sets > maximumGoalSets) {
      return (
        goal: null,
        problem: 'Enter the sets as a whole number from 1 to $maximumGoalSets.',
      );
    }
    if (value == null || value < 1) {
      return (
        goal: null,
        problem: 'Enter the ${_unitWord()} of each set as a whole number.',
      );
    }
    final goal = ExerciseGoal(
      days: _goalDays,
      sets: sets,
      value: value,
      measuredIn: _measuredIn,
    );
    return (goal: goal, problem: null);
  }

  Future<void> _save() async {
    final nameProblem = checkExerciseName(_nameField.text);
    final (:goal, :problem) = _readGoal();
    setState(() {
      _nameProblem = nameProblem;
      _goalProblem = problem;
    });
    if (nameProblem != null || problem != null) {
      return;
    }
    final actions = ExerciseActions(widget.appState);
    final exercise = widget.exercise;
    final start = formatDate(_goalStart);
    final saved = await saveOrShowError(context, () async {
      String exerciseId;
      if (exercise == null) {
        final created = await actions.createExercise(
          name: _nameField.text,
          measuredIn: _measuredIn,
          description: _descriptionField.text,
        );
        exerciseId = created.id;
      } else {
        await actions.changeExercise(
          exercise,
          name: _nameField.text,
          measuredIn: _measuredIn,
          description: _descriptionField.text,
        );
        exerciseId = exercise.id;
      }
      // A goal is written only when it differs from the one already in
      // force on its first day, so the record of goals holds real
      // changes only.
      if (goal != _log.goalOn(exerciseId, start)) {
        await actions.setGoal(exerciseId: exerciseId, date: start, goal: goal);
      }
    });
    if (saved && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final exercise = widget.exercise!;
    final actions = ExerciseActions(widget.appState);
    final messenger = ScaffoldMessenger.of(context);
    final deleted = await saveOrShowError(
      context,
      () => actions.deleteExercise(exercise.id),
    );
    if (!deleted || !mounted) {
      return;
    }
    Navigator.of(context).pop();
    showUndoMessage(
      messenger,
      message: 'Deleted ${exercise.name}. Its sets are kept.',
      onUndo: () => actions.restoreExercise(exercise.id),
    );
  }

  /// Everything the user can change here, for the discard guard.
  String _snapshot() => [
    _nameField.text,
    _measuredIn.name,
    _descriptionField.text,
    (_goalDays.toList()..sort()).join(','),
    _setsField.text,
    _valueField.text,
    formatDate(_goalStart),
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final isEditing = exercise != null;
    final unitChanged = isEditing && _measuredIn != exercise.measuredIn;
    return DiscardGuard(
      snapshot: _snapshot,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close without saving',
            icon: const Icon(Icons.close),
            // Through the discard guard, like the back button.
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(isEditing ? 'Edit exercise' : 'New exercise'),
          actions: [AppBarSaveButton(onPressed: _save)],
        ),
        body: ListView(
          padding: belowNavigationBar(context, const EdgeInsets.all(16)),
          children: [
            TextField(
              controller: _nameField,
              autofocus: !isEditing,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Name',
                errorText: _nameProblem,
              ),
            ),
            const SizedBox(height: 20),
            const FieldLabel('Counted in'),
            SegmentedButton<MeasuredIn>(
              expandedInsets: EdgeInsets.zero,
              segments: const [
                ButtonSegment(value: MeasuredIn.reps, label: Text('Reps')),
                ButtonSegment(
                  value: MeasuredIn.seconds,
                  label: Text('Seconds'),
                ),
              ],
              selected: {_measuredIn},
              showSelectedIcon: false,
              onSelectionChanged: (choice) =>
                  setState(() => _measuredIn = choice.single),
            ),
            const SizedBox(height: Spacing.tight),
            NoteText(
              unitChanged
                  ? 'Sets already saved keep the unit they were saved in.'
                  : 'Reps for push-ups or squats, seconds for a plank or a '
                        'hang.',
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _descriptionField,
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                hintText: 'Form cues, equipment, where it is from',
              ),
            ),
            const SizedBox(height: 28),
            ..._goalFields(),
            if (isEditing)
              DeleteButton(label: 'Delete this exercise', onPressed: _delete),
          ],
        ),
      ),
    );
  }

  /// A day of the week to pick for the goal. Picked days are filled in
  /// the accent color and unpicked ones only outlined, so the choice is
  /// plain at a glance. (The app's chip theme tints every chip, which
  /// suits logged things but would make both look the same here.)
  Widget _dayChip(int day) {
    final colors = Theme.of(context).colorScheme;
    final isSelected = _goalDays.contains(day);
    return FilterChip(
      label: Text(shortWeekdayNames[day - 1]),
      selected: isSelected,
      showCheckmark: false,
      backgroundColor: Colors.transparent,
      selectedColor: colors.primary,
      labelStyle: TextStyle(
        color: isSelected ? colors.onPrimary : colors.onSurface,
      ),
      side: BorderSide(color: isSelected ? colors.primary : colors.outline),
      onSelected: (isSelected) => setState(() {
        if (isSelected) {
          _goalDays.add(day);
        } else {
          _goalDays.remove(day);
        }
        _goalProblem = null;
      }),
    );
  }

  /// The goal: a heading, a chip per day of the week, then "3 × 20"
  /// (sets × reps) and the day it starts.
  List<Widget> _goalFields() {
    final textTheme = Theme.of(context).textTheme;
    return [
      Text('Goal', style: textTheme.titleMedium),
      const SizedBox(height: Spacing.tight),
      const NoteText(
        'Optional. Pick the days you plan to do it; pick none for no '
        'goal. On those days it is listed first on the Exercise tab, and '
        'logging it starts from the goal.',
      ),
      const SizedBox(height: Spacing.medium),
      const FieldLabel('Days'),
      Wrap(
        spacing: Spacing.tight,
        runSpacing: Spacing.tight,
        children: [for (var day = 1; day <= 7; day++) _dayChip(day)],
      ),
      if (_goalDays.isNotEmpty) ...[
        const SizedBox(height: 20),
        // Reads like the goal is written: "3 × 20".
        Row(
          children: [
            Expanded(
              child: _GoalNumberField(controller: _setsField, label: 'Sets'),
            ),
            const SizedBox(width: Spacing.small),
            const Text('×'),
            const SizedBox(width: Spacing.small),
            Expanded(
              child: _GoalNumberField(
                controller: _valueField,
                label: _measuredIn == MeasuredIn.reps
                    ? 'Reps each'
                    : 'Seconds each',
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 20),
      DateField(
        label: 'Goal starts on',
        day: _goalStart,
        allowsFuture: true,
        onChanged: (day) => setState(() => _goalStart = day),
      ),
      const SizedBox(height: Spacing.tight),
      const NoteText(
        'A change applies from this day on, until the next goal you set; '
        'days before it keep the goal they had.',
      ),
      if (_goalProblem != null) ...[
        const SizedBox(height: Spacing.small),
        ProblemText(_goalProblem!),
      ],
    ];
  }
}

/// A field for one number of the goal, labeled inside the field.
class _GoalNumberField extends StatelessWidget {
  const _GoalNumberField({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      decoration: InputDecoration(labelText: label),
    );
  }
}
