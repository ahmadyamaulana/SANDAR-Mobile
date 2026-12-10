import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/format.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';
import '../widgets/app_header.dart';
import '../widgets/order_card.dart';

class CartItem {
  final Map<String, dynamic> menu;
  final List<Map<String, dynamic>> addons;
  int qty;
  CartItem(this.menu, this.addons, this.qty);

  int get unitPrice =>
      toInt(menu['price']) +
      addons.fold<int>(0, (s, a) => s + toInt(a['price']));
  int get subtotal => unitPrice * qty;
  String get key {
    final ids = addons.map((a) => toInt(a['id'])).toList()..sort();
    return '${menu['id']}|${ids.join(',')}';
  }
}

bool _flag(dynamic v) => v == true || v == 1 || v == '1';

bool _tersedia(Map<String, dynamic> m) =>
    _flag(m['is_available']) && toInt(m['stock']) > 0;

int _sellerIdOf(Map<String, dynamic> m) {
  final s = m['seller'];
  return toInt(s is Map ? s['id'] : m['seller_id']);
}

List<Map<String, dynamic>> _menusOf(Map<String, dynamic> kantin) =>
    kantin['menus'] as List<Map<String, dynamic>>;

int _jumlahTersedia(Map<String, dynamic> kantin) =>
    _menusOf(kantin).where(_tersedia).length;

class BuyerScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  const BuyerScreen({super.key, this.user});

  @override
  State<BuyerScreen> createState() => _BuyerScreenState();
}

class _BuyerScreenState extends State<BuyerScreen> {
  int _tab = 0;
  List<Map<String, dynamic>> _menus = [];
  List<Map<String, dynamic>> _orders = [];
  final List<CartItem> _cart = [];
  bool _loadingMenus = true;
  bool _loadingOrders = true;
  String? _errMenus;
  String? _errOrders;
  TimeOfDay? _pickup;
  String _payment = 'QRIS';
  final TextEditingController _noteCtl = TextEditingController();
  bool _sending = false;
  int? _payingId;
  Timer? _poll;
  bool _fromCache = false;
  int? _canteenId;
  String _cari = '';
  final TextEditingController _cariCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadMenus();
    _loadOrders();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) {
      _cekNotif();
      _loadOrders();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cariCtl.dispose();
    _noteCtl.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.darkTeal,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(msg),
      ),
    );
  }

  // Notifikasi baru (mis. "Pesanan siap diambil")
  Future<void> _cekNotif() async {
    final r = await ApiService.get('notifications');
    if (!mounted || !r.ok) return;
    final baru = asMapList(r.data['notifications'])
        .where((n) => n['read_at'] == null)
        .toList();
    if (baru.isEmpty) return;
    await ApiService.post('notifications/read');
    if (!mounted) return;
    _snack('${baru.first['title']}: ${baru.first['body']}');
    _loadOrders();
  }

  // Katalog disimpan di cache supaya tetap tampil saat server tidak terjangkau
  Future<void> _loadMenus() async {
    final prefs = await SharedPreferences.getInstance();
    final r = await ApiService.get('menus');
    if (!mounted) return;
    if (r.ok) {
      await prefs.setString(
        'cache_menus',
        jsonEncode({'menus': r.data['menus']}),
      );
      setState(() {
        _loadingMenus = false;
        _menus = asMapList(r.data['menus']);
        _errMenus = null;
        _fromCache = false;
      });
      return;
    }
    final raw = prefs.getString('cache_menus');
    setState(() {
      _loadingMenus = false;
      if (raw != null) {
        final d = jsonDecode(raw) as Map<String, dynamic>;
        _menus = asMapList(d['menus']);
        _fromCache = true;
        _errMenus = null;
      } else {
        _errMenus = r.message;
      }
    });
  }

  Future<void> _loadOrders() async {
    final r = await ApiService.get('orders/my');
    if (!mounted) return;
    setState(() {
      _loadingOrders = false;
      if (r.ok) {
        _orders = asMapList(r.data['orders']);
        _errOrders = null;
      } else {
        _errOrders = r.message;
      }
    });
  }

  // ---------- Kantin (dikelompokkan dari daftar menu) ----------

  List<Map<String, dynamic>> get _canteens {
    final byId = <int, Map<String, dynamic>>{};
    for (final m in _menus) {
      final id = _sellerIdOf(m);
      final s = m['seller'];
      final c = byId.putIfAbsent(
        id,
        () => <String, dynamic>{
          'id': id,
          'name': s is Map ? '${s['name']}' : 'Kantin',
          'menus': <Map<String, dynamic>>[],
        },
      );
      _menusOf(c).add(m);
    }
    final list = byId.values.toList();
    list.sort((a, b) {
      final oa = _jumlahTersedia(a) > 0 ? 0 : 1;
      final ob = _jumlahTersedia(b) > 0 ? 0 : 1;
      if (oa != ob) return oa.compareTo(ob);
      return '${a['name']}'.toLowerCase().compareTo(
        '${b['name']}'.toLowerCase(),
      );
    });
    return list;
  }

  Map<String, dynamic>? _canteenDipilih(List<Map<String, dynamic>> list) {
    for (final c in list) {
      if (toInt(c['id']) == _canteenId) return c;
    }
    return null;
  }

  int? get _cartCanteenId =>
      _cart.isEmpty ? null : _sellerIdOf(_cart.first.menu);

  String get _cartCanteenName {
    if (_cart.isEmpty) return '';
    final s = _cart.first.menu['seller'];
    return s is Map ? '${s['name']}' : 'kantin';
  }

  // ---------- Keranjang ----------

  Future<void> _tambah(Map<String, dynamic> menu) async {
    final kantinKeranjang = _cartCanteenId;
    if (kantinKeranjang != null && kantinKeranjang != _sellerIdOf(menu)) {
      final ganti = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ganti kantin?'),
          content: Text(
            'Keranjangmu berisi pesanan dari $_cartCanteenName. Satu pesanan hanya untuk satu kantin. Kosongkan keranjang dan pesan dari kantin ini?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Kosongkan'),
            ),
          ],
        ),
      );
      if (ganti != true || !mounted) return;
      setState(() => _cart.clear());
    }

    // Add-on milik menu ini (diisi penjual)
    final menuAddons = asMapList(menu['addons']);
    final chosen = <int>{};
    int qty = 1;
    final stok = toInt(menu['stock']);

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final addonTotal = menuAddons
              .where((a) => chosen.contains(toInt(a['id'])))
              .fold<int>(0, (s, a) => s + toInt(a['price']));
          final total = (toInt(menu['price']) + addonTotal) * qty;
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              20 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${menu['name']}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  rupiah(menu['price']),
                  style: const TextStyle(
                    color: AppTheme.accentOrange,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (menuAddons.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Add-on',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  ...menuAddons.map((a) {
                    final id = toInt(a['id']);
                    return CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: chosen.contains(id),
                      onChanged: (v) => setS(() {
                        if (v == true) {
                          chosen.add(id);
                        } else {
                          chosen.remove(id);
                        }
                      }),
                      title: Text('${a['name']}'),
                      subtitle: Text('+ ${rupiah(a['price'])}'),
                    );
                  }),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text(
                      'Jumlah',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: qty > 1 ? () => setS(() => qty--) : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text(
                      '$qty',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      onPressed: qty < stok ? () => setS(() => qty++) : null,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('Tambah ke Keranjang  \u2022  ${rupiah(total)}'),
                ),
              ],
            ),
          );
        },
      ),
    );

    if (ok != true) return;
    final addons = menuAddons
        .where((a) => chosen.contains(toInt(a['id'])))
        .toList();
    final item = CartItem(menu, addons, qty);
    setState(() {
      final sama = _cart.where((c) => c.key == item.key);
      if (sama.isNotEmpty) {
        final c = sama.first;
        c.qty = (c.qty + qty).clamp(1, stok);
      } else {
        _cart.add(item);
      }
    });
    _snack('${menu['name']} masuk keranjang');
  }

  int get _total => _cart.fold<int>(0, (s, c) => s + c.subtotal);

  int get _estimasi => _cart.fold<int>(0, (m, c) {
    final p = toInt(c.menu['prep_minutes']);
    return p > m ? p : m;
  });

  Map<String, dynamic> get _jamKantin {
    if (_cart.isEmpty) return {};
    final s = _cart.first.menu['seller'];
    return s is Map ? Map<String, dynamic>.from(s) : {};
  }

  int _menitDari(String hhmm, int cadangan) {
    final p = hhmm.split(':');
    if (p.length < 2) return cadangan;
    return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p[1]) ?? 0);
  }

  Future<void> _pilihJam() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _pickup ?? TimeOfDay.now(),
    );
    if (t == null) return;
    final j = _jamKantin;
    final buka = '${j['open_time'] ?? '07:00'}';
    final tutup = '${j['close_time'] ?? '18:00'}';
    final menit = t.hour * 60 + t.minute;
    if (menit < _menitDari(buka, 420) || menit > _menitDari(tutup, 1080)) {
      _snack('Jam pengambilan harus antara $buka dan $tutup.');
      return;
    }
    setState(() => _pickup = t);
  }

  Future<void> _checkout() async {
    if (_cart.isEmpty) return;
    if (_pickup == null) {
      _snack('Pilih jam pengambilan dulu.');
      return;
    }
    final jam =
        '${_pickup!.hour.toString().padLeft(2, '0')}:${_pickup!.minute.toString().padLeft(2, '0')}';

    setState(() => _sending = true);
    final r = await ApiService.post('orders', {
      'pickup_time': jam,
      'payment_method': _payment,
      if (_noteCtl.text.trim().isNotEmpty) 'note': _noteCtl.text.trim(),
      'items': _cart
          .map(
            (c) => {
              'menu_id': toInt(c.menu['id']),
              'quantity': c.qty,
              'addon_ids': c.addons.map((a) => toInt(a['id'])).toList(),
            },
          )
          .toList(),
    });
    if (!mounted) return;
    setState(() => _sending = false);

    if (!r.ok) {
      _snack(r.message);
      _loadMenus();
      return;
    }
    setState(() {
      _cart.clear();
      _pickup = null;
      _tab = 2;
    });
    _snack('Pesanan dikirim ke penjual. Tunggu konfirmasi, lalu bayar.');
    _noteCtl.clear();
    final baru = r.data['order'];
    if (baru is Map) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // pembayaran dilakukan setelah penjual menerima pesanan
      });
    }
    _loadOrders();
    _loadMenus();
  }

  Future<void> _bayar(Map<String, dynamic> o) async {
    setState(() => _payingId = toInt(o['id']));
    final r = await ApiService.post('orders/${o['id']}/payment');
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _payingId = null);
      _snack(r.message);
      _loadOrders();
      return;
    }

    final pay = r.data['payment'] is Map
        ? Map<String, dynamic>.from(r.data['payment'])
        : <String, dynamic>{};
    final batas = DateTime.tryParse('${pay['expires_at']}')?.toLocal();

    final bayar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pembayaran QRIS'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_2, size: 160),
            Text(
              'Total: ${rupiah(pay['amount'])}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text('Referensi: ${pay['reference']}'),
            if (batas != null)
              Text('Bayar sebelum ${TimeOfDay.fromDateTime(batas).format(ctx)}'),
            const SizedBox(height: 8),
            const Text(
              'Simulasi: tekan Bayar untuk menyelesaikan pembayaran.',
              style: TextStyle(color: AppTheme.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Nanti'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bayar'),
          ),
        ],
      ),
    );

    if (bayar != true) {
      if (mounted) setState(() => _payingId = null);
      return;
    }

    final s = await ApiService.post('orders/${o['id']}/simulate-payment');
    if (!mounted) return;
    setState(() => _payingId = null);
    if (!s.ok) {
      _snack(s.message);
      return;
    }
    await _loadOrders();
    if (!mounted) return;
    final order = s.data['order'];
    final antrean = order is Map ? order['queue_number'] : '-';
    final code = order is Map ? order['verification_code'] : '-';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pembayaran berhasil'),
        content: Text(
          'Nomor antrean: $antrean\nKode verifikasi: $code\n\nTunjukkan kode ini ke penjual untuk mencocokkan isi pesananmu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Widget _scroll(Future<void> Function() onRefresh, List<Widget> children) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        children: children,
      ),
    );
  }

  BoxDecoration get _kartu => BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    boxShadow: [
      BoxShadow(
        color: AppTheme.primaryTeal.withValues(alpha: 0.08),
        blurRadius: 14,
        offset: const Offset(0, 4),
      ),
    ],
  );

  Widget _ikon(IconData icon) => Container(
    color: AppTheme.lightTeal,
    child: Icon(icon, color: AppTheme.primaryTeal),
  );

  Widget _foto(String url, double ukuran, IconData icon) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: ukuran,
        height: ukuran,
        child: url.isEmpty
            ? _ikon(icon)
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _ikon(icon),
              ),
      ),
    );
  }

  // ---------- Tab Menu: daftar kantin -> menu kantin ----------

  Widget _menuTab() {
    if (_loadingMenus) {
      return const Center(child: CircularProgressIndicator());
    }
    final kantin = _canteens;
    final aktif = _canteenDipilih(kantin);
    return _scroll(_loadMenus, [
      if (_fromCache)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFED7AA)),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.wifi_off_rounded,
                size: 18,
                color: AppTheme.accentOrange,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tidak bisa terhubung ke server. Menampilkan data terakhir yang tersimpan.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      if (_errMenus != null) Text(_errMenus!),
      if (aktif == null) ..._daftarKantin(kantin) else ..._daftarMenu(aktif),
    ]);
  }

  List<Widget> _daftarKantin(List<Map<String, dynamic>> semua) {
    final q = _cari.trim().toLowerCase();
    final list = q.isEmpty
        ? semua
        : semua.where((c) {
            if ('${c['name']}'.toLowerCase().contains(q)) return true;
            return _menusOf(c)
                .any((m) => '${m['name']}'.toLowerCase().contains(q));
          }).toList();
    return [
      const Text(
        'Pilih Kantin',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      const Text(
        'Pilih kantin dulu, lalu pilih menunya.',
        style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _cariCtl,
        onChanged: (v) => setState(() => _cari = v),
        decoration: InputDecoration(
          hintText: 'Cari kantin atau menu',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _cari.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    _cariCtl.clear();
                    setState(() => _cari = '');
                  },
                ),
        ),
      ),
      const SizedBox(height: 12),
      if (list.isEmpty)
        Text(
          _menus.isEmpty && _errMenus == null
              ? 'Belum ada kantin yang buka.'
              : 'Tidak ada kantin atau menu yang cocok.',
        ),
      ...list.map(_kartuKantin),
    ];
  }

  Widget _kartuKantin(Map<String, dynamic> c) {
    final menus = _menusOf(c);
    final buka = _jumlahTersedia(c);
    final foto = menus
        .map((m) => '${m['image_url'] ?? ''}')
        .firstWhere((u) => u.isNotEmpty && u != 'null', orElse: () => '');
    final siap = menus.where(_tersedia).toList();
    final cepat = siap.isEmpty
        ? 0
        : siap
              .map((m) => toInt(m['prep_minutes']))
              .reduce((a, b) => a < b ? a : b);
    final q = _cari.trim().toLowerCase();
    final cocok = (q.isEmpty || '${c['name']}'.toLowerCase().contains(q))
        ? <String>[]
        : menus
              .where((m) => '${m['name']}'.toLowerCase().contains(q))
              .map((m) => '${m['name']}')
              .take(2)
              .toList();
    final info = buka > 0
        ? '$buka menu tersedia${cepat > 0 ? '  \u2022  mulai \u00B1$cepat mnt' : ''}'
        : 'Semua menu sedang habis';

    return Opacity(
      opacity: buka > 0 ? 1 : 0.55,
      child: GestureDetector(
        onTap: () => setState(() {
          _canteenId = toInt(c['id']);
          _cariCtl.clear();
          _cari = '';
        }),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: _kartu,
          child: Row(
            children: [
              _foto(foto, 64, Icons.storefront_rounded),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${c['name']}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info,
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    if (cocok.isNotEmpty)
                      Text(
                        'Ada: ${cocok.join(', ')}',
                        style: const TextStyle(
                          color: AppTheme.primaryTeal,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppTheme.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _daftarMenu(Map<String, dynamic> c) {
    final menus = List<Map<String, dynamic>>.from(_menusOf(c));
    menus.sort((a, b) {
      final oa = _tersedia(a) ? 0 : 1;
      final ob = _tersedia(b) ? 0 : 1;
      if (oa != ob) return oa.compareTo(ob);
      return '${a['name']}'.toLowerCase().compareTo(
        '${b['name']}'.toLowerCase(),
      );
    });
    final kantinKeranjang = _cartCanteenId;
    final beda = kantinKeranjang != null && kantinKeranjang != toInt(c['id']);

    return [
      Row(
        children: [
          IconButton(
            onPressed: () => setState(() => _canteenId = null),
            icon: const Icon(Icons.arrow_back),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${c['name']}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${_jumlahTersedia(c)} dari ${menus.length} menu tersedia',
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (beda)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFFF7ED),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFFED7AA)),
          ),
          child: Text(
            'Keranjangmu berisi pesanan dari $_cartCanteenName. Menambah menu dari kantin ini akan mengosongkannya.',
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
      ...menus.map(_kartuMenu),
    ];
  }

  Widget _kartuMenu(Map<String, dynamic> m) {
    final stok = toInt(m['stock']);
    final tersedia = _tersedia(m);
    final foto = '${m['image_url'] ?? ''}';
    final prep = toInt(m['prep_minutes']);
    final info =
        '${tersedia ? 'Stok $stok' : 'Habis'}${prep > 0 ? '  \u2022  \u00B1$prep mnt' : ''}';
    return Opacity(
      opacity: tersedia ? 1 : 0.55,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: _kartu,
        child: Row(
          children: [
            _foto(foto == 'null' ? '' : foto, 56, Icons.fastfood_rounded),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${m['name']}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    info,
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    rupiah(m['price']),
                    style: const TextStyle(
                      color: AppTheme.accentOrange,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filled(
              onPressed: tersedia ? () => _tambah(m) : null,
              icon: const Icon(Icons.add),
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.primaryTeal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Tab Keranjang ----------

  Widget _cartTab() {
    if (_cart.isEmpty) {
      return const Center(child: Text('Keranjang masih kosong.'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        const Text(
          'Keranjang',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Pesanan dari $_cartCanteenName',
          style: const TextStyle(
            color: AppTheme.primaryTeal,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        ..._cart.map((c) {
          final stok = toInt(c.menu['stock']);
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${c.menu['name']}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      if (c.addons.isNotEmpty)
                        Text(
                          '+ ${c.addons.map((a) => a['name']).join(', ')}',
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      const SizedBox(height: 4),
                      Text(
                        rupiah(c.subtotal),
                        style: const TextStyle(
                          color: AppTheme.accentOrange,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() {
                    if (c.qty > 1) {
                      c.qty--;
                    } else {
                      _cart.remove(c);
                    }
                  }),
                  icon: Icon(
                    c.qty > 1
                        ? Icons.remove_circle_outline
                        : Icons.delete_outline,
                  ),
                ),
                Text(
                  '${c.qty}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  onPressed: c.qty < stok
                      ? () => setState(() => c.qty++)
                      : null,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 8),
        ListTile(
          onTap: _pilihJam,
          tileColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          leading: const Icon(Icons.schedule, color: AppTheme.primaryTeal),
          title: const Text('Jam pengambilan'),
          trailing: Text(
            _pickup == null ? 'Pilih' : _pickup!.format(context),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextField(
            controller: _noteCtl,
            maxLength: 255,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Catatan untuk penjual (opsional)',
              hintText: 'Contoh: jangan pedas, tanpa bawang',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(),
            ),
          ),
        ),
        if (_estimasi > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8, left: 4),
            child: Text(
              'Estimasi penyiapan \u00B1$_estimasi menit. Jam kerja ${_jamKantin['open_time'] ?? '07:00'}-${_jamKantin['close_time'] ?? '18:00'}, pesan maks ${_jamKantin['last_order_time'] ?? '17:30'}',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'Metode pembayaran',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: ['QRIS']
              .map(
                (m) => ChoiceChip(
                  label: Text(m),
                  selected: _payment == m,
                  onSelected: (_) => setState(() => _payment = m),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Total',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            Text(
              rupiah(_total),
              style: const TextStyle(
                color: AppTheme.accentOrange,
                fontSize: 20,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ElevatedButton(
          onPressed: _sending ? null : _checkout,
          child: Text(_sending ? 'Memproses...' : 'Buat Pesanan'),
        ),
      ],
    );
  }

  // ---------- Tab Pesanan ----------

  Widget _ordersTab() {
    if (_loadingOrders) {
      return const Center(child: CircularProgressIndicator());
    }
    return _scroll(_loadOrders, [
      if (_errOrders != null) Text(_errOrders!),
      const Text(
        'Pesanan Saya',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 12),
      if (_orders.isEmpty && _errOrders == null)
        const Text('Belum ada pesanan.'),
      ..._orders.map((o) {
        final menunggu = o['status'] == 'Menunggu Pembayaran';
        return OrderCard(
          order: o,
          showCode: !menunggu && !['Dibatalkan', 'Menunggu Konfirmasi'].contains(o['status']),
          actions: [
            if (menunggu)
              FilledButton(
                onPressed: _payingId == toInt(o['id']) ? null : () => _bayar(o),
                child: Text(
                  _payingId == toInt(o['id'])
                      ? 'Memproses...'
                      : 'Bayar Sekarang',
                ),
              ),
          ],
        );
      }),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final nama = widget.user?['name'] ?? 'Pengguna';
    final tabs = [_menuTab(), _cartTab(), _ordersTab()];
    return Scaffold(
      body: Column(
        children: [
          AppHeader(
            title: 'Halo, $nama',
            subtitle: 'Mau makan di kantin mana hari ini?',
          ),
          Expanded(child: tabs[_tab]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() {
          if (i == 0 && _tab == 0) _canteenId = null;
          _tab = i;
        }),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.storefront),
            label: 'Kantin',
          ),
          NavigationDestination(
            icon: Badge(
              label: Text('${_cart.length}'),
              isLabelVisible: _cart.isNotEmpty,
              child: const Icon(Icons.shopping_cart_outlined),
            ),
            label: 'Keranjang',
          ),
          const NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Pesanan',
          ),
        ],
      ),
    );
  }
}
