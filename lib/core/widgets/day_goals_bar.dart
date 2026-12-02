// SPDX-License-Identifier: GPL-3.0-or-later

/// The thin bar at the top of Home: how much of the day's goals is done,
/// and, once every one is met, a gold finish for the whole page.
library;

import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../day_goal.dart';
import '../theme.dart';
import 'section_card.dart';

/// The gold of a full day: the bar, and the accent Home takes on.
const Color fullDayGold = Color(0xFFE0A82E);

/// A thin bar with one segment per goal that counts on the day (see
/// [DayGoal]), each filled as far as that goal is along, so a glance
/// shows what is still open. Pressing it calls [onPressed] (the Day
/// goals screen).
///
/// When every goal is met the segments join into one gold bar, and the
/// first time that happens for a day, sparkles fly off it and a glint
/// runs along it, once. With no goal counting, the bar is an empty
/// track, still there to press.
class DayGoalsBar extends StatefulWidget {
  /// Creates the bar.
  const DayGoalsBar({
    super.key,
    required this.goals,
    required this.date,
    required this.onPressed,
  });

  /// The day's goals; only those that count are drawn.
  final List<DayGoal> goals;

  /// The day shown, `YYYY-MM-DD`: each day celebrates once.
  final String date;

  /// Called when the bar is pressed.
  final VoidCallback onPressed;

  @override
  State<DayGoalsBar> createState() => _DayGoalsBarState();
}

/// How tall the bar is drawn: thin, as asked.
const double _barHeight = 4;

/// The room the bar can be pressed in, above and below it.
const double _pressHeight = 32;

/// How long the celebration takes.
const Duration _celebration = Duration(milliseconds: 2200);

class _DayGoalsBarState extends State<DayGoalsBar>
    with SingleTickerProviderStateMixin {
  /// The days that have had their celebration since the app started, so
  /// coming back to Home does not play it again. Kept in memory only: it
  /// is a moment on screen, not data.
  static final Set<String> _celebrated = {};

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _celebration,
  );

  @override
  void initState() {
    super.initState();
    _celebrateIfNew();
  }

  @override
  void didUpdateWidget(DayGoalsBar old) {
    super.didUpdateWidget(old);
    _celebrateIfNew();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Plays the celebration if the day shown just became full and has
  /// not had it yet.
  void _celebrateIfNew() {
    if (!isFullDay(widget.goals) || _celebrated.contains(widget.date)) {
      return;
    }
    _celebrated.add(widget.date);
    // Someone who asked the phone for less motion gets the gold without
    // the movement.
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (!reduceMotion) {
      _controller.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final counting = widget.goals.where((goal) => goal.counts).toList();
    final isFull = isFullDay(widget.goals);
    final met = counting.where((goal) => goal.isMet).length;
    final label = counting.isEmpty
        ? 'Day goals, none set'
        : isFull
        ? 'Day goals, all ${counting.length} met'
        : 'Day goals, $met of ${counting.length} met';
    return Semantics(
      // Its own item for screen readers, not merged with the date below.
      container: true,
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: widget.onPressed,
        child: SizedBox(
          height: _pressHeight,
          child: Row(
            children: [
              Expanded(
                child: Center(
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (context, _) => CustomPaint(
                      size: const Size(double.infinity, _barHeight),
                      painter: _BarPainter(
                        progress: [for (final goal in counting) goal.progress!],
                        isFull: isFull,
                        track: colors.surfaceContainerHighest,
                        fill: colors.primary,
                        celebration: _controller.isAnimating
                            ? _controller.value
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
              // How many goals are met, in words, beside the bar.
              const SizedBox(width: Spacing.small),
              Text(
                counting.isEmpty ? 'Day goals' : '$met of ${counting.length}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: isFull ? fullDayGold : colors.onSurfaceVariant,
                  fontWeight: isFull ? FontWeight.w600 : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws the bar: segments with small gaps, or one gold bar when full,
/// with the celebration's sparkles and glint while it plays.
class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.progress,
    required this.isFull,
    required this.track,
    required this.fill,
    required this.celebration,
  });

  /// Each segment's progress, 0 to 1.
  final List<double> progress;

  final bool isFull;
  final Color track;
  final Color fill;

  /// How far the celebration is, 0 to 1, or null when it is not playing.
  final double? celebration;

  /// The gap between segments.
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(size.height / 2);
    if (isFull) {
      _paintGold(canvas, size, radius);
      return;
    }
    // With nothing counting, one empty track.
    final count = max(progress.length, 1);
    final width = (size.width - _gap * (count - 1)) / count;
    for (var index = 0; index < count; index++) {
      final left = index * (width + _gap);
      final whole = Rect.fromLTWH(left, 0, width, size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(whole, radius),
        Paint()..color = track,
      );
      final part = index < progress.length ? progress[index] : 0.0;
      if (part > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, 0, width * part, size.height),
            radius,
          ),
          Paint()..color = fill,
        );
      }
    }
  }

  /// The full bar: gold, a little lighter in the middle, with the
  /// celebration on top while it plays.
  void _paintGold(Canvas canvas, Size size, Radius radius) {
    final rect = Offset.zero & size;
    final gold = Paint()
      ..shader = const LinearGradient(
        colors: [
          Color(0xFFC98A1B),
          fullDayGold,
          Color(0xFFF3CF6B),
          fullDayGold,
          Color(0xFFC98A1B),
        ],
      ).createShader(rect);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), gold);
    final t = celebration;
    if (t == null) {
      return;
    }
    // A glint running along the bar, left to right.
    final glintX = size.width * Curves.easeInOut.transform(t);
    final glint = Paint()
      ..shader = RadialGradient(
        colors: [Colors.white.withValues(alpha: 0.9), Colors.transparent],
      ).createShader(Rect.fromCircle(center: Offset(glintX, 2), radius: 40));
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, radius));
    canvas.drawRect(rect, glint);
    canvas.restore();
    // Sparkles flying off the bar, up and down, fading as they go. The
    // same each time (a fixed seed), so the picture is steady.
    final random = Random(7);
    final fade = 1 - Curves.easeIn.transform(t);
    final travel = Curves.easeOut.transform(t);
    for (var index = 0; index < 34; index++) {
      final x = random.nextDouble() * size.width;
      final up = random.nextBool() ? -1 : 1;
      final distance = 8 + random.nextDouble() * 26;
      final start = random.nextDouble() * 0.3;
      if (t < start) {
        continue;
      }
      final center = Offset(
        x + (random.nextDouble() - 0.5) * 30 * travel,
        size.height / 2 + up * distance * travel,
      );
      _sparkle(
        canvas,
        center,
        3 + random.nextDouble() * 4,
        Color.lerp(
          fullDayGold,
          Colors.white,
          random.nextDouble() * 0.6,
        )!.withValues(alpha: fade),
      );
    }
  }

  /// A small four-pointed star at [center].
  void _sparkle(Canvas canvas, Offset center, double size, Color color) {
    final thin = size * 0.3;
    final path = Path()
      ..moveTo(center.dx, center.dy - size)
      ..lineTo(center.dx + thin, center.dy - thin)
      ..lineTo(center.dx + size, center.dy)
      ..lineTo(center.dx + thin, center.dy + thin)
      ..lineTo(center.dx, center.dy + size)
      ..lineTo(center.dx - thin, center.dy + thin)
      ..lineTo(center.dx - size, center.dy)
      ..lineTo(center.dx - thin, center.dy - thin)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.isFull != isFull ||
      old.celebration != celebration ||
      old.track != track ||
      old.fill != fill ||
      old.progress.length != progress.length ||
      [
        for (var index = 0; index < progress.length; index++)
          old.progress[index] != progress[index],
      ].any((changed) => changed);
}

/// The theme of a full day: [base] with gold as its accent, so every
/// accent on the page (tile icons, the week grid's highlight, buttons)
/// turns gold, and the cards get a thin gold edge.
ThemeData fullDayTheme(ThemeData base) {
  final key = (base.brightness, base.colorScheme.surface.toARGB32());
  final cached = _fullDayThemes[key];
  if (cached != null) {
    return cached;
  }
  final gold = buildTheme(
    fullDayGold,
    base.brightness,
    trueBlack: base.colorScheme.surface == Colors.black,
  );
  final themed = gold.copyWith(
    // The page's own text styles (already fitted to the language), so
    // the fade to gold only changes colors.
    textTheme: base.textTheme,
    primaryTextTheme: base.primaryTextTheme,
    cardTheme: gold.cardTheme.copyWith(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: fullDayGold.withValues(alpha: 0.55)),
      ),
    ),
  );
  _fullDayThemes[key] = themed;
  return themed;
}

/// The full-day themes built so far, by brightness and page color:
/// building one takes a moment, and Home redraws often.
final Map<(Brightness, int), ThemeData> _fullDayThemes = {};
