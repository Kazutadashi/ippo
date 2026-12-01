// SPDX-License-Identifier: GPL-3.0-or-later

/// One exercise on one day: its sets as a table, every attribute of a
/// set editable in place.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/clock_time.dart';
import '../../../core/dates.dart';
import '../../../core/number_input.dart';
import '../../../core/save_or_show_error.dart';
import '../../../core/undo_message.dart';
import '../../../core/widgets/section_card.dart';
import '../exercise.dart';
import '../exercise_actions.dart';
import '../exercise_log.dart';
import '../exercise_set.dart';
import 'exercise_form_screen.dart';
import 'set_fields.dart';

/// The sets of one exercise on [day], one row per set and one column
/// per attribute: reps (or seconds), added weight, time, and a note.
/// The last row is empty, to add a set. Below, the last session before,
/// to compare.
///
/// Every change is saved as soon as a field is left, as on the tracker.
class ExerciseDayScreen extends StatelessWidget {
  /// Creates the screen.
  const ExerciseDayScreen({
    super.key,
    required this.appState,
    required this.exerciseId,
    required this.day,
  });

  /// The app-wide state.
  final AppState appState;

  /// The exercise shown.
  final String exerciseId;

  /// The day shown.
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final log = ExerciseLog.of(appState);
        final exercise = log.exercises[exerciseId]!;
        final date = formatDate(day);
        final sets = log.setsOn(date, exerciseId);
        final previous = log.previousSessionOf(exerciseId, date);
        final goal = log.goalOn(exerciseId, date);
        final hint = goal != null && goal.measuredIn == exercise.measuredIn
            ? goal.value
            : null;
        return Scaffold(
          appBar: AppBar(
            title: Text(exercise.name),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (context) => ExerciseFormScreen(
                      appState: appState,
                      exercise: exercise,
                    ),
                  ),
                ),
                child: const Text('Edit'),
              ),
            ],
          ),
          body: ListView(
            padding: belowNavigationBar(context, const EdgeInsets.all(16)),
            children: [
              Text(
                describeToday(day),
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: Spacing.small),
              SectionCard(
                children: [
                  _HeaderRow(unit: exercise.measuredIn),
                  for (final (index, set) in sets.indexed)
                    _SetRow(
                      key: ValueKey(set.id),
                      appState: appState,
                      number: index + 1,
                      set: set,
                    ),
                  _NewSetRow(
                    // A new key once a set is added, so the row is empty
                    // again.
                    key: ValueKey('new-${sets.length}'),
                    appState: appState,
                    exercise: exercise,
                    date: date,
                    number: sets.length + 1,
                    sets: sets,
                    hint: hint,
                  ),
                ],
              ),
              if (previous != null) ...[
                const SizedBox(height: Spacing.medium),
                Text(
                  'Last time, ${describeDayOf(previous.date)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: Spacing.small),
                SectionCard(
                  children: [
                    for (final (index, set) in previous.sets.indexed)
                      _ReadOnlyRow(number: index + 1, set: set),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// The widths of the table's columns: set number, value, weight, time,
/// note.
const double _numberWidth = 32;
const double _noteWidth = 48;

/// A table row: the set number, then three equal columns, then the note.
Widget _tableRow({
  required Widget number,
  required Widget value,
  required Widget weight,
  required Widget time,
  required Widget note,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        SizedBox(width: _numberWidth, child: number),
        Expanded(child: value),
        const SizedBox(width: Spacing.small),
        Expanded(child: weight),
        const SizedBox(width: Spacing.small),
        Expanded(child: time),
        SizedBox(width: _noteWidth, child: note),
      ],
    ),
  );
}

/// The column names.
class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.unit});

  final MeasuredIn unit;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return _tableRow(
      number: Text('Set', style: style),
      value: Text(unit == MeasuredIn.reps ? 'Reps' : 'Seconds', style: style),
      weight: Text('Weight (kg)', style: style),
      time: Text('Time', style: style),
      note: const SizedBox(),
    );
  }
}

/// A saved set, every attribute editable.
class _SetRow extends StatelessWidget {
  const _SetRow({
    super.key,
    required this.appState,
    required this.number,
    required this.set,
  });

  final AppState appState;
  final int number;
  final ExerciseSet set;

  ExerciseActions get _actions => ExerciseActions(appState);

  Future<void> _commitValue(BuildContext context, String text) async {
    if (text.isEmpty) {
      final messenger = ScaffoldMessenger.of(context);
      final deleted = await saveOrShowError(
        context,
        () => _actions.deleteSet(set.id),
      );
      if (deleted) {
        showUndoMessage(
          messenger,
          message: 'Set deleted.',
          onUndo: () => _actions.restoreSet(set.id),
        );
      }
      return;
    }
    final value = int.tryParse(text);
    if (value != null) {
      await saveOrShowError(context, () => _actions.setValue(set, value));
    }
  }

  Future<void> _commitWeight(BuildContext context, String text) async {
    final weight = text.isEmpty ? null : parseAmount(text);
    if (text.isNotEmpty && weight == null) {
      return;
    }
    await saveOrShowError(context, () => _actions.setWeight(set, weight));
  }

  Future<void> _pickTime(BuildContext context) async {
    final start = set.doneAt;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: start.hour, minute: start.minute),
      helpText: 'Set $number done at',
    );
    if (picked != null && context.mounted) {
      await saveOrShowError(
        context,
        () => _actions.setTime(set, ClockTime(picked.hour, picked.minute)),
      );
    }
  }

  Future<void> _editNote(BuildContext context) async {
    final note = await showDialog<String>(
      context: context,
      builder: (context) => _NoteDialog(number: number, note: set.note ?? ''),
    );
    if (note != null && note.trim() != (set.note ?? '') && context.mounted) {
      await saveOrShowError(context, () => _actions.setNote(set, note));
    }
  }

  @override
  Widget build(BuildContext context) {
    final weight = set.weightKg;
    final hasNote = set.note != null;
    return _tableRow(
      number: Text('$number'),
      value: CommitField(
        text: '${set.value}',
        isFilled: true,
        isLast: false,
        semanticLabel: 'Set $number, ${set.measuredIn.unit}',
        onCommit: (text) => _commitValue(context, text),
      ),
      weight: CommitField(
        text: weight == null ? '' : formatAmount(weight),
        hint: '—',
        allowsDecimals: true,
        semanticLabel: 'Set $number, added weight in kilograms',
        onCommit: (text) => _commitWeight(context, text),
      ),
      time: OutlinedButton(
        onPressed: () => _pickTime(context),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(set.doneAt.shown),
      ),
      note: IconButton(
        tooltip: hasNote ? 'Note: ${set.note}' : 'Add a note to set $number',
        icon: Icon(hasNote ? Icons.sticky_note_2 : Icons.edit_note),
        onPressed: () => _editNote(context),
      ),
    );
  }
}

/// The empty row at the end: typing reps (or seconds) adds a set.
class _NewSetRow extends StatelessWidget {
  const _NewSetRow({
    super.key,
    required this.appState,
    required this.exercise,
    required this.date,
    required this.number,
    required this.sets,
    required this.hint,
  });

  final AppState appState;
  final Exercise exercise;
  final String date;
  final int number;
  final List<ExerciseSet> sets;
  final int? hint;

  Future<void> _commit(BuildContext context, String text) async {
    final value = int.tryParse(text);
    if (value == null) {
      return;
    }
    final nextNumber = sets.fold(
      1,
      (next, set) => set.setNumber >= next ? set.setNumber + 1 : next,
    );
    await saveOrShowError(
      context,
      () => ExerciseActions(appState).recordSet(
        date: date,
        exercise: exercise,
        setNumber: nextNumber,
        value: value,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return _tableRow(
      number: Text('$number', style: TextStyle(color: muted)),
      value: CommitField(
        text: '',
        hint: hint?.toString(),
        semanticLabel: 'New set, ${exercise.measuredIn.unit}',
        onCommit: (text) => _commit(context, text),
      ),
      weight: const SizedBox(),
      time: const SizedBox(),
      note: const SizedBox(),
    );
  }
}

/// A set of the last session, as plain text.
class _ReadOnlyRow extends StatelessWidget {
  const _ReadOnlyRow({required this.number, required this.set});

  final int number;
  final ExerciseSet set;

  @override
  Widget build(BuildContext context) {
    final weight = set.weightKg;
    return _tableRow(
      number: Text('$number'),
      value: Text('${set.value} ${set.measuredIn.unit}'),
      weight: Text(weight == null ? '—' : '${formatAmount(weight)} kg'),
      time: Text(set.doneAt.shown),
      note: set.note == null
          ? const SizedBox()
          : Tooltip(
              message: set.note!,
              child: const Icon(Icons.sticky_note_2_outlined),
            ),
    );
  }
}

/// A small dialog to type a set's note.
class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.number, required this.note});

  final int number;
  final String note;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final TextEditingController _field = TextEditingController(
    text: widget.note,
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Note for set ${widget.number}'),
      content: TextField(
        controller: _field,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Note'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_field.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
