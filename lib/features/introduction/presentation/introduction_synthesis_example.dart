import 'package:flutter/material.dart';
import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/introduction/presentation/introduction_motion.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/app_icons.dart';

/// When each part of the example comes in, as fractions of the drawing's entrance (about 3.2 s): the
/// three thoughts one after another, the connector, the note's card, then its lines one after another.
abstract final class _Moment {
  static const thoughts = <(double, double)>[(0.02, 0.14), (0.15, 0.27), (0.28, 0.40)];
  static const connector = (0.42, 0.52);
  static const card = (0.52, 0.68);
  static const title = (0.62, 0.72);
  static const text = (0.68, 0.78);
  static const heading = (0.74, 0.84);
  static const tasks = <(double, double)>[(0.80, 0.90), (0.86, 0.95)];
  static const origin = (0.92, 1.0);

  /// The thoughts settle back a little once the note is there, so the note is what the eye rests on.
  static const dimThoughts = (0.55, 0.80);
  static const dimmedOpacity = 0.8;
}

/// The Synthesis step's drawing: three thoughts, then the note Eudae wrote from them
/// (`IntroductionExample`). Laid out at a fixed size, 300 px wide, in its own text size: the page scales
/// the whole drawing, so the person's text size does not change it. Every line has its own room; the second
/// thought and the note's first point may take a second line in a wide font, and only there does the height
/// depend on the font (27 px more in the test font than in a phone's). Nothing in it can be tapped.
class IntroductionSynthesisExample extends StatelessWidget {
  /// 0 to 1, the progress of the drawing's entrance.
  final double v;

  const IntroductionSynthesisExample(this.v, {super.key});

  static const _fontSize = 12.0;
  static const _lineHeight = 1.2;
  static const _line = _fontSize * _lineHeight;

  /// Room of each thought's text in lines. The second thought is the longest: it fits on one line in
  /// the app's font, and may take a second in a wider one.
  static const _thoughtLines = [1, 2, 1];

  /// The same for the note's two points.
  static const _taskLines = [2, 1];

  /// How far each thought card sits from the left edge, so that they look scattered.
  static const _thoughtOffsets = [2.0, 22.0, 8.0];

  static const _thoughtWidth = 276.0;
  static const _noteWidth = 288.0;

  /// The air inside the note (user decision 2026-12-13, "it looks very cramped up"): around its lines,
  /// under the title, between its paragraphs, and above each point.
  static const _notePadding = 12.0;
  static const _underTitle = 6.0;
  static const _betweenParagraphs = 10.0;
  static const _abovePoint = 6.0;

  static TextStyle _style({
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.textPrimary,
    double size = _fontSize,
  }) => TextStyle(fontSize: size, height: _lineHeight, fontWeight: weight, color: color);

  /// [text] in a slot of [lines] lines. One line is shrunk to fit its width rather than cut; more than
  /// one wrap and are cut only past the last.
  static Widget _words(String text, TextStyle style, {int lines = 1}) {
    if (lines > 1) return Text(text, maxLines: lines, overflow: TextOverflow.ellipsis, style: style);
    return SizedBox(
      height: style.fontSize! * _lineHeight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(text, maxLines: 1, softWrap: false, style: style),
      ),
    );
  }

  /// Fades [child] in while it settles [dy] pixels down into place, during [moment] of the entrance.
  Widget _reveal((double, double) moment, Widget child, {double dy = 6}) {
    final t = introductionSlice(v, moment.$1, moment.$2);
    return Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, (1 - t) * dy), child: child),
    );
  }

  Widget _thought(int i) {
    final thought = IntroductionExample.thoughts[i];
    final (dimBegin, dimEnd) = _Moment.dimThoughts;
    final dim = 1 - (1 - _Moment.dimmedOpacity) * introductionSlice(v, dimBegin, dimEnd, Curves.easeInOut);
    return Align(
      alignment: Alignment.topLeft,
      child: Padding(
        padding: EdgeInsets.only(left: _thoughtOffsets[i]),
        child: _reveal(
          _Moment.thoughts[i],
          Opacity(
            opacity: dim,
            child: Container(
              width: _thoughtWidth,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: AppColors.cardDecoration(bgColor: AppColors.surfaceElevated).copyWith(
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Level with the first line of the text, whatever the number of lines.
                  SizedBox(
                    height: _line,
                    child: Icon(
                      thought.written ? AppIcons.writtenNote : Icons.mic_rounded,
                      size: 14,
                      color: AppColors.accentCapture,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(child: _words(thought.text, _style(), lines: _thoughtLines[i])),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _connector() {
    Widget stem() => Container(width: 1, height: 4, color: AppColors.borderFocus);
    return _reveal(
      _Moment.connector,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [stem(), const Icon(AppIcons.mark, size: 16, color: AppColors.accentCapture), stem()],
      ),
    );
  }

  Widget _folderChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(AppColors.pillRadius),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Text(
        IntroductionExample.folder,
        maxLines: 1,
        softWrap: false,
        style: _style(size: 11.5, weight: FontWeight.w600, color: AppColors.textSecondary),
      ),
    );
  }

  /// A point of the note: an empty box drawn as a shape, then the words.
  Widget _task(int i) {
    return _reveal(
      _Moment.tasks[i],
      Padding(
        padding: const EdgeInsets.only(top: _abovePoint),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 20,
              height: _line,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 13,
                  height: 13,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: AppColors.accentAI, width: 1.4),
                  ),
                ),
              ),
            ),
            Expanded(child: _words(IntroductionExample.noteTasks[i], _style(), lines: _taskLines[i])),
          ],
        ),
      ),
      dy: 4,
    );
  }

  Widget _note() {
    return _reveal(
      _Moment.card,
      Container(
        width: _noteWidth,
        padding: const EdgeInsets.all(_notePadding),
        decoration: AppColors.cardDecoration(borderColor: AppColors.accentCapture.withValues(alpha: 0.4)).copyWith(
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 14, offset: Offset(0, 5))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _reveal(
              _Moment.title,
              Row(
                children: [
                  Flexible(
                    child: _words(IntroductionExample.noteTitle, _style(size: 13.5, weight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 8),
                  _folderChip(),
                ],
              ),
              dy: 4,
            ),
            const SizedBox(height: _underTitle),
            _reveal(_Moment.text, _words(IntroductionExample.noteText, _style()), dy: 4),
            const SizedBox(height: _betweenParagraphs),
            _reveal(
              _Moment.heading,
              _words(IntroductionExample.noteHeading, _style(weight: FontWeight.w700)),
              dy: 4,
            ),
            for (var i = 0; i < IntroductionExample.noteTasks.length; i++) _task(i),
            const SizedBox(height: _betweenParagraphs),
            _reveal(
              _Moment.origin,
              _words(
                IntroductionExample.noteOrigin,
                _style(weight: FontWeight.w600, color: AppColors.accentAction),
              ),
              dy: 4,
            ),
          ],
        ),
      ),
      dy: 14,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withNoTextScaling(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < IntroductionExample.thoughts.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            _thought(i),
          ],
          _connector(),
          _note(),
        ],
      ),
    );
  }
}
