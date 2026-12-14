import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_motion.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_synthesis_example.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// The largest height the page gives the drawing of a step, [pageHeight] being the height of the step's
/// page. The Synthesis step's example is a real note in readable words and takes the whole upper area
/// (user request 2026-12-12); every other drawing keeps its room.
double introductionDrawingMaxHeight(IntroductionStepKind kind, double pageHeight) => switch (kind) {
  IntroductionStepKind.synthesis => math.min(330.0, 0.45 * pageHeight),
  _ => math.min(260.0, 0.36 * pageHeight),
};

/// The least room the page keeps above and below a drawing, between it and the text under it (the user,
/// 2026-12-14). It only comes into play where the drawing fills its room: the Synthesis example on a screen
/// up to about 730 dp tall. Elsewhere the room is larger than the drawing and nothing changes.
const double introductionDrawingGap = 24;

/// How long the drawing of a step plays. The Synthesis example has three thoughts, a note and its lines to
/// show one after another and takes about 3.2 seconds; the others come in with the step's text.
Duration introductionDrawingDuration(IntroductionStepKind kind) => switch (kind) {
  IntroductionStepKind.synthesis => const Duration(milliseconds: 3200),
  _ => introductionStepEntrance,
};

/// The drawing above a step's text. Built from containers and icons, 300 px wide at its natural size
/// (the page scales it down on small screens). Decorative, so hidden from screen readers; except the
/// Synthesis step's example, which is real words and carries one label that reads all of them.
class IntroductionIllustration extends StatelessWidget {
  final IntroductionStepKind kind;

  /// 0 to 1, plays once when the page becomes current, over `introductionDrawingDuration(kind)`.
  final Animation<double> entrance;

  const IntroductionIllustration({super.key, required this.kind, required this.entrance});

  @override
  Widget build(BuildContext context) {
    final drawing = SizedBox(
      width: 300,
      child: AnimatedBuilder(
        animation: entrance,
        builder: (context, _) {
          final v = entrance.value;
          return switch (kind) {
            IntroductionStepKind.brief => _BriefDrawing(v),
            IntroductionStepKind.speak => _SpeakDrawing(v),
            IntroductionStepKind.write => _WriteDrawing(v),
            IntroductionStepKind.synthesis => IntroductionSynthesisExample(v),
            IntroductionStepKind.private => _PrivateDrawing(v),
          };
        },
      ),
    );
    if (kind == IntroductionStepKind.synthesis) {
      return Semantics(label: IntroductionExample.semanticsLabel, excludeSemantics: true, child: drawing);
    }
    return ExcludeSemantics(child: drawing);
  }
}

/// Fades [child] in and scales it up from [from] over the slice [begin]..[end] of [v].
Widget _appear(double v, double begin, double end, Widget child, {double from = 0.9, double dy = 0}) {
  final t = introductionSlice(v, begin, end);
  return Opacity(
    opacity: t,
    child: Transform.translate(
      offset: Offset(0, (1 - t) * dy),
      child: Transform.scale(scale: from + (1 - from) * t, child: child),
    ),
  );
}

BoxDecoration _tileDecoration(double radius, {Color? border}) => BoxDecoration(
  color: AppColors.surfaceElevated,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: border ?? AppColors.borderSubtle),
  boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6))],
);

/// A small rounded label.
class _Chip extends StatelessWidget {
  final String text;
  const _Chip(this.text);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppColors.pillRadius),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
    );
  }
}

/// A row of chips that appear one by one from [begin].
Widget _chips(double v, List<String> labels, double begin) => Wrap(
  alignment: WrapAlignment.center,
  spacing: 8,
  runSpacing: 8,
  children: [
    for (var i = 0; i < labels.length; i++)
      _appear(v, begin + i * 0.12, begin + i * 0.12 + 0.25, _Chip(labels[i]), from: 0.9, dy: 8),
  ],
);

class _BriefDrawing extends StatelessWidget {
  final double v;
  const _BriefDrawing(this.v);

  Widget _tile(double begin, double size, IconData icon, {bool accent = false}) {
    return _appear(
      v,
      begin,
      begin + 0.3,
      Container(
        width: size,
        height: size,
        decoration: _tileDecoration(18, border: accent ? AppColors.accentCapture.withValues(alpha: 0.4) : null),
        child: Icon(icon, size: size * 0.45, color: accent ? AppColors.accentCapture : AppColors.textSecondary),
      ),
      dy: 10,
    );
  }

  Widget _dots(double begin) {
    return Opacity(
      opacity: introductionSlice(v, begin, begin + 0.2),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 3,
                height: 3,
                margin: EdgeInsets.only(left: i == 0 ? 0 : 4),
                decoration: const BoxDecoration(color: AppColors.borderFocus, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 240,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _tile(0.0, 64, Icons.mic_none_rounded),
          _dots(0.2),
          _tile(0.3, 72, AppIcons.mark, accent: true),
          _dots(0.5),
          _tile(0.6, 64, Icons.article_outlined),
        ],
      ),
    );
  }
}

class _SpeakDrawing extends StatelessWidget {
  final double v;
  const _SpeakDrawing(this.v);

  Widget _ring(double diameter, double alpha) {
    final t = introductionSlice(v, 0.1, 0.7);
    final size = 104 + (diameter - 104) * t;
    return Opacity(
      opacity: t,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.accentCapture.withValues(alpha: alpha)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 176,
          height: 176,
          child: Stack(
            alignment: Alignment.center,
            children: [
              _ring(176, 0.15),
              _ring(140, 0.35),
              _appear(
                v,
                0.0,
                0.4,
                Container(
                  width: 104,
                  height: 104,
                  decoration: const BoxDecoration(color: AppColors.accentCapture, shape: BoxShape.circle),
                  child: const Icon(Icons.mic_rounded, size: 44, color: AppColors.onAccent),
                ),
                from: 0.8,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _chips(v, const ['In the app', 'Notification', 'Widget'], 0.5),
      ],
    );
  }
}

class _WriteDrawing extends StatelessWidget {
  final double v;
  const _WriteDrawing(this.v);

  static const _line = 'Call the dentist on Monday';

  @override
  Widget build(BuildContext context) {
    final reveal = introductionSlice(v, 0.25, 0.9, Curves.easeInOut);
    final typing = reveal > 0 && reveal < 1;
    return Center(
      child: _appear(
        v,
        0.0,
        0.3,
        Container(
          width: 280,
          padding: const EdgeInsets.all(16),
          decoration: AppColors.cardDecoration(),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.borderSubtle),
                ),
                child: const Icon(AppIcons.writtenNote, size: 18, color: AppColors.accentCapture),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: ClipRect(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          widthFactor: reveal,
                          child: const Text(_line, style: TextStyle(fontSize: 14.5, color: AppColors.textPrimary)),
                        ),
                      ),
                    ),
                    Opacity(
                      opacity: typing ? 1 : 0,
                      child: Container(
                        width: 2,
                        height: 18,
                        margin: const EdgeInsets.only(left: 2),
                        color: AppColors.accentCapture,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        from: 0.96,
        dy: 10,
      ),
    );
  }
}

class _PrivateDrawing extends StatelessWidget {
  final double v;
  const _PrivateDrawing(this.v);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _appear(
          v,
          0.0,
          0.45,
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.borderFocus),
              boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: const Icon(Icons.lock_outline_rounded, size: 44, color: AppColors.accentCapture),
          ),
          from: 0.85,
        ),
        const SizedBox(height: 22),
        _chips(v, const ['No account', 'On this phone', 'Works offline'], 0.45),
      ],
    );
  }
}
