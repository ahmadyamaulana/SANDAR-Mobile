import 'package:flutter/material.dart';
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

class BuyerScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  const BuyerScreen({super.key, this.user});

  @override
  State<BuyerScreen> createState() => _BuyerScreenState();
}

class _BuyerScreenState extends State<BuyerScreen> {
  int _tab = 0;
  List<Map<String, dynamic>> _menus = [];
  List<Map<String, dynamic>> _addons = [];
  List<Map<String, dynamic>> _orders = [];
  final List<CartItem> _cart = [];
  bool _loadingMenus = true;
  bool _loadingOrders = true;
  String? _errMenus;
  String? _errOrders;
  TimeOfDay? _pickup;
  String _payment = 'QRIS';
  bool _sending = false;
  int? _payingId;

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
    final r = await ApiService.get('menus');
    if (!mounted) return;
    setState(() {
      _loadingMenus = false;
      if (r.ok) {
        _menus = asMapList(r.data['menus']);
        _addons = asMapList(r.data['addons']);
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

  Future<void> _tambah(Map<String, dynamic> menu) async {
    final chosen = <int>{};
    int qty = 1;
    final stok = toInt(menu['stock']);

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final addonTotal = _addons
            .where((a) => chosen.contains(toInt(a['id'])))
            .fold<int>(0, (s, a) => s + toInt(a['price']));
        final total = (toInt(menu['price']) + addonTotal) * qty;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${menu['name']}',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800)),
              Text(rupiah(menu['price']),
                  style: const TextStyle(
                      color: AppTheme.accentOrange,
                      fontWeight: FontWeight.w700)),
              if (_addons.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Add-on',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                ..._addons.map((a) {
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
                  const Text('Jumlah',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  IconButton(
                    onPressed: qty > 1 ? () => setS(() => qty--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('$qty',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  IconButton(
                    onPressed: qty < stok ? () => setS(() => qty++) : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Tambah ke Keranjang  •  ${rupiah(total)}'),
              ),
            ],
          ),
        );
      }),
    );

    if (ok != true) return;
    final addons =
        _addons.where((a) => chosen.contains(toInt(a['id']))).toList();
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

  Future<void> _pilihJam() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _pickup ?? TimeOfDay.now(),
    );
    if (t != null) setState(() => _pickup = t);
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
      'items': _cart
          .map((c) => {
                'menu_id': toInt(c.menu['id']),
                'quantity': c.qty,
                'addon_ids': c.addons.map((a) => toInt(a['id'])).toList(),
              })
          .toList(),
    });
    if (!mounted) return;
    setState(() => _sending = false);

    if (!r.ok) {
      _snack(r.message);
      return;
    }
    setState(() {
      _cart.clear();
      _pickup = null;
      _tab = 2;
    });
    _snack('Pesanan dibuat. Silakan lakukan pembayaran.');
    _loadOrders();
    _loadMenus();
  }

  Future<void> _bayar(Map<String, dynamic> o) async {
    setState(() => _payingId = toInt(o['id']));
    final r = await ApiService.post('orders/${o['id']}/pay');
    if (!mounted) return;
    setState(() => _payingId = null);
    if (!r.ok) {
      _snack(r.message);
      return;
    }
    await _loadOrders();
    if (!mounted) return;
    final order = r.data['order'];
    final code = order is Map ? order['verification_code'] : null;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pembayaran berhasil'),
        content: Text(
            'Kode verifikasi pesananmu: $code\n\nTunjukkan kode ini ke penjual saat mengambil pesanan.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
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

  Widget _menuTab() {
    if (_loadingMenus) {
      return const Center(child: CircularProgressIndicator());
    }
    return _scroll(_loadMenus, [
      if (_errMenus != null) Text(_errMenus!),
      const Text('Menu Tersedia',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      if (_menus.isEmpty && _errMenus == null)
        const Text('Belum ada menu tersedia.'),
      ..._menus.map((m) {
        final penjual = m['seller'] is Map ? m['seller']['name'] : '-';
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                  color: AppTheme.primaryTeal.withValues(alpha: 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 4)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: AppTheme.lightTeal,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(Icons.fastfood_rounded,
                    color: AppTheme.primaryTeal),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${m['name']}',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('Penjual: $penjual  •  Stok ${toInt(m['stock'])}',
                        style: const TextStyle(
                            color: AppTheme.textMuted, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text(rupiah(m['price']),
                        style: const TextStyle(
                            color: AppTheme.accentOrange,
                            fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              IconButton.filled(
                onPressed: () => _tambah(m),
                icon: const Icon(Icons.add),
                style: IconButton.styleFrom(
                    backgroundColor: AppTheme.primaryTeal),
              ),
            ],
          ),
        );
      }),
    ]);
  }

  Widget _cartTab() {
    if (_cart.isEmpty) {
      return const Center(child: Text('Keranjang masih kosong.'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      children: [
        const Text('Keranjang',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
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
                      Text('${c.menu['name']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 15)),
                      if (c.addons.isNotEmpty)
                        Text('+ ${c.addons.map((a) => a['name']).join(', ')}',
                            style: const TextStyle(
                                color: AppTheme.textMuted, fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(rupiah(c.subtotal),
                          style: const TextStyle(
                              color: AppTheme.accentOrange,
                              fontWeight: FontWeight.w800)),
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
                  icon: Icon(c.qty > 1
                      ? Icons.remove_circle_outline
                      : Icons.delete_outline),
                ),
                Text('${c.qty}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                IconButton(
                  onPressed:
                      c.qty < stok ? () => setState(() => c.qty++) : null,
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
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          leading: const Icon(Icons.schedule, color: AppTheme.primaryTeal),
          title: const Text('Jam pengambilan'),
          trailing: Text(
            _pickup == null ? 'Pilih' : _pickup!.format(context),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 12),
        const Text('Metode pembayaran',
            style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: ['QRIS', 'Transfer', 'Tunai']
              .map((m) => ChoiceChip(
                    label: Text(m),
                    selected: _payment == m,
                    onSelected: (_) => setState(() => _payment = m),
                  ))
              .toList(),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(
                child: Text('Total',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
            Text(rupiah(_total),
                style: const TextStyle(
                    color: AppTheme.accentOrange,
                    fontSize: 20,
                    fontWeight: FontWeight.w800)),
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

  Widget _ordersTab() {
    if (_loadingOrders) {
      return const Center(child: CircularProgressIndicator());
    }
    return _scroll(_loadOrders, [
      if (_errOrders != null) Text(_errOrders!),
      const Text('Pesanan Saya',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      if (_orders.isEmpty && _errOrders == null)
        const Text('Belum ada pesanan.'),
      ..._orders.map((o) {
        final menunggu = o['status'] == 'Menunggu Pembayaran';
        return OrderCard(
          order: o,
          showCode: !menunggu && o['status'] != 'Dibatalkan',
          actions: [
            if (menunggu)
              FilledButton(
                onPressed:
                    _payingId == toInt(o['id']) ? null : () => _bayar(o),
                child: Text(_payingId == toInt(o['id'])
                    ? 'Memproses...'
                    : 'Bayar Sekarang'),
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
          AppHeader(title: 'Halo, $nama', subtitle: 'Mau pesan apa hari ini?'),
          Expanded(child: tabs[_tab]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          const NavigationDestination(
              icon: Icon(Icons.restaurant_menu), label: 'Menu'),
          NavigationDestination(
            icon: Badge(
              label: Text('${_cart.length}'),
              isLabelVisible: _cart.isNotEmpty,
              child: const Icon(Icons.shopping_cart_outlined),
            ),
            label: 'Keranjang',
          ),
          const NavigationDestination(
              icon: Icon(Icons.receipt_long), label: 'Pesanan'),
        ],
      ),
    );
  }
}
