import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../admin/admin_order.dart';
import '../models/seed_order.dart';
import '../services/account_service.dart';

/// Writes order requests to the Firestore `orders` collection, and reads back
/// the signed-in farmer's own orders for their profile, or the orders placed
/// with the signed-in dealer for their dashboard.
///
/// The admin web panel is what reads every order (see OrderAdminService);
/// here a signed-in farmer may only create an order (stamped with their own
/// id; nobody can order without an account) and read the ones stamped with
/// their own id, and a dealer may read and update the status of the orders
/// that carry their `dealerUid`. The Firestore rules enforce both.
class OrderRepository {
  // Public names (not `this._firestore`) so tests in another library can pass
  // fakes; the initializing-formal lint would force a private parameter name.
  OrderRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _firestore = firestore, // ignore: prefer_initializing_formals
        _auth = auth; // ignore: prefer_initializing_formals

  // Resolved lazily so screens — and tests — can supply fakes.
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _authInstance => _auth ?? FirebaseAuth.instance;

  /// Saves [order] as a new document. Completes once the server has accepted
  /// it; while the phone is offline the write waits in Firestore's local
  /// queue and is sent when the connection returns.
  ///
  /// Only a signed-in farmer can place an order: the order is stamped with
  /// their id, which the rules require and which lists it under "My orders"
  /// in their profile. With nobody signed in, or a dealer, this throws a
  /// [StateError] and nothing is written. (The cart and checkout ask for the
  /// login long before this; it is the last line of defence.)
  Future<void> save(SeedOrder order) async {
    final user = _authInstance.currentUser;
    if (user == null || CassiaAccounts.roleOf(user) != AccountRole.farmer) {
      throw StateError('Only a signed-in farmer can place an order.');
    }
    await _db.collection('orders').doc().set({
      ...order.toMap(),
      'uid': user.uid,
      'status': 'new',
      'channel': 'whatsapp',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// The signed-in farmer's own orders, newest first. Kept live so a status
  /// change made in the admin panel shows up without reopening the profile.
  ///
  /// Sorted on the device (not with `orderBy`) so the query needs no composite
  /// index — a farmer, or a dealer, only ever has a modest number of orders.
  Stream<List<AdminOrder>> watchForFarmer(String uid) =>
      _watchWhere('uid', uid);

  /// The orders farmers placed with the signed-in dealer, newest first, kept
  /// live so a new order shows up while the dealer has the app open.
  Stream<List<AdminOrder>> watchForDealer(String dealerUid) =>
      _watchWhere('dealerUid', dealerUid);

  /// A dealer marking one of their orders confirmed, delivered or cancelled.
  /// The rules let a dealer change only the status of an order that carries
  /// their own `dealerUid`.
  Future<void> setStatus(String id, OrderStatus status) {
    return _db.collection('orders').doc(id).update({
      'status': status.value,
      'statusUpdatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<AdminOrder>> _watchWhere(String field, String value) {
    return _db
        .collection('orders')
        .where(field, isEqualTo: value)
        .snapshots()
        .map((snap) {
      final orders = [
        for (final doc in snap.docs)
          AdminOrder.fromMap(
            doc.id,
            doc.data(),
            createdAt: _date(doc.data()['createdAt']),
          ),
      ]..sort((a, b) {
          final at = a.createdAt;
          final bt = b.createdAt;
          // Orders still waiting for the server's timestamp sort to the top.
          if (at == null) return bt == null ? 0 : -1;
          if (bt == null) return 1;
          return bt.compareTo(at);
        });
      return orders;
    });
  }

  static DateTime? _date(Object? value) =>
      value is Timestamp ? value.toDate() : null;
}
