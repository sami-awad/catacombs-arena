import 'dart:typed_data';

import 'vec.dart';
import 'weapons.dart';

/// Tile values. Anything that is not [kEmpty] blocks movement.
const int kEmpty = 0;
const int kStone = 1;
const int kStoneDark = 2;
const int kMoss = 3;
const int kBone = 4;

class WeaponSpot {
  final Vec2 pos;
  final WeaponId weapon;
  const WeaponSpot(this.pos, this.weapon);
}

/// A map is pure data: a tile grid, spawn points and pickup spots.
/// A second map is another builder function, nothing else changes.
class Level {
  final String id;
  final String name;
  final int cols;
  final int rows;
  final double tileSize;
  final Uint8List tiles;
  final List<Vec2> spawns;
  final List<WeaponSpot> weaponSpots;
  final List<Vec2> healthSpots;

  Level({
    required this.id,
    required this.name,
    required this.cols,
    required this.rows,
    required this.tiles,
    required this.spawns,
    required this.weaponSpots,
    required this.healthSpots,
    this.tileSize = 32,
  });

  double get width => cols * tileSize;
  double get height => rows * tileSize;

  int tileAt(int cx, int cy) {
    if (cx < 0 || cy < 0 || cx >= cols || cy >= rows) return kStone;
    return tiles[cy * cols + cx];
  }

  void setTile(int cx, int cy, int v) {
    if (cx < 0 || cy < 0 || cx >= cols || cy >= rows) return;
    tiles[cy * cols + cx] = v;
  }

  bool isSolidTile(int cx, int cy) => tileAt(cx, cy) != kEmpty;

  bool isSolidAt(double x, double y) =>
      isSolidTile((x / tileSize).floor(), (y / tileSize).floor());

  int tileIndexAt(int cx, int cy) => cy * cols + cx;

  static Level catacombs() => _CatacombsBuilder().build();
}

class _CatacombsBuilder {
  static const int cols = 64;
  static const int rows = 40;
  static const double ts = 32;

  late Uint8List t = Uint8List(cols * rows);

  void fill(int x0, int y0, int x1, int y1, int v) {
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        if (x < 0 || y < 0 || x >= cols || y >= rows) continue;
        t[y * cols + x] = v;
      }
    }
  }

  void carve(int x0, int y0, int x1, int y1) => fill(x0, y0, x1, y1, kEmpty);

  void pillar(int x, int y0, int y1, {int w = 1}) {
    fill(x, y0, x + w - 1, y1, kStoneDark);
  }

  void slab(int x0, int x1, int y) => fill(x0, y, x1, y, kStone);

  Level build() {
    // Bedrock border.
    fill(0, 0, cols - 1, 1, kStoneDark);
    fill(0, rows - 2, cols - 1, rows - 1, kStoneDark);
    fill(0, 0, 1, rows - 1, kStoneDark);
    fill(cols - 2, 0, cols - 1, rows - 1, kStoneDark);

    // Fill everything solid first, then carve the halls out of it. Easier to
    // keep the rock mass coherent and the walls at least 2 tiles thick.
    fill(2, 2, cols - 3, rows - 3, kStone);

    // ---- level bands (row ranges) ----
    // upper gallery 2..8 | gallery floor 9..10 | mid air 11..15
    // mid floor 16..17 | main hall 18..23 | main floor 24..25
    // lower crypt 26..29 | lower floor 30..31 | undercroft 32..35
    // bedrock 36..37

    // ===== main hall (rows 18..23) =====
    carve(4, 18, 59, 23);
    // central hub opening, west and east wings are the same band
    // pillars in the side halls (cover)
    pillar(9, 21, 23, w: 2);
    pillar(15, 18, 20, w: 2);
    pillar(50, 21, 23, w: 2);
    pillar(44, 18, 20, w: 2);
    // hub keeps clear line of sight, small centre plinth
    fill(24, 22, 27, 23, kStoneDark);

    // ===== main floor (rows 24..25) with shafts down =====
    // already solid except where we cut:
    carve(12, 24, 14, 26); // west shaft down to the lower crypt
    carve(48, 24, 50, 26); // east shaft
    carve(30, 24, 33, 26); // hub shaft down
    // stair ledges beside the west shaft
    slab(10, 11, 24);
    slab(46, 47, 25);

    // ===== lower crypt (rows 26..29): tight corridors =====
    carve(4, 27, 21, 29);
    carve(22, 27, 41, 29);
    carve(42, 27, 59, 29);
    // chokepoint doorways (2 tiles tall)
    fill(21, 27, 21, 27, kStoneDark);
    fill(42, 27, 42, 27, kStoneDark);
    // ambush niches
    carve(7, 26, 8, 26);
    carve(35, 26, 36, 26);
    carve(55, 26, 56, 26);
    // crypt pillars
    pillar(17, 28, 29);
    pillar(26, 28, 29);
    pillar(38, 28, 29);
    pillar(46, 28, 29);

    // ===== lower floor (rows 30..31) with pits =====
    carve(12, 30, 14, 31);
    carve(48, 30, 50, 31);
    slab(18, 24, 30);
    slab(40, 45, 30);

    // ===== undercroft (rows 32..35) =====
    carve(6, 32, 24, 35);
    carve(26, 32, 38, 35);
    carve(40, 32, 58, 35);
    fill(25, 32, 25, 35, kStoneDark);
    fill(39, 32, 39, 35, kStoneDark);
    pillar(15, 34, 35);
    pillar(30, 34, 35);
    pillar(52, 34, 35);
    // connect the two side undercrofts to the middle one
    carve(24, 33, 26, 34);

    // ===== mid floor (rows 16..17) with gaps =====
    carve(4, 16, 59, 17);
    fill(4, 16, 59, 17, kStone);
    // gaps you drop through, and the hub shaft
    carve(10, 16, 12, 17);
    carve(22, 16, 24, 17);
    carve(30, 16, 33, 17);
    carve(40, 16, 42, 17);
    carve(51, 16, 53, 17);

    // ===== mid air (rows 11..15) =====
    carve(4, 11, 59, 15);
    // stacked ledges for jetpack fights
    slab(8, 13, 13);
    slab(20, 26, 12);
    slab(37, 43, 12);
    slab(50, 56, 13);
    slab(28, 35, 14);
    pillar(16, 14, 15);
    pillar(47, 14, 15);

    // ===== gallery floor (rows 9..10) with wide gaps =====
    carve(4, 9, 59, 10);
    fill(4, 9, 59, 10, kStone);
    carve(13, 9, 18, 10);
    carve(27, 9, 32, 10);
    carve(44, 9, 49, 10);
    // narrow bridges over the gaps
    slab(15, 16, 9);
    slab(29, 30, 9);
    slab(46, 47, 9);

    // ===== upper gallery (rows 2..8) =====
    carve(4, 2, 59, 8);
    pillar(11, 7, 8);
    pillar(24, 7, 8);
    pillar(39, 7, 8);
    pillar(52, 7, 8);
    slab(6, 10, 5);
    slab(18, 22, 4);
    slab(33, 38, 5);
    slab(50, 55, 4);
    // ceiling alcoves
    carve(14, 2, 16, 2);
    carve(44, 2, 46, 2);

    // Stone texture variation for the renderer (purely cosmetic).
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final i = y * cols + x;
        if (t[i] != kStone) continue;
        final h = (x * 73856093) ^ (y * 19349663);
        final m = h.abs() % 11;
        if (m == 0) {
          t[i] = kMoss;
        } else if (m == 1 || m == 2) {
          t[i] = kStoneDark;
        } else if (m == 3) {
          t[i] = kBone;
        }
      }
    }

    final spawns = <Vec2>[
      Vec2(8 * ts, 34 * ts),
      Vec2(56 * ts, 34 * ts),
      Vec2(34 * ts, 34 * ts),
      Vec2(10 * ts, 28 * ts),
      Vec2(54 * ts, 28 * ts),
      Vec2(30 * ts, 28 * ts),
      Vec2(8 * ts, 21 * ts),
      Vec2(56 * ts, 21 * ts),
      Vec2(30 * ts, 21 * ts),
      Vec2(14 * ts, 14 * ts),
      Vec2(48 * ts, 14 * ts),
      Vec2(30 * ts, 6 * ts),
      Vec2(6 * ts, 6 * ts),
      Vec2(58 * ts, 6 * ts),
    ];

    final weaponSpots = <WeaponSpot>[
      WeaponSpot(Vec2(34 * ts + 16, 34 * ts), WeaponId.shotgun),
      WeaponSpot(Vec2(10 * ts, 28 * ts), WeaponId.smg),
      WeaponSpot(Vec2(54 * ts, 28 * ts), WeaponId.rocket),
      WeaponSpot(Vec2(8 * ts, 21 * ts), WeaponId.smg),
      WeaponSpot(Vec2(56 * ts, 21 * ts), WeaponId.shotgun),
      WeaponSpot(Vec2(30 * ts, 6 * ts), WeaponId.rocket),
      WeaponSpot(Vec2(14 * ts, 14 * ts), WeaponId.sword),
      WeaponSpot(Vec2(48 * ts, 14 * ts), WeaponId.pistol),
      WeaponSpot(Vec2(36 * ts, 3 * ts), WeaponId.shotgun),
    ];

    final healthSpots = <Vec2>[
      Vec2(16 * ts, 34 * ts),
      Vec2(46 * ts, 34 * ts),
      Vec2(30 * ts, 12 * ts),
      Vec2(6 * ts, 13 * ts),
      Vec2(58 * ts, 13 * ts),
      Vec2(24 * ts, 3 * ts),
    ];

    return Level(
      id: 'catacombs',
      name: 'Catacombs',
      cols: cols,
      rows: rows,
      tiles: t,
      spawns: spawns,
      weaponSpots: weaponSpots,
      healthSpots: healthSpots,
      tileSize: ts,
    );
  }
}
