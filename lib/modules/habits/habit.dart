// SPDX-License-Identifier: GPL-3.0-or-later

/// A habit, and one day's entry for it.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/dates.dart';
import '../../core/events/things.dart';
import '../../core/theme.dart';
import 'habit_frequency.dart';

/// The value types a habit can have. The names are stored in the data and
/// must never change. The app currently creates yes/no habits only.
const List<String> habitValueTypes = [
  'yes_no',
  'number',
  'duration',
  'time_of_day',
];

/// The longest name allowed for a habit.
const int maximumHabitNameLength = 60;

/// A habit, such as "Read 10 pages". Created by `habit_created`; see
/// "Module: habits" in `docs/data-format.md`.
class Habit {
  /// Creates a habit.
  const Habit({
    required this.id,
    required this.name,
    required this.valueType,
    required this.color,
    required this.isArchived,
    required this.isDeleted,
    this.frequency = HabitFrequency.everyDay,
    this.description,
    this.createdDate,
  });

  /// Reads a habit from its collected events. Returns null if the data is
  /// not a valid habit.
  static Habit? fromRecord(ThingRecord record) {
    final name = record.fields['name'];
    final valueType = record.fields['value_type'];
    if (name is! String || name.trim().isEmpty) {
      return null;
    }
    if (valueType is! String || !habitValueTypes.contains(valueType)) {
      return null;
    }
    return Habit(
      id: record.id,
      name: name,
      valueType: valueType,
      // A color that is not `#RRGGBB` is treated as no color.
      color: parseHexColor(record.fields['color']),
      isArchived: record.fields['archived'] == true,
      isDeleted: record.isDeleted,
      frequency: HabitFrequency.fromJson(record.fields['frequency']),
      description: _descriptionFrom(record.fields['description']),
      createdDate: formatDate(currentDay(record.createdAtUtc.toLocal())),
    );
  }

  /// The day (`YYYY-MM-DD`) the habit was made on, as lived where it
  /// was made; null when not known.
  final String? createdDate;

  /// The habit's id.
  final String id;

  /// The habit's name.
  final String name;

  /// What the habit means, in the user's words, such as "Review the
  /// day's flashcards" for a habit named "Anki"; null if none. Shown in
  /// the habit's form (tap its name), so short names stay
  /// understandable.
  final String? description;

  /// What is recorded each day: `yes_no`, `number`, ...
  final String valueType;

  /// The color the user picked, or null to use the accent color.
  final Color? color;

  /// The color to draw the habit in, on a screen with [theme].
  ///
  /// Without a color of its own, a habit uses the accent color. A
  /// picked color keeps its hue in light and dark mode alike, made just
  /// light or dark enough to read on the background: a yellow habit is
  /// a deeper yellow in light mode.
  Color displayColor(ThemeData theme) {
    final color = this.color;
    if (color == null) {
      return theme.colorScheme.primary;
    }
    return habitColorAsShown(color, theme);
  }

  /// The color for the habit's name in [theme]: its own color (or the
  /// accent), made dark or light enough to read as text (4.5:1 on the
  /// cards), which is more than marks such as ticks need.
  Color textColor(ThemeData theme) => readableOn(
    color ?? theme.colorScheme.primary,
    theme.colorScheme.surfaceContainer,
    minimum: textContrast,
  );

  /// How often the habit is meant to be done; every day by default.
  final HabitFrequency frequency;

  /// Whether the habit is hidden without being deleted.
  final bool isArchived;

  /// Whether the habit was deleted.
  final bool isDeleted;
}

/// [value] if it is text with something in it, trimmed; else null.
String? _descriptionFrom(Object? value) {
  if (value is! String || value.trim().isEmpty) {
    return null;
  }
  return value.trim();
}

/// One day's entry for a habit. Created by `habit_entry_recorded`.
class HabitEntry {
  /// Creates an entry.
  const HabitEntry({
    required this.id,
    required this.habitId,
    required this.date,
    required this.value,
    required this.isDeleted,
  });

  /// Reads an entry from its collected events. Returns null if the data
  /// is not valid.
  static HabitEntry? fromRecord(ThingRecord record) {
    final habitId = record.fields['habit_id'];
    final date = record.fields['date'];
    if (habitId is! String || date is! String || !isValidDate(date)) {
      return null;
    }
    return HabitEntry(
      id: record.id,
      habitId: habitId,
      date: date,
      value: record.fields['value'],
      isDeleted: record.isDeleted,
    );
  }

  /// The entry's id.
  final String id;

  /// The habit.
  final String habitId;

  /// The day it counts for, `YYYY-MM-DD`.
  final String date;

  /// The recorded value: `true` or `false` for a yes/no habit. It may be
  /// missing (a skipped day, from other tools).
  final Object? value;

  /// Whether the entry was deleted.
  final bool isDeleted;
}

/// Checks a habit name the user typed. Returns null if it is fine, or a
/// message explaining what is wrong.
String? checkHabitName(String name) {
  if (name.trim().isEmpty) {
    return 'Please enter a name.';
  }
  if (name.trim().length > maximumHabitNameLength) {
    return 'Please use at most $maximumHabitNameLength characters.';
  }
  return null;
}
