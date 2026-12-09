import 'package:flutter/material.dart';
import 'package:eudaemonia/features/introduction/domain/introduction_content.dart';
import 'package:eudaemonia/features/synthesis/domain/folder_definition.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// The one optional line about what the person does, under the text of the Synthesis step (user
/// decision 2026-12-09, `fold-start`, FR11.41): a caption, a single-line field of at most
/// [maxWorkLineLength] characters, and a note that says what it is for. Drawn as the folder editor
/// draws its fields. The text lives in [controller], which the introduction keeps, so it survives the
/// page being left and come back to.
class IntroductionWorkField extends StatelessWidget {
  final TextEditingController controller;

  const IntroductionWorkField({super.key, required this.controller});

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        borderSide: BorderSide(color: color),
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text(
              IntroductionContent.workFieldCaption,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
            ),
          ),
          TextField(
            key: const Key('introduction_work_field'),
            controller: controller,
            maxLength: maxWorkLineLength,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            // The field sits above a note and, with the keyboard open, a bar: leave room for the note.
            scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 72),
            style: const TextStyle(color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: IntroductionContent.workFieldHint,
              hintStyle: const TextStyle(color: AppColors.textTertiary),
              counterText: '',
              filled: true,
              fillColor: AppColors.surface,
              border: _border(AppColors.borderSubtle),
              enabledBorder: _border(AppColors.borderSubtle),
              focusedBorder: _border(AppColors.accentCapture),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Text(
              IntroductionContent.workFieldNote,
              style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
