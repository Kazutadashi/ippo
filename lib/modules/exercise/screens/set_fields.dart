// SPDX-License-Identifier: GPL-3.0-or-later

/// Logging sets by typing them: one small number field per set.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/save_or_show_error.dart';
import '../../../core/undo_message.dart';
import '../exercise.dart';
import '../exercise_actions.dart';
import '../exercise_set.dart';

/// A number field that saves itself: it shows [text], and when it loses
/// focus with something else typed in, calls [onCommit] with what was
/// typed. Pressing Next or Done on the keyboard moves the focus on, so
/// that saves too.
///
/// While it has focus, a change to [text] (from a sync, say) does not
/// overwrite what is being typed.
class CommitField extends StatefulWidget {
  /// Creates the field.
  const CommitField({
    super.key,
    required this.text,
    required this.onCommit,
    this.hint,
    this.isFilled = false,
    this.allowsDecimals = false,
    this.isLast = true,
    this.semanticLabel,
    this.isEnabled = true,
    this.autofocus = false,
    this.onLeftEmpty,
  });

  /// The saved value, as shown when the field is not being edited.
  final String text;

  /// Called with the typed text when it differs from [text].
  final ValueChanged<String> onCommit;

  /// Faint text shown while the field is empty, such as the goal.
  final String? hint;

  /// Whether the field shows a saved value (tinted) rather than an empty
  /// one (outlined).
  final bool isFilled;

  /// Whether a decimal point can be typed (for weights).
  final bool allowsDecimals;

  /// Whether this is the last field of its row: the keyboard then shows
  /// Done instead of Next.
  final bool isLast;

  /// What the field is, for screen readers, such as "Set 2, reps".
  final String? semanticLabel;

  /// Whether the field can be typed in.
  final bool isEnabled;

  /// Whether the field takes the focus as soon as it appears.
  final bool autofocus;

  /// Called when the field loses focus still empty and nothing was
  /// saved in it: for a field that should then go away.
  final VoidCallback? onLeftEmpty;

  @override
  State<CommitField> createState() => _CommitFieldState();
}

class _CommitFieldState extends State<CommitField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.text,
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(CommitField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _controller.text != widget.text) {
      _controller.text = widget.text;
    }
  }

  void _onFocusChange() {
    if (!mounted) {
      return;
    }
    if (_focus.hasFocus) {
      return;
    }
    final typed = _controller.text.trim();
    if (typed != widget.text) {
      widget.onCommit(typed);
    } else if (typed.isEmpty) {
      widget.onLeftEmpty?.call();
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final filled = widget.isFilled;
    return Semantics(
      label: widget.semanticLabel,
      textField: true,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        enabled: widget.isEnabled,
        keyboardType: TextInputType.numberWithOptions(
          decimal: widget.allowsDecimals,
        ),
        inputFormatters: [
          widget.allowsDecimals
              ? FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
              : FilteringTextInputFormatter.digitsOnly,
        ],
        textAlign: TextAlign.center,
        textInputAction: widget.isLast
            ? TextInputAction.done
            : TextInputAction.next,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: filled ? FontWeight.w600 : null,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: InputDecoration(
          hintText: widget.hint,
          // Faint, so a goal shown in an empty field never looks like a
          // logged set.
          hintStyle: TextStyle(
            color: colors.onSurfaceVariant.withValues(alpha: 0.45),
            fontWeight: FontWeight.w400,
          ),
          filled: filled,
          fillColor: colors.secondaryContainer,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          // A saved set is a tinted box without an outline; an empty
          // one is outlined, waiting to be typed in.
          enabledBorder: filled
              ? OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                )
              : OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }
}

/// The sets of one exercise on one day, as a row of number fields: one
/// per saved set, then empty ones for the sets still to do, then a +
/// that adds another empty one.
///
/// Typing a number into an empty field logs a set of exactly that. A
/// saved set can be retyped to change it, or emptied to delete it (with
/// Undo). A field added with + takes the focus at once and goes away if
/// it is left empty. Nothing is logged that was not typed: [hint] (the goal's reps
/// or seconds) is only shown faintly in the empty fields.
class SetFields extends StatefulWidget {
  /// Creates the row.
  const SetFields({
    super.key,
    required this.appState,
    required this.exercise,
    required this.date,
    required this.sets,
    required this.slots,
    required this.hint,
  });

  /// The app-wide state, to save through.
  final AppState appState;

  /// The exercise.
  final Exercise exercise;

  /// The day the sets count for, `YYYY-MM-DD`.
  final String date;

  /// The day's saved sets, in the order logged.
  final List<ExerciseSet> sets;

  /// How many fields to show before any + is pressed: the goal's sets on
  /// a planned day, else 1. Saved sets fill them first.
  final int slots;

  /// The goal's reps (or seconds), shown faintly in empty fields.
  final int? hint;

  @override
  State<SetFields> createState() => _SetFieldsState();
}

class _SetFieldsState extends State<SetFields> {
  /// Empty fields added with +. Each goes away again if it is left
  /// empty, so a + pressed by mistake leaves nothing behind.
  int _extra = 0;

  /// Whether the field just added with + should take the focus.
  bool _focusNewField = false;

  int get _emptyCount {
    final planned = widget.slots - widget.sets.length;
    return (planned > 0 ? planned : 0) + _extra;
  }

  ExerciseActions get _actions => ExerciseActions(widget.appState);

  String get _unit =>
      widget.exercise.measuredIn == MeasuredIn.reps ? 'reps' : 'seconds';

  /// Takes away a field added with + that was left empty.
  void _removeExtra() {
    if (mounted && _extra > 0) {
      setState(() {
        _extra--;
        _focusNewField = false;
      });
    }
  }

  /// Saves what was typed into the saved set [set].
  Future<void> _commitSaved(ExerciseSet set, String text) async {
    if (!mounted) {
      return;
    }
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
    if (value != null && value != set.value) {
      await saveOrShowError(context, () => _actions.setValue(set, value));
    }
  }

  /// Logs what was typed into an empty field as a new set.
  Future<void> _commitNew(String text) async {
    final value = int.tryParse(text);
    if (value == null || !mounted) {
      return;
    }
    // A field added with + is used up by this set.
    if (widget.sets.length >= widget.slots && _extra > 0) {
      setState(() {
        _extra--;
        _focusNewField = false;
      });
    }
    final nextNumber = widget.sets.fold(
      1,
      (next, set) => set.setNumber >= next ? set.setNumber + 1 : next,
    );
    await saveOrShowError(
      context,
      () => _actions.recordSet(
        date: widget.date,
        exercise: widget.exercise,
        setNumber: nextNumber,
        value: value,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sets = widget.sets;
    final total = sets.length + _emptyCount;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var index = 0; index < total; index++)
          SizedBox(
            width: 64,
            child: CommitField(
              // By position, so the focus stays put when a set is saved
              // and its field turns from empty to filled.
              key: ValueKey('slot-$index'),
              text: index < sets.length ? '${sets[index].value}' : '',
              hint: index < sets.length ? null : widget.hint?.toString(),
              isFilled: index < sets.length,
              isLast: index == total - 1,
              autofocus: _focusNewField && index == total - 1,
              onLeftEmpty: index >= total - _extra ? _removeExtra : null,
              semanticLabel: 'Set ${index + 1}, $_unit',
              onCommit: (text) => index < sets.length
                  ? _commitSaved(sets[index], text)
                  : _commitNew(text),
            ),
          ),
        SizedBox(
          width: 48,
          height: 48,
          child: IconButton.outlined(
            tooltip: 'Another set of ${widget.exercise.name}',
            onPressed: () => setState(() {
              _extra++;
              _focusNewField = true;
            }),
            icon: const Icon(Icons.add),
          ),
        ),
      ],
    );
  }
}
