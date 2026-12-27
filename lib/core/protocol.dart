import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'physics.dart';
import 'sim.dart';
import 'vec.dart';
import 'weapons.dart';

/// Wire protocol. Every packet is framed as a u16 little-endian length
/// followed by the payload, because TCP is a byte stream.
class Pkt {
  static const int input = 1;
  static const int join = 2;
  static const int welcome = 3;
  static const int snapshot = 4;
  static const int roster = 5;
  static const int matchEnd = 6;
  static const int rematch = 7;
  static const int ping = 8;
  static const int pong = 9;
  static const int settings = 10;
  static const int chat = 11;
}

class ByteWriter {
  final BytesBuilder _b = BytesBuilder(copy: false);
  final ByteData _scratch = ByteData(8);

  int get length => _b.length;

  void u8(int v) {
    _scratch.setUint8(0, v & 0xFF);
    _b.add(Uint8List.fromList([_scratch.getUint8(0)]));
  }

  void i8(int v) {
    _scratch.setInt8(0, v.clamp(-128, 127));
    _b.add(Uint8List.fromList([_scratch.getUint8(0)]));
  }

  void u16(int v) {
    _scratch.setUint16(0, v & 0xFFFF, Endian.little);
    _b.add(Uint8List.fromList([
      _scratch.getUint8(0),
      _scratch.getUint8(1),
    ]));
  }

  void i16(int v) {
    _scratch.setInt16(0, v.clamp(-32768, 32767), Endian.little);
    _b.add(Uint8List.fromList([
      _scratch.getUint8(0),
      _scratch.getUint8(1),
    ]));
  }

  void u32(int v) {
    _scratch.setUint32(0, v & 0xFFFFFFFF, Endian.little);
    _b.add(Uint8List.fromList([
      _scratch.getUint8(0),
      _scratch.getUint8(1),
      _scratch.getUint8(2),
      _scratch.getUint8(3),
    ]));
  }

  void utf8(String s) {
    final bytes = utf8Encode(s);
    final n = math.min(bytes.length, 255);
    u8(n);
    _b.add(Uint8List.sublistView(bytes, 0, n));
  }

  Uint8List bytes() => _b.toBytes();
}

Uint8List utf8Encode(String s) => Uint8List.fromList(const Utf8Encoder().convert(s));

class ByteReader {
  final Uint8List data;
  int offset = 0;
  ByteReader(this.data);

  int get remaining => data.length - offset;

  int u8() => data[offset++];
  int i8() => data[offset++] > 127 ? data[offset - 1] - 256 : data[offset - 1];
  int u16() {
    final v = data[offset] | (data[offset + 1] << 8);
    offset += 2;
    return v;
  }

  int i16() {
    final v = u16();
    return v >= 32768 ? v - 65536 : v;
  }

  int u32() {
    final v = data[offset] |
        (data[offset + 1] << 8) |
        (data[offset + 2] << 16) |
        (data[offset + 3] << 24);
    offset += 4;
    return v & 0xFFFFFFFF;
  }

  String utf8() {
    final n = u8();
    final s = const Utf8Decoder(allowMalformed: true)
        .convert(Uint8List.sublistView(data, offset, offset + n));
    offset += n;
    return s;
  }
}

/// Frame a payload with its length prefix.
Uint8List frame(Uint8List payload) {
  final out = Uint8List(payload.length + 2);
  out[0] = payload.length & 0xFF;
  out[1] = (payload.length >> 8) & 0xFF;
  out.setRange(2, out.length, payload);
  return out;
}

// ---------------------------------------------------------------- client->host

Uint8List encodeJoin(String name) {
  final w = ByteWriter();
  w.u8(Pkt.join);
  w.utf8(name);
  return frame(w.bytes());
}

Uint8List encodeInput(int seq, PlayerInput input) {
  final w = ByteWriter();
  w.u8(Pkt.input);
  w.u16(seq);
  w.i8((input.moveX.clamp(-1.0, 1.0) * 100).round());
  w.i8((input.moveY.clamp(-1.0, 1.0) * 100).round());
  final aim = Vec2(input.aimX, input.aimY);
  final n = aim.length;
  final dir = n < 0.01 ? Vec2(1, 0) : Vec2(aim.x / n, aim.y / n);
  w.i8((dir.x * 100).round());
  w.i8((dir.y * 100).round());
  var buttons = 0;
  if (input.fire) buttons |= 1;
  if (input.jet) buttons |= 2;
  if (input.jump) buttons |= 4;
  w.u8(buttons);
  return frame(w.bytes());
}

Uint8List encodePing(int clientMs) {
  final w = ByteWriter();
  w.u8(Pkt.ping);
  w.u32(clientMs);
  return frame(w.bytes());
}

Uint8List encodeRematch() {
  final w = ByteWriter();
  w.u8(Pkt.rematch);
  return frame(w.bytes());
}

// ---------------------------------------------------------------- host->client

class PlayerSnap {
  int id = 0;
  double x = 0;
  double y = 0;
  double aim = 0;
  int hp = 0;
  int fuel = 0;
  bool alive = false;
  bool jetting = false;
  bool firing = false;
  bool reloading = false;
  bool onGround = false;
  WeaponId weapon = WeaponId.pistol;
  int ammo = 0;
  int score = 0;
}

class ProjSnap {
  int id = 0;
  double x = 0;
  double y = 0;
  double dirX = 1;
  double dirY = 0;
  WeaponId weapon = WeaponId.pistol;
  int owner = 0;
}

class EventSnap {
  int id = 0;
  GameEventType type = GameEventType.shot;
  double x = 0;
  double y = 0;
  int a = 0;
  int b = 0;
}

class Snapshot {
  int tick = 0;
  double timeLeft = 0;
  bool ended = false;
  int winnerId = -1;
  int pickupMask = 0;
  final List<PlayerSnap> players = [];
  final List<ProjSnap> projectiles = [];
  final List<EventSnap> events = [];
  int serverMs = 0;
}

class RosterEntry {
  final int id;
  final String name;
  final int colorIndex;
  final bool isBot;
  const RosterEntry(this.id, this.name, this.colorIndex, this.isBot);
}

class Welcome {
  int myId = 0;
  int tickRate = 30;
  String mapId = 'catacombs';
  int weaponMask = 0;
  int scoreLimit = 25;
  int timeLimitSec = 300;
  bool started = false;
}

Uint8List encodeWelcome({
  required int myId,
  required int tickRate,
  required String mapId,
  required int weaponMask,
  required int scoreLimit,
  required int timeLimitSec,
  required bool started,
}) {
  final w = ByteWriter();
  w.u8(Pkt.welcome);
  w.u8(myId);
  w.u8(tickRate);
  w.utf8(mapId);
  w.u8(weaponMask);
  w.u8(scoreLimit);
  w.u16(timeLimitSec);
  w.u8(started ? 1 : 0);
  return frame(w.bytes());
}

Uint8List encodeRoster(List<RosterEntry> entries) {
  final w = ByteWriter();
  w.u8(Pkt.roster);
  w.u8(entries.length);
  for (final e in entries) {
    w.u8(e.id);
    w.u8(e.colorIndex);
    w.u8(e.isBot ? 1 : 0);
    w.utf8(e.name);
  }
  return frame(w.bytes());
}

Uint8List encodeMatchEnd(int winnerId) {
  final w = ByteWriter();
  w.u8(Pkt.matchEnd);
  w.i8(winnerId);
  return frame(w.bytes());
}

Uint8List encodeSettings({
  required int weaponMask,
  required int scoreLimit,
  required int timeLimitSec,
  required bool started,
}) {
  final w = ByteWriter();
  w.u8(Pkt.settings);
  w.u8(weaponMask);
  w.u8(scoreLimit);
  w.u16(timeLimitSec);
  w.u8(started ? 1 : 0);
  return frame(w.bytes());
}

Uint8List encodeSnapshot(ArenaSim sim, int sinceEventId) {
  final w = ByteWriter();
  w.u8(Pkt.snapshot);
  w.u16(sim.tick);
  w.u16((sim.timeLeft * 10).clamp(0, 65535).round());
  w.u8(sim.ended ? 1 : 0);
  w.i8(sim.winnerId);
  final players = sim.players.values.toList()..sort((a, b) => a.id.compareTo(b.id));
  w.u8(players.length);
  for (final p in players) {
    w.u8(p.id);
    w.i16(p.pos.x.round());
    w.i16(p.pos.y.round());
    w.u8(((p.aim / (math.pi * 2)) % 1 * 255).round());
    w.u8(p.hp.clamp(0, 255));
    w.u8(p.fuel.clamp(0, 100).round());
    var flags = 0;
    if (p.alive) flags |= 1;
    if (p.jetting) flags |= 2;
    if (p.firing) flags |= 4;
    if (p.reloading) flags |= 8;
    if (p.motion.onGround) flags |= 16;
    w.u8(flags);
    w.u8(p.weapon.index);
    w.u8(p.mag.clamp(0, 255));
    w.u8(p.score.clamp(0, 255));
  }
  final projs = sim.projectiles;
  w.u8(math.min(projs.length, 200));
  for (var i = 0; i < projs.length && i < 200; i++) {
    final pr = projs[i];
    w.u16(pr.id);
    w.i16(pr.pos.x.round());
    w.i16(pr.pos.y.round());
    final n = pr.vel.length;
    final dx = n == 0 ? 1.0 : pr.vel.x / n;
    final dy = n == 0 ? 0.0 : pr.vel.y / n;
    w.i8((dx * 100).round());
    w.i8((dy * 100).round());
    w.u8(pr.weapon.index);
    w.u8(pr.ownerId);
  }
  var mask = 0;
  for (final pick in sim.pickups) {
    if (pick.active && pick.index < 16) mask |= 1 << pick.index;
  }
  w.u16(mask);
  final newEvents = sim.events.where((e) => e.id > sinceEventId).toList();
  final capped = newEvents.length > 40
      ? newEvents.sublist(newEvents.length - 40)
      : newEvents;
  w.u8(capped.length);
  for (final e in capped) {
    w.u16(e.id);
    w.u8(e.type.index);
    w.i16(e.pos.x.round());
    w.i16(e.pos.y.round());
    w.u8(e.a.clamp(0, 255));
    w.u8(e.b.clamp(0, 255));
  }
  w.u32(DateTime.now().millisecondsSinceEpoch & 0xFFFFFFFF);
  return frame(w.bytes());
}

Uint8List encodePong(int echoed, int serverMs) {
  final w = ByteWriter();
  w.u8(Pkt.pong);
  w.u32(echoed);
  w.u32(serverMs);
  return frame(w.bytes());
}

// ---------------------------------------------------------------- decoding

class Decoded {
  final int type;
  final ByteReader r;
  Decoded(this.type, this.r);
}

Decoded decode(Uint8List payload) {
  final r = ByteReader(payload);
  final type = r.u8();
  return Decoded(type, r);
}

PlayerInput decodeInput(ByteReader r) {
  final input = PlayerInput();
  r.u16(); // seq
  input.moveX = r.i8() / 100.0;
  input.moveY = r.i8() / 100.0;
  input.aimX = r.i8() / 100.0;
  input.aimY = r.i8() / 100.0;
  final buttons = r.u8();
  input.fire = buttons & 1 != 0;
  input.jet = buttons & 2 != 0;
  input.jump = buttons & 4 != 0;
  return input;
}

Snapshot decodeSnapshot(ByteReader r) {
  final s = Snapshot();
  s.tick = r.u16();
  s.timeLeft = r.u16() / 10.0;
  s.ended = r.u8() == 1;
  s.winnerId = r.i8();
  final n = r.u8();
  for (var i = 0; i < n; i++) {
    final p = PlayerSnap();
    p.id = r.u8();
    p.x = r.i16().toDouble();
    p.y = r.i16().toDouble();
    p.aim = r.u8() / 255.0 * math.pi * 2;
    p.hp = r.u8();
    p.fuel = r.u8();
    final flags = r.u8();
    p.alive = flags & 1 != 0;
    p.jetting = flags & 2 != 0;
    p.firing = flags & 4 != 0;
    p.reloading = flags & 8 != 0;
    p.onGround = flags & 16 != 0;
    p.weapon = WeaponId.values[r.u8() % WeaponId.values.length];
    p.ammo = r.u8();
    p.score = r.u8();
    s.players.add(p);
  }
  final pn = r.u8();
  for (var i = 0; i < pn; i++) {
    final pr = ProjSnap();
    pr.id = r.u16();
    pr.x = r.i16().toDouble();
    pr.y = r.i16().toDouble();
    pr.dirX = r.i8() / 100.0;
    pr.dirY = r.i8() / 100.0;
    pr.weapon = WeaponId.values[r.u8() % WeaponId.values.length];
    pr.owner = r.u8();
    s.projectiles.add(pr);
  }
  s.pickupMask = r.u16();
  final en = r.u8();
  for (var i = 0; i < en; i++) {
    final e = EventSnap();
    e.id = r.u16();
    e.type = GameEventType.values[r.u8() % GameEventType.values.length];
    e.x = r.i16().toDouble();
    e.y = r.i16().toDouble();
    e.a = r.u8();
    e.b = r.u8();
    s.events.add(e);
  }
  s.serverMs = r.u32();
  return s;
}

Welcome decodeWelcome(ByteReader r) {
  final w = Welcome();
  w.myId = r.u8();
  w.tickRate = r.u8();
  w.mapId = r.utf8();
  w.weaponMask = r.u8();
  w.scoreLimit = r.u8();
  w.timeLimitSec = r.u16();
  w.started = r.u8() == 1;
  return w;
}

List<RosterEntry> decodeRoster(ByteReader r) {
  final n = r.u8();
  final out = <RosterEntry>[];
  for (var i = 0; i < n; i++) {
    final id = r.u8();
    final color = r.u8();
    final isBot = r.u8() == 1;
    final name = r.utf8();
    out.add(RosterEntry(id, name, color, isBot));
  }
  return out;
}

String decodeJoinName(ByteReader r) => r.utf8();

class Settings {
  int weaponMask = 0;
  int scoreLimit = 25;
  int timeLimitSec = 300;
  bool started = false;
}

Settings decodeSettings(ByteReader r) {
  final s = Settings();
  s.weaponMask = r.u8();
  s.scoreLimit = r.u8();
  s.timeLimitSec = r.u16();
  s.started = r.u8() == 1;
  return s;
}

int decodePing(ByteReader r) => r.u32();
