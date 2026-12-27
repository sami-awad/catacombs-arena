import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'bot.dart';
import 'level.dart';
import 'physics.dart';
import 'protocol.dart';
import 'sim.dart';
import 'weapons.dart';

const int kDefaultPort = 40404;
const int kMaxPlayers = 12;
const int kHostPlayerId = 0;
const int kFirstBotId = 100;

class _Conn {
  final Socket socket;
  final int id;
  Uint8List _buf = Uint8List(0);
  int lastEventId = 0;
  bool closed = false;
  _Conn(this.socket, this.id);
}

/// Host authoritative server: fixed 30 Hz tick, snapshots at 20 Hz, one TCP
/// connection per client. The host also plays (player id 0).
class GameServer {
  final Level level;
  final ArenaSim sim;
  final Map<int, _Conn> _conns = {};
  final Map<int, BotBrain> _bots = {};
  ServerSocket? _server;
  Timer? _timer;
  int port = 0;
  int _nextRemoteId = 1;
  int _snapshotCounter = 0;
  bool started = false;
  int tickMs = 33;
  int snapshotEvery = 2; // 30 Hz / 2 => 15 Hz snapshots
  bool disposed = false;
  void Function()? onRosterChanged;
  void Function()? onMatchEnded;
  bool _endAnnounced = false;

  GameServer({
    required this.level,
    required Set<WeaponId> weapons,
    int scoreLimit = 25,
    int timeLimitSec = 300,
    int seed = 20261227,
  }) : sim = ArenaSim(
          level: level,
          enabledWeapons: weapons,
          scoreLimit: scoreLimit,
          timeLimit: timeLimitSec.toDouble(),
          seed: seed,
        );

  int get playerCount => sim.players.length;
  int get connectionCount => _conns.length;
  bool get matchStarted => started;

  Future<int> start({int preferredPort = kDefaultPort}) async {
    for (var p = preferredPort; p < preferredPort + 12; p++) {
      try {
        _server = await ServerSocket.bind(InternetAddress.anyIPv4, p);
        port = p;
        break;
      } on SocketException {
        continue;
      }
    }
    if (_server == null) {
      throw StateError('no free port near $preferredPort');
    }
    _server!.listen(_onConnection, onError: (_) {});
    // The host itself is player 0.
    sim.addPlayer(id: kHostPlayerId, name: 'Host');
    _timer = Timer.periodic(Duration(milliseconds: tickMs), (_) => _tick());
    return port;
  }

  void _onConnection(Socket socket) {
    if (sim.players.length >= kMaxPlayers) {
      socket.destroy();
      return;
    }
    final id = _nextRemoteId++;
    final conn = _Conn(socket, id);
    _conns[id] = conn;
    socket.done.catchError((Object _) {});
    socket.listen(
      (data) => _onData(conn, data),
      onDone: () => _dropClient(id),
      onError: (Object _) => _dropClient(id),
      cancelOnError: true,
    );
  }

  void _onData(_Conn conn, Uint8List data) {
    conn._buf = Uint8List.fromList([...conn._buf, ...data]);
    var offset = 0;
    while (conn._buf.length - offset >= 2) {
      final len = conn._buf[offset] | (conn._buf[offset + 1] << 8);
      if (conn._buf.length - offset - 2 < len) break;
      final payload = Uint8List.sublistView(conn._buf, offset + 2, offset + 2 + len);
      offset += 2 + len;
      _handlePacket(conn, payload);
    }
    if (offset > 0) {
      conn._buf = Uint8List.fromList(conn._buf.sublist(offset));
    }
  }

  void _handlePacket(_Conn conn, Uint8List payload) {
    final d = decode(payload);
    switch (d.type) {
      case Pkt.join:
        final name = decodeJoinName(d.r);
        if (!sim.players.containsKey(conn.id)) {
          sim.addPlayer(id: conn.id, name: name);
        }
        conn.socket.add(encodeWelcome(
          myId: conn.id,
          tickRate: 30,
          mapId: level.id,
          weaponMask: maskOf(sim.enabled),
          scoreLimit: sim.scoreLimit,
          timeLimitSec: sim.timeLimit.round(),
          started: started,
        ));
        _broadcastRoster();
        onRosterChanged?.call();
        break;
      case Pkt.input:
        if (sim.players.containsKey(conn.id)) {
          sim.setInput(conn.id, decodeInput(d.r));
        }
        break;
      case Pkt.ping:
        final echoed = decodePing(d.r);
        conn.socket.add(encodePong(echoed, DateTime.now().millisecondsSinceEpoch));
        break;
      case Pkt.rematch:
        // Only the host can restart; ignore from clients for now.
        break;
    }
  }

  void _dropClient(int id) {
    if (disposed) return;
    final conn = _conns.remove(id);
    if (conn != null) {
      conn.closed = true;
      try {
        conn.socket.destroy();
      } catch (_) {}
    }
    if (sim.players.containsKey(id)) {
      sim.removePlayer(id);
      _broadcastRoster();
      onRosterChanged?.call();
    }
  }

  List<RosterEntry> get roster => sim.players.values
      .map((p) => RosterEntry(p.id, p.name, p.colorIndex, p.isBot))
      .toList()
    ..sort((a, b) => a.id.compareTo(b.id));

  void setLocalInput(PlayerInput input) {
    sim.setInput(kHostPlayerId, input);
  }

  void setLocalName(String name) {
    final p = sim.players[kHostPlayerId];
    if (p != null) p.name = name;
  }

  int addBot() {
    if (sim.players.length >= kMaxPlayers) return -1;
    final id = kFirstBotId + _bots.length;
    final p = sim.addPlayer(id: id, name: 'Bot ${_bots.length + 1}', isBot: true);
    _bots[id] = BotBrain(id);
    _broadcastRoster();
    onRosterChanged?.call();
    return p.id;
  }

  void removeBot() {
    if (_bots.isEmpty) return;
    final id = _bots.keys.last;
    _bots.remove(id);
    sim.removePlayer(id);
    _broadcastRoster();
    onRosterChanged?.call();
  }

  void setWeapons(Set<WeaponId> weapons) {
    sim.enabled = Set<WeaponId>.from(weapons);
    sim.rebuildPickups();
  }

  void setRules({int? scoreLimit, int? timeLimitSec}) {
    if (scoreLimit != null) sim.scoreLimit = scoreLimit;
    if (timeLimitSec != null) {
      sim.timeLimit = timeLimitSec.toDouble();
      sim.timeLeft = sim.timeLimit;
    }
  }

  void beginMatch() {
    started = true;
    sim.resetMatch();
    _endAnnounced = false;
    _broadcast(encodeSettings(
      weaponMask: maskOf(sim.enabled),
      scoreLimit: sim.scoreLimit,
      timeLimitSec: sim.timeLimit.round(),
      started: true,
    ));
    _broadcast(encodeRoster(roster));
    onRosterChanged?.call();
  }

  void _tick() {
    if (disposed) return;
    if (!started) {
      _snapshotCounter++;
      if (_snapshotCounter % 6 == 0) _broadcastSnapshots();
      return;
    }
    for (final entry in _bots.entries) {
      sim.setInput(entry.key, entry.value.think(sim, tickMs / 1000.0));
    }
    sim.step(tickMs / 1000.0);
    _snapshotCounter++;
    if (_snapshotCounter % snapshotEvery == 0) {
      _broadcastSnapshots();
    }
    if (sim.ended && !_endAnnounced) {
      _endAnnounced = true;
      _broadcast(encodeMatchEnd(sim.winnerId));
      onMatchEnded?.call();
    }
  }

  void _broadcastSnapshots() {
    if (disposed) return;
    final dead = <int>[];
    for (final conn in _conns.values.toList()) {
      if (conn.closed) continue;
      try {
        conn.socket.add(encodeSnapshot(sim, conn.lastEventId));
        if (sim.events.isNotEmpty) conn.lastEventId = sim.events.last.id;
      } catch (_) {
        dead.add(conn.id);
      }
    }
    for (final id in dead) {
      final conn = _conns.remove(id);
      conn?.closed = true;
      try {
        conn?.socket.destroy();
      } catch (_) {}
      sim.removePlayer(id);
    }
    if (dead.isNotEmpty) onRosterChanged?.call();
  }

  void _broadcastRoster() {
    _broadcast(encodeRoster(roster));
  }

  void _broadcast(Uint8List bytes) {
    if (disposed) return;
    final dead = <int>[];
    for (final conn in _conns.values.toList()) {
      if (conn.closed) continue;
      try {
        conn.socket.add(bytes);
      } catch (_) {
        dead.add(conn.id);
      }
    }
    if (dead.isEmpty) return;
    for (final id in dead) {
      final conn = _conns.remove(id);
      conn?.closed = true;
      try {
        conn?.socket.destroy();
      } catch (_) {}
      sim.removePlayer(id);
    }
    onRosterChanged?.call();
  }

  Future<void> dispose() async {
    disposed = true;
    _timer?.cancel();
    for (final c in _conns.values) {
      try {
        c.socket.destroy();
      } catch (_) {}
    }
    _conns.clear();
    await _server?.close();
    _server = null;
  }

  static Future<List<String>> localAddresses() async {
    final out = <String>[];
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final i in ifaces) {
        for (final a in i.addresses) {
          if (a.address.startsWith('169.254.')) continue;
          out.add(a.address);
        }
      }
    } catch (_) {}
    out.sort((a, b) {
      final ap = a.startsWith('192.168.') || a.startsWith('10.') ? 0 : 1;
      final bp = b.startsWith('192.168.') || b.startsWith('10.') ? 0 : 1;
      return ap.compareTo(bp);
    });
    return out;
  }
}
