// SPDX-License-Identifier: GPL-3.0-or-later

/// Logging what was done of one exercise on one day: the exercise is
/// "stamped" onto the day as a list of sets, filled in from its goal,
/// and each number can be changed before saving.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/dates.dart';
import '../../../core/number_input.dart';
import '../../../core/save_or_show_error.dart';
import '../../../core/widgets/day_bar.dart';
import '../../../core/widgets/discard_guard.dart';
import '../../../core/widgets/section_card.dart';
import '../exercise.dart';
import '../exercise_actions.dart';
import '../exercise_goal.dart';
import '../exercise_log.dart';
import '../exercise_set.dart';
import 'exercise_form_screen.dart';

/// The sets of [exercise] on [day], as a list of rows to fill in.
///
/// With sets already saved that day, the rows are those sets. Without,
/// the rows are a stamp of what was planned: the goal's sets (3 rows of
/// 20 for "3 × 20"), or else the last session's sets, or else one empty
/// row. Nothing is saved until Save, and only what changed is written.
/// An empty row is skipped; emptying a saved set deletes it.
class ExerciseLogScreen extends StatefulWidget {
  /// Creates the screen.
  const ExerciseLogScreen({
    super.key,
    required this.appState,
    required this.exercise,
    required this.day,
  });

  /// The app-wide state.
  final AppState appState;

  /// The exercise logged.
  final Exercise exercise;

  /// The day the sets count for.
  final DateTime day;

  @override
  State<ExerciseLogScreen> createState() => _ExerciseLogScreenState();
}

/// Where the rows came from when the screen opened, said once above
/// them, so it is plain that a stamp is not saved yet.
enum _Source { saved, goal, lastSession, empty }

class _ExerciseLogScreenState extends State<ExerciseLogScreen> {
  late final ExerciseLog _log = ExerciseLog.of(widget.appState);
  late final String _date = formatDate(widget.day);
  late final List<ExerciseSet> _savedSets = _log.setsOn(
    _date,
    widget.exercise.id,
  );
  late final ExerciseGoal? _goal = _log.goalOn(widget.exercise.id, _date);
  late final ({String date, List<ExerciseSet> sets})? _previous = _log
      .previousSessionOf(widget.exercise.id, _date);

  final List<_Row> _rows = [];
  late final _Source _source;
  String? _problem;

  @override
  void initState() {
    super.initState();
    final goal = _goal;
    final previous = _previous;
    final unit = widget.exercise.measuredIn;
    if (_savedSets.isNotEmpty) {
      _source = _Source.saved;
      for (final set in _savedSets) {
        _rows.add(_Row.of(set.value, set.weightKg, set.measuredIn, set));
      }
    } else if (goal != null && goal.measuredIn == unit) {
      _source = _Source.goal;
      for (var count = 0; count < goal.sets; count++) {
        _rows.add(_Row.of(goal.value, null, unit, null));
      }
    } else if (previous != null &&
        previous.sets.every((set) => set.measuredIn == unit)) {
      _source = _Source.lastSession;
      for (final set in previous.sets) {
        _rows.add(_Row.of(set.value, set.weightKg, unit, null));
      }
    } else {
      _source = _Source.empty;
      _rows.add(_Row.of(null, null, unit, null));
    }
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  /// Adds a row like the last one, as the next set is usually the same.
  void _addRow() {
    final last = _rows.isEmpty ? null : _rows.last;
    setState(() {
      _rows.add(
        _Row.of(
          int.tryParse(last?.value.text.trim() ?? ''),
          parseAmount(last?.weight.text.trim() ?? ''),
          widget.exercise.measuredIn,
          null,
        ),
      );
    });
  }

  void _removeRow(_Row row) {
    setState(() => _rows.remove(row));
    // Disposed after this frame, once its fields are gone from screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => row.dispose());
  }

  /// The rows as numbers, or null if one holds something that is not a
  /// number (then [_problem] says which).
  List<SetRow>? _readRows() {
    final rows = <SetRow>[];
    for (final (index, row) in _rows.indexed) {
      final valueText = row.value.text.trim();
      final weightText = row.weight.text.trim();
      final value = valueText.isEmpty ? null : int.tryParse(valueText);
      final weightKg = weightText.isEmpty ? null : parseAmount(weightText);
      if ((valueText.isNotEmpty && (value == null || value < 0)) ||
          (weightText.isNotEmpty && (weightKg == null || weightKg < 0))) {
        _problem =
            'Set ${index + 1}: please enter whole ${_unitWord(row.unit)} '
            'and a weight in kg (or leave the weight empty).';
        return null;
      }
      rows.add((existing: row.existing, value: value, weightKg: weightKg));
    }
    _problem = null;
    return rows;
  }

  Future<void> _save() async {
    final rows = _readRows();
    setState(() {});
    if (rows == null) {
      return;
    }
    final saved = await saveOrShowError(
      context,
      () => ExerciseActions(widget.appState).saveDay(
        exercise: widget.exercise,
        date: _date,
        savedSets: _savedSets,
        rows: rows,
      ),
    );
    if (saved && mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Opens the exercise's builder. This screen closes first, as the
  /// goal it was filled in from may change.
  void _editExercise() {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (context) => ExerciseFormScreen(
          appState: widget.appState,
          exercise: widget.exercise,
        ),
      ),
    );
  }

  /// Everything the user can change here, for the discard guard.
  String _snapshot() =>
      [for (final row in _rows) '${row.value.text}|${row.weight.text}']
          .join('\n');

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final goal = _goal;
    final previous = _previous;
    return DiscardGuard(
      snapshot: _snapshot,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Close without saving',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: Text(widget.exercise.name),
          actions: [
            IconButton(
              tooltip: 'Edit exercise',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _editExercise,
            ),
            AppBarSaveButton(onPressed: _save),
          ],
        ),
        body: ListView(
          padding: belowNavigationBar(context, const EdgeInsets.all(16)),
          children: [
            InfoRow(
              values: [
                InfoValue(label: 'Day', value: describeDay(widget.day)),
                InfoValue(
                  label: 'Goal',
                  value: goal == null
                      ? 'None'
                      : goal.isPlannedOn(widget.day)
                      ? goal.describe()
                      : '${goal.describeDays()} · ${goal.describe()}',
                ),
              ],
            ),
            if (previous != null) ...[
              const SizedBox(height: Spacing.medium),
              Text(
                'Last time (${describeDayOf(previous.date)}): '
                '${previous.sets.map((set) => set.value).join(' · ')} '
                '${previous.sets.first.measuredIn.unit}',
                style: textTheme.bodyMedium?.copyWith(color: muted),
              ),
            ],
            const SizedBox(height: 20),
            NoteText(switch (_source) {
              _Source.saved =>
                'Saved sets. Change a number, or empty a set '
                    'to delete it.',
              _Source.goal =>
                'Filled in from the goal, not saved yet. '
                    'Change any number to what you did, then Save.',
              _Source.lastSession =>
                'Filled in from last time, not saved '
                    'yet. Change any number to what you did, then Save.',
              _Source.empty => 'Enter what you did, then Save.',
            }),
            const SizedBox(height: Spacing.medium),
            for (final (index, row) in _rows.indexed)
              _SetRowFields(
                key: ObjectKey(row),
                number: index + 1,
                row: row,
                onRemove: () => _removeRow(row),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _addRow,
                icon: const Icon(Icons.add),
                label: const Text('Add set'),
              ),
            ),
            if (_problem != null) ...[
              const SizedBox(height: Spacing.small),
              ProblemText(_problem!),
            ],
          ],
        ),
      ),
    );
  }
}

/// `reps` or `seconds`.
String _unitWord(MeasuredIn unit) =>
    unit == MeasuredIn.reps ? 'reps' : 'seconds';

/// One row's fields and the saved set it shows, if any.
class _Row {
  _Row(this.value, this.weight, this.unit, this.existing);

  /// A row holding [value] and [weightKg] (either may be null).
  factory _Row.of(
    int? value,
    double? weightKg,
    MeasuredIn unit,
    ExerciseSet? existing,
  ) {
    return _Row(
      TextEditingController(text: value == null ? '' : '$value'),
      TextEditingController(
        text: weightKg == null ? '' : formatAmount(weightKg),
      ),
      unit,
      existing,
    );
  }

  final TextEditingController value;
  final TextEditingController weight;
  final MeasuredIn unit;
  final ExerciseSet? existing;

  void dispose() {
    value.dispose();
    weight.dispose();
  }
}

/// A set's row: its number, the reps (or seconds), the added weight,
/// and a button that removes the row.
class _SetRowFields extends StatelessWidget {
  const _SetRowFields({
    super.key,
    required this.number,
    required this.row,
    required this.onRemove,
  });

  final int number;
  final _Row row;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final unitLabel = row.unit == MeasuredIn.reps ? 'Reps' : 'Seconds';
    return Padding(
      padding: const EdgeInsets.only(bottom: Spacing.small),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              'Set $number',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          Expanded(
            flex: 3,
            child: TextField(
              controller: row.value,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              decoration: InputDecoration(labelText: unitLabel),
            ),
          ),
          const SizedBox(width: Spacing.small),
          Expanded(
            flex: 2,
            child: TextField(
              controller: row.weight,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textAlign: TextAlign.center,
              decoration: const InputDecoration(labelText: '+ kg'),
            ),
          ),
          IconButton(
            tooltip: 'Remove set $number',
            icon: const Icon(Icons.close),
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
