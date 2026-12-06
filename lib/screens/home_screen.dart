import 'package:flutter/material.dart';
import 'buyer_screen.dart';
import 'seller_screen.dart';

class HomeScreen extends StatelessWidget {
  final Map<String, dynamic>? user;
  const HomeScreen({super.key, this.user});

  @override
  Widget build(BuildContext context) {
    final role = '${user?['role'] ?? 'buyer'}';
    if (role == 'seller' || role == 'admin') {
      return SellerScreen(user: user);
    }
    return BuyerScreen(user: user);
  }
}
