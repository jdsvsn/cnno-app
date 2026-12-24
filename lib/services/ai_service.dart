import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../config.dart';
import '../models/product.dart';

class Recommendation {
  const Recommendation({required this.product, required this.message, required this.fromAi});
  final Product product;
  final String message;

  /// False when the AI was unavailable and a simple rule was used (FR-AI-03).
  final bool fromAi;
}

class ChatMessage {
  const ChatMessage({required this.fromUser, required this.text});
  final bool fromUser;
  final String text;
}

/// Result of one Order Assistant question.
enum ReplyStatus {
  /// The AI answered from the CNNO menu and facts.
  answered,

  /// The AI was not confident, so the customer is told to contact CNNO (BR-09).
  notSure,

  /// The AI could not be reached or timed out. The app offers a retry (FR-AI-03).
  failed,
}

class AssistantReply {
  const AssistantReply(this.text, this.status);
  final String text;
  final ReplyStatus status;
}

/// Sends a system instruction and a conversation to Gemini and returns its
/// raw text. Replaced in tests.
typedef GenerateText = Future<String> Function(String systemInstruction, List<ChatMessage> contents);

/// Generative AI features (FR-AI-01 to FR-AI-04).
///
/// Gemini is called through Firebase AI Logic (Gemini Developer API), which
/// works on the free Spark plan. The Gemini API key is held by Firebase, never
/// in the app or the repository. Only flavour preferences, product names and
/// the customer's question are sent, never names, emails or phone numbers
/// (NFR-AI-04, PDPA 2010).
class AiService {
  AiService({FirebaseFirestore? db, FirebaseAuth? auth, GenerateText? generate})
      : _dbOverride = db,
        _authOverride = auth,
        _generate = generate; // ignore: prefer_initializing_formals

  final FirebaseFirestore? _dbOverride;
  final FirebaseAuth? _authOverride;
  final GenerateText? _generate;

  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  static const _timeout = Duration(seconds: 20);

  // ---------- FR-AI-01 Smart Recommendation ----------

  Future<Recommendation?> recommend({
    required List<Product> products,
    required List<String> favourites,
    required List<String> pastOrderedProductIds,
  }) async {
    final available = products.where((p) => p.available).toList();
    if (available.isEmpty) return null;
    try {
      await _checkQuota();
      final names = {for (final p in products) p.id: p.name};
      final past = pastOrderedProductIds.map((id) => names[id]).whereType<String>().toList();
      final raw = await _call(
        recommendationPrompt(available),
        [
          ChatMessage(
            fromUser: true,
            text: 'Favourite flavours: ${favourites.isEmpty ? 'none given' : favourites.join(', ')}. '
                'Past orders: ${past.isEmpty ? 'no past orders' : past.join(', ')}.',
          ),
        ],
      );
      final r = parseRecommendation(raw, available);
      if (r != null) return r;
    } catch (_) {
      // Fall through to the simple rule below (FR-AI-03).
    }
    return fallbackRecommendation(available, favourites, pastOrderedProductIds);
  }

  static String recommendationPrompt(List<Product> available) => '''
You recommend one CNNO product to a customer.
Pick exactly one product id from the AVAILABLE list. Prefer a flavour the customer has not ordered
before that suits their favourites. Write a short message (max 10 words) such as
"Love chocolate? You may enjoy Pistachio." Do not mention prices or discounts.

AVAILABLE:
${menuText(available)}

Reply as JSON: {"productId": string, "message": string}''';

  /// Accepts the AI's answer only if it names an available product.
  static Recommendation? parseRecommendation(String raw, List<Product> available) {
    final out = _decode(raw);
    if (out == null) return null;
    final id = out['productId'];
    final message = (out['message'] is String ? out['message'] as String : '').trim();
    final match = available.where((p) => p.id == id);
    if (match.isEmpty || message.isEmpty) return null;
    return Recommendation(
      product: match.first,
      message: message.length > 80 ? message.substring(0, 80) : message,
      fromAi: true,
    );
  }

  /// Rule used when the AI is unavailable: suggest an available single roll
  /// the customer has not ordered yet, preferring their favourite flavours.
  static Recommendation? fallbackRecommendation(
    List<Product> available,
    List<String> favourites,
    List<String> pastOrderedProductIds,
  ) {
    final singles = available.where((p) => p.category == ProductCategory.single).toList();
    final pool = singles.isEmpty ? available : singles;
    if (pool.isEmpty) return null;
    bool isFav(Product p) =>
        favourites.any((f) => p.name.toLowerCase().contains(f.toLowerCase()));
    final notTried = pool.where((p) => !pastOrderedProductIds.contains(p.id)).toList();
    final candidates = notTried.isEmpty ? pool : notTried;
    final pick = candidates.firstWhere(isFav, orElse: () => candidates.first);
    final flavour = pick.name.replaceAll(' Roll', '');
    return Recommendation(
      product: pick,
      message: 'Fancy something new? Try the $flavour.',
      fromAi: false,
    );
  }

  // ---------- FR-AI-02 Order Assistant ----------

  /// Answers come from the Firestore menu, never from model memory.
  Future<AssistantReply> ask(List<ChatMessage> history) async {
    final messages = history
        .where((m) => m.text.trim().isNotEmpty)
        .map((m) => ChatMessage(
              fromUser: m.fromUser,
              text: m.text.length > 500 ? m.text.substring(0, 500) : m.text,
            ))
        .toList();
    if (messages.isEmpty || !messages.last.fromUser) {
      return const AssistantReply(AppConfig.contactCnnoMessage, ReplyStatus.notSure);
    }
    final recent = messages.length > 10 ? messages.sublist(messages.length - 10) : messages;
    try {
      await _checkQuota();
      final menu = _menuOverride ?? await _loadMenu();
      final raw = await _call(assistantPrompt(menu), recent);
      return parseAssistantReply(raw);
    } on QuotaExceeded {
      return const AssistantReply(AppConfig.aiLimitMessage, ReplyStatus.notSure);
    } catch (_) {
      return const AssistantReply(AppConfig.assistantUnavailableMessage, ReplyStatus.failed);
    }
  }

  /// Menu used in tests instead of Firestore.
  List<Product>? _menuOverride;
  set menuForTests(List<Product> menu) => _menuOverride = menu;

  Future<List<Product>> _loadMenu() async {
    final snap = await _db.collection('products').get().timeout(_timeout);
    return snap.docs.map(Product.fromDoc).toList()..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  static String assistantPrompt(List<Product> menu) => '''
You are the CNNO Order Assistant inside the CNNO app.
Answer the customer's question in 1 to 3 short, friendly sentences in the language they used.
Use ONLY the menu and facts below. Never invent products, prices, discounts, opening hours,
delivery fees or promises. Do not ask for or repeat personal data.
If the answer is not in the menu or facts, or you are not sure, set "confident" to false.

MENU (from the CNNO database):
${menuText(menu)}
$businessRules
Reply as JSON: {"reply": string, "confident": boolean}''';

  /// Uses the AI's answer only when it says it is confident (BR-09).
  static AssistantReply parseAssistantReply(String raw) {
    final out = _decode(raw);
    final reply = (out?['reply'] is String ? out!['reply'] as String : '').trim();
    if (out == null || out['confident'] != true || reply.isEmpty) {
      return const AssistantReply(AppConfig.contactCnnoMessage, ReplyStatus.notSure);
    }
    return AssistantReply(reply.length > 800 ? reply.substring(0, 800) : reply, ReplyStatus.answered);
  }

  // ---------- FR-AI-04 AI User Feedback ----------

  /// Saves a thumbs up or down on an AI answer so CNNO can review it.
  Future<void> sendFeedback({
    required String feature,
    required String aiText,
    required bool helpful,
    String question = '',
  }) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return;
    await _db.collection('aiFeedback').add({
      'userId': uid,
      'feature': feature,
      'question': question.length > 500 ? question.substring(0, 500) : question,
      'aiText': aiText.length > 800 ? aiText.substring(0, 800) : aiText,
      'helpful': helpful,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  // ---------- shared ----------

  static String menuText(List<Product> products) => products.map((p) {
        final prices = p.variants
            .map((v) => p.variants.length > 1
                ? '${v.name} RM ${v.price.toStringAsFixed(2)}'
                : 'RM ${v.price.toStringAsFixed(2)}')
            .join(', ');
        final desc = [p.tagline, p.description].where((s) => s.isNotEmpty).join(' ');
        return '- ${p.name} [id: ${p.id}] (${p.available ? 'available' : 'SOLD OUT'}): $prices. $desc';
      }).join('\n');

  static const businessRules = '''
CNNO facts (only use these):
- CNNO sells handmade cinnamon rolls. Prices are in ringgit (RM).
- Customers order in the CNNO app: add rolls to the cart, go to checkout, choose Pickup or Delivery,
  and choose a preferred pre-order date and time. The earliest date is tomorrow.
- Delivery is booked by CNNO on Grab outside the app. The delivery fee is quoted separately by CNNO.
- Payment is made outside the app. CNNO sends payment details after the order is placed.
- After ordering, the customer gets an email receipt and can track the order status in the Orders tab.
- Order statuses: Pending, Being prepared, Ready for pickup (pickup) or Out for delivery (delivery), Completed.
''';

  static Map<String, dynamic>? _decode(String raw) {
    var s = raw.trim();
    // Models sometimes wrap JSON in a code fence.
    if (s.startsWith('```')) {
      s = s.replaceFirst(RegExp(r'^```[a-zA-Z]*\s*'), '').replaceFirst(RegExp(r'```\s*$'), '');
    }
    try {
      final v = jsonDecode(s);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<String> _call(String system, List<ChatMessage> contents) {
    final gen = _generate ?? _gemini;
    return gen(system, contents).timeout(_timeout);
  }

  static Future<String> _gemini(String system, List<ChatMessage> contents) async {
    final model = FirebaseAI.googleAI().generativeModel(
      model: AppConfig.aiModel,
      systemInstruction: Content.system(system),
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        temperature: 0.3,
        maxOutputTokens: 400,
      ),
    );
    final res = await model.generateContent([
      for (final m in contents) Content(m.fromUser ? 'user' : 'model', [TextPart(m.text)]),
    ]);
    return res.text ?? '';
  }

  /// Per-customer daily limit so one account cannot use up the free AI quota
  /// (NFR-AI-03). Firestore rules only let a user count up their own usage.
  Future<void> _checkQuota() async {
    if (_generate != null) return; // tests
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('not signed in');
    final now = DateTime.now().toUtc();
    final day =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final ref = _db.collection('aiUsage').doc('${uid}_$day');
    final count = await _db.runTransaction((tx) async {
      final s = await tx.get(ref);
      final n = (s.exists ? (s.data()!['count'] as num).toInt() : 0) + 1;
      tx.set(ref, {'uid': uid, 'day': day, 'count': n});
      return n;
    }).timeout(_timeout);
    if (count > AppConfig.maxDailyAiCalls) throw QuotaExceeded();
  }
}

class QuotaExceeded implements Exception {}
