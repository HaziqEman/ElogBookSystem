import 'dart:math' as math;

import 'package:flutter/physics.dart';

/// Default settling tolerance for Apple-style interactive springs.
const Tolerance appleSpringTolerance = Tolerance(distance: 0.5, velocity: 1.0);

/// Builds a [SpringDescription] parameterized by perceptual [response] duration
/// (seconds) and [dampingRatio] (`1.0` = critically damped, no bounce; `< 1.0` =
/// under-damped momentum settle).
SpringDescription appleSpring({
  required double response,
  double dampingRatio = 1.0,
  double mass = 1.0,
}) {
  assert(response > 0);
  assert(mass > 0);
  final omega = 2.0 * math.pi / response;
  final stiffness = mass * omega * omega;
  final damping = 2.0 * dampingRatio * math.sqrt(stiffness * mass);
  return SpringDescription(mass: mass, stiffness: stiffness, damping: damping);
}

/// Apple WWDC exponential momentum projection for interactive UI gestures.
///
/// Matches UIScrollView / Picture-in-Picture deceleration:
/// `project(v) = (v / 1000) * d / (1 - d)`.
double appleProject(
  double velocityPxPerSec, {
  double decelerationRate = 0.994,
}) {
  assert(decelerationRate > 0 && decelerationRate < 1.0);
  return (velocityPxPerSec / 1000.0) *
      decelerationRate /
      (1.0 - decelerationRate);
}

/// Hyperbolic boundary resistance beyond screen/scroll limits (`c = 0.55`).
double appleRubberband(
  double overshoot,
  double dimension, {
  double constant = 0.55,
}) {
  if (overshoot <= 0 || dimension <= 0) return 0.0;
  return (overshoot * dimension * constant) /
      (dimension + constant * overshoot);
}

/// Inverts [appleRubberband] for a constrained offset [displacement] (`< dimension`).
double appleRubberbandInverse(
  double displacement,
  double dimension, {
  double constant = 0.55,
}) {
  if (displacement <= 0 || dimension <= 0 || constant <= 0) return 0.0;
  final denominator = math.max(1.0, constant * (dimension - displacement));
  return (displacement * dimension) / denominator;
}

/// Clamps [value] to `[min, max]` with soft hyperbolic resistance outside bounds.
double appleRubberbandClamp(
  double value,
  double min,
  double max,
  double dimension, {
  double constant = 0.55,
}) {
  if (value < min) {
    return min -
        appleRubberband(min - value, dimension, constant: constant);
  }
  if (value > max) {
    return max +
        appleRubberband(value - max, dimension, constant: constant);
  }
  return value;
}
