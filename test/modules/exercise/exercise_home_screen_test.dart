// SPDX-License-Identifier: GPL-3.0-or-later

/// Checks that the exercise screen shows each exercise with today's sets,
/// and that the quick-add row logs sets.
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
  late String pushUpId;

  setUp(() {
    settingsFolder = Directory.systemTemp.createTempSync('ippo_settings_');
    dataFolder = Directory.systemTemp.createTempSync('ippo_data_');
  });

  tearDown(() {
    settingsFolder.deleteSync(recursive: true);
    dataFolder.deleteSync(recursive: true);
  });

  /// Sets up a push-up exercise with [todaysReps] already logged today.
  Future<void> setUpPushUps(WidgetTester tester, List<int> todaysReps) async {
    appState = AppState(
      settingsFile: SettingsFile(settingsFolder.path),
      isAndroid: false,
      defaultDeviceName: 'my-desktop',
    );
    // Real file access needs runAsync inside widget tests.
    await tester.runAsync(() async {
      await appState.load();
      await appState.chooseLinuxDataFolder(dataFolder.path);
      final actions = ExerciseActions(appState);
      final event = await actions.createExercise(
        name: 'Push-up',
        measuredIn: MeasuredIn.reps,
      );
      pushUpId = event.id;
      for (final reps in todaysReps) {
        await actions.recordSets(
          date: formatDate(today()),
          exercise: ExerciseLog.fromEvents(appState.eventLog!.events)
              .exercises[pushUpId]!,
          value: reps,
          setCount: 1,
          log: ExerciseLog.fromEvents(appState.eventLog!.events),
        );
      }
    });
    await tester.pumpWidget(
      MaterialApp(home: ExerciseHomeScreen(appState: appState)),
    );
  }

  testWidgets('shows today\'s sets as chips, in order', (tester) async {
    await setUpPushUps(tester, [10, 7]);

    expect(find.text('Push-up'), findsOneWidget);
    // Each set is a tappable chip, named for screen readers.
    expect(find.bySemanticsLabel('Set 1: 10 Reps'), findsOneWidget);
    expect(find.bySemanticsLabel('Set 2: 7 Reps'), findsOneWidget);
    // There is nothing about progressions or statistics.
    expect(find.textContaining('rogression'), findsNothing);
    expect(find.text('History'), findsNothing);
  });

  testWidgets('the last session is shown under the day', (tester) async {
    await setUpPushUps(tester, []);
    await tester.runAsync(() async {
      final log = ExerciseLog.fromEvents(appState.eventLog!.events);
      await ExerciseActions(appState).recordSets(
        date: formatDate(addDays(today(), -1)),
        exercise: log.exercises[pushUpId]!,
        value: 12,
        setCount: 2,
        log: log,
      );
    });
    await tester.pump();

    // The last session on one quiet line, under today's (none yet).
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('12 · 12 reps'), findsOneWidget);
    expect(find.text('No sets yet'), findsOneWidget);
    // Once in the card, once in the day bar at the top.
    expect(find.text('Today'), findsNWidgets(2));
  });

  testWidgets('the reps field starts at the last set', (tester) async {
    await setUpPushUps(tester, [10, 7]);

    final repsField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Reps'),
    );
    expect(repsField.controller!.text, '7');
  });

  testWidgets('plus and minus change the reps', (tester) async {
    await setUpPushUps(tester, [10]);

    await tester.tap(find.byTooltip('More 1'));
    await tester.tap(find.byTooltip('More 1'));
    await tester.tap(find.byTooltip('Fewer 1'));
    await tester.pump();

    final repsField = tester.widget<TextField>(
      find.widgetWithText(TextField, 'Reps'),
    );
    expect(repsField.controller!.text, '11');
  });

  testWidgets('Add set logs one set with the typed reps', (tester) async {
    await setUpPushUps(tester, []);

    await tester.enterText(find.widgetWithText(TextField, 'Reps'), '20');
    // Saving writes real files, so let it run outside the test clock.
    await tester.runAsync(() async {
      await tester.tap(find.text('Add set'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    final log = ExerciseLog.fromEvents(appState.eventLog!.events);
    final sets = log.setsOn(formatDate(today()), pushUpId);
    expect(sets.map((set) => set.value), [20]);
    // Today's line now has a set: the chips and their unit, no "No sets".
    expect(find.text('No sets yet'), findsNothing);
    expect(find.text('reps'), findsOneWidget);
    // A mistaken tap is easy to take back.
    expect(find.text('Set added to Push-up'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
  });

  group('goals', () {
    /// Adds lunges with a goal of 3 × 12 today, and a plank with a
    /// goal on another day of the week, besides the push-ups.
    Future<void> addGoals(WidgetTester tester) async {
      // Tall enough for every card, as the list only builds what shows.
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final todayWeekday = today().weekday;
      final otherWeekday = todayWeekday % 7 + 1;
      await tester.runAsync(() async {
        final actions = ExerciseActions(appState);
        final lunge = await actions.createExercise(
          name: 'Lunge',
          measuredIn: MeasuredIn.reps,
        );
        final plank = await actions.createExercise(
          name: 'Plank',
          measuredIn: MeasuredIn.seconds,
        );
        final log = ExerciseLog.fromEvents(appState.eventLog!.events);
        await actions.setGoal(
          exercise: log.exercises[lunge.id]!,
          date: formatDate(today()),
          goal: ExerciseGoal(days: [todayWeekday], sets: 3, value: 12),
        );
        await actions.setGoal(
          exercise: log.exercises[plank.id]!,
          date: formatDate(today()),
          goal: ExerciseGoal(days: [otherWeekday], sets: 3, value: 60),
        );
      });
      await tester.pump();
    }

    testWidgets('only the day\'s planned exercises show, the rest folded', (
      tester,
    ) async {
      await setUpPushUps(tester, []);
      await addGoals(tester);

      expect(find.text('Lunge'), findsOneWidget);
      expect(find.text('3 × 12 reps'), findsOneWidget);
      expect(find.text('0 of 3 sets'), findsOneWidget);
      // Planned for today, so the reps start at the goal.
      final repsField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Reps'),
      );
      expect(repsField.controller!.text, '12');
      // Push-ups (no goal) and the plank (another day) are folded away.
      expect(find.text('Push-up'), findsNothing);
      expect(find.text('Plank'), findsNothing);

      await tester.tap(find.text('Other exercises (2)'));
      await tester.pump();
      expect(find.text('Push-up'), findsOneWidget);
      expect(find.text('Plank'), findsOneWidget);
      // The plank's goal is shown quietly, with its day.
      expect(find.textContaining('3 × 60 s'), findsOneWidget);
    });

    testWidgets('an exercise done today stays in view without a goal', (
      tester,
    ) async {
      await setUpPushUps(tester, [10]);
      await addGoals(tester);

      expect(find.text('Push-up'), findsOneWidget);
      expect(find.text('Other exercises (1)'), findsOneWidget);
    });

    testWidgets('the form saves a goal from today', (tester) async {
      await setUpPushUps(tester, []);
      final exercise = ExerciseLog.fromEvents(
        appState.eventLog!.events,
      ).exercises[pushUpId]!;
      await tester.pumpWidget(
        MaterialApp(
          home: ExerciseFormScreen(appState: appState, exercise: exercise),
        ),
      );

      // Days first; the numbers appear once a day is picked.
      expect(find.widgetWithText(TextField, 'Sets'), findsNothing);
      await tester.tap(find.text('Sat'));
      await tester.tap(find.text('Sun'));
      await tester.pump();
      await tester.enterText(find.widgetWithText(TextField, 'Sets'), '3');
      await tester.enterText(
        find.widgetWithText(TextField, 'Reps each'),
        '20',
      );
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();

      final log = ExerciseLog.fromEvents(appState.eventLog!.events);
      final goal = log.goalOn(pushUpId, formatDate(today()))!;
      expect(goal.days, [6, 7]);
      expect((goal.sets, goal.value), (3, 20));
      // The name did not change, so no rename was written.
      final types = appState.eventLog!.events.map((event) => event.type);
      expect(types.where((type) => type == 'exercise_changed'), isEmpty);
    });
  });
}
