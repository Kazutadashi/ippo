// SPDX-License-Identifier: GPL-3.0-or-later

/// The Day goals screen, opened from the thin bar at the top of Home:
/// each goal of a full day, how far along it is, and its fields.
library;

import 'package:material_ui/material_ui.dart';

import '../modules/all_modules.dart';
import 'app_state.dart';
import 'dates.dart';
import 'day_goal.dart';
import 'widgets/section_card.dart';

/// Every module's day goals (see `IppoModule.dayGoals`), one card each:
/// how far along it is on [day], then the fields that set it. Fields
/// save by themselves, from today on, so past days keep their goals.
class DayGoalsScreen extends StatelessWidget {
  /// Creates the screen for [day].
  const DayGoalsScreen({super.key, required this.appState, required this.day});

  /// The app-wide state.
  final AppState appState;

  /// The day whose progress is shown, as on Home.
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          day == today() ? 'Day goals' : 'Day goals, ${formatShortDate(day)}',
        ),
      ),
      body: ListenableBuilder(
        listenable: appState,
        builder: (context, _) {
          final goals = [
            for (final module in allModules) ...module.dayGoals(appState, day),
          ];
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [for (final goal in goals) _card(context, goal)],
          );
        },
      ),
    );
  }

  /// One goal: its icon, title and progress, then its fields.
  Widget _card(BuildContext context, DayGoal goal) {
    final editor = goal.editor;
    return SectionCard(
      children: [
        CardHeader(
          iconWidget: goal.icon,
          title: goal.title,
          action: _Status(goal: goal),
        ),
        if (editor != null) ...[const SizedBox(height: Spacing.small), editor],
      ],
    );
  }
}

/// How far along a goal is: its status, with a check once it is met.
class _Status extends StatelessWidget {
  const _Status({required this.goal});

  final DayGoal goal;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final status = goal.status;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status != null)
          Flexible(
            child: Text(
              status,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (goal.isMet) ...[
          const SizedBox(width: Spacing.small),
          Icon(Icons.check_circle, size: 20, color: colors.primary),
        ],
      ],
    );
  }
}
