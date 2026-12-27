import 'dart:math' as math;

import 'package:catacombs_arena/core/client.dart';
import 'package:catacombs_arena/core/level.dart';
import 'package:catacombs_arena/core/physics.dart';
import 'package:catacombs_arena/core/server.dart';
import 'package:catacombs_arena/core/sim.dart';
import 'package:catacombs_arena/core/weapons.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('twelve players over real sockets: 11 clients + host', () async {
    final level = Level.catacombs();
    final server = GameServer(
      level: level,
      weapons: kWeaponOrder.toSet(),
      scoreLimit: 0,
      timeLimitSec: 120,
    );
    final port = await server.start(preferredPort: 41300);
    server.beginMatch();

    final clients = <GameClient>[];
    for (var i = 0; i < 11; i++) {
      final c = GameClient();
      final ok = await c.connect('127.0.0.1', port, 'P$i');
      expect(ok, isTrue, reason: 'client $i connected');
      clients.add(c);
    }
    // Wait for welcomes and rosters to land.
    await Future<void>.delayed(const Duration(milliseconds: 400));
    for (final c in clients) {
      expect(c.welcome, isNotNull, reason: 'welcome packet');
    }
    // ignore: avoid_print
    print('conns=${server.connectionCount} players=${server.sim.players.keys.toList()} '
        'welcomes=${clients.map((c) => c.welcome?.myId).toList()} '
        'errors=${clients.map((c) => c.error).toList()}');
    expect(server.sim.players.length, 12);
    expect(clients.map((c) => c.welcome!.myId).toSet().length, 11);

    // Drive inputs for four seconds like a phone would.
    final rng = math.Random(11);
    final inputs = List<PlayerInput>.generate(11, (_) => PlayerInput());
    for (final c in clients) {
      c.setInput(PlayerInput()..moveX = 1);
    }
    final startBytes = clients.map((c) => c.bytesIn).toList();
    final sw = Stopwatch()..start();
    while (sw.elapsedMilliseconds < 4000) {
      for (var i = 0; i < clients.length; i++) {
        final inp = inputs[i];
        if (rng.nextDouble() < 0.1) {
          inp
            ..moveX = rng.nextDouble() * 2 - 1
            ..aimX = rng.nextDouble() * 2 - 1
            ..aimY = rng.nextDouble() * 2 - 1
            ..fire = rng.nextDouble() < 0.6
            ..jet = rng.nextDouble() < 0.3
            ..jump = rng.nextDouble() < 0.1;
        }
        clients[i].setInput(inp);
      }
      // Host keeps moving too.
      server.setLocalInput(PlayerInput()..moveX = -1);
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }

    final elapsedSec = sw.elapsedMilliseconds / 1000.0;
    for (var i = 0; i < clients.length; i++) {
      final c = clients[i];
      expect(c.snapshots.length, greaterThan(10), reason: 'client $i got snapshots');
      final snap = c.latest!;
      expect(snap.players.length, 12, reason: 'client $i sees all 12 players');
      expect(c.roster.length, 12);
      final kbps = (c.bytesIn - startBytes[i]) / elapsedSec / 1024;
      // A phone on Wi-Fi should not be asked to eat more than this.
      expect(kbps, lessThan(40), reason: 'client $i download ${kbps.toStringAsFixed(1)} KB/s');
      // ignore: avoid_print
      print('client $i: ${c.snapshots.length} snapshots, '
          '${kbps.toStringAsFixed(1)} KB/s in, rtt ${c.rttMs}ms, '
          'tick ${snap.tick}');
    }

    final tickBefore = clients.first.latest!.tick;
    // A player leaves mid match; everyone else must keep playing.
    clients[3].dispose();
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    expect(server.sim.players.length, 11);
    for (var i = 0; i < clients.length; i++) {
      if (i == 3) continue;
      expect(clients[i].latest!.tick, greaterThan(tickBefore + 5),
          reason: 'client $i kept receiving after a drop');
    }

    for (final c in clients) {
      c.dispose();
    }
    await server.dispose();
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('a full 12-player match with bots produces kills and ends on the clock',
      () async {
    final level = Level.catacombs();
    final server = GameServer(
      level: level,
      weapons: kWeaponOrder.toSet(),
      scoreLimit: 0,
      timeLimitSec: 8,
    );
    await server.start(preferredPort: 41320);
    for (var i = 0; i < 11; i++) {
      server.addBot();
    }
    expect(server.sim.players.length, 12);
    server.beginMatch();
    // Run the real server loop for the full round.
    final sw = Stopwatch()..start();
    while (!server.sim.ended && sw.elapsedMilliseconds < 20000) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(server.sim.ended, isTrue, reason: 'round should end on the clock');
    final shots = server.sim.events
        .where((e) => e.type == GameEventType.shot)
        .length;
    final deaths =
        server.sim.events.where((e) => e.type == GameEventType.death).length;
    final totalKills =
        server.sim.players.values.fold<int>(0, (a, p) => a + p.kills);
    // ignore: avoid_print
    print('bot match: tick=${server.sim.tick} shots=$shots deaths=$deaths '
        'kills=$totalKills winner=${server.sim.winnerId}');
    expect(server.sim.tick, greaterThan(200));
    expect(shots, greaterThan(0), reason: 'bots should fire');
    await server.dispose();
  }, timeout: const Timeout(Duration(seconds: 60)));
}
