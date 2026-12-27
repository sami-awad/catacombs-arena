import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'physics.dart';
import 'protocol.dart';

/// Client side of the connection: sends input at 30 Hz, keeps the last few
/// snapshots for interpolation, and tracks roster/ping.
class GameClient {
  Socket? _socket;
  Uint8List _buf = Uint8List(0);
  Welcome? welcome;
  final List<Snapshot> snapshots = [];
  final List<int> snapshotRecvMs = [];
  List<RosterEntry> roster = [];
  int lastEventId = 0;
  int rttMs = 0;
  int serverClockSkewMs = 0;
  bool ended = false;
  bool started = false;
  int winnerId = -1;
  String? error;
  bool connected = false;
  int bytesIn = 0;
  int packetsIn = 0;
  Timer? _inputTimer;
  Timer? _pingTimer;
  final PlayerInput _pending = PlayerInput();
  int _seq = 0;
  int _pingSeq = 0;
  final Map<int, int> _pingSentAt = {};
  void Function()? onEnded;
  void Function()? onRoster;

  Snapshot? get latest => snapshots.isEmpty ? null : snapshots.last;

  Future<bool> connect(
    String host,
    int port,
    String name, {
    Duration timeout = const Duration(seconds: 6),
  }) async {
    try {
      _socket = await Socket.connect(host, port, timeout: timeout);
    } on SocketException catch (e) {
      error = e.message;
      return false;
    } catch (e) {
      error = e.toString();
      return false;
    }
    connected = true;
    final socket = _socket!;
    socket.setOption(SocketOption.tcpNoDelay, true);
    socket.listen(
      _onData,
      onDone: () {
        connected = false;
        error ??= 'disconnected';
      },
      onError: (Object e) {
        connected = false;
        error = e.toString();
      },
      cancelOnError: true,
    );
    socket.add(encodeJoin(name));
    _inputTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
      _seq++;
      try {
        socket.add(encodeInput(_seq, _pending));
      } catch (_) {}
    });
    _pingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _pingSeq++;
      _pingSentAt[_pingSeq] = DateTime.now().millisecondsSinceEpoch;
      try {
        socket.add(encodePing(_pingSeq));
      } catch (_) {}
    });
    return true;
  }

  void setInput(PlayerInput input) {
    _pending.moveX = input.moveX;
    _pending.moveY = input.moveY;
    _pending.aimX = input.aimX;
    _pending.aimY = input.aimY;
    _pending.fire = input.fire;
    _pending.jet = input.jet;
    _pending.jump = input.jump;
  }

  void requestRematch() {
    try {
      _socket?.add(encodeRematch());
    } catch (_) {}
  }

  void _onData(Uint8List data) {
    bytesIn += data.length;
    _buf = Uint8List.fromList([..._buf, ...data]);
    var offset = 0;
    while (_buf.length - offset >= 2) {
      final len = _buf[offset] | (_buf[offset + 1] << 8);
      if (_buf.length - offset - 2 < len) break;
      final payload = Uint8List.sublistView(_buf, offset + 2, offset + 2 + len);
      offset += 2 + len;
      packetsIn++;
      _handle(payload);
    }
    if (offset > 0) {
      _buf = Uint8List.fromList(_buf.sublist(offset));
    }
  }

  void _handle(Uint8List payload) {
    final d = decode(payload);
    switch (d.type) {
      case Pkt.welcome:
        welcome = decodeWelcome(d.r);
        started = welcome!.started;
        break;
      case Pkt.roster:
        roster = decodeRoster(d.r);
        onRoster?.call();
        break;
      case Pkt.snapshot:
        final snap = decodeSnapshot(d.r);
        snapshots.add(snap);
        snapshotRecvMs.add(DateTime.now().millisecondsSinceEpoch);
        if (snapshots.length > 16) {
          snapshots.removeAt(0);
          snapshotRecvMs.removeAt(0);
        }
        if (snap.ended && !ended) {
          ended = true;
          winnerId = snap.winnerId;
          onEnded?.call();
        }
        break;
      case Pkt.settings:
        final st = decodeSettings(d.r);
        started = st.started;
        if (st.started) {
          ended = false;
          winnerId = -1;
          snapshots.clear();
          snapshotRecvMs.clear();
        }
        break;
      case Pkt.matchEnd:
        ended = true;
        winnerId = d.r.i8();
        onEnded?.call();
        break;
      case Pkt.pong:
        final echoed = d.r.u32();
        final serverMs = d.r.u32();
        final now = DateTime.now().millisecondsSinceEpoch;
        final sentAt = _pingSentAt.remove(echoed);
        if (sentAt != null) rttMs = now - sentAt;
        serverClockSkewMs = serverMs - now;
        break;
    }
  }

  void dispose() {
    _inputTimer?.cancel();
    _pingTimer?.cancel();
    try {
      _socket?.destroy();
    } catch (_) {}
    _socket = null;
    connected = false;
  }
}
