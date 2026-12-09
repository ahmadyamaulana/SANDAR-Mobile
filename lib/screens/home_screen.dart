import 'package:flutter/material.dart';
import 'admin_screen.dart';
import 'buyer_screen.dart';
import 'seller_screen.dart';

class HomeScreen extends StatelessWidget {
  final Map<String, dynamic>? user;
  const HomeScreen({super.key, this.user});

  @override
  Widget build(BuildContext context) {
    switch ('${user?['role'] ?? 'buyer'}') {
      case 'admin':
        return AdminScreen(user: user);
      case 'seller':
        return SellerScreen(user: user);
      default:
        return BuyerScreen(user: user);
    }
  }
}