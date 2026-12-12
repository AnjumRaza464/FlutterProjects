import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import 'account_exception.dart';
import 'account_service.dart';

/// What the Google step of a reset hands back: the Firebase user it signed in,
/// and whether Firebase had to create that user just now (which means the
/// Google account was not linked to anything).
typedef GoogleSignInOutcome = ({User user, bool isNewUser});

/// Talks to Google. Kept apart from [GoogleRecovery] so tests can replace it:
/// the real one opens Google's own account chooser, which a test cannot drive.
///
/// On the web Firebase shows Google's popup itself. On a phone the
/// `google_sign_in` plugin shows the accounts already on the device and hands
/// back a token, which is then given to Firebase.
class GoogleAuthGateway {
  const GoogleAuthGateway();

  static Future<void>? _ready;

  /// Adds the Google account the person picks to [user] as a second way in.
  Future<void> link(User user) async {
    if (kIsWeb) {
      await user.linkWithPopup(_webProvider());
    } else {
      await user.linkWithCredential(await _pickOnDevice());
    }
  }

  /// Signs in to Firebase with the Google account the person picks.
  Future<GoogleSignInOutcome> signIn(FirebaseAuth auth) async {
    final result = kIsWeb
        ? await auth.signInWithPopup(_webProvider())
        : await auth.signInWithCredential(await _pickOnDevice());
    return (
      user: result.user!,
      isNewUser: result.additionalUserInfo?.isNewUser ?? false,
    );
  }

  /// Forgets the Google account chosen on this device, so the next attempt
  /// shows the chooser again instead of silently reusing a wrong pick.
  Future<void> forget() async {
    if (kIsWeb) return;
    try {
      await _ensureReady();
      await GoogleSignIn.instance.signOut();
    } catch (_) {
      // Nothing to forget, or Google is not set up — either way, nothing to do.
    }
  }

  GoogleAuthProvider _webProvider() =>
      // Always ask which account, even when the browser is signed in to one.
      GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});

  /// The plugin must be initialised exactly once before use. A failed attempt
  /// is not kept, so a later tap can try again.
  Future<void> _ensureReady() => _ready ??= _initialise();

  static Future<void> _initialise() async {
    try {
      await GoogleSignIn.instance.initialize();
    } catch (_) {
      _ready = null;
      rethrow;
    }
  }

  Future<AuthCredential> _pickOnDevice() async {
    await _ensureReady();
    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AccountException(AccountError.other);
    }
    return GoogleAuthProvider.credential(idToken: idToken);
  }
}

/// Lets a farmer or dealer recover their account with a Google account.
///
/// The mobile-number sign-in has no real e-mail behind it, so Firebase's
/// "reset by e-mail" cannot reach anyone. Instead the person links their
/// Google account once, while signed in. If they later forget their secret
/// number / password, signing in with that Google account opens the very same
/// Cassia account, and a fresh sign-in is all Firebase asks for before a new
/// secret can be set — no old one needed, no SMS, no admin, and no server
/// code (so it runs on Firebase's free plan).
///
/// One instance serves one [role]: a farmer's Google account must not open a
/// dealer's reset, and the other way round.
class GoogleRecovery {
  GoogleRecovery({
    required this.role,
    FirebaseAuth? auth,
    GoogleAuthGateway? gateway,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _gateway = gateway ?? const GoogleAuthGateway();

  final AccountRole role;
  final FirebaseAuth _auth;
  final GoogleAuthGateway _gateway;

  static const _googleProvider = 'google.com';

  /// The signed-in account, if it is one of this [role].
  User? get _account {
    final user = _auth.currentUser;
    return CassiaAccounts.roleOf(user) == role ? user : null;
  }

  /// Whether the signed-in account has a Google account linked.
  bool get isLinked => linkedEmail != null;

  /// Whether there is an account of this [role] signed in that has no Google
  /// account yet — that is, whether offering to link one makes sense.
  bool get canLink => _account != null && !isLinked;

  /// The Google e-mail linked to the signed-in account, or null if none is.
  /// (An empty string if it is linked but Google gave no address.)
  String? get linkedEmail {
    final user = _account;
    if (user == null) return null;
    for (final info in user.providerData) {
      if (info.providerId == _googleProvider) return info.email ?? '';
    }
    return null;
  }

  /// Links the Google account the person picks to the signed-in account.
  ///
  /// Throws [AccountError.cancelled] if they back out, and
  /// [AccountError.googleInUse] if that Google account already recovers a
  /// different Cassia account.
  Future<void> link() async {
    final user = _account;
    if (user == null) throw const AccountException(AccountError.other);
    if (isLinked) return;
    try {
      await _gateway.link(user);
    } on AccountException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'provider-already-linked') return;
      throw AccountException(_mapFirebase(e.code));
    } on GoogleSignInException catch (e) {
      throw AccountException(_mapGoogle(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    } finally {
      // Whatever happened, do not leave a Google account "remembered" on the
      // device: the next link or reset should ask again.
      await _gateway.forget();
    }
  }

  /// First half of a reset: signs in with the Google account the person
  /// picks. On success the Cassia account it was linked to is signed in, and
  /// [setNewSecret] can be called.
  ///
  /// Throws [AccountError.noLinkedAccount] — and leaves nobody signed in — if
  /// that Google account is not linked to an account of this [role].
  Future<void> signInToReset() async {
    final GoogleSignInOutcome outcome;
    try {
      outcome = await _gateway.signIn(_auth);
    } on AccountException {
      rethrow;
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapFirebase(e.code));
    } on GoogleSignInException catch (e) {
      throw AccountException(_mapGoogle(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    } finally {
      await _gateway.forget();
    }

    if (CassiaAccounts.roleOf(outcome.user) == role) return;

    // The Google account opened something else: a brand-new empty user that
    // Firebase made on the spot (never linked), or an account of the other
    // kind. Remove the empty user so it does not pile up, and sign out.
    if (outcome.isNewUser) {
      try {
        await outcome.user.delete();
      } catch (_) {
        // Left behind at worst; it has no role and can do nothing.
      }
    }
    await _auth.signOut();
    throw const AccountException(AccountError.noLinkedAccount);
  }

  /// Second half of a reset: sets the new secret number / password. Works
  /// without the old one because [signInToReset] has only just signed in.
  Future<void> setNewSecret(String secret) async {
    final user = _account;
    if (user == null) throw const AccountException(AccountError.other);
    try {
      await user.updatePassword(secret);
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapFirebase(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  /// Backs out of a reset after [signInToReset]: the person is signed out
  /// again rather than left inside an account whose secret they do not know.
  Future<void> abandonReset() => _auth.signOut();

  static AccountError _mapFirebase(String code) => switch (code) {
        'credential-already-in-use' ||
        'email-already-in-use' =>
          AccountError.googleInUse,
        'account-exists-with-different-credential' ||
        'user-not-found' =>
          AccountError.noLinkedAccount,
        'popup-closed-by-user' ||
        'cancelled-popup-request' ||
        'web-context-cancelled' ||
        'web-context-canceled' =>
          AccountError.cancelled,
        'network-request-failed' => AccountError.network,
        _ => AccountError.other,
      };

  static AccountError _mapGoogle(GoogleSignInExceptionCode code) =>
      switch (code) {
        GoogleSignInExceptionCode.canceled ||
        GoogleSignInExceptionCode.interrupted =>
          AccountError.cancelled,
        _ => AccountError.other,
      };
}
