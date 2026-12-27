import 'package:material_ui/material_ui.dart';

import 'host_page.dart';
import 'join_page.dart';
import 'theme.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackdrop,
      body: CaveBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'CATACOMBS',
                        style: TextStyle(
                          color: kSand,
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                          height: 1,
                        ),
                      ),
                      const Text(
                        'ARENA',
                        style: TextStyle(
                          color: kAccent,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 8,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'أرينا محلية على نفس الواي فاي.\nمفيش إنترنت، مفيش حساب، مفيش سيرفر بره.',
                        style: TextStyle(
                          color: Color(0xFF9C917C),
                          fontSize: 13,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'حتى ١٢ لاعب · خريطة واحدة · أسلحة يختارها الهوست',
                        style: TextStyle(
                          color: Color(0xFF6B6152),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ArenaButton(
                        label: 'استضافة ماتش',
                        sub: 'انت الهوست، والناس تنضم عليك',
                        big: true,
                        color: const Color(0xFF243021),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const HostPage(playerName: 'Host'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ArenaButton(
                        label: 'انضمام',
                        sub: 'امسح كود الهوست أو اكتب الأدريس',
                        big: true,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const JoinPage()),
                        ),
                      ),
                      const SizedBox(height: 10),
                      ArenaButton(
                        label: 'تدريب لوحدك',
                        sub: 'ماتش مع ٣ بوتات على نفس الجهاز',
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const HostPage(
                              practice: true,
                              playerName: 'Sami',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'prototype 0.1 · flame + dart sockets',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Color(0xFF4A443C),
                          fontSize: 10,
                        ),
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
