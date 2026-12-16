import 'package:flutter/material.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_spacing.dart';

/// Standard card container used across every PitMate screen.
///
/// Automatically picks Light/Dark surface and border colors from [AppColors].
/// Optional parameters let you customize a single card without changing the theme:
/// - [padding]: inner spacing (defaults to 16px via [AppSpacing.p16]).
/// - [color] / [borderColor] / [borderRadius]: override card background, border, or corners.
/// - [accentBorderTop] / [accentBorderLeft]: adds a colored highlight stripe on top (4px) or left (3.5px).
/// - [onTap]: makes the whole card clickable with an InkWell ripple.
class PitCard extends StatelessWidget {
  const PitCard({
    super.key,
    required this.child,
    this.padding = AppSpacing.p16,
    this.margin,
    this.color,
    this.borderColor,
    this.borderRadius,
    this.elevation = 0,
    this.onTap,
    this.accentBorderLeft,
    this.accentBorderTop,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final Color? borderColor;
  final BorderRadius? borderRadius;
  final double elevation;
  final VoidCallback? onTap;
  final Color? accentBorderLeft;
  final Color? accentBorderTop;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final effectiveBg = color ?? (isDark ? AppColors.surfaceDark : AppColors.surfaceLight);
    final effectiveBorder = borderColor ?? (isDark ? AppColors.borderDark : AppColors.borderLight);
    final effectiveRadius = borderRadius ?? AppSpacing.roundedCard;

    final hasAccent = accentBorderTop != null || accentBorderLeft != null;

    // Build inner content, overlaying an optional top or left colored stripe.
    Widget content = hasAccent
        ? Stack(
            children: [
              if (accentBorderTop != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 4.0,
                  child: Container(color: accentBorderTop),
                )
              else if (accentBorderLeft != null)
                Positioned(
                  top: 0,
                  left: 0,
                  bottom: 0,
                  width: 3.5,
                  child: Container(color: accentBorderLeft),
                ),
              Padding(
                padding: padding ?? AppSpacing.p16,
                child: child,
              ),
            ],
          )
        : (padding != null ? Padding(padding: padding!, child: child) : child);

    Widget cardBody = Container(
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: effectiveRadius,
        border: Border.all(color: effectiveBorder, width: 1.0),
      ),
      child: content,
    );

    // Clip to rounded corners when an accent stripe sits at the edge.
    if (hasAccent) {
      cardBody = ClipRRect(
        borderRadius: effectiveRadius,
        child: cardBody,
      );
    }

    if (onTap != null) {
      cardBody = Material(
        color: Colors.transparent,
        borderRadius: effectiveRadius,
        child: InkWell(
          onTap: onTap,
          borderRadius: effectiveRadius,
          child: cardBody,
        ),
      );
    }

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: cardBody,
    );
  }
}
