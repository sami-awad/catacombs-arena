import 'package:material_ui/material_ui.dart';

import '../core/session.dart';
import '../core/weapons.dart';
import 'theme.dart';

String mmss(double seconds) {
  final s = seconds.clamp(0, 9999).round();
  final m = s ~/ 60;
  final r = s % 60;
  return '$m:${r.toString().padLeft(2, '0')}';
}

const List<int> kPlayerColorsLite = [
  0xFFE2574C,
  0xFF4C9FE2,
  0xFF57C785,
  0xFFE2B84C,
  0xFFB75CE2,
  0xFF4CE2D9,
  0xFFE27AB4,
  0xFF9EE24C,
  0xFFE2904C,
  0xFF6C7CE2,
  0xFFE24C6C,
  0xFF4CE27A,
];

class HudBar extends StatelessWidget {
  final MatchSession session;
  const HudBar({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final frame = session.frame;
    final me = frame.localPlayer;
    final alive = frame.players.where((p) => p.alive).length;
    return Row(
      children: [
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(
            mmss(frame.timeLeft),
            style: const TextStyle(
              color: kSand,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: 8),
        if (me != null)
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Color(
                      kPlayerColorsLite[me.colorIndex % kPlayerColorsLite.length],
                    ),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${me.score}',
                  style: const TextStyle(
                    color: kAccent,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        const Spacer(),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Text(
            '$alive/${frame.players.length}  ·  '
            '${session.isHost ? "HOST" : "${session.rttMs}ms"}',
            style: const TextStyle(color: Color(0xFF9C917C), fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class HudStatus extends StatelessWidget {
  final MatchSession session;
  const HudStatus({super.key, required this.session});

  @override
  Widget build(BuildContext context) {
    final me = session.frame.localPlayer;
    if (me == null) return const SizedBox.shrink();
    final spec = kWeapons[me.weapon]!;
    final ammoText = spec.isMelee ? '∞' : '${me.ammo}';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _Bar(
              label: 'HP',
              value: me.hp / 100,
              color: me.hp > 55
                  ? const Color(0xFF6FD37A)
                  : (me.hp > 25 ? const Color(0xFFE8C15A) : kBlood),
              text: '${me.hp}',
            ),
            const SizedBox(height: 4),
            _Bar(
              label: 'FUEL',
              value: me.fuel / 100,
              color: const Color(0xFFF2A03D),
              text: '',
            ),
          ],
        ),
        const Spacer(),
        Panel(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Text(
                spec.nameAr,
                style: const TextStyle(
                  color: kSand,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                me.reloading ? '...' : ammoText,
                style: TextStyle(
                  color: me.reloading ? kAccent : kSand,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  final String text;
  const _Bar({
    required this.label,
    required this.value,
    required this.color,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 34,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFF9C917C),
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
        Container(
          width: 96,
          height: 10,
          decoration: BoxDecoration(
            color: const Color(0xAA000000),
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: const Color(0x66FFFFFF), width: 0.8),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
        if (text.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 5),
            child: Text(
              text,
              style: const TextStyle(color: kSand, fontSize: 11),
            ),
          ),
      ],
    );
  }
}

/// Scoreboard shown when a round ends.
class ScoreboardPanel extends StatelessWidget {
  final MatchSession session;
  final VoidCallback? onRematch;
  final VoidCallback? onExit;
  const ScoreboardPanel({
    super.key,
    required this.session,
    this.onRematch,
    this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final frame = session.frame;
    final players = [...frame.players]
      ..sort((a, b) => b.score.compareTo(a.score));
    String? winnerName;
    for (final p in players) {
      if (p.id == frame.winnerId) winnerName = p.name;
    }
    return Center(
      child: Panel(
        padding: const EdgeInsets.all(18),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460, maxHeight: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                winnerName == null ? 'تعادل' : 'الفايز: $winnerName',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: kAccent,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: players.length,
                  itemBuilder: (context, i) {
                    final p = players[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: Color(kPlayerColorsLite[
                                  p.colorIndex % kPlayerColorsLite.length]),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              p.name,
                              style: TextStyle(
                                color: p.isLocal ? kAccent : kSand,
                                fontSize: 14,
                                fontWeight: p.isLocal
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                          Text(
                            '${p.score}',
                            style: const TextStyle(
                              color: kSand,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (onRematch != null)
                    ArenaButton(
                      label: 'مباراة تانية',
                      onTap: onRematch,
                      color: const Color(0xFF1E2A1E),
                    )
                  else
                    const Padding(
                      padding: EdgeInsets.only(right: 10),
                      child: Text(
                        'استنى الهوست يبدأ تاني',
                        style: TextStyle(color: Color(0xFF9C917C), fontSize: 12),
                      ),
                    ),
                  const SizedBox(width: 10),
                  ArenaButton(label: 'خروج', onTap: onExit),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
