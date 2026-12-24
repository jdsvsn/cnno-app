import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../services/notification_service.dart';
import '../../services/order_repository.dart';
import '../../state/cart.dart';
import '../../state/session.dart';
import '../../widgets/common.dart';
import 'assistant_screen.dart';
import 'cart_screen.dart';
import 'menu_screen.dart';
import 'orders_screen.dart';
import 'profile_screen.dart';

/// Customer bottom navigation: Menu, Cart, Orders, Assistant, Profile.
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});

  static void goToTab(BuildContext context, int index) =>
      context.findAncestorStateOfType<_CustomerShellState>()?.setTab(index);

  static const menu = 0, cart = 1, orders = 2, assistant = 3, profile = 4;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _index = 0;
  StreamSubscription<List<CnnoOrder>>? _ordersSub;
  Map<String, OrderStatus>? _known;

  void setTab(int i) => setState(() => _index = i);

  @override
  void initState() {
    super.initState();
    _watchOrderStatus();
  }

  /// FR-15: tell the customer when CNNO changes an order's status.
  Future<void> _watchOrderStatus() async {
    final notifications = context.read<NotificationService>();
    final orders = context.read<OrderRepository>();
    final uid = context.read<Session>().user!.uid;
    await notifications.init();
    if (!mounted) return;
    _ordersSub = orders.watchMyOrders(uid).listen((list) {
      final known = _known;
      _known = {for (final o in list) o.id: o.status};
      if (known == null) return; // first load: nothing changed yet
      for (final o in NotificationService.changedOrders(known, list)) {
        notifications.showStatus(o);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Order ${o.label} is now ${o.status.label}'),
            action: SnackBarAction(label: 'View', onPressed: () => setTab(CustomerShell.orders)),
          ));
        }
      }
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _ordersSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = context.watch<Cart>().count;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          MenuScreen(),
          CartScreen(),
          OrdersScreen(),
          AssistantScreen(),
          ProfileScreen(),
        ],
      ),
      bottomNavigationBar: CnnoBottomNav(
        labels: const ['Menu', 'Cart', 'Orders', 'Assistant', 'Profile'],
        index: _index,
        badges: {CustomerShell.cart: count},
        onTap: setTab,
      ),
    );
  }
}
