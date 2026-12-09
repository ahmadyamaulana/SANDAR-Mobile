import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../widgets/app_header.dart';

class AdminScreen extends StatefulWidget {
  final Map<String, dynamic>? user;
  const AdminScreen({super.key, this.user});
  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  List sellers = [];
  Map<String, dynamic> report = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _snack(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _load() async {
    setState(() => loading = true);
    final r = await ApiService.get('admin/sellers');
    final rep = await ApiService.get('admin/reports/sales');
    if (!mounted) return;
    setState(() {
      sellers = (r.data['sellers'] as List?) ?? [];
      report = rep.data;
      loading = false;
    });
  }

  Future<void> _form([Map? s]) async {
    final name = TextEditingController(text: s?['name']?.toString());
    final email = TextEditingController(text: s?['email']?.toString());
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s == null ? 'Tambah Penjual' : 'Edit Penjual'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Nama')),
            TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email')),
            TextField(
                controller: pass,
                obscureText: true,
                decoration: InputDecoration(
                    labelText: s == null ? 'Password (min 8)' : 'Password baru (opsional)')),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Simpan')),
        ],
      ),
    );
    if (ok != true) return;
    final body = {
      'name': name.text.trim(),
      'email': email.text.trim(),
      'password': pass.text,
    };
    final r = s == null
        ? await ApiService.post('admin/sellers', body)
        : await ApiService.put('admin/sellers/${s['id']}', body);
    _snack(r.message);
    if (r.ok) _load();
  }

  Future<void> _toggle(Map s) async {
    final aktif = s['is_active'] == true || s['is_active'] == 1;
    final r = await ApiService.put('admin/sellers/${s['id']}', {'is_active': !aktif});
    _snack(r.message);
    if (r.ok) _load();
  }

  Future<void> _delete(Map s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus penjual?'),
        content: Text('Akun ${s['name']} akan dihapus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (ok != true) return;
    final r = await ApiService.delete('admin/sellers/${s['id']}');
    _snack(r.message);
    if (r.ok) _load();
  }

  @override
  Widget build(BuildContext context) {
    final nama = widget.user?['name'] ?? 'Admin';
    return Scaffold(
      floatingActionButton: FloatingActionButton(
          onPressed: () => _form(), child: const Icon(Icons.person_add)),
      body: Column(children: [
        AppHeader(title: 'Halo, $nama', subtitle: 'Kelola akun penjual'),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.bar_chart),
                        title: Text('Bulan ${report['month'] ?? '-'}'),
                        subtitle: Text(
                            '${report['total_orders'] ?? 0} pesanan • Rp ${report['total_revenue'] ?? 0}'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (sellers.isEmpty)
                      const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: Text('Belum ada penjual. Tekan tombol + untuk menambah.'))),
                    ...sellers.map((s) {
                      final aktif = s['is_active'] == true || s['is_active'] == 1;
                      return Card(
                        child: ListTile(
                          title: Text('${s['name']}'),
                          subtitle: Text('${s['email']} • ${s['menus_count']} menu'
                              '${aktif ? '' : ' • NONAKTIF'}'),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) {
                              if (v == 'edit') _form(s);
                              if (v == 'toggle') _toggle(s);
                              if (v == 'delete') _delete(s);
                            },
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                  value: 'toggle', child: Text(aktif ? 'Nonaktifkan' : 'Aktifkan')),
                              const PopupMenuItem(value: 'delete', child: Text('Hapus')),
                            ],
                          ),
                        ),
                      );
                    }),
                  ]),
                ),
        ),
      ]),
    );
  }
}