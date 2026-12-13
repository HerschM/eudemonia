import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:eudaemonia/features/hints/presentation/hint_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// A button of a [HintBubble].
class HintButton {
  final Key? key;
  final String label;

  /// What the button does, given what was typed in the bubble's field (empty without a field). The
  /// bubble is dismissed after it; null does nothing but dismiss.
  final void Function(String fieldText)? onPressed;

  const HintButton({this.key, required this.label, this.onPressed});
}

/// The text field of a [HintBubble]: one line unless [maxLines] says more.
class HintField {
  final Key? key;
  final String hintText;

  /// The most that can be typed.
  final int maxLength;

  /// How many lines the field shows before it scrolls. Above one, Enter starts a new line.
  final int maxLines;

  /// What the field is typed in, when its owner keeps the words beyond the bubble (the card that asks for
  /// feedback). The owner frees it: the bubble only uses it. Without one the bubble has its own, freed with it.
  final TextEditingController? controller;

  const HintField({this.key, required this.hintText, required this.maxLength, this.maxLines = 1, this.controller});
}

/// A one-time hint: a small highlighted bubble (an accent border, the colour of the cards, text in the
/// secondary size, the app's own labels drawn stronger). A tap on it, or on one of its buttons (after
/// what that button does), calls [onDismiss] (on the Tips screen it starts the tour at the tip, on the
/// tour's own bubble there is none: a tap does nothing); a tap in its [field] does not. Without
/// [onDismiss] it is only shown. A [caption] sits at the left of the row of buttons. Pure presentational
/// widget: the owner dismisses, stores and acts.
class HintBubble extends StatefulWidget {
  final HintText text;
  final VoidCallback? onDismiss;
  final List<HintButton> buttons;
  final HintField? field;

  /// A small line at the left of the row of buttons (the tour's `Tip 3 of 10`); shown with the buttons.
  final String? caption;

  const HintBubble({
    super.key,
    required this.text,
    this.onDismiss,
    this.buttons = const [],
    this.field,
    this.caption,
  });

  @override
  State<HintBubble> createState() => _HintBubbleState();
}

class _HintBubbleState extends State<HintBubble> {
  /// The bubble's own controller, made when its field was not given one; never one that was given.
  TextEditingController? _ownController;

  TextEditingController get _controller => widget.field?.controller ?? (_ownController ??= TextEditingController());

  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }

  void _press(HintButton button) {
    button.onPressed?.call(widget.field == null ? '' : _controller.text);
    widget.onDismiss?.call();
  }

  static const TextStyle _style = TextStyle(fontSize: 12.5, height: 1.45, color: AppColors.textPrimary);

  InputDecoration _fieldDecoration(HintField field) => InputDecoration(
        hintText: field.hintText,
        hintStyle: const TextStyle(color: AppColors.textTertiary),
        counterText: '',
        isDense: true,
        filled: true,
        fillColor: AppColors.surfaceElevated,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppColors.buttonRadius),
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppColors.buttonRadius),
          borderSide: const BorderSide(color: AppColors.borderSubtle),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppColors.buttonRadius),
          borderSide: const BorderSide(color: AppColors.accentAction),
        ),
      );

  /// The buttons at the lower right, with the caption (if any) at the left of them on the same row.
  Widget _buttonRow(BuildContext context) {
    final buttons = Wrap(
      alignment: WrapAlignment.end,
      spacing: 4,
      children: [
        for (final button in widget.buttons)
          TextButton(
            key: button.key,
            onPressed: () => _press(button),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.accentAction,
              minimumSize: const Size(48, 40),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              // The theme's own font, which a style of a button given whole would drop.
              textStyle: (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
                  .copyWith(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
            child: Text(button.label),
          ),
      ],
    );
    final caption = widget.caption;
    if (caption == null) return buttons;
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(caption, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        ),
        Expanded(flex: 3, child: buttons),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.field;
    return Material(
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppColors.cardRadius),
        side: BorderSide(color: AppColors.accentAction.withValues(alpha: 0.7)),
      ),
      child: InkWell(
        onTap: widget.onDismiss,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.lightbulb_outline, size: 16, color: AppColors.accentAction),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: _style,
                        children: [
                          for (final span in widget.text.spans)
                            TextSpan(
                              text: span.text,
                              style: span.label
                                  ? const TextStyle(fontWeight: FontWeight.w700, color: AppColors.accentAction)
                                  : null,
                            ),
                        ],
                      ),
                    ),
                    if (field != null) ...[
                      const SizedBox(height: 10),
                      TextField(
                        key: field.key,
                        controller: _controller,
                        minLines: field.maxLines > 1 ? 1 : null,
                        maxLines: field.maxLines,
                        inputFormatters: [LengthLimitingTextInputFormatter(field.maxLength)],
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: field.maxLines > 1 ? TextInputAction.newline : TextInputAction.done,
                        style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                        decoration: _fieldDecoration(field),
                      ),
                    ],
                    if (widget.buttons.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: _buttonRow(context),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
