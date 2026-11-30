import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:eudaemonia/features/theme/app_colors.dart';

/// Height of every bubble of the shell's bottom row.
const double glassBubbleHeight = 52.0;

/// The light a glass bubble is tinted with, strongest at its top edge ([glassBubbleTopAlpha]) and
/// fading to [glassBubbleBottomAlpha]. Light, not the card colour: over the cards that scroll
/// behind it a card-coloured bubble cannot be told from them (Round 7, decision 2).
const double glassBubbleTopAlpha = 0.24;
const double glassBubbleBottomAlpha = 0.12;

/// One translucent, glass-like bubble: clipped to a round / obround shape, a blur of whatever
/// scrolls behind it, a thin wash of light over it, a light rim and a soft dark halo around it
/// that lifts it off the page. The blur lives only inside the bubble (never a full-width layer),
/// so scrolling stays cheap. With [solidTint] the bubble is an opaque tint instead (no blur is
/// drawn behind it).
///
/// Round when given a [width] of [glassBubbleHeight]; otherwise as wide as its parent allows.
/// [label] is what screen readers say and, for a tappable bubble, the tooltip.
class GlassBubble extends StatelessWidget {
  final Widget child;
  final String label;
  final VoidCallback? onTap;
  final double? width;
  final Color? solidTint;
  final Color? borderColor;
  final AlignmentGeometry alignment;

  const GlassBubble({
    super.key,
    required this.child,
    required this.label,
    this.onTap,
    this.width,
    this.solidTint,
    this.borderColor,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(glassBubbleHeight / 2);
    Widget bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: solidTint,
        gradient: solidTint != null
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  AppColors.textPrimary.withValues(alpha: glassBubbleTopAlpha),
                  AppColors.textPrimary.withValues(alpha: glassBubbleBottomAlpha),
                ],
              ),
        borderRadius: radius,
        border: Border.all(color: borderColor ?? AppColors.textPrimary.withValues(alpha: 0.32), width: 1.0),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Align(alignment: alignment, child: child),
        ),
      ),
    );
    if (solidTint == null) {
      bubble = BackdropFilter(filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16), child: bubble);
    }
    bubble = ClipRRect(borderRadius: radius, child: bubble);
    // Drawn outside the shape only, so the halo never darkens what shows through the glass.
    bubble = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 14, blurStyle: BlurStyle.outer)],
      ),
      child: bubble,
    );
    if (onTap != null) bubble = Tooltip(message: label, excludeFromSemantics: true, child: bubble);
    return Semantics(
      container: true,
      button: onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox(width: width, height: glassBubbleHeight, child: bubble),
    );
  }
}
