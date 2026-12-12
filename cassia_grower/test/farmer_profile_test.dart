// Tests for the farmer profile feature's logic layer: linking orders to the
// signed-in farmer, reading their own orders back (filtered and newest-first),
// and saving profile edits. The UI (header menu, profile page) is driven
// against real Firebase by hand; these cover the parts where bugs would hide.

import 'package:cassia_grower/admin/admin_order.dart';
import 'package:cassia_grower/data/order_repository.dart';
import 'package:cassia_grower/models/cart_item.dart';
import 'package:cassia_grower/models/seed_order.dart';
import 'package:cassia_grower/services/account_exception.dart';
import 'package:cassia_grower/services/farmer_auth_service.dart';
import 'package:cassia_grower/services/order_service.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

/// A signed-in farmer. The app turns a mobile number into a synthetic e-mail;
/// the `@farmer.cassiaseed.app` suffix is what marks the account as a farmer.
MockFirebaseAuth _farmer({String uid = 'farmer-1'}) => MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: uid, email: '923001234567@farmer.cassiaseed.app'),
    );

MockFirebaseAuth _dealer() => MockFirebaseAuth(
      signedIn: true,
      mockUser:
          MockUser(uid: 'dealer-1', email: '923009999999@dealer.cassiaseed.app'),
    );

SeedOrder _order(String ref) => SeedOrder(
      ref: ref,
      customer: const CustomerDetails(name: 'Ali', phone: '0300', city: 'Hyd'),
      items: const [CartItem(productId: 'p1', name: 'Redo F1', quantity: 2)],
    );

Future<DocumentReference<Map<String, dynamic>>> _seedOrder(
  FakeFirebaseFirestore db, {
  required String uid,
  required String ref,
  String? dealerUid,
  DateTime? createdAt,
}) {
  return db.collection('orders').add({
    'uid': uid,
    'ref': ref,
    'dealerUid': ?dealerUid,
    if (dealerUid != null) 'dealer': {'uid': dealerUid, 'name': 'Shop'},
    'status': 'new',
    'customer': {'name': 'A', 'phone': '', 'city': ''},
    'items': [
      {'productId': 'p', 'name': 'X', 'quantity': 1},
    ],
    if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt),
  });
}

void main() {
  group('OrderRepository.save stamps the farmer', () {
    test('a signed-in farmer\'s id is written onto the order', () async {
      final db = FakeFirebaseFirestore();
      final repo = OrderRepository(firestore: db, auth: _farmer());

      await repo.save(_order('CS-1'));

      final docs = await db.collection('orders').get();
      expect(docs.docs, hasLength(1));
      final data = docs.docs.first.data();
      expect(data['uid'], 'farmer-1');
      expect(data['status'], 'new');
      expect(data['channel'], 'whatsapp');
    });

    test('nobody can place an order while signed out', () async {
      final db = FakeFirebaseFirestore();
      final repo = OrderRepository(firestore: db, auth: MockFirebaseAuth());

      await expectLater(repo.save(_order('CS-2')), throwsStateError);

      expect((await db.collection('orders').get()).docs, isEmpty);
    });

    test('a dealer is not treated as a farmer, so cannot order', () async {
      final db = FakeFirebaseFirestore();
      final repo = OrderRepository(firestore: db, auth: _dealer());

      await expectLater(repo.save(_order('CS-3')), throwsStateError);

      expect((await db.collection('orders').get()).docs, isEmpty);
    });

    test('the order service reports a signed-out order as failed', () async {
      final db = FakeFirebaseFirestore();
      final service = OrderService(
          orders: OrderRepository(firestore: db, auth: MockFirebaseAuth()));

      expect(await service.save(_order('CS-4')), SaveOutcome.failed);
      expect((await db.collection('orders').get()).docs, isEmpty);
    });
  });

  group('OrderRepository.watchForFarmer', () {
    test('returns only this farmer\'s orders, newest first', () async {
      final db = FakeFirebaseFirestore();
      await _seedOrder(db, uid: 'farmer-1', ref: 'CS-OLD',
          createdAt: DateTime(2026, 1, 1));
      await _seedOrder(db, uid: 'farmer-1', ref: 'CS-NEW',
          createdAt: DateTime(2026, 6, 1));
      await _seedOrder(db, uid: 'someone-else', ref: 'CS-OTHER',
          createdAt: DateTime(2026, 3, 1));

      final repo = OrderRepository(firestore: db, auth: _farmer());
      final list = await repo.watchForFarmer('farmer-1').first;

      expect(list.map((o) => o.order.ref), ['CS-NEW', 'CS-OLD']);
    });

    test('an order still waiting for its server timestamp sorts to the top',
        () async {
      final db = FakeFirebaseFirestore();
      await _seedOrder(db, uid: 'farmer-1', ref: 'CS-DATED',
          createdAt: DateTime(2026, 1, 1));
      await _seedOrder(db, uid: 'farmer-1', ref: 'CS-PENDING'); // no createdAt

      final repo = OrderRepository(firestore: db, auth: _farmer());
      final list = await repo.watchForFarmer('farmer-1').first;

      expect(list.first.order.ref, 'CS-PENDING');
    });

    test('no orders yields an empty list', () async {
      final db = FakeFirebaseFirestore();
      final repo = OrderRepository(firestore: db, auth: _farmer());

      final list = await repo.watchForFarmer('farmer-1').first;

      expect(list, isEmpty);
    });
  });

  group('OrderRepository and dealers', () {
    test('an order placed with a dealer is saved with the dealer\'s id',
        () async {
      final db = FakeFirebaseFirestore();
      final repo = OrderRepository(firestore: db, auth: _farmer());

      await repo.save(SeedOrder(
        ref: 'CS-D',
        customer: const CustomerDetails(name: 'Ali', phone: '0300', city: 'H'),
        items: const [CartItem(productId: 'p1', name: 'Redo F1')],
        dealer: const OrderDealer(uid: 'dealer-1', name: 'Hyd Seeds'),
      ));

      final data = (await db.collection('orders').get()).docs.single.data();
      expect(data['uid'], 'farmer-1');
      expect(data['dealerUid'], 'dealer-1');
      expect((data['dealer'] as Map)['name'], 'Hyd Seeds');
    });

    test('watchForDealer returns only that dealer\'s orders, newest first',
        () async {
      final db = FakeFirebaseFirestore();
      await _seedOrder(db, uid: 'f1', ref: 'CS-OLD', dealerUid: 'dealer-1',
          createdAt: DateTime(2026, 1, 1));
      await _seedOrder(db, uid: 'f2', ref: 'CS-NEW', dealerUid: 'dealer-1',
          createdAt: DateTime(2026, 6, 1));
      await _seedOrder(db, uid: 'f1', ref: 'CS-OTHER', dealerUid: 'dealer-2',
          createdAt: DateTime(2026, 3, 1));
      await _seedOrder(db, uid: 'f1', ref: 'CS-DIRECT',
          createdAt: DateTime(2026, 4, 1));

      final repo = OrderRepository(firestore: db, auth: _dealer());
      final list = await repo.watchForDealer('dealer-1').first;

      expect(list.map((o) => o.order.ref), ['CS-NEW', 'CS-OLD']);
      expect(list.every((o) => o.viaDealer), isTrue);
    });

    test('setStatus writes the new status and when it changed', () async {
      final db = FakeFirebaseFirestore();
      final doc = await _seedOrder(db, uid: 'f1', ref: 'CS-1',
          dealerUid: 'dealer-1');

      final repo = OrderRepository(firestore: db, auth: _dealer());
      await repo.setStatus(doc.id, OrderStatus.confirmed);

      final data = (await doc.get()).data()!;
      expect(data['status'], 'confirmed');
      expect(data.containsKey('statusUpdatedAt'), isTrue);
      // Nothing else about the order was touched.
      expect(data['ref'], 'CS-1');
      expect(data['dealerUid'], 'dealer-1');
    });
  });

  group('FarmerAuthService.updateProfile', () {
    test('saves the edited fields and keeps the phone (merge)', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('farmers').doc('farmer-1').set({
        'name': 'Old Name',
        'phone': '923001234567',
        'district': 'Old',
      });
      final service = FarmerAuthService(auth: _farmer(), firestore: db);

      await service.updateProfile(
        uid: 'farmer-1',
        name: 'New Name',
        district: 'Hyderabad',
        town: 'Tando Jam',
        village: 'Green Village',
        crops: ['Tomato', 'Chilli'],
      );

      final doc = await db.collection('farmers').doc('farmer-1').get();
      final data = doc.data()!;
      expect(data['name'], 'New Name');
      expect(data['district'], 'Hyderabad');
      expect(data['town'], 'Tando Jam');
      expect(data['village'], 'Green Village');
      expect(data['crops'], ['Tomato', 'Chilli']);
      // The phone was not part of the edit, so the merge preserved it.
      expect(data['phone'], '923001234567');
    });
  });

  group('FarmerAuthService.changePin', () {
    test('refuses when nobody is signed in', () async {
      final db = FakeFirebaseFirestore();
      final service =
          FarmerAuthService(auth: MockFirebaseAuth(), firestore: db);

      expect(
        () => service.changePin(currentPin: '111111', newPin: '222222'),
        throwsA(isA<AccountException>()),
      );
    });
  });
}
