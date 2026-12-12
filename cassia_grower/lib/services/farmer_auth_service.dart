import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/farmer_profile.dart';
import 'account_exception.dart';
import 'account_service.dart';
import 'google_recovery.dart';

/// Signs farmers in and out and keeps their profile in Firestore.
///
/// A farmer signs in with their mobile number and a 6-digit secret number
/// (PIN). Behind the scenes the number becomes a Firebase Auth e-mail and the
/// PIN is the password — the farmer never sees that.
class FarmerAuthService {
  FarmerAuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleAuthGateway? google,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance,
        recovery = GoogleRecovery(
          role: AccountRole.farmer,
          auth: auth,
          gateway: google,
        );

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// Recovery with a Google account: linking one while signed in, and using
  /// it to set a new secret number when the old one is forgotten.
  final GoogleRecovery recovery;

  CollectionReference<Map<String, dynamic>> get _farmers =>
      _db.collection(CassiaAccounts.farmersCollection);

  /// Creates the account and saves the farmer's profile. Throws an
  /// [AccountException] the screen can turn into a message.
  Future<void> register({
    required String name,
    required String phone,
    required String pin,
    String district = '',
    String town = '',
    String village = '',
    List<String> crops = const [],
  }) async {
    final UserCredential cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(
        email: CassiaAccounts.farmerEmail(phone),
        password: pin,
      );
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapSignUp(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    }

    final uid = cred.user!.uid;
    try {
      await cred.user!.updateDisplayName(name);
      final profile = FarmerProfile(
        uid: uid,
        name: name,
        phone: CassiaAccounts.normalizePhone(phone),
        district: district,
        town: town,
        village: village,
        crops: crops,
      );
      await _farmers.doc(uid).set(profile.toCreateMap());
    } catch (_) {
      // The auth account exists but the profile write failed. Leave the
      // farmer signed in (their next open loads an empty profile) rather than
      // deleting the account they just made.
      throw const AccountException(AccountError.other);
    }
  }

  /// Signs an existing farmer in with their mobile number and secret number.
  Future<void> login({required String phone, required String pin}) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: CassiaAccounts.farmerEmail(phone),
        password: pin,
      );
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapSignIn(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  Future<void> signOut() => _auth.signOut();

  /// Saves the farmer's edited profile (everything but the phone number, which
  /// is their login identity and can't change here). Merged, so a field the
  /// farmer leaves blank doesn't wipe the rest of the document.
  Future<void> updateProfile({
    required String uid,
    required String name,
    required String district,
    required String town,
    required String village,
    required List<String> crops,
  }) async {
    try {
      await _farmers.doc(uid).set({
        'name': name,
        'district': district,
        'town': town,
        'village': village,
        'crops': crops,
      }, SetOptions(merge: true));
      final user = _auth.currentUser;
      if (user != null && name.isNotEmpty) {
        await user.updateDisplayName(name);
      }
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  /// Changes the farmer's secret number (their Firebase password). Firebase
  /// asks the farmer to have signed in recently, so we first re-confirm the
  /// current PIN, then set the new one. A wrong current PIN surfaces as
  /// [AccountError.wrongCredentials].
  Future<void> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw const AccountException(AccountError.other);
    }
    try {
      final cred =
          EmailAuthProvider.credential(email: email, password: currentPin);
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPin);
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapSignIn(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  /// Updates just the farmer's location, so a farmer who registered before
  /// these fields existed (or who skipped them) can set their district and
  /// town from the Find a Dealer screen and get matched to nearby dealers.
  Future<void> updateLocation({
    required String uid,
    required String district,
    required String town,
  }) {
    return _farmers.doc(uid).set({
      'district': district,
      'town': town,
    }, SetOptions(merge: true));
  }

  /// The farmer's profile, read once (used by Find a Dealer to learn their
  /// district and town). Null if it hasn't been created yet.
  Future<FarmerProfile?> loadProfile(String uid) async {
    final doc = await _farmers.doc(uid).get();
    return doc.exists ? FarmerProfile.fromDoc(doc) : null;
  }

  /// The signed-in farmer's profile, kept live. Null until it loads or if
  /// nobody is signed in.
  Stream<FarmerProfile?> watchProfile(String uid) =>
      _farmers.doc(uid).snapshots().map(
            (doc) => doc.exists ? FarmerProfile.fromDoc(doc) : null,
          );

  static AccountError _mapSignUp(String code) => switch (code) {
        'email-already-in-use' => AccountError.alreadyExists,
        'network-request-failed' => AccountError.network,
        _ => AccountError.other,
      };

  static AccountError _mapSignIn(String code) => switch (code) {
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' =>
          AccountError.wrongCredentials,
        'network-request-failed' => AccountError.network,
        _ => AccountError.other,
      };
}
