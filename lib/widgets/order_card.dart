import 'package:flutter/material.dart';
import '../core/format.dart';
import '../core/theme/app_theme.dart';

class OrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final String? buyer;
  final bool showCode;
  final List<Widget> actions;

  const OrderCard({
    super.key,
    required this.order,
    this.buyer,
    this.showCode = false,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final status = '${order['status'] ?? '-'}';
    final items = asMapList(order['items']);
    final code = order['verification_code'];
    final antrean = order['queue_number'] ?? '#${order['id']}';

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('$antrean',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: statusColor(status).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(status,
                    style: TextStyle(
                        color: statusColor(status),
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          if (buyer != null) ...[
            const SizedBox(height: 4),
            Text('Pembeli: $buyer',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 13)),
          ],
          const SizedBox(height: 4),
          Text(
              'Ambil jam ${order['pickup_time'] ?? '-'}  •  ${order['payment_method'] ?? '-'}',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 13)),
          if ('${order['note'] ?? ''}'.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Catatan: ${order['note']}',
                  style: const TextStyle(fontSize: 13, fontStyle: FontStyle.italic)),
            ),
          const Divider(height: 24),
          ...items.map((it) {
            final menu = it['menu'];
            final nama = menu is Map ? '${menu['name']}' : 'Menu dihapus';
            final addons = asMapList(it['addons']);
            final qty = toInt(it['quantity']);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${qty}x $nama',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (addons.isNotEmpty)
                          Text('+ ${addons.map((a) => a['name']).join(', ')}',
                              style: const TextStyle(
                                  color: AppTheme.textMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                  Text(rupiah(toInt(it['price']) * qty),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            );
          }),
          const Divider(height: 16),
          Row(
            children: [
              const Expanded(
                  child: Text('Total',
                      style: TextStyle(fontWeight: FontWeight.w700))),
              Text(rupiah(order['total_price']),
                  style: const TextStyle(
                      color: AppTheme.accentOrange,
                      fontWeight: FontWeight.w800,
                      fontSize: 16)),
            ],
          ),
          if (showCode && code != null && '$code'.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.lightTeal,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text('Kode verifikasi: $code\nTunjukkan ke penjual saat mengambil pesanan.',
                  style: const TextStyle(
                      color: AppTheme.darkTeal, fontWeight: FontWeight.w600)),
            ),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}
