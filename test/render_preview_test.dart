import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:catacombs_arena/core/level.dart';
import 'package:catacombs_arena/core/sim.dart';
import 'package:catacombs_arena/core/vec.dart';
import 'package:catacombs_arena/core/weapons.dart';
import 'package:catacombs_arena/game/art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Renders the cave and a mock frame to PNG files so the art can be looked at
/// without a phone. Not part of the gameplay tests: it only draws.
void main() {
  test('render preview images', () async {
    final level = Level.catacombs();
    final levelImage = await renderLevelImage(level);

    // Whole map.
    final mapRecorder = ui.PictureRecorder();
    final mapCanvas = Canvas(mapRecorder);
    mapCanvas.drawImage(levelImage, Offset.zero, Paint());
    for (final spot in level.spawns) {
      mapCanvas.drawCircle(
        Offset(spot.x, spot.y),
        5,
        Paint()..color = const Color(0x8800FF88),
      );
    }
    final mapPng = await mapRecorder.endRecording().toImage(
          level.width.toInt(),
          level.height.toInt(),
        );
    await _save(mapPng, '/downloads/preview-map.png');

    // A slice of the main hall with six figures and some effects.
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const w = 1280.0;
    const h = 620.0;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = kBackdrop);
    canvas.save();
    // Same framing the game camera uses on a phone screen (zoom ~0.87).
    canvas.scale(0.87);
    canvas.translate(-560, -470);
    canvas.drawImage(levelImage, Offset.zero, Paint());
    for (final pick in [
      Vec2(20 * 32, 20 * 32),
      Vec2(30 * 32, 20 * 32),
    ]) {
      drawPickup(canvas, pick, false, WeaponId.shotgun);
    }
    drawPickup(canvas, Vec2(36 * 32, 20 * 32), true, null);

    final poses = <List<Object>>[
      [Vec2(300, 660), 0.0, 0, WeaponId.pistol, false, false],
      [Vec2(420, 660), -0.5, 1, WeaponId.smg, true, false],
      [Vec2(560, 640), 3.14, 2, WeaponId.shotgun, false, true],
      [Vec2(700, 700), 0.9, 3, WeaponId.rocket, false, false],
      [Vec2(840, 660), -1.4, 4, WeaponId.sword, false, false],
      [Vec2(980, 690), 0.2, 5, WeaponId.pistol, false, false],
    ];
    for (var i = 0; i < poses.length; i++) {
      final p = poses[i];
      drawPlayer(
        canvas,
        pos: p[0] as Vec2,
        aim: p[1] as double,
        color: playerColor(p[2] as int),
        alive: true,
        jetting: p[4] as bool,
        firing: p[5] as bool,
        walkPhase: i * 1.7,
        weapon: p[3] as WeaponId,
        isLocal: i == 0,
        label: 'P$i',
        hp: 100 - i * 17,
      );
    }
    drawProjectile(canvas, Vec2(520, 648), Vec2(1, 0), WeaponId.shotgun);
    drawProjectile(canvas, Vec2(660, 690), Vec2(-0.8, 0.2), WeaponId.rocket);
    drawExplosionRing(canvas, Vec2(700, 700), 0.4, 92);
    for (var i = 0; i < 14; i++) {
      final a = i / 14 * math.pi * 2;
      drawSplat(
        canvas,
        Splat(
          Vec2(700, 700),
          Vec2(math.cos(a) * 90, math.sin(a) * 90),
          0.5,
          3.5,
          const Color(0xFFF2A03D),
        ),
      );
    }
    canvas.restore();
    final framePng = await recorder.endRecording().toImage(w.toInt(), h.toInt());
    await _save(framePng, '/downloads/preview-game.png');
  }, timeout: const Timeout(Duration(seconds: 120)));
}

/// Local dev convenience: dump to /downloads when it is writable, otherwise to
/// a temp dir so the suite stays green on a CI runner.
String _outDir() {
  final downloads = Directory('/downloads');
  if (downloads.existsSync()) {
    try {
      final probe = File('${downloads.path}/.probe');
      probe.writeAsStringSync('');
      probe.deleteSync();
      return downloads.path;
    } catch (_) {}
  }
  return Directory.systemTemp.path;
}

Future<void> _save(ui.Image image, String path) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${_outDir()}/${path.split('/').last}');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(data!.buffer.asUint8List());
  // ignore: avoid_print
  print('wrote ${file.path} (${data.lengthInBytes} bytes)');
}
