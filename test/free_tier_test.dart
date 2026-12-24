import 'package:cnno_app/config.dart';
import 'package:cnno_app/data/menu_seed.dart';
import 'package:cnno_app/models/order.dart';
import 'package:cnno_app/services/ai_service.dart';
import 'package:cnno_app/services/notification_service.dart';
import 'package:cnno_app/services/receipt_service.dart';
import 'package:flutter_test/flutter_test.dart';

CnnoOrder order({
  String id = 'a',
  OrderStatus status = OrderStatus.pending,
  Fulfilment fulfilment = Fulfilment.pickup,
  String name = 'Aina',
}) =>
    CnnoOrder(
      id: id,
      number: 1001,
      userId: 'u1',
      customerName: name,
      customerEmail: 'aina@example.com',
      items: const [
        OrderLine(productId: 'og-cinnamon', name: 'OG Cinnamon Roll', unitPrice: 8, quantity: 2),
        OrderLine(productId: 'chocolate', name: 'Chocolate Roll', unitPrice: 10, quantity: 1),
      ],
      total: 26,
      fulfilment: fulfilment,
      preferredDate: DateTime(2026, 12, 28),
      preferredTime: '10:00 AM',
      phone: '0123456789',
      address: fulfilment == Fulfilment.delivery ? 'Jalan Uni, Kota Samarahan' : '',
      paymentMethod: 'Cash',
      status: status,
      createdAt: DateTime(2026, 12, 24),
    );

void main() {
  group('Order Assistant replies (FR-AI-02, BR-09)', () {
    test('uses a confident answer', () {
      final r = AiService.parseAssistantReply('{"reply": "The OG roll is RM 8.00.", "confident": true}');
      expect(r.status, ReplyStatus.answered);
      expect(r.text, 'The OG roll is RM 8.00.');
    });

    test('accepts JSON wrapped in a code fence', () {
      final r = AiService.parseAssistantReply('```json\n{"reply": "Yes!", "confident": true}\n```');
      expect(r.status, ReplyStatus.answered);
    });

    test('not confident means contact CNNO', () {
      final r = AiService.parseAssistantReply('{"reply": "Maybe 9am?", "confident": false}');
      expect(r.status, ReplyStatus.notSure);
      expect(r.text, AppConfig.contactCnnoMessage);
    });

    test('broken output means contact CNNO', () {
      expect(AiService.parseAssistantReply('sorry').status, ReplyStatus.notSure);
      expect(AiService.parseAssistantReply('{"confident": true}').status, ReplyStatus.notSure);
    });

    test('the prompt carries the Firestore menu and prices', () {
      final p = AiService.assistantPrompt(cnnoMenu);
      expect(p, contains('OG Cinnamon'));
      expect(p, contains('RM 8.00'));
      expect(p, isNot(contains('Gula Apong')));
    });

    test('ask() answers from the AI when it works', () async {
      final ai = AiService(generate: (_, _) async => '{"reply": "Pistachio is RM 11.00.", "confident": true}')
        ..menuForTests = cnnoMenu;
      final r = await ai.ask(const [ChatMessage(fromUser: true, text: 'Pistachio price?')]);
      expect(r.status, ReplyStatus.answered);
    });

    test('ask() reports a failure so the app can offer a retry (FR-AI-03)', () async {
      final ai = AiService(generate: (_, _) async => throw Exception('offline'))..menuForTests = cnnoMenu;
      final r = await ai.ask(const [ChatMessage(fromUser: true, text: 'Hi')]);
      expect(r.status, ReplyStatus.failed);
      expect(r.text, AppConfig.assistantUnavailableMessage);
    });

    test('ask() sends only the conversation, ending with the question', () async {
      List<ChatMessage>? sent;
      final ai = AiService(generate: (_, c) async {
        sent = c;
        return '{"reply": "ok", "confident": true}';
      })
        ..menuForTests = cnnoMenu;
      await ai.ask([for (var i = 0; i < 15; i++) ChatMessage(fromUser: i.isEven, text: 'm$i')]);
      expect(sent!.length, 10);
      expect(sent!.last.fromUser, isTrue);
    });
  });

  group('Smart Recommendation (FR-AI-01)', () {
    final available = cnnoMenu.where((p) => p.available).toList();

    test('accepts an available product', () {
      final r = AiService.parseRecommendation(
          '{"productId": "pistachio", "message": "Love nuts? Try Pistachio."}', available);
      expect(r!.product.id, 'pistachio');
      expect(r.fromAi, isTrue);
    });

    test('rejects a product that is not on the menu', () {
      expect(AiService.parseRecommendation('{"productId": "gula-apong", "message": "Try it"}', available),
          isNull);
    });

    test('falls back to the simple rule when the AI fails (FR-AI-03)', () async {
      final ai = AiService(generate: (_, _) async => throw Exception('offline'));
      final r = await ai.recommend(products: cnnoMenu, favourites: const [], pastOrderedProductIds: const []);
      expect(r, isNotNull);
      expect(r!.fromAi, isFalse);
    });
  });

  group('Email receipt (FR-10)', () {
    test('lists products, quantities, total and details', () {
      final r = ReceiptService.build(order());
      expect(r.to, 'aina@example.com');
      expect(r.subject, contains('#1001'));
      expect(r.text, contains('2 x OG Cinnamon Roll  RM 16.00'));
      expect(r.text, contains('1 x Chocolate Roll  RM 10.00'));
      expect(r.text, contains('Total: RM 26.00'));
      expect(r.text, contains('Pickup on 28 Dec 2026, 10:00 AM'));
      expect(r.text, contains('Payment: Cash'));
    });

    test('delivery receipts include the address and the Grab note', () {
      final r = ReceiptService.build(order(fulfilment: Fulfilment.delivery));
      expect(r.text, contains('Address: Jalan Uni'));
      expect(r.text, contains('Grab'));
    });

    test('HTML escapes customer text', () {
      final r = ReceiptService.build(order(name: '<b>Aina</b>'));
      expect(r.html, contains('&lt;b&gt;Aina'));
      expect(r.html, isNot(contains('<b>Aina')));
    });
  });

  group('Order status notification (FR-15)', () {
    test('reports only orders whose status changed', () {
      final known = {'a': OrderStatus.pending, 'b': OrderStatus.preparing};
      final changed = NotificationService.changedOrders(known, [
        order(id: 'a', status: OrderStatus.preparing),
        order(id: 'b', status: OrderStatus.preparing),
        order(id: 'c', status: OrderStatus.pending),
      ]);
      expect(changed.map((o) => o.id), ['a']);
    });

    test('every status has a message', () {
      for (final s in OrderStatus.values) {
        expect(NotificationService.statusMessage(order(status: s)), isNotEmpty);
      }
    });
  });
}
