// SPDX-License-Identifier: GPL-3.0-or-later

/// A field for one value of the day, such as the steps or the weight,
/// that saves itself when the typing is done: the one way a logged
/// value is saved on a module's tab.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// A labeled field showing a saved value, which saves itself.
///
/// When the field loses focus, or Done is pressed, with something new
/// typed in, [onSave] is called with the text. It returns null once
/// saved, or a short problem to show under the field. A field emptied
/// goes back to the saved value: emptying does not delete anything.
///
/// A check at the end of the field shows the value is saved; there is
/// no Save button to press. Saving on a deliberate end of typing (not
/// on every key) keeps half-typed numbers out of the data.
class SaveOnLeaveField extends StatefulWidget {
  /// Creates the field.
  const SaveOnLeaveField({
    super.key,
    required this.label,
    required this.savedText,
    required this.onSave,
    this.suffixText,
    this.helperText,
    this.allowsDecimals = false,
  });

  /// What the value is, such as `Steps`.
  final String label;

  /// The saved value as text, or empty for none yet.
  final String savedText;

  /// Saves the typed text; returns null when saved, else a problem.
  final Future<String?> Function(String text) onSave;

  /// The unit after the value, such as `kg`.
  final String? suffixText;

  /// A short fact under the field, such as the last weighing.
  final String? helperText;

  /// Whether a decimal point can be typed.
  final bool allowsDecimals;

  @override
  State<SaveOnLeaveField> createState() => _SaveOnLeaveFieldState();
}

class _SaveOnLeaveFieldState extends State<SaveOnLeaveField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.savedText,
  );
  final FocusNode _focus = FocusNode();
  String? _problem;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(SaveOnLeaveField old) {
    super.didUpdateWidget(old);
    // Another day, or the value changed elsewhere: show the saved one,
    // unless it is being typed in.
    if (!_focus.hasFocus && old.savedText != widget.savedText) {
      _controller.text = widget.savedText;
      _problem = null;
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocusChange);
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (!_focus.hasFocus) {
      _save();
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _save() async {
    final typed = _controller.text.trim();
    if (typed.isEmpty) {
      _controller.text = widget.savedText;
      setState(() => _problem = null);
      return;
    }
    if (typed == widget.savedText) {
      return;
    }
    final problem = await widget.onSave(typed);
    if (!mounted) {
      return;
    }
    if (problem == null) {
      HapticFeedback.selectionClick();
    }
    setState(() => _problem = problem);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isSaved =
        !_focus.hasFocus &&
        widget.savedText.isNotEmpty &&
        _controller.text.trim() == widget.savedText;
    return TextField(
      controller: _controller,
      focusNode: _focus,
      keyboardType: TextInputType.numberWithOptions(
        decimal: widget.allowsDecimals,
      ),
      textInputAction: TextInputAction.done,
      onSubmitted: (_) => _focus.unfocus(),
      onTapOutside: (_) => _focus.unfocus(),
      decoration: InputDecoration(
        labelText: widget.label,
        suffixText: widget.suffixText,
        helperText: _problem == null ? widget.helperText : null,
        errorText: _problem,
        // A card's white, so the field stands on the gray page.
        filled: true,
        fillColor: colors.surfaceContainer,
        suffixIcon: isSaved
            ? Semantics(
                label: 'Saved',
                child: Icon(Icons.check, color: colors.primary, size: 20),
              )
            : null,
      ),
    );
  }
}
