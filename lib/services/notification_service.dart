import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/order.dart';

/// FR-15 Order status notification.
///
/// On the free Spark plan there is no server to send push messages, so the
/// app watches the customer's orders in Firestore and shows a phone
/// notification when the admin changes a status. This works while the app is
/// open or in the background (not after it has been closed fully).
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static bool get _supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (!_supported || _ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {
      // Notifications are a "Could" feature: the app works without them.
    }
  }

  Future<void> showStatus(CnnoOrder o) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: o.number,
        title: 'Order ${o.label}: ${o.status.label}',
        body: statusMessage(o),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'order_status',
            'Order status',
            channelDescription: 'Updates when CNNO changes the status of your order',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
      );
    } catch (_) {}
  }

  /// Text shown to the customer for each status.
  static String statusMessage(CnnoOrder o) => switch (o.status) {
        OrderStatus.pending => 'CNNO has received your order.',
        OrderStatus.preparing => 'CNNO is preparing your order.',
        OrderStatus.ready => 'Your order is ready for pickup.',
        OrderStatus.outForDelivery => 'Your order is on its way.',
        OrderStatus.completed => 'Your order is completed. Thank you!',
      };

  /// Orders whose status differs from the last known one. Orders seen for
  /// the first time are not reported (they are new, not changed).
  static List<CnnoOrder> changedOrders(Map<String, OrderStatus> known, List<CnnoOrder> current) => [
        for (final o in current)
          if (known.containsKey(o.id) && known[o.id] != o.status) o,
      ];
}
