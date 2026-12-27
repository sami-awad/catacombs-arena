import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/client.dart';
import '../core/server.dart';
import '../core/level.dart';
import '../core/session.dart';
import 'game_page.dart';
import 'theme.dart';

class JoinPage extends StatefulWidget {
  const JoinPage({super.key});

  @override
  State<JoinPage> createState() => _JoinPageState();
}

class _JoinPageState extends State<JoinPage> {
  final TextEditingController _address =
      TextEditingController(text: '192.168.1.100');
  final TextEditingController _name = TextEditingController(text: 'Sami');
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    final scanned = await showDialog<String>(
      context: context,
      builder: (context) => const _ScanDialog(),
    );
    if (scanned == null || !mounted) return;
    final parsed = parseAddress(scanned);
    if (parsed != null) {
      setState(() {
        _address.text = parsed;
        _error = null;
      });
    }
  }

  Future<void> _connect() async {
    final target = parseAddress(_address.text);
    if (target == null) {
      setState(() => _error = 'اكتب الأدريس زي 192.168.1.5');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final parts = target.split(':');
    final host = parts[0];
    final port = parts.length > 1 ? int.tryParse(parts[1]) ?? kDefaultPort : kDefaultPort;
    final client = GameClient();
    final ok = await client.connect(host, port, _name.text.trim().isEmpty ? 'Player' : _name.text.trim());
    if (!ok) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'مش لاقي الهوست على $target. اتأكد إنكم على نفس الواي فاي.';
        });
      }
      return;
    }
    // Give the welcome packet a moment so the HUD knows our id.
    for (var i = 0; i < 30 && client.welcome == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) return;
    if (client.welcome == null) {
      client.dispose();
      setState(() {
        _busy = false;
        _error = 'اتصلنا بالعنوان بس الهوست مش بيرد.';
      });
      return;
    }
    final session = ClientSession(level: Level.catacombs(), client: client);
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GamePage(session: session)),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBackdrop,
      body: CaveBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(18),
              child: Panel(
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'انضم لماتش',
                      style: TextStyle(
                        color: kSand,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'اكتب الأدريس اللي ظاهر عند الهوست، أو امسح الكود',
                      style: TextStyle(color: Color(0xFF9C917C), fontSize: 12),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: 340,
                      child: TextField(
                        controller: _address,
                        keyboardType: TextInputType.text,
                        style: const TextStyle(color: kSand, fontSize: 18),
                        decoration: InputDecoration(
                          labelText: 'العنوان (IP:PORT)',
                          labelStyle: const TextStyle(
                            color: Color(0xFF9C917C),
                            fontSize: 12,
                          ),
                          filled: true,
                          fillColor: const Color(0x33000000),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: kPanelEdge),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: kAccent),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: 340,
                      child: TextField(
                        controller: _name,
                        style: const TextStyle(color: kSand, fontSize: 16),
                        decoration: InputDecoration(
                          labelText: 'اسمك',
                          labelStyle: const TextStyle(
                            color: Color(0xFF9C917C),
                            fontSize: 12,
                          ),
                          filled: true,
                          fillColor: const Color(0x33000000),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: kPanelEdge),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: kAccent),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          _error!,
                          style: const TextStyle(color: kBlood, fontSize: 12),
                        ),
                      ),
                    Row(
                      children: [
                        ArenaButton(
                          label: _busy ? 'بنتواصل...' : 'اتصل',
                          big: true,
                          color: const Color(0xFF243021),
                          onTap: _busy ? null : _connect,
                        ),
                        const SizedBox(width: 10),
                        ArenaButton(
                          label: 'امسح QR',
                          onTap: _busy ? null : _scan,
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
            ),
          ),
        ),
      ),
    );
  }
}

/// Accepts "192.168.1.5", "192.168.1.5:40404" or "arena://192.168.1.5:40404".
String? parseAddress(String raw) {
  var s = raw.trim();
  if (s.isEmpty) return null;
  if (s.startsWith('arena://')) s = s.substring('arena://'.length);
  s = s.replaceAll(RegExp(r'\s+'), '');
  final m = RegExp(r'^([0-9]{1,3}(\.[0-9]{1,3}){3})(:([0-9]{1,5}))?$').firstMatch(s);
  if (m == null) return null;
  final ip = m.group(1)!;
  final port = m.group(4);
  return port == null ? '$ip:$kDefaultPort' : '$ip:$port';
}

class _ScanDialog extends StatefulWidget {
  const _ScanDialog();

  @override
  State<_ScanDialog> createState() => _ScanDialogState();
}

class _ScanDialogState extends State<_ScanDialog> {
  bool _handled = false;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF14120F),
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 420,
        height: 300,
        child: Stack(
          children: [
            MobileScanner(
              onDetect: (capture) {
                if (_handled) return;
                if (capture.barcodes.isEmpty) return;
                final value = capture.barcodes.first.rawValue;
                if (value == null) return;
                _handled = true;
                Navigator.of(context).pop(value);
              },
            ),
            Positioned(
              left: 8,
              top: 8,
              child: GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: kPanel,
                    shape: BoxShape.circle,
                    border: Border.all(color: kPanelEdge),
                  ),
                  child: const Icon(Icons.close, color: kSand, size: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
