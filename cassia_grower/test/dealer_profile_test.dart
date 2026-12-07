// Tests for the dealer profile additions. The dashboard UI (details card,
// change-password sheet) is driven against real Firebase by hand; this covers
// the one piece with branching logic — the change-password guard.

import 'package:cassia_grower/services/account_exception.dart';
import 'package:cassia_grower/services/dealer_auth_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
