// Tests for FindDealerService.search — the logic behind "Find a Dealer".
//
// The screen must never be a dead end: dealers in the farmer's own district
// are suggested first ("near you"), and every other dealer is still offered
// below ("rest") so a farmer with no local dealer can reach out to anyone.
// These tests pin that split, the ordering, and the no-local-dealer fallback.

import 'package:cassia_grower/models/dealer_listing.dart';
import 'package:cassia_grower/services/find_dealer_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _seed(
  FakeFirebaseFirestore db, {
  required String uid,
  required String business,
  required String district,
  String town = '',
}) {
  return db.collection('dealer_directory').doc(uid).set({
    'businessName': business,
    'ownerName': 'owner-$uid',
    'phone': '92300$uid',
    'district': district,
    'town': town,
    'shopAddress': '',
    'products': '',
  });
}

List<String> _names(List<DealerListing> list) =>
    [for (final d in list) d.businessName];

void main() {
  group('FindDealerService.search', () {
    test('splits dealers into the farmer\'s district (near) and the rest',
        () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, uid: '1', business: 'Hyd Seeds', district: 'Hyderabad');
      await _seed(db, uid: '2', business: 'Badin Agro', district: 'Badin');
      final finder = FindDealerService(firestore: db);

      final res = await finder.search(district: 'Hyderabad');

      expect(_names(res.near), ['Hyd Seeds']);
      expect(_names(res.rest), ['Badin Agro']);
    });

    test('within the district, a same-town dealer is listed first', () async {
      final db = FakeFirebaseFirestore();
      await _seed(db,
          uid: '1',
          business: 'Zeta Seeds',
          district: 'Hyderabad',
          town: 'Qasimabad');
      await _seed(db,
          uid: '2',
          business: 'Alpha Seeds',
          district: 'Hyderabad',
          town: 'Tando Jam');
      final finder = FindDealerService(firestore: db);

      // Farmer is in Tando Jam, so Alpha (same town) outranks Zeta even though
      // Zeta would win on name order.
      final res = await finder.search(district: 'Hyderabad', town: 'Tando Jam');

      expect(_names(res.near), ['Alpha Seeds', 'Zeta Seeds']);
    });

    test('the rest are sorted by name', () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, uid: '1', business: 'Zebra', district: 'Badin');
      await _seed(db, uid: '2', business: 'Apple', district: 'Sanghar');
      await _seed(db, uid: '3', business: 'Mango', district: 'Thatta');
      final finder = FindDealerService(firestore: db);

      final res = await finder.search(district: 'Hyderabad');

      expect(res.near, isEmpty);
      expect(_names(res.rest), ['Apple', 'Mango', 'Zebra']);
    });

    test('no dealer in the district still returns every dealer as fallback',
        () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, uid: '1', business: 'Badin Agro', district: 'Badin');
      await _seed(db, uid: '2', business: 'Sanghar Seeds', district: 'Sanghar');
      final finder = FindDealerService(firestore: db);

      // The farmer's own district has no dealer — this is the case the old
      // screen dead-ended on.
      final res = await finder.search(district: 'Hyderabad', town: 'Tando Jam');

      expect(res.near, isEmpty);
      expect(_names(res.rest), ['Badin Agro', 'Sanghar Seeds']);
    });

    test('an empty directory yields two empty lists', () async {
      final db = FakeFirebaseFirestore();
      final finder = FindDealerService(firestore: db);

      final res = await finder.search(district: 'Hyderabad');

      expect(res.near, isEmpty);
      expect(res.rest, isEmpty);
    });

    test('onlyNearby is the one dealer in the district, else nothing',
        () async {
      // Checkout picks this dealer for the farmer without asking. With two
      // nearby (or none) it stays null, and the farmer chooses from the list.
      final db = FakeFirebaseFirestore();
      await _seed(db, uid: '1', business: 'Hyd Seeds', district: 'Hyderabad');
      await _seed(db, uid: '2', business: 'Badin Agro', district: 'Badin');
      await _seed(db, uid: '3', business: 'Badin Seeds', district: 'Badin');
      final finder = FindDealerService(firestore: db);

      final one = await finder.search(district: 'Hyderabad');
      expect(one.onlyNearby?.businessName, 'Hyd Seeds');
      expect(one.onlyNearby?.toOrderDealer().uid, '1');

      final two = await finder.search(district: 'Badin');
      expect(two.near, hasLength(2));
      expect(two.onlyNearby, isNull);

      final none = await finder.search(district: 'Thatta');
      expect(none.near, isEmpty);
      expect(none.onlyNearby, isNull);
    });

    test('a blank district puts everyone in the rest, no accidental matches',
        () async {
      final db = FakeFirebaseFirestore();
      await _seed(db, uid: '1', business: 'Badin Agro', district: 'Badin');
      await _seed(db, uid: '2', business: 'No District', district: '');
      final finder = FindDealerService(firestore: db);

      final res = await finder.search(district: '');

      expect(res.near, isEmpty);
      expect(_names(res.rest), ['Badin Agro', 'No District']);
    });
  });
}
