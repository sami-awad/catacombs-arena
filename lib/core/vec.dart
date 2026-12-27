import 'dart:math' as math;

/// Minimal 2D vector so the simulation stays free of Flutter imports.
class Vec2 {
  double x;
  double y;
  Vec2(this.x, this.y);
  Vec2.zero()
      : x = 0,
        y = 0;

  Vec2 clone() => Vec2(x, y);

  void set(double nx, double ny) {
    x = nx;
    y = ny;
  }

  void setFrom(Vec2 o) {
    x = o.x;
    y = o.y;
  }

  Vec2 operator +(Vec2 o) => Vec2(x + o.x, y + o.y);
  Vec2 operator -(Vec2 o) => Vec2(x - o.x, y - o.y);
  Vec2 operator *(double s) => Vec2(x * s, y * s);

  double get length => math.sqrt(x * x + y * y);
  double get lengthSquared => x * x + y * y;
  double get angle => math.atan2(y, x);

  Vec2 get normalized {
    final l = length;
    if (l < 1e-9) return Vec2.zero();
    return Vec2(x / l, y / l);
  }

  void addScaled(Vec2 o, double s) {
    x += o.x * s;
    y += o.y * s;
  }

  double distanceTo(Vec2 o) {
    final dx = x - o.x;
    final dy = y - o.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  static Vec2 fromAngle(double a, [double r = 1]) =>
      Vec2(math.cos(a) * r, math.sin(a) * r);

  static double lerpAngle(double a, double b, double t) {
    var d = (b - a) % (math.pi * 2);
    if (d > math.pi) d -= math.pi * 2;
    if (d < -math.pi) d += math.pi * 2;
    return a + d * t;
  }

  @override
  String toString() => '(${x.toStringAsFixed(1)}, ${y.toStringAsFixed(1)})';
}

double clampd(double v, double lo, double hi) => v < lo ? lo : (v > hi ? hi : v);
int clampi(int v, int lo, int hi) => v < lo ? lo : (v > hi ? hi : v);
