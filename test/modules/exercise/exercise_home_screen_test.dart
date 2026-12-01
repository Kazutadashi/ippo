// SPDX-License-Identifier: GPL-3.0-or-later

/// Checks the exercise screens: the tracker (the Exercise tab), the log
/// screen a tap on an exercise opens, and the builder (the form).
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ippo/core/app_state.dart';
import 'package:ippo/core/dates.dart';
import 'package:ippo/core/storage/settings_file.dart';
import 'package:ippo/modules/exercise/exercise.dart';
import 'package:ippo/modules/exercise/exercise_actions.dart';
import 'package:ippo/modules/exercise/exercise_goal.dart';
import 'package:ippo/modules/exercise/exercise_log.dart';
import 'package:ippo/modules/exercise/screens/exercise_form_screen.dart';
import 'package:ippo/modules/exercise/screens/exercise_home_screen.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory settingsFolder;
  late Directory dataFolder;
  late AppState appState;

  setUp(() {
    settingsFolder = Directory.systemTemp.createTempSync('ippo_settings_');
    dataFolder = Directory.systemTemp.createTempSync('ippo_data_');
  });

  tearDown(() {
    settingsFolder.deleteSync(recursive: true);
    dataFolder.deleteSync(recursive: true);
  });

  ExerciseLog currentLog() => ExerciseLog.fromEvents(appState.eventLog!.events);
  final todayDate = formatDate(today());

  /// Sets up the app with the exercises in [names] (all in reps), with
  /// the sets in [todaysSets] done today, and a goal for each name in
  /// [goals]: sets × value on the given weekdays. Returns the ids by name.
  Future<Map<String, String>> setUpExercises(
    WidgetTester tester,
    List<String> names, {
    Map<String, List<int>> todaysSets = const {},
    Map<String, ({List<int> days, int sets, int value})> goals = const {},
  }) async {
    // Tall enough for every row, as a list only builds what shows.
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appState = AppState(
      settingsFile: SettingsFile(settingsFolder.path),
      isAndroid: false,
      defaultDeviceName: 'my-desktop',
    );
    final ids = <String, String>{};
    // Real file access needs runAsync inside widget tests.
    await tester.runAsync(() async {
      await appState.load();
      await appState.chooseLinuxDataFolder(dataFolder.path);
      final actions = ExerciseActions(appState);
      for (final name in names) {
        final event = await actions.createExercise(
          name: name,
          measuredIn: MeasuredIn.reps,
        );
        ids[name] = event.id;
      }
      for (final MapEntry(key: name, value: goal) in goals.entries) {
        await actions.setGoal(
          exerciseId: ids[name]!,
          date: todayDate,
          goal: ExerciseGoal(
            days: goal.days,
            sets: goal.sets,
            value: goal.value,
            measuredIn: MeasuredIn.reps,
          ),
        );
      }
      for (final MapEntry(key: name, value: values) in todaysSets.entries) {
        for (final value in values) {
          await actions.recordSets(
            date: todayDate,
            exercise: currentLog().exercises[ids[name]]!,
            value: value,
            setCount: 1,
            log: currentLog(),
          );
        }
      }
    });
    await tester.pumpWidget(
      MaterialApp(home: ExerciseHomeScreen(appState: appState)),
    );
    return ids;
  }

  /// Taps Save, letting the files be written outside the test clock.
  Future<void> save(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('Save'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  final todayWeekday = today().weekday;
  final otherWeekday = todayWeekday % 7 + 1;

  group('tracker', () {
    testWidgets('without a plan, every exercise is a row with the day\'s '
        'sets', (tester) async {
      await setUpExercises(
        tester,
        ['Push-up', 'Squat'],
        todaysSets: {
          'Push-up': [10, 7],
        },
      );

      expect(find.text('Exercises'), findsOneWidget);
      expect(find.text('Push-up'), findsOneWidget);
      expect(find.text('10 · 7 reps'), findsOneWidget);
      expect(find.text('Squat'), findsOneWidget);
      expect(find.text('Tap to log'), findsOneWidget);
      // There are no per-set buttons on the tab any more.
      expect(find.text('Add set'), findsNothing);
    });

    testWidgets('the day\'s planned exercises come first, the rest folded', (
      tester,
    ) async {
      await setUpExercises(
        tester,
        ['Push-up', 'Lunge', 'Plank'],
        goals: {
          'Lunge': (days: [todayWeekday], sets: 3, value: 12),
          'Plank': (days: [otherWeekday], sets: 3, value: 60),
        },
      );

      expect(find.text('Planned'), findsOneWidget);
      expect(find.text('Lunge'), findsOneWidget);
      expect(find.text('Goal 3 × 12 reps'), findsOneWidget);
      expect(find.text('0/3'), findsOneWidget);
      expect(find.text('Push-up'), findsNothing);
      expect(find.text('Plank'), findsNothing);

      await tester.tap(find.text('Other exercises (2)'));
      await tester.pump();
      expect(find.text('Push-up'), findsOneWidget);
      expect(find.text('Plank'), findsOneWidget);
      expect(find.textContaining('· 3 × 12 reps'), findsNothing);
    });

    testWidgets('an exercise done today stays in view without a goal', (
      tester,
    ) async {
      await setUpExercises(
        tester,
        ['Push-up', 'Lunge'],
        todaysSets: {
          'Push-up': [10],
        },
        goals: {
          'Lunge': (days: [todayWeekday], sets: 3, value: 12),
        },
      );

      expect(find.text('Push-up'), findsOneWidget);
      expect(find.textContaining('Other exercises'), findsNothing);
    });
  });

  group('log screen', () {
    testWidgets('a planned exercise is stamped from its goal, then saved', (
      tester,
    ) async {
      final ids = await setUpExercises(
        tester,
        ['Lunge'],
        goals: {
          'Lunge': (days: [todayWeekday], sets: 3, value: 12),
        },
      );

      await tester.tap(find.text('Lunge'));
      await tester.pumpAndSettle();
      // Three rows of 12, not saved yet.
      expect(find.textContaining('Filled in from the goal'), findsOneWidget);
      final repsFields = find.widgetWithText(TextField, 'Reps');
      expect(repsFields, findsNWidgets(3));
      expect(
        tester
            .widgetList<TextField>(repsFields)
            .map((field) => field.controller!.text),
        ['12', '12', '12'],
      );
      expect(currentLog().setsOn(todayDate, ids['Lunge']!), isEmpty);

      // The last set came out at 10.
      await tester.enterText(repsFields.last, '10');
      await save(tester);

      final sets = currentLog().setsOn(todayDate, ids['Lunge']!);
      expect(sets.map((set) => set.value), [12, 12, 10]);
      // Back on the tracker: two sets reached the goal.
      expect(find.text('2/3'), findsOneWidget);
    });

    testWidgets('saved sets can be changed, emptied, added to', (tester) async {
      final ids = await setUpExercises(
        tester,
        ['Push-up'],
        todaysSets: {
          'Push-up': [10, 8],
        },
      );

      await tester.tap(find.text('Push-up'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Saved sets'), findsOneWidget);
      final repsFields = find.widgetWithText(TextField, 'Reps');
      await tester.enterText(repsFields.first, '11');
      await tester.enterText(repsFields.last, '');
      // A new row starts like the one before it.
      await tester.tap(find.text('Add set'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Reps').last, '9');
      await save(tester);

      final sets = currentLog().setsOn(todayDate, ids['Push-up']!);
      expect(sets.map((set) => set.value), [11, 9]);
    });

    testWidgets('without a goal, the last session is the stamp', (
      tester,
    ) async {
      final ids = await setUpExercises(tester, ['Push-up']);
      await tester.runAsync(() async {
        await ExerciseActions(appState).recordSets(
          date: formatDate(addDays(today(), -2)),
          exercise: currentLog().exercises[ids['Push-up']]!,
          value: 15,
          setCount: 2,
          log: currentLog(),
        );
      });
      await tester.pump();

      await tester.tap(find.text('Push-up'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Filled in from last time'), findsOneWidget);
      expect(find.textContaining('15 · 15 reps'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Reps'), findsNWidgets(2));
    });
  });

  group('builder', () {
    testWidgets('a new exercise with a goal from today', (tester) async {
      await setUpExercises(tester, []);
      await tester.tap(find.text('New exercise'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Plank');
      await tester.tap(find.text('Seconds'));
      await tester.pump();
      // The numbers appear once a day is picked.
      expect(find.widgetWithText(TextField, 'Sets'), findsNothing);
      await tester.tap(find.text('Sat'));
      await tester.tap(find.text('Sun'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Sets'), '3');
      await tester.enterText(
        find.widgetWithText(TextField, 'Seconds each'),
        '60',
      );
      await save(tester);

      final log = currentLog();
      final plank = log.activeExercises.single;
      expect(plank.measuredIn, MeasuredIn.seconds);
      final goal = log.goalOn(plank.id, todayDate)!;
      expect(goal.days, [6, 7]);
      expect(
        (goal.sets, goal.value, goal.measuredIn),
        (3, 60, MeasuredIn.seconds),
      );
    });

    testWidgets('editing writes only what changed', (tester) async {
      final ids = await setUpExercises(
        tester,
        ['Push-up'],
        goals: {
          'Push-up': (days: [1], sets: 3, value: 20),
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ExerciseFormScreen(
            appState: appState,
            exercise: currentLog().exercises[ids['Push-up']]!,
          ),
        ),
      );
      final eventsBefore = appState.eventLog!.events.length;

      // Saved unchanged: nothing is written.
      await save(tester);
      expect(appState.eventLog!.events.length, eventsBefore);
    });

    testWidgets('the unit can be changed later', (tester) async {
      final ids = await setUpExercises(tester, ['Hang']);
      await tester.pumpWidget(
        MaterialApp(
          home: ExerciseFormScreen(
            appState: appState,
            exercise: currentLog().exercises[ids['Hang']]!,
          ),
        ),
      );

      await tester.tap(find.text('Seconds'));
      await tester.pump();
      expect(
        find.textContaining('keep the unit they were saved in'),
        findsOneWidget,
      );
      await save(tester);
      expect(
        currentLog().exercises[ids['Hang']]!.measuredIn,
        MeasuredIn.seconds,
      );
    });
  });
}
