import 'package:eudaemonia/features/notices/domain/app_notice.dart';

/// The title of the section of the status sheet that lists the messages.
const String noticesSectionTitle = 'Messages';

/// What the message says.
String describeNotice(AppNotice notice) => switch (notice.kind) {
      NoticeKind.failedThoughts => notice.count == 1
          ? '1 thought could not be written into a note.'
          : '${notice.count} thoughts could not be written into notes.',
      NoticeKind.failedRecordings => notice.count == 1
          ? '1 recording could not be transcribed.'
          : '${notice.count} recordings could not be transcribed.',
      NoticeKind.rewriteFailed => switch (notice.rewrite) {
          RewriteFailureKind.styleChange =>
            '${notice.label} could not be rewritten as ${notice.styleLabel}. It is unchanged.',
          RewriteFailureKind.tooLong => '${notice.label}: This note is too long for a short summary. It is unchanged.',
          _ => '${notice.label} could not be written again. It is unchanged.',
        },
      NoticeKind.runFailed => 'Synthesis stopped before it finished. What was waiting is still waiting.',
      NoticeKind.unreadNotes => notice.count == 1
          ? '1 note you have not read yet.'
          : '${notice.count} notes you have not read yet.',
    };

/// The label of the one action of the message: `View` to look at what it counts, `Try again` to ask
/// for the same work again. Null when there is none: a note too long for a short summary fails the
/// same way every time, so its message only says why.
String? noticeActionLabel(AppNotice notice) => switch (notice.kind) {
      NoticeKind.failedThoughts || NoticeKind.failedRecordings || NoticeKind.unreadNotes => 'View',
      NoticeKind.rewriteFailed when notice.rewrite == RewriteFailureKind.tooLong => null,
      NoticeKind.rewriteFailed || NoticeKind.runFailed => 'Try again',
    };

/// What the chip's semantic label gains while its red dot shows: `, 1 message`, `, 3 messages`.
String describeChipMessages(int count) => count == 1 ? ', 1 message' : ', $count messages';

/// What the chip's semantic label gains while notes are not read yet: `, 1 unread note`, `, 3 unread notes`.
String describeChipUnread(int count) => count == 1 ? ', 1 unread note' : ', $count unread notes';
