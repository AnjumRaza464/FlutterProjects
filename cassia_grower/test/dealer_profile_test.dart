// Tests for the dealer profile additions. The dashboard UI (details card,
// edit form, change-password sheet) is driven against real Firebase by hand;
// this covers the pieces with branching logic — the change-password guard and
// what "Edit profile" may and may not write.

import 'package:cassia_grower/services/account_exception.dart';
import 'package:cassia_grower/services/dealer_auth_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

MockFirebaseAuth _dealer() => MockFirebaseAuth(
      signedIn: true,
      mockUser:
          MockUser(uid: 'dealer-1', email: '923009999999@dealer.cassiaseed.app'),
    );

const _account = {
  'ownerName': 'Old Owner',
  'phone': '923009999999',
  'businessName': 'Old Shop',
  'city': 'Old Town',
  'district': 'Old',
  'shopAddress': '',
  'products': 'Chilli',
  'notes': '',
  'status': 'approved',
  'tier': 'Gold',
  'outstandingBalance': 12500,
  'totalPurchases': 90000,
  'awards': ['Top seller'],
};

void main() {
  group('DealerAuthService.updateProfile', () {
    test('saves the application details and leaves the ledger alone',
        () async {
      final db = FakeFirebaseFirestore();
      await db.collection('dealers').doc('dealer-1').set(_account);
      final service = DealerAuthService(auth: _dealer(), firestore: db);

      await service.updateProfile(
        uid: 'dealer-1',
        ownerName: 'New Owner',
        businessName: 'New Shop',
        city: 'Tando Jam',
        district: 'Hyderabad',
        shopAddress: 'Main bazaar',
        products: 'Chilli, Cotton',
        notes: 'Open till 8pm',
        approved: true,
      );

      final data =
          (await db.collection('dealers').doc('dealer-1').get()).data()!;
      expect(data['ownerName'], 'New Owner');
      expect(data['businessName'], 'New Shop');
      expect(data['city'], 'Tando Jam');
      expect(data['district'], 'Hyderabad');
      expect(data['shopAddress'], 'Main bazaar');
      expect(data['products'], 'Chilli, Cotton');
      expect(data['notes'], 'Open till 8pm');
      // The login number and everything the company sets are untouched.
      expect(data['phone'], '923009999999');
      expect(data['status'], 'approved');
      expect(data['tier'], 'Gold');
      expect(data['outstandingBalance'], 12500);
      expect(data['totalPurchases'], 90000);
      expect(data['awards'], ['Top seller']);
    });

    test('refreshes an approved dealer\'s public listing', () async {
      final db = FakeFirebaseFirestore();
      await db.collection('dealers').doc('dealer-1').set(_account);
      await db.collection('dealer_directory').doc('dealer-1').set({
        'businessName': 'Old Shop',
        'ownerName': 'Old Owner',
        'phone': '923009999999',
        'district': 'Old',
        'town': 'Old Town',
        'shopAddress': '',
        'products': 'Chilli',
      });
      final service = DealerAuthService(auth: _dealer(), firestore: db);

      await service.updateProfile(
        uid: 'dealer-1',
        ownerName: 'New Owner',
        businessName: 'New Shop',
        city: 'Tando Jam',
        district: 'Hyderabad',
        shopAddress: 'Main bazaar',
        products: 'Chilli, Cotton',
        notes: '',
        approved: true,
      );

      final listing =
          (await db.collection('dealer_directory').doc('dealer-1').get())
              .data()!;
      expect(listing['businessName'], 'New Shop');
      expect(listing['ownerName'], 'New Owner');
      expect(listing['district'], 'Hyderabad');
      expect(listing['town'], 'Tando Jam');
      expect(listing['shopAddress'], 'Main bazaar');
      expect(listing['products'], 'Chilli, Cotton');
      expect(listing['phone'], '923009999999');
      // Notes are private to the application; they never reach the listing.
      expect(listing.containsKey('notes'), isFalse);
    });

    test('never creates a listing for a dealer who has none', () async {
      final db = FakeFirebaseFirestore();
      await db
          .collection('dealers')
          .doc('dealer-1')
          .set({..._account, 'status': 'pending'});
      final service = DealerAuthService(auth: _dealer(), firestore: db);

      // Pending: not listed, so nothing to mirror.
      await service.updateProfile(
        uid: 'dealer-1',
        ownerName: 'New Owner',
        businessName: 'New Shop',
        city: 'Tando Jam',
        district: 'Hyderabad',
        shopAddress: '',
        products: '',
        notes: '',
      );
      // Approved but never relisted (approved before the directory existed):
      // the save still goes through and still creates no listing.
      await service.updateProfile(
        uid: 'dealer-1',
        ownerName: 'New Owner',
        businessName: 'New Shop',
        city: 'Tando Jam',
        district: 'Hyderabad',
        shopAddress: '',
        products: '',
        notes: '',
        approved: true,
      );

      final listing =
          await db.collection('dealer_directory').doc('dealer-1').get();
      expect(listing.exists, isFalse);
      final data =
          (await db.collection('dealers').doc('dealer-1').get()).data()!;
      expect(data['businessName'], 'New Shop');
    });
  });

  group('DealerAuthService.changePassword', () {
    test('refuses when nobody is signed in', () async {
      final service = DealerAuthService(
        auth: MockFirebaseAuth(),
        firestore: FakeFirebaseFirestore(),
      );

      expect(
        () => service.changePassword(
          currentPassword: 'oldpass12',
          newPassword: 'newpass12',
        ),
        throwsA(isA<AccountException>()),
      );
    });
  });
}
