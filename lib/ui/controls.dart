import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../game/control_state.dart';

/// Dual-stick touch pad: left stick moves, right stick aims and fires,
/// a jetpack button and a jump button above them. Multitouch, hit-tested by
/// hand so a finger never fights the widget tree.
class StickPad extends StatefulWidget {
  final ControlState state;
  const StickPad({super.key, required this.state});

  @override
  State<StickPad> createState() => _StickPadState();
}

enum _Role { move, aim, jet, jump }

class _Finger {
  final int id;
  _Role role;
  Offset origin;
  Offset current;
  _Finger(this.id, this.role, this.origin, this.current);
}

class _StickPadState extends State<StickPad> {
  final Map<int, _Finger> _fingers = {};
  Size _size = Size.zero;

  static const double kStickRadius = 66;
  static const double kKnobRadius = 26;
  static const double kButtonRadius = 38;

  Offset _jetCenter() => Offset(_size.width - 62, _size.height - 176);
  Offset _jumpCenter() => Offset(62, _size.height - 176);

  void _applyMove() {
    final state = widget.state;
    _Finger? move;
    _Finger? aim;
    for (final f in _fingers.values) {
      if (f.role == _Role.move) move = f;
      if (f.role == _Role.aim) aim = f;
    }
    if (move == null) {
      state.moveX = 0;
      state.moveY = 0;
    } else {
      var dx = (move.current.dx - move.origin.dx) / kStickRadius;
      var dy = (move.current.dy - move.origin.dy) / kStickRadius;
      final m = math.sqrt(dx * dx + dy * dy);
      if (m > 1) {
        dx /= m;
        dy /= m;
      }
      if (m < 0.16) {
        dx = 0;
        dy = 0;
      }
      state.moveX = dx;
      state.moveY = dy;
    }
    if (aim == null) {
      state.fire = false;
    } else {
      var dx = (aim.current.dx - aim.origin.dx) / kStickRadius;
      var dy = (aim.current.dy - aim.origin.dy) / kStickRadius;
      final m = math.sqrt(dx * dx + dy * dy);
      if (m < 0.28) {
        state.fire = false;
      } else {
        dx /= m;
        dy /= m;
        state.aimX = dx;
        state.aimY = dy;
        state.fire = true;
      }
    }
    state.jet = _fingers.values.any((f) => f.role == _Role.jet);
    setState(() {});
  }

  void _onDown(PointerDownEvent e) {
    final p = e.localPosition;
    if ((p - _jetCenter()).distance < kButtonRadius + 6) {
      _fingers[e.pointer] = _Finger(e.pointer, _Role.jet, p, p);
      _applyMove();
      return;
    }
    if ((p - _jumpCenter()).distance < kButtonRadius + 6) {
      _fingers[e.pointer] = _Finger(e.pointer, _Role.jump, p, p);
      widget.state.pressJump();
      _applyMove();
      return;
    }
    final role = p.dx < _size.width / 2 ? _Role.move : _Role.aim;
    for (final f in _fingers.values) {
      if (f.role == role) return;
    }
    _fingers[e.pointer] = _Finger(e.pointer, role, p, p);
    _applyMove();
  }

  void _onMove(PointerMoveEvent e) {
    final f = _fingers[e.pointer];
    if (f == null) return;
    f.current = e.localPosition;
    final delta = f.current - f.origin;
    final m = delta.distance;
    if (m > kStickRadius) {
      f.origin = f.current - delta * (kStickRadius / m);
    }
    _applyMove();
  }

  void _onUp(PointerEvent e) {
    _fingers.remove(e.pointer);
    _applyMove();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      _size = Size(constraints.maxWidth, constraints.maxHeight);
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: _onDown,
        onPointerMove: _onMove,
        onPointerUp: _onUp,
        onPointerCancel: _onUp,
        child: CustomPaint(
          size: _size,
          painter: _PadPainter(
            fingers: _fingers.values.toList(),
            jetCenter: _jetCenter(),
            jumpCenter: _jumpCenter(),
            jetDown: _fingers.values.any((f) => f.role == _Role.jet),
            jumpDown: _fingers.values.any((f) => f.role == _Role.jump),
          ),
        ),
      );
    });
  }
}

class _PadPainter extends CustomPainter {
  final List<_Finger> fingers;
  final Offset jetCenter;
  final Offset jumpCenter;
  final bool jetDown;
  final bool jumpDown;
  _PadPainter({
    required this.fingers,
    required this.jetCenter,
    required this.jumpCenter,
    required this.jetDown,
    required this.jumpDown,
  });

  @override
  void paint(Canvas canvas, Size size) {
    for (final f in fingers) {
      if (f.role != _Role.move && f.role != _Role.aim) continue;
      final base = Paint()..color = const Color(0x2EFFFFFF);
      final edge = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x55FFFFFF);
      canvas.drawCircle(f.origin, _StickPadState.kStickRadius, base);
      canvas.drawCircle(f.origin, _StickPadState.kStickRadius, edge);
      var delta = f.current - f.origin;
      final m = delta.distance;
      if (m > _StickPadState.kStickRadius) {
        delta = delta * (_StickPadState.kStickRadius / m);
      }
      final knob = f.origin + delta;
      canvas.drawCircle(
        knob,
        _StickPadState.kKnobRadius,
        Paint()..color = const Color(0x66FFFFFF),
      );
      canvas.drawCircle(
        knob,
        _StickPadState.kKnobRadius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xAAFFFFFF),
      );
      final icon = f.role == _Role.move ? 'MOVE' : 'AIM';
      final tp = TextPainter(
        text: TextSpan(
          text: icon,
          style: const TextStyle(color: Color(0x88FFFFFF), fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, f.origin + const Offset(-14, 76));
    }

    _button(canvas, jetCenter, 'JET', const Color(0xFFF2A03D), jetDown);
    _button(canvas, jumpCenter, 'JUMP', const Color(0xFF7FB2E8), jumpDown);
  }

  void _button(Canvas canvas, Offset c, String label, Color color, bool down) {
    canvas.drawCircle(
      c,
      _StickPadState.kButtonRadius,
      Paint()..color = color.withValues(alpha: down ? 0.55 : 0.24),
    );
    canvas.drawCircle(
      c,
      _StickPadState.kButtonRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = color.withValues(alpha: 0.9),
    );
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, c - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _PadPainter old) => true;
}
