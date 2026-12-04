import 'package:eudaemonia/features/capture/native_capture_channel.dart';

/// What Settings tells the user after asking Android to add a Quick Settings tile, for each
/// answer, so a tap is never silent (user report 2026-12-04: a tile already in Quick Settings made
/// the tap look dead). [name] is `Record` or `Write`.
String tileAddMessage(TileAddResult result, String name) => switch (result) {
      TileAddResult.added => 'The $name tile is now in Quick Settings.',
      TileAddResult.alreadyAdded => 'The $name tile is already in Quick Settings.',
      TileAddResult.notAdded =>
        'Not added. You can also open Quick Settings, tap the pencil and drag "$name" into your tiles.',
      TileAddResult.unavailable => 'Open Quick Settings, tap the pencil, then drag "$name" into your tiles.',
    };
