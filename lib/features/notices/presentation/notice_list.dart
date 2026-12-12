import 'package:flutter/material.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/notices/presentation/notice_texts.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';
import 'package:eudaemonia/features/theme/widgets/extended_hit_area.dart';

/// The rows of the list of messages (Round 8, decision 5): a dot and the text, one action under the
/// text, left-aligned with it, and, on a failure, a `×` at the right end of the first line that
/// dismisses it. The action is a compact button (32 dp high) with a touch target of 44 dp; the `×`
/// is a 44 dp box that overlaps the row instead of making it taller. A pure widget: it reads no provider, and what the
/// user taps goes out through [onAction] and [onDismiss].
///
/// Keys, by the message's id: `notice_row_<id>`, `notice_dot_<id>`, `notice_action_<id>` and
/// `notice_dismiss_<id>`.
class NoticeList extends StatelessWidget {
  final List<AppNotice> notices;
  final ValueChanged<AppNotice> onAction;
  final ValueChanged<AppNotice> onDismiss;

  const NoticeList({super.key, required this.notices, required this.onAction, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, notice) in notices.indexed) ...[
          if (i > 0) const SizedBox(height: 6),
          _NoticeRow(
            key: Key('notice_row_${notice.id}'),
            notice: notice,
            onAction: () => onAction(notice),
            onDismiss: () => onDismiss(notice),
          ),
        ],
      ],
    );
  }
}

class _NoticeRow extends StatelessWidget {
  final AppNotice notice;
  final VoidCallback onAction;
  final VoidCallback onDismiss;

  /// The room of the dot and its gap: what the action is indented by, to stand under the text.
  static const double _dotColumn = 18;

  /// The `×`: a 44 dp box in the row's top-right corner, so it takes no room of its own.
  static const double _dismissBox = 44;

  const _NoticeRow({super.key, required this.notice, required this.onAction, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final failure = notice.isFailure;
    final label = noticeActionLabel(notice);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppColors.buttonRadius),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Stack(
        children: [
          Padding(
            // The text never runs under the ×.
            padding: EdgeInsets.fromLTRB(12, 6, notice.canDismiss ? _dismissBox : 12, label == null ? 8 : 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ExcludeSemantics(
                        child: Container(
                          key: Key('notice_dot_${notice.id}'),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: failure ? AppColors.accentError : AppColors.unreadDot,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: _dotColumn - 8),
                    Expanded(
                      child: Text(
                        describeNotice(notice),
                        style: const TextStyle(fontSize: 12.5, height: 1.3, color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
                if (label != null) ...[
                  // Drawn 32 dp high, touched 44 dp high: 8 dp over the text above it, 4 dp below. The
                  // hit area is a direct child of the column, which is what lets it reach past the button.
                  ExtendedHitArea(
                    extra: const EdgeInsets.only(top: 8, bottom: 4),
                    child: Padding(
                      padding: const EdgeInsets.only(left: _dotColumn),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          key: Key('notice_action_${notice.id}'),
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.accentAction,
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(44, 32),
                            maximumSize: const Size.fromHeight(32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            alignment: Alignment.centerLeft,
                            // From the theme, so that it is set in the app's font like the rest of the sheet.
                            textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                          onPressed: onAction,
                          child: Text(label),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                ],
              ],
            ),
          ),
          if (notice.canDismiss)
            Positioned(
              top: 0,
              right: 0,
              width: _dismissBox,
              height: _dismissBox,
              child: IconButton(
                key: Key('notice_dismiss_${notice.id}'),
                tooltip: 'Dismiss',
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.close, size: 18, color: AppColors.textSecondary),
                onPressed: onDismiss,
              ),
            ),
        ],
      ),
    );
  }
}
