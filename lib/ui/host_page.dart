import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../core/level.dart';
import '../core/server.dart';
import '../core/session.dart';
import '../core/weapons.dart';
import 'game_page.dart';
import 'theme.dart';

class HostPage extends StatefulWidget {
  final bool practice;
  final String playerName;
  const HostPage({super.key, this.practice = false, this.playerName = 'Host'});

  @override
  State<HostPage> createState() => _HostPageState();
}

class _HostPageState extends State<HostPage> {
  GameServer? _server;
  String? _error;
  String? _ip;
  int _port = 0;
  int _bots = 0;
  int _scoreLimit = 25;
  int _timeLimit = 300;
  final Set<WeaponId> _enabled = kWeaponOrder.toSet();
  Timer? _refresh;
  bool _handedOff = false;

  @override
  void initState() {
    super.initState();
    _bots = widget.practice ? 3 : 0;
    _boot();
  }

  Future<void> _boot() async {
    final server = GameServer(
      level: Level.catacombs(),
      weapons: _enabled,
      scoreLimit: _scoreLimit,
      timeLimitSec: _timeLimit,
    );
    try {
      _port = await server.start();
    } catch (e) {
      if (mounted) setState(() => _error = 'مش قادر أفتح بورت على الواي فاي: $e');
      return;
    }
    final ips = await GameServer.localAddresses();
    for (var i = 0; i < _bots; i++) {
      server.addBot();
    }
    server.setLocalName(widget.playerName);
    if (!mounted) {
      await server.dispose();
      return;
    }
    setState(() {
      _server = server;
      _ip = ips.isEmpty ? null : ips.first;
    });
    _refresh = Timer.periodic(const Duration(milliseconds: 700), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    if (!_handedOff) _server?.dispose();
    super.dispose();
  }

  void _start() {
    final server = _server;
    if (server == null) return;
    server.setLocalName(widget.playerName);
    server.beginMatch();
    _handedOff = true;
    _refresh?.cancel();
    final session = HostSession(level: server.level, server: server);
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => GamePage(session: session, server: server),
        ))
        .then((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _toggleWeapon(WeaponId w) {
    setState(() {
      if (_enabled.contains(w)) {
        if (_enabled.length > 1) _enabled.remove(w);
      } else {
        _enabled.add(w);
      }
      _server?.setWeapons(_enabled);
    });
  }

  void _setBots(int n) {
    final server = _server;
    if (server == null) return;
    setState(() {
      while (_bots < n) {
        server.addBot();
        _bots++;
      }
      while (_bots > n) {
        server.removeBot();
        _bots--;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final server = _server;
    final roster = server?.roster ?? const [];
    final address = _ip == null ? null : '$_ip:$_port';
    return Scaffold(
      backgroundColor: kBackdrop,
      body: CaveBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'غرفة الاستضافة',
                        style: TextStyle(
                          color: kSand,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'خلي كل الناس على نفس شبكة الواي فاي',
                        style: TextStyle(color: Color(0xFF9C917C), fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      if (_error != null)
                        Panel(
                          child: Text(
                            _error!,
                            style: const TextStyle(color: kBlood, fontSize: 12),
                          ),
                        )
                      else if (address == null)
                        const Panel(
                          child: SizedBox(
                            height: 60,
                            child: Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            ),
                          ),
                        )
                      else
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: QrImageView(
                                data: 'arena://$address',
                                version: QrVersions.auto,
                                size: 128,
                                backgroundColor: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'الأدريـس',
                                    style: TextStyle(
                                      color: Color(0xFF9C917C),
                                      fontSize: 11,
                                    ),
                                  ),
                                  SelectableText(
                                    address,
                                    style: const TextStyle(
                                      color: kAccent,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'اللي عايز ينضم: انضمام ← امسح الكود أو اكتب الأدريس',
                                    style: TextStyle(
                                      color: Color(0xFF9C917C),
                                      fontSize: 10,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: Panel(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'اللاعبين (${roster.length}/$kMaxPlayers)',
                                style: const TextStyle(
                                  color: kSand,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: ListView(
                                  children: [
                                    for (final r in roster)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 4),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                color: Color(kPlayerColorInts[
                                                    r.colorIndex %
                                                        kPlayerColorInts.length]),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              r.name,
                                              style: const TextStyle(
                                                color: kSand,
                                                fontSize: 13,
                                              ),
                                            ),
                                            if (r.isBot)
                                              const Padding(
                                                padding:
                                                    EdgeInsets.only(left: 5),
                                                child: Text(
                                                  'bot',
                                                  style: TextStyle(
                                                    color: Color(0xFF9C917C),
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'الأسلحة المتاحة في الماب',
                        style: TextStyle(
                          color: kSand,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        children: [
                          for (final w in kWeaponOrder)
                            Chip2(
                              label: kWeapons[w]!.nameAr,
                              selected: _enabled.contains(w),
                              onTap: () => _toggleWeapon(w),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'بوتات (تلعب لوحدك)',
                        style: TextStyle(
                          color: kSand,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        children: [
                          for (final n in [0, 1, 2, 3, 4, 5])
                            Chip2(
                              label: '$n',
                              selected: _bots == n,
                              onTap: () => _setBots(n),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'النقاط والفريق',
                        style: TextStyle(
                          color: kSand,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        children: [
                          for (final s in [10, 25, 50])
                            Chip2(
                              label: '$s نقطة',
                              selected: _scoreLimit == s,
                              onTap: () {
                                setState(() => _scoreLimit = s);
                                _server?.setRules(scoreLimit: s);
                              },
                            ),
                          for (final m in [3, 5, 10])
                            Chip2(
                              label: '$m دقايق',
                              selected: _timeLimit == m * 60,
                              onTap: () {
                                setState(() => _timeLimit = m * 60);
                                _server?.setRules(timeLimitSec: m * 60);
                              },
                            ),
                        ],
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          ArenaButton(
                            label: 'ابدأ الماتش',
                            sub: '${_bots + 1} لاعب',
                            big: true,
                            onTap: _server == null ? null : _start,
                            color: const Color(0xFF243021),
                          ),
                          const SizedBox(width: 10),
                          ArenaButton(
                            label: 'رجوع',
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const List<int> kPlayerColorInts = [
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
