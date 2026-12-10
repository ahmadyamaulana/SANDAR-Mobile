import 'package:flutter/material.dart';

int toInt(dynamic v) =>
    v is int ? v : (v is num ? v.toInt() : (int.tryParse('$v') ?? 0));

String rupiah(dynamic v) {
  final s = toInt(v)
      .toString()
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return 'Rp $s';
}

List<Map<String, dynamic>> asMapList(dynamic v) {
  if (v is! List) return [];
  return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

Color statusColor(String s) {
  switch (s) {
    case 'Menunggu Konfirmasi':
    case 'Menunggu Pembayaran':
      return const Color(0xFFF59E0B);
    case 'Diproses':
      return const Color(0xFF2563EB);
    case 'Siap Diambil':
      return const Color(0xFF0F6B6E);
    case 'Diambil':
    case 'Selesai':
      return const Color(0xFF16A34A);
    case 'Dibatalkan':
      return const Color(0xFFDC2626);
    default:
      return const Color(0xFF64748B);
  }
}
