// SPDX-License-Identifier: GPL-3.0-or-later

/// The shared food list in `foods/` works in Ippo: copied into a data
/// folder's `events/`, it is gathered into the food list, and every food
/// reads as a valid food.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ippo/core/events/event_files.dart';
import 'package:ippo/core/events/event_log_reader.dart';
import 'package:ippo/core/storage/local_data_folder.dart';
import 'package:ippo/modules/food/food_diary.dart';

void main() {
  test('the shared foods are gathered in, each a valid food', () async {
    final shared = File('foods/foods.jsonl');
    final lines = shared.readAsLinesSync().where((line) => line.isNotEmpty);
    final folder = Directory.systemTemp.createTempSync('ippo_shared_');
    addTearDown(() => folder.deleteSync(recursive: true));
    Directory('${folder.path}/events').createSync();
    shared.copySync('${folder.path}/events/shared-foods.jsonl');
    final dataFolder = LocalDataFolder(folder.path);

    await gatherEventFiles(dataFolder, DateTime(2026, 12, 1));
    expect(File('${folder.path}/events/foods.jsonl').existsSync(), isTrue);

    final log = await readEventLog(dataFolder);
    expect(log.problems, isEmpty);
    final diary = FoodDiary.fromEvents(log.events);
    expect(diary.invalidCount, 0);
    expect(diary.foods, hasLength(lines.length));
  });
}
