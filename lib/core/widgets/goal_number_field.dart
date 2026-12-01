// SPDX-License-Identifier: GPL-3.0-or-later

/// A whole-number field for a goal, such as "Steps a day", that saves
/// itself when left.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A labeled field for a whole number, such as a goal of 8,000 steps.
///
/// It saves itself: when it loses focus (or Done is pressed) with a
/// different number typed in, it calls [onCommit] with the number, or
/// with null when it was emptied (or 0 was typed), meaning "no goal".
/// While it has focus, a change to [value] (from a sync, say) does not
/// overwrite what is being typed.
class GoalNumberField extends StatefulWidget {
  /// Creates the field.
  const GoalNumberField({
    super.key,
    required this.label,
    required this.value,
    required this.onCommit,
    this.suffix,
    this.hint,
    this.most = 1000000,
  });

  /// What the number is, such as `Steps a day`.
  final String label;

  /// The saved number, or null for none (an empty field).
  final int? value;

  /// Called with the new number, or null for none.
  final ValueChanged<int?> onCommit;

  /// The unit after the number, such as `kcal`.
  final String? suffix;

  /// Faint text in the empty field, such as `None`.
  final String? hint;

  /// The largest number allowed; more is saved as this.
  final int most;

  @override
  State<GoalNumberField> createState() => _GoalNumberFieldState();
}

class _GoalNumberFieldState extends State<GoalNumberField> {
  late final TextEditingController _controller = TextEditingController(
    text: _shown(widget.value),
  );
  final FocusNode _focus = FocusNode();

  static String _shown(int? value) => value == null ? '' : '$value';

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(GoalNumberField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && _controller.text != _shown(widget.value)) {
      _controller.text = _shown(widget.value);
    }
  }

  void _onFocusChange() {
    if (!mounted || _focus.hasFocus) {
      return;
    }
    final typed = int.tryParse(_controller.text.trim());
    // 0 means no goal, like an empty field.
    final number = typed == null || typed <= 0
        ? null
        : typed.clamp(1, widget.most);
    _controller.text = _shown(number);
    if (number != widget.value) {
      widget.onCommit(number);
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
    return TextField(
      controller: _controller,
      focusNode: _focus,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _focus.unfocus(),
      onTapOutside: (_) => _focus.unfocus(),
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: widget.hint,
        suffixText: widget.suffix,
      ),
    );
  }
}
