import 'package:flutter/material.dart';

/// Compatibility screen retained for old navigation references.
/// Staff are now local records and never require a login or password.
class FloorCashierAccountsPage extends StatelessWidget {
  const FloorCashierAccountsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Staff Access')),
    body: const Padding(
      padding: EdgeInsets.all(20),
      child: Card(
        child: Padding(
          padding: EdgeInsets.all(18),
          child: Text(
            'Dogar POS ab single Owner mode mein chalta hai. Cashier, Kitchen aur Order Taker ke liye alag login ya password nahi chahiye. Staff ke naam aur Order Taker table assignments, Staff & Roles aur Floor Order Takers sections mein manage karein.',
            style: TextStyle(fontSize: 15, height: 1.5),
          ),
        ),
      ),
    ),
  );
}
