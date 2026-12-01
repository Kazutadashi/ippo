// SPDX-License-Identifier: GPL-3.0-or-later

/// Every exercise, with its goal and days; archived ones apart.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/app_state.dart';
import '../../../core/dates.dart';
import '../../../core/widgets/section_card.dart';
import '../exercise.dart';
import '../exercise_log.dart';
import 'exercise_form_screen.dart';

/// The list of exercises: name, goal and days. Pressing one opens it in
/// [ExerciseFormScreen]; "New exercise" makes another.
class ExerciseListScreen extends StatelessWidget {
  /// Creates the screen.
  const ExerciseListScreen({super.key, required this.appState});

  /// The app-wide state.
  final AppState appState;

  void _open(BuildContext context, Exercise? exercise) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) =>
            ExerciseFormScreen(appState: appState, exercise: exercise),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Exercises')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-exercise',
        onPressed: () => _open(context, null),
        icon: const Icon(Icons.add),
        label: const Text('New exercise'),
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final log = ExerciseLog.of(appState);
          final todayDate = formatDate(today());
          Widget row(Exercise exercise) {
            final goal = log.goalOn(exercise.id, todayDate);
            final unit = exercise.measuredIn == MeasuredIn.reps
                ? 'Reps'
                : 'Seconds';
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(exercise.name),
              subtitle: Text(goal == null ? unit : goal.describe()),
              trailing: Text(goal?.describeDays() ?? ''),
              onTap: () => _open(context, exercise),
            );
          }

          return ListView(
            // Room under the last row for the floating button.
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              if (log.shownExercises.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: NoteText('No exercises yet.'),
                )
              else
                SectionCard(
                  children: [for (final e in log.shownExercises) row(e)],
                ),
              if (log.archivedExercises.isNotEmpty) ...[
                const SizedBox(height: Spacing.medium),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 4),
                  child: Text(
                    'Archived',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                SectionCard(
                  children: [for (final e in log.archivedExercises) row(e)],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
