// SPDX-License-Identifier: GPL-3.0-or-later

/// The monthly backup of the event file.
///
/// See "backups" in `docs/data-format.md`. Once a month, each device
/// copies the event file to `backups/<device id>/<date>-events.jsonl`.
/// (Object tables have their own daily backup when they change: see
/// `saveObjectTable`.) The app never reads backups; they are a safety
/// net in case a data file is ever damaged.
library;

import '../dates.dart';
import '../storage/data_folder.dart';
import 'event_files.dart';
import 'event_log_reader.dart';

/// The folder inside the data folder that holds the backups.
const String backupsFolderName = 'backups';

/// Makes this month's backup of the event file into the folder of
/// the device [deviceId], unless that device made one this month.
///
/// [now] is the current time; tests pass a fixed one. Returns true if a
/// backup was made. Does nothing if there are no events yet. Throws
/// [DataFolderException] if the folder cannot be read or written.
Future<bool> makeMonthlyBackup(
  DataFolder dataFolder, {
  required String deviceId,
  required DateTime now,
}) async {
  final backupFolder = '$backupsFolderName/$deviceId';
  // Backups are named by the day they were made, such as 2026-11-18;
  // any name starting with this month means this month is done.
  final thisMonth = formatDate(now).substring(0, 7);
  final made = await dataFolder.listFileNames(backupFolder);
  if (made.any((name) => name.startsWith(thisMonth))) {
    return false;
  }
  final present = await dataFolder.listFileNames(eventsFolderName);
  var madeAny = false;
  for (final fileName in [eventsFileName]) {
    if (!present.contains(fileName)) {
      continue;
    }
    final text = await dataFolder.readTextFile('$eventsFolderName/$fileName');
    if (text.isEmpty) {
      continue;
    }
    // Appending to a file that does not exist yet creates it: the backup
    // is a new file holding a copy of the whole data file.
    await dataFolder.appendToTextFile(
      '$backupFolder/${formatDate(now)}-$fileName',
      text,
    );
    madeAny = true;
  }
  return madeAny;
}
