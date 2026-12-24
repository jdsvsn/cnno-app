import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../config.dart';
import '../models/order.dart';
import '../utils/format.dart';

class Receipt {
  const Receipt({required this.to, required this.toName, required this.subject, required this.text, required this.html});
  final String to;
  final String toName;
  final String subject;
  final String text;
  final String html;
}

/// FR-10 Email receipt, sent with EmailJS (free plan, no server needed).
///
/// The EmailJS template uses these variables: {{to_email}}, {{to_name}},
/// {{subject}}, {{order_number}}, {{receipt_text}} and {{{receipt_html}}}
/// (three braces so the HTML table is not escaped). See docs/FIREBASE_SETUP.md.
class ReceiptService {
  ReceiptService({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  static final _endpoint = Uri.parse('https://api.emailjs.com/api/v1.0/email/send');

  /// Builds the receipt: products, quantities, total and order details.
  static Receipt build(CnnoOrder o) {
    final date = DateFormat('d MMM yyyy').format(o.preferredDate);
    final method = o.fulfilment.label;
    final delivery = o.fulfilment == Fulfilment.delivery;
    final text = [
      'Hi ${o.customerName},',
      '',
      'Thank you for your order #${o.number} with CNNO.',
      '',
      for (final i in o.items) '${i.quantity} x ${i.name}  ${rm(i.lineTotal)}',
      'Total: ${rm(o.total)}',
      '',
      '$method on $date, ${o.preferredTime}',
      if (delivery) 'Address: ${o.address}',
      if (delivery) 'Delivery is booked by CNNO on Grab. The fee is quoted separately.',
      'Payment: ${o.paymentMethod} (outside the app). CNNO will send payment details.',
      '',
      AppConfig.brandText,
    ].join('\n');

    final rows = o.items
        .map((i) => '<tr><td>${_esc('${i.quantity} x ${i.name}')}</td>'
            '<td align="right">${rm(i.lineTotal)}</td></tr>')
        .join();
    final html = '<p>Hi ${_esc(o.customerName)},</p>'
        '<p>Thank you for your order <b>#${o.number}</b> with CNNO.</p>'
        '<table cellpadding="4">$rows'
        '<tr><td><b>Total</b></td><td align="right"><b>${rm(o.total)}</b></td></tr></table>'
        '<p>$method on ${_esc(date)}, ${_esc(o.preferredTime)}'
        '${delivery ? '<br>Address: ${_esc(o.address)}<br>Delivery is booked by CNNO on Grab. The fee is quoted separately.' : ''}</p>'
        '<p>Payment: ${_esc(o.paymentMethod)} (outside the app). CNNO will send payment details.</p>'
        '<p>${_esc(AppConfig.brandText)}</p>';

    return Receipt(
      to: o.customerEmail,
      toName: o.customerName,
      subject: 'CNNO receipt for order #${o.number}',
      text: text,
      html: html,
    );
  }

  /// Sends the receipt. Returns false if email is not set up or sending fails;
  /// the order itself is already saved either way.
  Future<bool> send(CnnoOrder order) async {
    if (!AppConfig.emailConfigured || order.customerEmail.isEmpty) return false;
    final r = build(order);
    try {
      final res = await _client
          .post(
            _endpoint,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'service_id': AppConfig.emailJsServiceId,
              'template_id': AppConfig.emailJsTemplateId,
              'user_id': AppConfig.emailJsPublicKey,
              'template_params': {
                'to_email': r.to,
                'to_name': r.toName,
                'subject': r.subject,
                'order_number': '${order.number}',
                'receipt_text': r.text,
                'receipt_html': r.html,
              },
            }),
          )
          .timeout(const Duration(seconds: 20));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
}
