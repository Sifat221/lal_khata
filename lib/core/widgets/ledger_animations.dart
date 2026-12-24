import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Pure animation constants and math helpers for C1 (ledger page turn, entry
/// row fade-in, and Milan seal drop-in).
abstract final class LedgerAnimationMath {
  static const Duration pageTurnDuration = Duration(milliseconds: 350);
  static const Duration slideFallbackDuration = Duration(milliseconds: 200);
  static const Duration entryFadeDuration = Duration(milliseconds: 250);
  static const Duration sealDropDuration = Duration(milliseconds: 300);

  static const double sealStartScale = 1.6;
  static const double sealStartAngleRadians = 8.0 * math.pi / 180.0;

  /// Computes the Y-axis rotation angle (in radians, `[0, pi/2]`) around the
  /// left spine edge for a ledger page turn:
  /// - Forward (`isForward == true`): incoming page stays flat underneath (`0`),
  ///   while the outgoing page lifts from `0` to `pi/2` turning away to the left.
  /// - Backward (`isForward == false`): outgoing page stays flat underneath (`0`),
  ///   while the incoming page flips back down from `pi/2` to `0`.
  static double pageTurnAngleY({
    required double animationValue,
    required bool isIncoming,
    required bool isForward,
  }) {
    final t = animationValue.clamp(0.0, 1.0);
    if (isForward) {
      if (isIncoming) return 0.0;
      return (1.0 - t) * (math.pi / 2);
    } else {
      if (!isIncoming) return 0.0;
      return (1.0 - t) * (math.pi / 2);
    }
  }

  /// Opacity for the thin shadow strip along the turning page edge.
  static double turningEdgeShadowOpacity(double angleY) {
    if (angleY <= 0.001 || angleY >= (math.pi / 2) - 0.001) return 0.0;
    return (math.sin(angleY).abs() * 0.24).clamp(0.0, 0.24);
  }

  /// Computes scale (`1.6 -> 1.0`) and extra rotation (`8 deg -> 0 deg`) for
  /// the Milan seal drop-in at normalized progress [t] in `[0, 1]`.
  static ({double scale, double extraAngleRadians}) sealDropTransform(
    double t,
  ) {
    final clamped = t.clamp(0.0, 1.0);
    final scale = sealStartScale + (1.0 - sealStartScale) * clamped;
    final extraAngle = sealStartAngleRadians * (1.0 - clamped);
    return (scale: scale, extraAngleRadians: extraAngle);
  }
}

/// Turns a ledger page around its left spine edge with perspective (`rotateY`)
/// and a thin translucent shadow strip along the turning edge (no gradients).
class LedgerPageTurnTransition extends StatelessWidget {
  const LedgerPageTurnTransition({
    super.key,
    required this.animation,
    required this.isIncoming,
    required this.isForward,
    required this.child,
  });

  final Animation<double> animation;
  final bool isIncoming;
  final bool isForward;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, builtChild) {
        final angle = LedgerAnimationMath.pageTurnAngleY(
          animationValue: animation.value,
          isIncoming: isIncoming,
          isForward: isForward,
        );
        if (angle <= 0.0001) {
          return builtChild ?? const SizedBox.shrink();
        }
        if (angle >= (math.pi / 2) - 0.001) {
          return const SizedBox.shrink();
        }

        final shadowAlpha = LedgerAnimationMath.turningEdgeShadowOpacity(angle);
        final matrix = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(angle);

        return Transform(
          alignment: Alignment.centerLeft,
          transform: matrix,
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              ?builtChild,
              if (shadowAlpha > 0)
                Positioned(
                  top: 0,
                  bottom: 0,
                  right: 0,
                  width: 10,
                  child: IgnorePointer(
                    child: ColoredBox(
                      color: AppColors.pageTurnShadow.withValues(
                        alpha: shadowAlpha,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
