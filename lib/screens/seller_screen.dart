import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme/app_theme.dart';
import '../services/api_service.dart';
import '../widgets/app_header.dart';
import '../widgets/order_card.dart';

// Satu baris input add-on di dialog menu
class _AddonRow {
  final int? id; // null = add-on baru
  final TextEditingController nama;
  final TextEditingController harga;
  _AddonRow({this.id, String nama = '', String harga = ''})
    : nama = TextEditingController(text: nama),
      harga = TextEditingController(text: harga);
}

class SellerScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  const SellerScreen({super.key, this.user});

  @override
  State<SellerScreen> createState() => _SellerScreenState();
}

class _SellerScreenState extends State<SellerScreen> {
  int _tab = 0;
  List<Map<String, dynamic>> _menus = [];
  List<Map<String, dynamic>> _orders = [];
  bool _loadingMenus = true;
  bool _loadingOrders = true;
  String? _errMenus;
  String? _errOrders;

  @override
  void initState() {
    super.initState();
    _loadMenus();
    _loadOrders();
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

  Future<void> _loadMenus() async {
    final r = await ApiService.get('seller/menus');
    if (!mounted) return;
    setState(() {
      _loadingMenus = false;
      if (r.ok) {
        _menus = asMapList(r.data['menus']);
        _errMenus = null;
      } else {
        _errMenus = r.message;
      }
    });
  }

  Future<void> _loadOrders() async {
    final r = await ApiService.get('seller/orders');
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

  Future<Map<String, dynamic>?> _formMenu({Map<String, dynamic>? menu}) {
    final nama = TextEditingController(text: menu?['name']?.toString() ?? '');
    final harga = TextEditingController(
      text: menu == null ? '' : '${toInt(menu['price'])}',
    );
    final stok = TextEditingController(
      text: menu == null ? '' : '${toInt(menu['stock'])}',
    );
    final addonRows = <_AddonRow>[
      for (final a in asMapList(menu?['addons']))
        _AddonRow(
          id: toInt(a['id']),
          nama: '${a['name']}',
          harga: '${toInt(a['price'])}',
        ),
    ];
    String? err;

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(menu == null ? 'Tambah Menu' : 'Ubah Menu'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nama,
                  decoration: const InputDecoration(hintText: 'Nama menu'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: harga,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: 'Harga (Rp)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: stok,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: 'Stok'),
                ),
                const SizedBox(height: 18),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Add-on (opsional)',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 8),
                ...addonRows.map(
                  (row) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: row.nama,
                            decoration: const InputDecoration(hintText: 'Nama'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: row.harga,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              hintText: 'Harga',
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => setS(() => addonRows.remove(row)),
                          icon: const Icon(
                            Icons.close,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => setS(() => addonRows.add(_AddonRow())),
                    icon: const Icon(Icons.add),
                    label: const Text('Tambah Add-on'),
                  ),
                ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      err!,
                      style: const TextStyle(color: Color(0xFFDC2626)),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                final n = nama.text.trim();
                final h = int.tryParse(harga.text.trim());
                final s = int.tryParse(stok.text.trim());
                if (n.isEmpty || h == null || s == null || h < 0 || s < 0) {
                  setS(() => err = 'Isi nama, harga, dan stok dengan benar.');
                  return;
                }

                final addons = <Map<String, dynamic>>[];
                for (final row in addonRows) {
                  final an = row.nama.text.trim();
                  final ah = row.harga.text.trim();
                  if (an.isEmpty && ah.isEmpty)
                    continue; // baris kosong diabaikan
                  final p = int.tryParse(ah);
                  if (an.isEmpty || p == null || p < 0) {
                    setS(() => err = 'Isi nama dan harga add-on dengan benar.');
                    return;
                  }
                  addons.add({
                    if (row.id != null) 'id': row.id,
                    'name': an,
                    'price': p,
                  });
                }

                Navigator.pop(ctx, {
                  'name': n,
                  'price': h,
                  'stock': s,
                  'addons': addons,
                });
              },
              child: const Text('Simpan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _tambahMenu() async {
    final data = await _formMenu();
    if (data == null) return;
    final r = await ApiService.post('menus', data);
    if (!mounted) return;
    _snack(r.message);
    if (r.ok) _loadMenus();
  }

  Future<void> _ubahMenu(Map<String, dynamic> m) async {
    final data = await _formMenu(menu: m);
    if (data == null) return;
    final r = await ApiService.put('menus/${m['id']}', data);
    if (!mounted) return;
    _snack(r.message);
    if (r.ok) _loadMenus();
  }

  Future<void> _toggleMenu(Map<String, dynamic> m, bool v) async {
    final r = await ApiService.put('menus/${m['id']}', {'is_available': v});
    if (!mounted) return;
    if (!r.ok) _snack(r.message);
    _loadMenus();
  }

  Future<void> _hapusMenu(Map<String, dynamic> m) async {
    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus menu?'),
        content: Text('${m['name']} akan dihapus permanen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yakin != true) return;
    final r = await ApiService.delete('menus/${m['id']}');
    if (!mounted) return;
    _snack(r.message);
    if (r.ok) _loadMenus();
  }

  Future<void> _ubahStatus(
    Map<String, dynamic> o,
    String status, {
    String? code,
  }) async {
    final r = await ApiService.patch('orders/${o['id']}/status', {
      'status': status,
      if (code != null && code.isNotEmpty) 'verification_code': code,
    });
    if (!mounted) return;
    _snack(r.message);
    if (r.ok) _loadOrders();
  }

  Future<void> _selesaikan(Map<String, dynamic> o) async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Kode verifikasi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Minta 6 digit kode dari pembeli.'),
            const SizedBox(height: 10),
            TextField(
              controller: c,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(hintText: '000000'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Selesaikan'),
          ),
        ],
      ),
    );
    if (code == null) return;
    await _ubahStatus(o, 'Selesai', code: code);
  }

  Widget _scroll(Future<void> Function() onRefresh, List<Widget> children) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 90),
        children: children,
      ),
    );
  }

  Widget _menuTab() {
    if (_loadingMenus) {
      return const Center(child: CircularProgressIndicator());
    }
    return _scroll(_loadMenus, [
      if (_errMenus != null) Text(_errMenus!),
      const Text(
        'Menu Saya',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 12),
      if (_menus.isEmpty && _errMenus == null)
        const Text('Belum ada menu. Tekan tombol Tambah Menu.'),
      ..._menus.map((m) {
        final tersedia = m['is_available'] == true;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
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
                      '${m['name']}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Stok ${toInt(m['stock'])}',
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    Text(
                      rupiah(m['price']),
                      style: const TextStyle(
                        color: AppTheme.accentOrange,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (asMapList(m['addons']).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          'Add-on: ${asMapList(m['addons']).map((a) => a['name']).join(', ')}',
                          style: const TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                children: [
                  Switch(value: tersedia, onChanged: (v) => _toggleMenu(m, v)),
                  Text(
                    tersedia ? 'Tersedia' : 'Habis',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: () => _ubahMenu(m),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                onPressed: () => _hapusMenu(m),
                icon: const Icon(
                  Icons.delete_outline,
                  color: Color(0xFFDC2626),
                ),
              ),
            ],
          ),
        );
      }),
    ]);
  }

  Future<void> _konfirmasiBayar(Map<String, dynamic> o) async {
    final metode = '${o['payment_method']}';
    final total = toInt(o['total_price']);
    final cash = TextEditingController();
    final yakin = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Konfirmasi pembayaran?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Metode: $metode\nTotal: ${rupiah(total)}'),
            const SizedBox(height: 8),
            Text(metode == 'Cash'
                ? 'Pastikan uang tunai sudah kamu terima.'
                : metode == 'QRIS'
                    ? 'Cek bukti pembayaran QRIS di HP pembeli.'
                    : 'Terima sebagian tunai dan cek bukti QRIS untuk sisanya.'),
            if (metode == 'Gabungan')
              TextField(
                controller: cash,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Nominal tunai (Rp)',
                  helperText: 'Sisanya dianggap QRIS',
                ),
              ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Belum')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sudah Diterima')),
        ],
      ),
    );
    if (yakin != true) return;
    final body = <String, dynamic>{};
    if (metode == 'Gabungan') {
      final c = int.tryParse(cash.text.trim()) ?? 0;
      if (c <= 0 || c >= total) {
        _snack('Nominal tunai harus lebih dari 0 dan kurang dari total.');
        return;
      }
      body['cash_amount'] = c;
    }
    final r = await ApiService.post('orders/${o['id']}/confirm-payment', body);
    if (!mounted) return;
    _snack(r.message);
    _loadOrders();
  }

  List<Widget> _aksi(Map<String, dynamic> o) {
    final batal = OutlinedButton(
      onPressed: () => _ubahStatus(o, 'Dibatalkan'),
      child: const Text('Batalkan'),
    );
    switch ('${o['status']}') {
      case 'Menunggu Pembayaran':
        return [
          FilledButton(
            onPressed: () => _konfirmasiBayar(o),
            child: const Text('Konfirmasi Pembayaran'),
          ),
          batal,
        ];
      case 'Dibayar':
        return [
          FilledButton(
            onPressed: () => _ubahStatus(o, 'Diterima'),
            child: const Text('Terima'),
          ),
          batal,
        ];
      case 'Diterima':
        return [
          FilledButton(
            onPressed: () => _ubahStatus(o, 'Diproses'),
            child: const Text('Proses'),
          ),
          batal,
        ];
      case 'Diproses':
        return [
          FilledButton(
            onPressed: () => _ubahStatus(o, 'Siap Diambil'),
            child: const Text('Siap Diambil'),
          ),
          batal,
        ];
      case 'Siap Diambil':
        return [
          FilledButton(
            onPressed: () => _selesaikan(o),
            child: const Text('Sudah Diambil'),
          ),
          batal,
        ];
      default:
        return [];
    }
  }

  Widget _ordersTab() {
    if (_loadingOrders) {
      return const Center(child: CircularProgressIndicator());
    }
    return _scroll(_loadOrders, [
      if (_errOrders != null) Text(_errOrders!),
      const Text(
        'Pesanan Masuk',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 12),
      if (_orders.isEmpty && _errOrders == null)
        const Text('Belum ada pesanan masuk.'),
      ..._orders.map(
        (o) => OrderCard(
          order: o,
          buyer: o['user'] is Map ? '${o['user']['name']}' : null,
          actions: _aksi(o),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final nama = widget.user?['name'] ?? 'Penjual';
    final tabs = [_menuTab(), _ordersTab()];
    return Scaffold(
      body: Column(
        children: [
          AppHeader(title: 'Halo, $nama', subtitle: 'Kelola menu dan pesanan'),
          Expanded(child: tabs[_tab]),
        ],
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              onPressed: _tambahMenu,
              backgroundColor: AppTheme.primaryTeal,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: const Text('Tambah Menu'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.restaurant_menu),
            label: 'Menu Saya',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long),
            label: 'Pesanan Masuk',
          ),
        ],
      ),
    );
  }
}
