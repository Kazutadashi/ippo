// SPDX-License-Identifier: GPL-3.0-or-later

/// Creating or changing an exercise.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/dates.dart';
import '../../../core/save_or_show_error.dart';
import '../../../core/undo_message.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/section_card.dart';
import '../exercise.dart';
import '../exercise_actions.dart';
import '../exercise_goal.dart';
import '../exercise_log.dart';

/// The form for an exercise: its name, whether it counts reps or
/// seconds, and an optional goal (the days it is planned for, and how
/// many sets of how many reps or seconds).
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
  late final TextEditingController _nameField = TextEditingController(
    text: widget.exercise?.name ?? '',
  );
  late MeasuredIn _measuredIn = widget.exercise?.measuredIn ?? MeasuredIn.reps;
  String? _nameProblem;

  /// Today, the first day a goal saved here applies to.
  final String _today = formatDate(today());

  /// The goal that applies today, as the form starts with.
  late final ExerciseGoal? _savedGoal = widget.exercise == null
      ? null
      : ExerciseLog.of(widget.appState).goalOn(widget.exercise!.id, _today);

  /// The goal's days (1 is Monday, 7 Sunday). No days means no goal.
  late final Set<int> _goalDays = {...?_savedGoal?.days};
  late final TextEditingController _setsField = TextEditingController(
    text: _startText(_savedGoal?.sets),
  );
  late final TextEditingController _valueField = TextEditingController(
    text: _startText(_savedGoal?.value),
  );
  String? _goalProblem;

  static String _startText(int? number) => number == null ? '' : '$number';

  @override
  void dispose() {
    _nameField.dispose();
    _setsField.dispose();
    _valueField.dispose();
    super.dispose();
  }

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
    return (
      goal: ExerciseGoal(days: _goalDays, sets: sets, value: value),
      problem: null,
    );
  }

  String _unitWord() => _measuredIn == MeasuredIn.reps ? 'reps' : 'seconds';

  Future<void> _save() async {
    final problem = checkExerciseName(_nameField.text);
    final (:goal, problem: goalProblem) = _readGoal();
    setState(() {
      _nameProblem = problem;
      _goalProblem = goalProblem;
    });
    if (problem != null || goalProblem != null) {
      return;
    }
    final actions = ExerciseActions(widget.appState);
    final exercise = widget.exercise;
    final saved = await saveOrShowError(context, () async {
      var saving = exercise;
      if (saving == null) {
        final created = await actions.createExercise(
          name: _nameField.text,
          measuredIn: _measuredIn,
        );
        saving = ExerciseLog.of(widget.appState).exercises[created.id]!;
      } else if (_nameField.text.trim() != saving.name) {
        await actions.renameExercise(saving.id, _nameField.text);
      }
      // Only a goal that changed is written, so the record of goals
      // holds real changes only.
      if (goal != _savedGoal) {
        await actions.setGoal(exercise: saving, date: _today, goal: goal);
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
    (_goalDays.toList()..sort()).join(','),
    _setsField.text,
    _valueField.text,
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.exercise != null;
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
            const SizedBox(height: 16),
            if (isEditing) ...[
              // Fixed once created, because past sets were counted in this
              // unit. So it is shown as information, not as a dead control.
              InfoValue(
                label: 'Counted in',
                value: _measuredIn == MeasuredIn.reps ? 'Reps' : 'Seconds',
              ),
              const SizedBox(height: Spacing.tight),
              const NoteText(
                'This cannot be changed, so past sets keep their meaning.',
              ),
            ] else ...[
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
              const NoteText(
                'Reps for push-ups or squats, seconds for a plank or a '
                'hang. This cannot be changed later.',
              ),
            ],
            const SizedBox(height: 20),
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

  /// The goal: a chip per day of the week, then "3 × 20" (sets × reps).
  ///
  /// Saturday and Sunday are there like any other day. The goal is a
  /// plan: on its days, the Exercise tab shows the exercise first, with
  /// how many sets reached the goal so far.
  List<Widget> _goalFields() {
    return [
      const FieldLabel('Goal days'),
      Wrap(
        spacing: Spacing.tight,
        runSpacing: Spacing.tight,
        children: [
          for (var day = 1; day <= 7; day++) _dayChip(day),
        ],
      ),
      const SizedBox(height: Spacing.tight),
      const NoteText(
        'Optional. On these days the exercise is shown first, with its '
        'goal. Pick no days for no goal. A change applies from today; '
        'past days keep the goal they had.',
      ),
      if (_goalDays.isNotEmpty) ...[
        const SizedBox(height: Spacing.medium),
        // Reads like the goal is written: "3 × 20".
        Row(
          children: [
            _GoalNumberField(controller: _setsField, label: 'Sets'),
            const SizedBox(width: Spacing.small),
            const Text('×'),
            const SizedBox(width: Spacing.small),
            _GoalNumberField(
              controller: _valueField,
              label: _measuredIn == MeasuredIn.reps
                  ? 'Reps each'
                  : 'Seconds each',
            ),
          ],
        ),
      ],
      if (_goalProblem != null) ...[
        const SizedBox(height: Spacing.small),
        ProblemText(_goalProblem!),
      ],
    ];
  }
}

/// A small field for one number of the goal, labeled for screen readers
/// and inside the field.
class _GoalNumberField extends StatelessWidget {
  const _GoalNumberField({required this.controller, required this.label});

  final TextEditingController controller;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      // Room for the label "Seconds each".
      width: 112,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}
