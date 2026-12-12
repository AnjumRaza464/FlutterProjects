// Tests for recovering an account with Google: linking a Google account while
// signed in, and using it to set a new secret number / password when the old
// one is forgotten. Google's own account chooser cannot be driven from a test,
// so a fake gateway stands in for it; everything around it — who may link,
// which account a reset may open, what is cleaned up when it is the wrong
// one — is the real code. (On screen all of this is worded as "email".)

import 'package:cassia_grower/main.dart';
import 'package:cassia_grower/services/account_exception.dart';
import 'package:cassia_grower/services/account_service.dart';
import 'package:cassia_grower/services/dealer_auth_service.dart';
import 'package:cassia_grower/services/farmer_auth_service.dart';
import 'package:cassia_grower/services/google_recovery.dart';
import 'package:cassia_grower/state/app_settings.dart';
import 'package:cassia_grower/state/cart_controller.dart';
import 'package:cassia_grower/widgets/google_recovery_ui.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _farmerEmail = '923001234567@farmer.cassiaseed.app';
const _dealerEmail = '923009999999@dealer.cassiaseed.app';
const _gmail = 'ali@gmail.com';

UserInfo _provider(String id, String email) => UserInfo.fromJson({
      'providerId': id,
      'email': email,
      'uid': email,
      'isAnonymous': false,
      'isEmailVerified': true,
    });

/// A farmer or dealer account. [linked] adds the Google account to it, the
/// way a successful link does.
MockUser _account(String email, {bool linked = false, String uid = 'u1'}) =>
    MockUser(
      uid: uid,
      email: email,
      providerData: [
        _provider('password', email),
        if (linked) _provider('google.com', _gmail),
      ],
    );

/// The empty user Firebase creates when someone signs in with a Google
/// account that was never linked to anything.
MockUser _strayGoogleUser() => MockUser(
      uid: 'stray',
      email: _gmail,
      providerData: [_provider('google.com', _gmail)],
    );

/// Stands in for Google's account chooser.
class _FakeGoogle extends GoogleAuthGateway {
  _FakeGoogle({this.opens, this.isNewUser = false, this.error});

  /// The Firebase user that picking the Google account signs in.
  final MockUser? opens;
  final bool isNewUser;

  /// Thrown instead of completing, to play a failure or a cancel.
  final Object? error;

  int forgotten = 0;

  @override
  Future<void> link(User user) async {
    if (error != null) throw error!;
    user.providerData.add(_provider('google.com', _gmail));
  }

  @override
  Future<GoogleSignInOutcome> signIn(FirebaseAuth auth) async {
    if (error != null) throw error!;
    final mock = auth as MockFirebaseAuth;
    mock.mockUser = opens;
    await mock.signInWithCredential(null);
    return (user: mock.currentUser!, isNewUser: isNewUser);
  }

  @override
  Future<void> forget() async => forgotten++;
}

/// Puts [child] on a bare screen inside the real app shell, so it has the
/// app's colours and wording.
Future<void> _show(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(CassiaApp(
    settings: AppSettings(),
    cart: CartController(),
    home: Scaffold(body: Center(child: child)),
  ));
  await tester.pumpAndSettle();
}

Matcher _throwsAccount(AccountError error) => throwsA(
      isA<AccountException>().having((e) => e.error, 'error', error),
    );

void main() {
  group('CassiaAccounts.roleOf', () {
    test('a linked Google account does not change the role', () {
      expect(CassiaAccounts.roleOf(_account(_farmerEmail, linked: true)),
          AccountRole.farmer);
      expect(CassiaAccounts.roleOf(_account(_dealerEmail, linked: true)),
          AccountRole.dealer);
    });

    test('the role survives Firebase reporting the Google e-mail first', () {
      // The account's headline e-mail is the Google one, but the
      // mobile-number sign-in is still among its providers.
      final user = MockUser(
        uid: 'u1',
        email: _gmail,
        providerData: [
          _provider('google.com', _gmail),
          _provider('password', _farmerEmail),
        ],
      );
      expect(CassiaAccounts.roleOf(user), AccountRole.farmer);
    });

    test('a Google-only user has no role', () {
      expect(CassiaAccounts.roleOf(_strayGoogleUser()), AccountRole.none);
    });
  });

  group('Linking a Google account', () {
    test('a signed-in farmer links one and sees which', () async {
      final auth =
          MockFirebaseAuth(signedIn: true, mockUser: _account(_farmerEmail));
      final google = _FakeGoogle();
      final recovery = GoogleRecovery(
          role: AccountRole.farmer, auth: auth, gateway: google);

      expect(recovery.canLink, isTrue);
      expect(recovery.isLinked, isFalse);

      await recovery.link();

      expect(recovery.isLinked, isTrue);
      expect(recovery.linkedEmail, _gmail);
      expect(recovery.canLink, isFalse);
      // The device does not keep the Google account "remembered".
      expect(google.forgotten, 1);
    });

    test('nothing to link when nobody is signed in', () async {
      final recovery = GoogleRecovery(
          role: AccountRole.farmer,
          auth: MockFirebaseAuth(),
          gateway: _FakeGoogle());

      expect(recovery.canLink, isFalse);
      expect(recovery.link(), _throwsAccount(AccountError.other));
    });

    test('a dealer cannot link through the farmer side', () async {
      final auth =
          MockFirebaseAuth(signedIn: true, mockUser: _account(_dealerEmail));
      final recovery = GoogleRecovery(
          role: AccountRole.farmer, auth: auth, gateway: _FakeGoogle());

      expect(recovery.canLink, isFalse);
      expect(recovery.link(), _throwsAccount(AccountError.other));
    });

    test('a Google account that recovers another account is refused',
        () async {
      final auth =
          MockFirebaseAuth(signedIn: true, mockUser: _account(_farmerEmail));
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(
            error: FirebaseAuthException(code: 'credential-already-in-use')),
      );

      await expectLater(
          recovery.link(), _throwsAccount(AccountError.googleInUse));
      expect(recovery.isLinked, isFalse);
    });

    test('closing the chooser is reported as a cancel, not a failure',
        () async {
      final auth =
          MockFirebaseAuth(signedIn: true, mockUser: _account(_farmerEmail));
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(
            error: FirebaseAuthException(code: 'popup-closed-by-user')),
      );

      await expectLater(
          recovery.link(), _throwsAccount(AccountError.cancelled));
    });
  });

  group('Resetting with Google', () {
    test('the linked Google account opens the farmer account', () async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(opens: _account(_farmerEmail, linked: true)),
      );

      await recovery.signInToReset();

      expect(auth.currentUser, isNotNull);
      expect(CassiaAccounts.roleOf(auth.currentUser), AccountRole.farmer);
      // …and a new secret number can be set without the old one.
      await recovery.setNewSecret('654321');
    });

    test('a Google account that was never linked is turned away', () async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(opens: _strayGoogleUser(), isNewUser: true),
      );

      await expectLater(recovery.signInToReset(),
          _throwsAccount(AccountError.noLinkedAccount));
      // Nobody is left signed in as the empty Google user.
      expect(auth.currentUser, isNull);
    });

    test('a Google account linked to a dealer cannot reset a farmer',
        () async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(opens: _account(_dealerEmail, linked: true)),
      );

      await expectLater(recovery.signInToReset(),
          _throwsAccount(AccountError.noLinkedAccount));
      expect(auth.currentUser, isNull);
    });

    test('a new secret cannot be set before the Google step', () async {
      final recovery = GoogleRecovery(
          role: AccountRole.farmer,
          auth: MockFirebaseAuth(),
          gateway: _FakeGoogle());

      expect(recovery.setNewSecret('654321'),
          _throwsAccount(AccountError.other));
    });

    test('backing out half-way signs the person out again', () async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.dealer,
        auth: auth,
        gateway: _FakeGoogle(opens: _account(_dealerEmail, linked: true)),
      );

      await recovery.signInToReset();
      expect(auth.currentUser, isNotNull);

      await recovery.abandonReset();
      expect(auth.currentUser, isNull);
    });

    test('no internet is reported as such', () async {
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: MockFirebaseAuth(),
        gateway: _FakeGoogle(
            error: FirebaseAuthException(code: 'network-request-failed')),
      );

      await expectLater(
          recovery.signInToReset(), _throwsAccount(AccountError.network));
    });
  });

  group('The auth services expose recovery for their own role', () {
    test('farmer service recovers farmers, dealer service dealers', () {
      final db = FakeFirebaseFirestore();
      final farmers = FarmerAuthService(
          auth: MockFirebaseAuth(), firestore: db, google: _FakeGoogle());
      final dealers = DealerAuthService(
          auth: MockFirebaseAuth(), firestore: db, google: _FakeGoogle());

      expect(farmers.recovery.role, AccountRole.farmer);
      expect(dealers.recovery.role, AccountRole.dealer);
    });
  });

  group('Recovery screens', () {
    testWidgets('the account card links an email and then shows which',
        (tester) async {
      final auth =
          MockFirebaseAuth(signedIn: true, mockUser: _account(_farmerEmail));
      final recovery = GoogleRecovery(
          role: AccountRole.farmer, auth: auth, gateway: _FakeGoogle());

      await _show(tester,
          GoogleRecoveryCard(recovery: recovery, kind: SecretKind.pin));
      expect(find.text('Link your email'), findsOneWidget);
      expect(find.text(_gmail), findsNothing);

      await tester.tap(find.text('Link your email'));
      await tester.pumpAndSettle();

      expect(find.text('Link your email'), findsNothing);
      expect(find.text(_gmail), findsOneWidget);
    });

    testWidgets('the account card explains an email already in use',
        (tester) async {
      final auth =
          MockFirebaseAuth(signedIn: true, mockUser: _account(_dealerEmail));
      final recovery = GoogleRecovery(
        role: AccountRole.dealer,
        auth: auth,
        gateway: _FakeGoogle(
            error: FirebaseAuthException(code: 'credential-already-in-use')),
      );

      await _show(tester,
          GoogleRecoveryCard(recovery: recovery, kind: SecretKind.password));
      await tester.tap(find.text('Link your email'));
      await tester.pumpAndSettle();

      expect(find.textContaining('already linked to another account'),
          findsOneWidget);
      // Still offered, so they can pick a different one.
      expect(find.text('Link your email'), findsOneWidget);
    });

    testWidgets('a farmer who forgot their secret number sets a new one',
        (tester) async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(opens: _account(_farmerEmail, linked: true)),
      );

      await _show(
          tester, ForgotSecretLink(recovery: recovery, kind: SecretKind.pin));
      await tester.tap(find.text('Forgot secret number?'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reset with email'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a new secret number'), findsOneWidget);

      // Two different numbers are caught before anything is saved.
      await tester.enterText(find.byType(EditableText).at(0), '123456');
      await tester.enterText(find.byType(EditableText).at(1), '123450');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('The secret numbers do not match.'), findsOneWidget);

      await tester.enterText(find.byType(EditableText).at(1), '123456');
      await tester.tap(find.text('Save changes'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Secret number changed.'), findsOneWidget);
      await tester.pumpAndSettle();
      // The sheet is gone and the farmer is signed in to their account.
      expect(find.text('Choose a new secret number'), findsNothing);
      expect(CassiaAccounts.roleOf(auth.currentUser), AccountRole.farmer);
    });

    testWidgets('a dealer password must still be 8 characters', (tester) async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.dealer,
        auth: auth,
        gateway: _FakeGoogle(opens: _account(_dealerEmail, linked: true)),
      );

      await _show(tester,
          ForgotSecretLink(recovery: recovery, kind: SecretKind.password));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset with email'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a new password'), findsOneWidget);

      await tester.enterText(find.byType(EditableText).at(0), 'short');
      await tester.enterText(find.byType(EditableText).at(1), 'short');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(find.text('The password must be at least 8 characters.'),
          findsOneWidget);
    });

    testWidgets('cancelling half-way through a reset signs out again',
        (tester) async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(opens: _account(_farmerEmail, linked: true)),
      );

      await _show(
          tester, ForgotSecretLink(recovery: recovery, kind: SecretKind.pin));
      await tester.tap(find.text('Forgot secret number?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset with email'));
      await tester.pumpAndSettle();
      expect(auth.currentUser, isNotNull);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(auth.currentUser, isNull);
    });

    testWidgets('an email that was never linked is turned away with a reason',
        (tester) async {
      final auth = MockFirebaseAuth();
      final recovery = GoogleRecovery(
        role: AccountRole.farmer,
        auth: auth,
        gateway: _FakeGoogle(opens: _strayGoogleUser(), isNewUser: true),
      );

      await _show(
          tester, ForgotSecretLink(recovery: recovery, kind: SecretKind.pin));
      await tester.tap(find.text('Forgot secret number?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset with email'));
      await tester.pumpAndSettle();

      expect(find.textContaining('No account is linked to this email'),
          findsOneWidget);
      // Still on the first step, and nobody is signed in.
      expect(find.text('Reset with email'), findsOneWidget);
      expect(auth.currentUser, isNull);
    });

    testWidgets('after sign-in the link offer shows only when not linked',
        (tester) async {
      final unlinked = GoogleRecovery(
        role: AccountRole.farmer,
        auth:
            MockFirebaseAuth(signedIn: true, mockUser: _account(_farmerEmail)),
        gateway: _FakeGoogle(),
      );
      final linked = GoogleRecovery(
        role: AccountRole.farmer,
        auth: MockFirebaseAuth(
            signedIn: true, mockUser: _account(_farmerEmail, linked: true)),
        gateway: _FakeGoogle(),
      );

      await _show(tester, const SizedBox());
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));

      offerGoogleLink(navigator, linked, kind: SecretKind.pin);
      await tester.pumpAndSettle();
      expect(find.text('Protect your account'), findsNothing);

      offerGoogleLink(navigator, unlinked, kind: SecretKind.pin);
      await tester.pumpAndSettle();
      expect(find.text('Protect your account'), findsOneWidget);

      // "Later" just closes it; nothing is linked.
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Protect your account'), findsNothing);
      expect(unlinked.isLinked, isFalse);
    });
  });
}
