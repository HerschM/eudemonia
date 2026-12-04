import 'package:eudaemonia/features/capture/native_capture_channel.dart';

/// What Settings tells the user after asking Android to add the Record tile to Quick Settings, for
/// each answer, so a tap is never silent (user report 2026-12-04: a tile already in Quick Settings
/// made the tap look dead, and after a few refusals Android stops asking without saying so).
String tileAddMessage(TileAddResult result) => switch (result) {
      TileAddResult.added => 'The Record tile is now in Quick Settings.',
      TileAddResult.alreadyAdded => 'The Record tile is already in Quick Settings.',
      TileAddResult.notAdded => 'The Record tile was not added.',
      TileAddResult.blocked =>
        'Android has stopped offering the Record tile because the request was declined a few times. '
            'To add it, swipe down twice from the top, tap the pencil and drag "Record" up.',
      TileAddResult.unavailable => 'Open Quick Settings, tap the pencil, then drag "Record" into your tiles.',
    };
