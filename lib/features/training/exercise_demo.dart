import 'package:flutter/material.dart';
import '../../core/ui.dart';

/// Two authored positions ordered as head, shoulder, elbow, wrist, hip,
/// knee, ankle and toes. The second frame is selected by the candidate.
enum ExerciseDemoKind {
  incline(
    'Incline push-up',
    'Lower',
    [
      Offset(117, 31),
      Offset(110, 46),
      Offset(112, 57),
      Offset(120, 67),
      Offset(79, 60),
      Offset(60, 73),
      Offset(38, 89),
      Offset(47, 93),
    ],
    [
      Offset(123, 50),
      Offset(116, 62),
      Offset(101, 65),
      Offset(120, 67),
      Offset(79, 73),
      Offset(60, 80),
      Offset(38, 89),
      Offset(47, 93),
    ],
  ),
  squat(
    'Bodyweight squat',
    'Lower',
    [
      Offset(81, 22),
      Offset(81, 36),
      Offset(94, 44),
      Offset(109, 41),
      Offset(80, 60),
      Offset(83, 77),
      Offset(83, 89),
      Offset(95, 93),
    ],
    [
      Offset(90, 35),
      Offset(86, 49),
      Offset(101, 50),
      Offset(116, 47),
      Offset(66, 66),
      Offset(91, 74),
      Offset(82, 89),
      Offset(95, 93),
    ],
  ),
  pull(
    'Supported pull-up',
    'Lift',
    [
      Offset(82, 39),
      Offset(82, 52),
      Offset(67, 34),
      Offset(64, 16),
      Offset(84, 72),
      Offset(91, 81),
      Offset(90, 93),
      Offset(100, 93),
    ],
    [
      Offset(82, 12),
      Offset(83, 27),
      Offset(65, 43),
      Offset(64, 16),
      Offset(85, 56),
      Offset(92, 76),
      Offset(91, 93),
      Offset(102, 93),
    ],
  ),
  plank('Plank', null, [
    Offset(117, 56),
    Offset(106, 68),
    Offset(108, 93),
    Offset(130, 93),
    Offset(77, 72),
    Offset(56, 81),
    Offset(37, 88),
    Offset(43, 93),
  ], null);

  const ExerciseDemoKind(this.title, this.movementLabel, this.start, this.end);
  final String title;
  final String? movementLabel;
  final List<Offset> start;
  final List<Offset>? end;

  static ExerciseDemoKind? forExercise(String code) =>
      values.where((item) => item.title == code).firstOrNull;
}

class ExerciseDemo extends StatefulWidget {
  const ExerciseDemo({super.key, required this.kind});
  final ExerciseDemoKind kind;

  @override
  State<ExerciseDemo> createState() => _ExerciseDemoState();
}

class _ExerciseDemoState extends State<ExerciseDemo> {
  bool finish = false;

  @override
  Widget build(BuildContext context) {
    final kind = widget.kind;
    final state = finish
        ? kind.movementLabel ?? 'Start position'
        : 'Start position';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          image: true,
          label: tr(context, '{exercise} · {position}', {
            'exercise': tr(context, kind.title),
            'position': tr(context, state),
          }),
          child: ColoredBox(
            color: context.colors.surfaceContainerLow,
            child: SizedBox(
              height: 132,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: finish ? 1 : 0),
                duration: context.reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => CustomPaint(
                  painter: _PosePainter(
                    kind,
                    value,
                    context.colors.onSurface,
                    context.colors.secondary,
                    context.colors.outline,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (kind.end != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => setState(() => finish = !finish),
              icon: Icon(
                finish ? Icons.restart_alt_rounded : Icons.play_arrow_rounded,
              ),
              label: Text(
                tr(context, finish ? 'Start position' : kind.movementLabel!),
              ),
            ),
          ),
      ],
    );
  }
}

class _PosePainter extends CustomPainter {
  const _PosePainter(
    this.kind,
    this.progress,
    this.ink,
    this.accent,
    this.support,
  );
  final ExerciseDemoKind kind;
  final double progress;
  final Color ink, accent, support;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = (size.width / 160).clamp(0.0, size.height / 104);
    if (scale == 0) return;
    canvas.save();
    canvas.translate(
      (size.width - scale * 160) / 2,
      (size.height - scale * 104) / 2,
    );
    canvas.scale(scale);
    final line = Paint()
      ..color = support
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final body = Paint()
      ..color = ink
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;
    final focus = Paint()
      ..color = accent
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(18, 95), const Offset(145, 95), line);
    if (kind == ExerciseDemoKind.incline) {
      canvas.drawLine(const Offset(108, 69), const Offset(142, 69), line);
      canvas.drawLine(const Offset(139, 69), const Offset(139, 95), line);
    }
    if (kind == ExerciseDemoKind.pull) {
      canvas.drawLine(const Offset(53, 15), const Offset(115, 15), line);
      canvas.drawLine(const Offset(115, 15), const Offset(115, 95), line);
    }
    Offset p(int index) => Offset.lerp(
      kind.start[index],
      (kind.end ?? kind.start)[index],
      progress,
    )!;
    canvas.drawCircle(p(0), 6.6, Paint()..color = ink);
    for (final (a, b) in [
      (0, 1),
      (1, 4),
      (4, 5),
      (5, 6),
      (6, 7),
      (1, 2),
      (2, 3),
    ]) {
      canvas.drawLine(p(a), p(b), a == 1 && b == 4 ? focus : body);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PosePainter old) =>
      old.kind != kind ||
      old.progress != progress ||
      old.ink != ink ||
      old.accent != accent ||
      old.support != support;
}
