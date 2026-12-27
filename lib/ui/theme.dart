import 'package:material_ui/material_ui.dart';

import '../audio/app_audio.dart';

export '../game/art.dart' show kBackdrop;

const Color kSand = Color(0xFFE8DFC8);
const Color kBlood = Color(0xFFC0463A);
const Color kPanel = Color(0xE614120F);
const Color kPanelEdge = Color(0xFF6B6152);
const Color kAccent = Color(0xFFF2A03D);

class ArenaButton extends StatelessWidget {
  final String label;
  final String? sub;
  final VoidCallback? onTap;
  final Color? color;
  final bool big;
  const ArenaButton({
    super.key,
    required this.label,
    this.sub,
    this.onTap,
    this.color,
    this.big = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                appAudio.uiTap();
                onTap!();
              },
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: big ? 26 : 18,
            vertical: big ? 16 : 12,
          ),
          decoration: BoxDecoration(
            color: (color ?? kPanel).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: kPanelEdge, width: 1.6),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 3)),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: kSand,
                  fontSize: big ? 20 : 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
              if (sub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    sub!,
                    style: const TextStyle(
                      color: Color(0xFF9C917C),
                      fontSize: 11,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: kPanel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kPanelEdge, width: 1.4),
      ),
      child: child,
    );
  }
}

class Chip2 extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const Chip2({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        appAudio.uiToggle();
        onTap();
      },
      child: Container(
        margin: const EdgeInsets.only(right: 6, bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? kAccent.withValues(alpha: 0.22) : const Color(0x3314120F),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? kAccent : kPanelEdge,
            width: 1.3,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? kAccent : const Color(0xFF9C917C),
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Dark cave backdrop with a couple of stone silhouettes, used behind menus.
class CaveBackdrop extends StatelessWidget {
  final Widget child;
  const CaveBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0, -0.4),
          radius: 1.1,
          colors: [Color(0xFF26211B), Color(0xFF100E0C)],
        ),
      ),
      child: CustomPaint(painter: _CavePainter(), child: child),
    );
  }
}

class _CavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0x22000000);
    for (var i = 0; i < 7; i++) {
      final w = size.width * (0.08 + (i % 3) * 0.05);
      final h = size.height * (0.18 + (i % 4) * 0.12);
      final x = size.width * (i / 7.0) + 10;
      canvas.drawRect(Rect.fromLTWH(x, size.height - h, w, h), p);
    }
    final line = Paint()
      ..color = const Color(0x1AFFFFFF)
      ..strokeWidth = 1;
    for (var y = 20.0; y < size.height; y += 34) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
