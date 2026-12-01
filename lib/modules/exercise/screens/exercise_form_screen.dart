// SPDX-License-Identifier: GPL-3.0-or-later

/// The exercise builder: an exercise's attributes, each on its own row.
library;

import 'package:flutter/services.dart';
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

/// The exercise as a list of attributes: a label column on the left
/// (Name, Description, Unit, then the goal's Sets, Per set and Days) and
/// the control for each on the right. The same screen creates and
/// changes an exercise, and everything is on it from the start.
///
/// The goal is saved as its own dated record (`goal_recorded`, from
/// today), so changing it never changes the goal of past days.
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
  final String _today = formatDate(today());

  /// The goal in force today, which the form starts with.
  late final ExerciseGoal? _savedGoal = widget.exercise == null
      ? null
      : _log.goalOn(widget.exercise!.id, _today);

  late final TextEditingController _nameField = TextEditingController(
    text: widget.exercise?.name ?? '',
  );
  late final TextEditingController _descriptionField = TextEditingController(
    text: widget.exercise?.description ?? '',
  );
  late MeasuredIn _unit = widget.exercise?.measuredIn ?? MeasuredIn.reps;

  /// A new exercise starts at 3 × 10; an existing one at its goal, or
  /// empty if it has none.
  late final TextEditingController _setsField = TextEditingController(
    text: widget.exercise == null ? '3' : (_savedGoal?.sets.toString() ?? ''),
  );
  late final TextEditingController _perSetField = TextEditingController(
    text: widget.exercise == null ? '10' : (_savedGoal?.value.toString() ?? ''),
  );
  late final Set<int> _days = {...?_savedGoal?.days};

  String? _problem;

  @override
  void initState() {
    super.initState();
    // Save is only offered once there is a name.
    _nameField.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameField.dispose();
    _descriptionField.dispose();
    _setsField.dispose();
    _perSetField.dispose();
    super.dispose();
  }

  /// The goal as filled in, or null for none (Sets empty). Sets a
  /// problem and returns false as the first value if it is not valid.
  (bool, ExerciseGoal?) _readGoal() {
    final setsText = _setsField.text.trim();
    if (setsText.isEmpty) {
      return (true, null);
    }
    final sets = int.tryParse(setsText);
    final perSet = int.tryParse(_perSetField.text.trim());
    if (sets == null || sets < 1 || sets > maximumGoalSets) {
      _problem = 'Sets: a number from 1 to $maximumGoalSets, or empty.';
      return (false, null);
    }
    if (perSet == null || perSet < 1) {
      _problem = 'Per set: a number from 1.';
      return (false, null);
    }
    final goal = ExerciseGoal(
      days: _days,
      sets: sets,
      value: perSet,
      measuredIn: _unit,
    );
    return (true, goal);
  }

  Future<void> _save() async {
    final nameProblem = checkExerciseName(_nameField.text);
    _problem = nameProblem;
    final (isValid, goal) = nameProblem == null ? _readGoal() : (false, null);
    setState(() {});
    if (!isValid) {
      return;
    }
    final actions = ExerciseActions(widget.appState);
    final exercise = widget.exercise;
    final saved = await saveOrShowError(context, () async {
      String exerciseId;
      if (exercise == null) {
        final created = await actions.createExercise(
          name: _nameField.text,
          measuredIn: _unit,
          description: _descriptionField.text,
        );
        exerciseId = created.id;
      } else {
        await actions.changeExercise(
          exercise,
          name: _nameField.text,
          measuredIn: _unit,
          description: _descriptionField.text,
        );
        exerciseId = exercise.id;
      }
      // Only a goal that changed is written, so the goals' history
      // holds real changes only.
      if (goal != _savedGoal) {
        await actions.setGoal(exerciseId: exerciseId, date: _today, goal: goal);
      }
    });
    if (saved && mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Archives (or restores) the exercise, or deletes it if it has no
  /// sets, then closes the form.
  Future<void> _archiveOrDelete() async {
    final exercise = widget.exercise!;
    final actions = ExerciseActions(widget.appState);
    final messenger = ScaffoldMessenger.of(context);
    final hasSets = _log.hasSets(exercise.id);
    final done = await saveOrShowError(context, () {
      if (exercise.isArchived) {
        return actions.setArchived(exercise, archived: false);
      }
      return hasSets
          ? actions.setArchived(exercise, archived: true)
          : actions.deleteExercise(exercise.id);
    });
    if (!done || !mounted) {
      return;
    }
    Navigator.of(context).pop();
    if (exercise.isArchived) {
      return;
    }
    showUndoMessage(
      messenger,
      message: hasSets
          ? 'Archived ${exercise.name}.'
          : 'Deleted ${exercise.name}.',
      onUndo: () => hasSets
          ? actions.setArchived(exercise, archived: false)
          : actions.restoreExercise(exercise.id),
    );
  }

  /// Everything the user can change here, for the discard guard.
  String _snapshot() => [
    _nameField.text,
    _descriptionField.text,
    _unit.name,
    _setsField.text,
    _perSetField.text,
    (_days.toList()..sort()).join(','),
  ].join('\n');

  /// Adds [by] to the number in [field], never below 1.
  void _nudge(TextEditingController field, int by) {
    final current = int.tryParse(field.text.trim()) ?? 0;
    final next = current + by < 1 ? 1 : current + by;
    setState(() => field.text = '$next');
  }

  @override
  Widget build(BuildContext context) {
    final exercise = widget.exercise;
    final textTheme = Theme.of(context).textTheme;
    final unitWord = _unit == MeasuredIn.reps ? 'reps' : 's';
    final hasName = _nameField.text.trim().isNotEmpty;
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
          title: Text(exercise?.name ?? 'New exercise'),
          actions: [AppBarSaveButton(onPressed: hasName ? _save : null)],
        ),
        body: ListView(
          padding: belowNavigationBar(context, const EdgeInsets.all(16)),
          children: [
            SectionCard(
              children: [
                _Attribute(
                  label: 'Name',
                  child: TextField(
                    controller: _nameField,
                    autofocus: exercise == null,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ),
                _Attribute(
                  label: 'Description',
                  alignTop: true,
                  child: TextField(
                    controller: _descriptionField,
                    textCapitalization: TextCapitalization.sentences,
                    minLines: 2,
                    maxLines: 5,
                  ),
                ),
                _Attribute(
                  label: 'Unit',
                  isLast: true,
                  child: SegmentedButton<MeasuredIn>(
                    expandedInsets: EdgeInsets.zero,
                    segments: const [
                      ButtonSegment(
                        value: MeasuredIn.reps,
                        label: Text('Reps'),
                      ),
                      ButtonSegment(
                        value: MeasuredIn.seconds,
                        label: Text('Seconds'),
                      ),
                    ],
                    selected: {_unit},
                    onSelectionChanged: (choice) =>
                        setState(() => _unit = choice.single),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Spacing.medium),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 4),
              child: Text('Goal', style: textTheme.titleSmall),
            ),
            SectionCard(
              children: [
                _Attribute(
                  label: 'Sets',
                  child: _Stepper(
                    field: _setsField,
                    label: 'Sets',
                    onNudge: (by) => _nudge(_setsField, by),
                  ),
                ),
                _Attribute(
                  label: 'Per set',
                  child: _Stepper(
                    field: _perSetField,
                    label: 'Per set',
                    suffix: unitWord,
                    onNudge: (by) => _nudge(
                      _perSetField,
                      _unit == MeasuredIn.reps ? by : by * 5,
                    ),
                  ),
                ),
                const SizedBox(height: Spacing.small),
                Text(
                  'Days',
                  style: textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: Spacing.small),
                Row(
                  children: [
                    for (var day = 1; day <= 7; day++) ...[
                      if (day > 1) const SizedBox(width: 6),
                      Expanded(child: _dayButton(day)),
                    ],
                  ],
                ),
                const SizedBox(height: Spacing.small),
              ],
            ),
            if (_problem != null) ...[
              const SizedBox(height: Spacing.small),
              ProblemText(_problem!),
            ],
            if (exercise != null) ...[
              const SizedBox(height: 24),
              Center(
                child: exercise.isArchived
                    ? FilledButton.tonal(
                        onPressed: _archiveOrDelete,
                        child: const Text('Restore'),
                      )
                    : _log.hasSets(exercise.id)
                    ? FilledButton.tonal(
                        onPressed: _archiveOrDelete,
                        child: const Text('Archive'),
                      )
                    : DeleteButton(
                        label: 'Delete',
                        onPressed: _archiveOrDelete,
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// A day of the week, picked or not: filled when picked, outlined when
  /// not, with its short name.
  Widget _dayButton(int day) {
    final colors = Theme.of(context).colorScheme;
    final isPicked = _days.contains(day);
    return Semantics(
      selected: isPicked,
      button: true,
      label: fullWeekdayNames[day - 1],
      excludeSemantics: true,
      child: Material(
        color: isPicked ? colors.primary : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: isPicked ? colors.primary : colors.outline),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() {
            if (!_days.remove(day)) {
              _days.add(day);
            }
          }),
          child: SizedBox(
            height: 44,
            child: Center(
              child: FittedBox(
                child: Text(
                  shortWeekdayNames[day - 1],
                  style: TextStyle(
                    color: isPicked ? colors.onPrimary : colors.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The weekdays in full, Monday first, for screen readers.
const List<String> fullWeekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// One attribute: its [label] in a fixed column on the left, its control
/// on the right, and a line under it unless [isLast].
class _Attribute extends StatelessWidget {
  const _Attribute({
    required this.label,
    required this.child,
    this.alignTop = false,
    this.isLast = false,
  });

  final String label;
  final Widget child;
  final bool alignTop;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: Spacing.small),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: alignTop
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 96,
            child: Padding(
              padding: EdgeInsets.only(top: alignTop ? 14 : 0),
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

/// A number field with − and + beside it. The number can be typed.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.field,
    required this.label,
    required this.onNudge,
    this.suffix,
  });

  final TextEditingController field;
  final String label;
  final ValueChanged<int> onNudge;
  final String? suffix;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton.outlined(
          tooltip: '$label: fewer',
          onPressed: () => onNudge(-1),
          icon: const Icon(Icons.remove),
        ),
        const SizedBox(width: Spacing.small),
        Expanded(
          child: Semantics(
            label: label,
            child: TextField(
              controller: field,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              decoration: InputDecoration(suffixText: suffix),
            ),
          ),
        ),
        const SizedBox(width: Spacing.small),
        IconButton.outlined(
          tooltip: '$label: more',
          onPressed: () => onNudge(1),
          icon: const Icon(Icons.add),
        ),
      ],
    );
  }
}
