// SPDX-License-Identifier: GPL-3.0-or-later

/// The two data files, and gathering every other event file into them.
///
/// All of Ippo's data is in two files in `events/`, shared by every
/// device: `foods.jsonl`, the food list (the foods themselves, which
/// can be shared with other people), and `events.jsonl`, everything
/// else. See "Files and folders" in `docs/data-format.md`.
///
/// Any other file in `events/` is gathered in: a sync tool's conflict
/// copy (two devices wrote at the same time), or a file in the older
/// layout of one file per device. Its events that the two files lack
/// are appended to them, then the file is copied to `backups/` and
/// removed from `events/`. Nothing is ever overwritten, and the original
/// file stays in the backups.
library;

import 'dart:convert';

import '../dates.dart';
import '../storage/data_folder.dart';
import 'event_log_reader.dart';
import 'monthly_backup.dart';

/// The file of everything but the food list.
const String eventsFileName = 'events.jsonl';

/// The file of the food list.
const String foodsFileName = 'foods.jsonl';

/// The event types of the food list: the foods themselves, not what was
/// eaten (each diary entry keeps its own copy of the food's values).
const Set<String> _foodListTypes = {
  'food_created',
  'food_changed',
  'food_deleted',
  'food_restored',
};

/// The file (in `events/`) an event of [module] and [type] goes to.
String eventFileFor(String module, String type) =>
    module == 'food' && _foodListTypes.contains(type)
    ? foodsFileName
    : eventsFileName;

/// Gathers every other file in `events/` into the two data files (see
/// the library comment). Hidden files (a sync tool's unfinished ones)
/// are left alone. Returns how many events were added.
///
/// Safe to stop at any moment: an event already in the two files is
/// never added again, and a file is only removed after its copy is in
/// `backups/`. Throws [DataFolderException] if the folder cannot be read
/// or written.
Future<int> gatherEventFiles(DataFolder dataFolder, DateTime now) async {
  final names = await dataFolder.listFileNames(eventsFolderName);
  final others = [
    for (final name in names)
      if (!name.startsWith('.') &&
          name != eventsFileName &&
          name != foodsFileName)
        name,
  ];
  if (others.isEmpty) {
    return 0;
  }
  // The ids already in the two files, and whether each ends mid-line.
  final known = <String>{};
  final endsMidLine = <String, bool>{};
  for (final main in [eventsFileName, foodsFileName]) {
    if (!names.contains(main)) {
      continue;
    }
    final text = await dataFolder.readTextFile('$eventsFolderName/$main');
    known.addAll(_idsIn(text));
    endsMidLine[main] = text.isNotEmpty && !text.endsWith('\n');
  }

  String two(int number) => number.toString().padLeft(2, '0');
  final stamp =
      '${formatDate(now)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
  var added = 0;
  for (final name in others) {
    final text = await dataFolder.readTextFile('$eventsFolderName/$name');
    final missing = {
      eventsFileName: StringBuffer(),
      foodsFileName: StringBuffer(),
    };
    for (final line in const LineSplitter().convert(text)) {
      final event = _parse(line);
      // A line that is not an event stays only in the backup copy.
      if (event == null || !known.add(event.id)) {
        continue;
      }
      missing[eventFileFor(event.module, event.type)]!.writeln(line);
      added++;
    }
    for (final entry in missing.entries) {
      var lines = entry.value.toString();
      if (lines.isEmpty) {
        continue;
      }
      // A file that ends mid-line (an interrupted write) gets a new line
      // first, so the added lines do not join on to the broken one.
      if (endsMidLine[entry.key] ?? false) {
        lines = '\n$lines';
        endsMidLine[entry.key] = false;
      }
      await dataFolder.appendToTextFile(
        '$eventsFolderName/${entry.key}',
        lines,
      );
    }
    // The original, whole, goes to the backups before it leaves events/.
    await dataFolder.appendToTextFile(
      '$backupsFolderName/gathered-$stamp/$name',
      text,
    );
    await dataFolder.deleteFile('$eventsFolderName/$name');
  }
  return added;
}

/// The id, module and type of the event on [line], or null if the line
/// is not a JSON object with all three as text.
({String id, String module, String type})? _parse(String line) {
  if (line.trim().isEmpty) {
    return null;
  }
  try {
    final json = jsonDecode(line);
    if (json is Map &&
        json['id'] is String &&
        json['module'] is String &&
        json['type'] is String) {
      return (
        id: json['id'] as String,
        module: json['module'] as String,
        type: json['type'] as String,
      );
    }
  } on FormatException {
    return null;
  }
  return null;
}

/// The event ids of the lines in [text], skipping lines without one.
Iterable<String> _idsIn(String text) sync* {
  for (final line in const LineSplitter().convert(text)) {
    final event = _parse(line);
    if (event != null) {
      yield event.id;
    }
  }
}
