/// Weapon table. Every weapon has its own ammo, reload and behaviour.
enum WeaponId { pistol, smg, shotgun, rocket, sword }

class WeaponSpec {
  final WeaponId id;
  final String name;
  final String nameAr;
  final int damage;
  final double fireInterval; // seconds between shots
  final double spreadRad;
  final int pellets;
  final double projectileSpeed;
  final int magSize;
  final double reloadTime;
  final int startReserve;
  final bool infiniteReserve;
  final double splashRadius;
  final int splashDamage;
  final double meleeRange;
  final double projectileLife;
  final bool automatic;
  final double knockback;

  const WeaponSpec({
    required this.id,
    required this.name,
    required this.nameAr,
    required this.damage,
    required this.fireInterval,
    this.spreadRad = 0.02,
    this.pellets = 1,
    required this.projectileSpeed,
    required this.magSize,
    required this.reloadTime,
    required this.startReserve,
    this.infiniteReserve = false,
    this.splashRadius = 0,
    this.splashDamage = 0,
    this.meleeRange = 0,
    this.projectileLife = 1.4,
    this.automatic = false,
    this.knockback = 0,
  });

  bool get isMelee => meleeRange > 0;
}

const Map<WeaponId, WeaponSpec> kWeapons = {
  WeaponId.pistol: WeaponSpec(
    id: WeaponId.pistol,
    name: 'Pistol',
    nameAr: 'مسدس',
    damage: 24,
    fireInterval: 0.28,
    spreadRad: 0.02,
    projectileSpeed: 1250,
    magSize: 12,
    reloadTime: 1.1,
    startReserve: 0,
    infiniteReserve: true,
    projectileLife: 1.3,
    automatic: false,
    knockback: 40,
  ),
  WeaponId.smg: WeaponSpec(
    id: WeaponId.smg,
    name: 'SMG',
    nameAr: 'رشاش',
    damage: 10,
    fireInterval: 0.075,
    spreadRad: 0.09,
    projectileSpeed: 1150,
    magSize: 32,
    reloadTime: 1.7,
    startReserve: 64,
    projectileLife: 1.1,
    automatic: true,
    knockback: 14,
  ),
  WeaponId.shotgun: WeaponSpec(
    id: WeaponId.shotgun,
    name: 'Shotgun',
    nameAr: 'شوزن',
    damage: 11,
    fireInterval: 0.85,
    spreadRad: 0.20,
    pellets: 6,
    projectileSpeed: 1000,
    magSize: 6,
    reloadTime: 2.0,
    startReserve: 18,
    projectileLife: 0.45,
    automatic: false,
    knockback: 90,
  ),
  WeaponId.rocket: WeaponSpec(
    id: WeaponId.rocket,
    name: 'Rocket',
    nameAr: 'صاروخ',
    damage: 45,
    fireInterval: 1.1,
    spreadRad: 0.0,
    projectileSpeed: 620,
    magSize: 3,
    reloadTime: 2.6,
    startReserve: 3,
    splashRadius: 92,
    splashDamage: 58,
    projectileLife: 2.2,
    automatic: false,
    knockback: 120,
  ),
  WeaponId.sword: WeaponSpec(
    id: WeaponId.sword,
    name: 'Blade',
    nameAr: 'سيف',
    damage: 38,
    fireInterval: 0.45,
    projectileSpeed: 0,
    magSize: 1,
    reloadTime: 0.0,
    startReserve: 0,
    infiniteReserve: true,
    meleeRange: 54,
    automatic: false,
  ),
};

/// Weapons in the order the lobby lists them.
const List<WeaponId> kWeaponOrder = [
  WeaponId.pistol,
  WeaponId.smg,
  WeaponId.shotgun,
  WeaponId.rocket,
  WeaponId.sword,
];

int weaponBit(WeaponId id) => 1 << id.index;

int maskOf(Iterable<WeaponId> ids) => ids.fold(0, (m, w) => m | weaponBit(w));

bool maskHas(int mask, WeaponId id) => (mask & weaponBit(id)) != 0;
