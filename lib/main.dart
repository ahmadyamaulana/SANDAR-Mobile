import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/theme/app_theme.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';

const _batasIdle = Duration(minutes: 10);
const _kAktif = 'last_activity';
final _navKey = GlobalKey<NavigatorState>();

void main() {
  runApp(const SandarApp());
}

class SandarApp extends StatefulWidget {
  const SandarApp({super.key});

  @override
  State<SandarApp> createState() => _SandarAppState();
}

class _SandarAppState extends State<SandarApp> {
  Timer? _timer;
  DateTime _aktifTerakhir = DateTime.now();
  int _tersimpan = 0;
  Widget? _home;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _mulai();
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _timer?.cancel();
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    _aktif();
    return false;
  }

  // Cek sesi tersimpan: masih valid dan belum 10 menit idle -> langsung masuk
  Future<void> _mulai() async {
    final token = await ApiService.getToken();
    final prefs = await SharedPreferences.getInstance();
    final last = prefs.getInt(_kAktif) ?? 0;
    final idle = DateTime.now().millisecondsSinceEpoch - last;

    if (token != null && idle < _batasIdle.inMilliseconds) {
      final r = await ApiService.get('me');
      final u = r.data['user'];
      if (r.ok && u is Map) {
        if (!mounted) return;
        setState(() => _home = HomeScreen(user: Map<String, dynamic>.from(u)));
        _aktif();
        return;
      }
    }
    if (token != null) await ApiService.logout();
    if (!mounted) return;
    setState(() => _home = const LoginScreen());
  }

  void _aktif() {
    final now = DateTime.now();
    if (now.difference(_aktifTerakhir) > _batasIdle) _keluar();
    _aktifTerakhir = now;
    _timer?.cancel();
    _timer = Timer(_batasIdle, _keluar);
    if (now.millisecondsSinceEpoch - _tersimpan > 5000) {
      _tersimpan = now.millisecondsSinceEpoch;
      SharedPreferences.getInstance().then((p) => p.setInt(_kAktif, _tersimpan));
    }
  }

  Future<void> _keluar() async {
    _timer?.cancel();
    if (await ApiService.getToken() == null) return;
    await ApiService.logout();
    _navKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SANDAR - Sistem Anteran Nyemil Untidar',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      navigatorKey: _navKey,
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _aktif(),
        onPointerMove: (_) => _aktif(),
        onPointerSignal: (_) => _aktif(),
        child: child ?? const SizedBox.shrink(),
      ),
      home: _home ??
          const Scaffold(body: Center(child: CircularProgressIndicator())),
    );
  }
}