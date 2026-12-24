import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/menu_seed.dart';
import '../models/product.dart';

/// FR-03, FR-04 (customer) and FR-11 (admin).
class ProductRepository {
  ProductRepository({FirebaseFirestore? db}) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('products');

  Stream<List<Product>> watchAll() => _col.snapshots().map((s) {
        final list = s.docs.map(Product.fromDoc).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        return list;
      });

  Future<void> setAvailable(String id, bool available) =>
      _col.doc(id).update({'available': available});

  Future<void> save(Product p) {
    final ref = p.id.isEmpty ? _col.doc() : _col.doc(p.id);
    return ref.set(p.toMap());
  }

  Future<void> delete(String id) => _col.doc(id).delete();

  /// Writes the agreed menu (admin only, allowed by security rules).
  Future<void> seedMenu() async {
    final batch = _db.batch();
    for (final p in cnnoMenu) {
      batch.set(_col.doc(p.id), p.toMap());
    }
    await batch.commit();
  }
}
