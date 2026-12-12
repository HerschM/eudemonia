import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Makes the touch target of [child] larger than what is drawn and laid out: a tap up to [extra] dp
/// outside the child's box, on any side, reaches it as if it landed on its edge. The layout does not
/// change, so a compact control (a 32 dp text button) can keep a touch target of 44 dp or more
/// without taking the room. Every widget between this one and the ancestor that decides the hit
/// (a `Column`, a `Stack`) is asked first and answers only for its own box, so this must be a
/// direct child of that ancestor, and the extra area must lie inside the ancestor's box.
class ExtendedHitArea extends SingleChildRenderObjectWidget {
  final EdgeInsets extra;

  const ExtendedHitArea({super.key, required this.extra, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderExtendedHitArea(extra);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderExtendedHitArea).extra = extra;
  }
}

class _RenderExtendedHitArea extends RenderProxyBox {
  EdgeInsets extra;

  _RenderExtendedHitArea(this.extra);

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final area = Rect.fromLTRB(-extra.left, -extra.top, size.width + extra.right, size.height + extra.bottom);
    if (!area.contains(position)) return false;
    // As if the tap landed on the nearest point of the child.
    final onEdge = Offset(
      position.dx.clamp(0.0, math.max(0.0, size.width - 0.01)),
      position.dy.clamp(0.0, math.max(0.0, size.height - 0.01)),
    );
    return super.hitTest(result, position: onEdge);
  }
}
