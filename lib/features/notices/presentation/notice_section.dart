import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:eudaemonia/features/capture/capture_status_request.dart';
import 'package:eudaemonia/features/capture/presentation/capture_view_filter.dart';
import 'package:eudaemonia/features/notices/application/notice_log.dart';
import 'package:eudaemonia/features/notices/application/notices.dart';
import 'package:eudaemonia/features/notices/domain/app_notice.dart';
import 'package:eudaemonia/features/notices/presentation/notice_list.dart';
import 'package:eudaemonia/features/notices/presentation/notice_texts.dart';
import 'package:eudaemonia/features/synthesis/application/session_actions.dart';
import 'package:eudaemonia/features/synthesis/presentation/synthesis_filtering.dart';
import 'package:eudaemonia/features/synthesis/synthesis_triage_request.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// The `Messages` section at the top of the status sheet (Round 8, decision 5): the list of messages
/// with what its buttons do. Nothing at all, no title and no gap, while there is nothing to say.
///
/// - `View` closes the sheet and asks for the Capture tab under Failed, or for the Synthesis tab
///   under Unread.
/// - `Try again` of a failed rewrite asks [SessionActions] for the same rewrite again and takes the
///   message away (a new failure brings a new one); of a failed run it closes the sheet and
///   calls [onTryRunAgain].
/// - `×` dismisses a failure.
///
/// Opening the sheet sees every failure: those listed when it opens and those that arrive while it
/// stays open.
class NoticeSection extends ConsumerStatefulWidget {
  /// Starts a manual Synthesis run; called after the sheet is closed.
  final VoidCallback onTryRunAgain;

  const NoticeSection({super.key, required this.onTryRunAgain});

  @override
  ConsumerState<NoticeSection> createState() => _NoticeSectionState();
}

class _NoticeSectionState extends ConsumerState<NoticeSection> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen());
  }

  void _markSeen() {
    if (!mounted) return;
    final listed = ref.read(noticesProvider);
    if (listed.any((n) => n.isFailure && !n.seen)) ref.read(noticeLogProvider.notifier).markSeen(listed);
  }

  void _act(AppNotice notice) {
    switch (notice.kind) {
      case NoticeKind.failedThoughts || NoticeKind.failedRecordings:
        Navigator.pop(context);
        ref.read(captureStatusRequestProvider.notifier).request(CaptureStatusFilter.failed);
      case NoticeKind.unreadNotes:
        Navigator.pop(context);
        ref.read(synthesisTriageRequestProvider.notifier).request(SynthesisTriage.unread);
      case NoticeKind.rewriteFailed:
        // The same rewrite again: the style that failed, or the note's own for a plain rewrite. A
        // new failure brings the message back.
        ref.read(noticeLogProvider.notifier).resolveRewrite(notice.clusterId!);
        unawaited(ref.read(sessionActionsProvider).applyStyle(notice.clusterId!, notice.styleId!));
      case NoticeKind.runFailed:
        Navigator.pop(context);
        widget.onTryRunAgain();
    }
  }

  @override
  Widget build(BuildContext context) {
    // A failure that arrives while the sheet is open is on the screen: it is seen. After the frame,
    // not in the listener: seeing it changes the list again.
    ref.listen(noticesProvider, (_, _) => WidgetsBinding.instance.addPostFrameCallback((_) => _markSeen()));
    final notices = ref.watch(noticesProvider);
    if (notices.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          noticesSectionTitle,
          key: Key('notices_section_title'),
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 8),
        NoticeList(
          notices: notices,
          onAction: _act,
          onDismiss: (notice) => ref.read(noticeLogProvider.notifier).dismiss(notice),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}
