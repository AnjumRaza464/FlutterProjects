import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/dealer_account.dart';
import 'account_exception.dart';
import 'account_service.dart';
import 'google_recovery.dart';

/// Signs dealers in and out and stores their account/application in Firestore.
///
/// A dealer signs in with their mobile number and a password (8+ characters).
/// Applying creates the Firebase Auth account and a `dealers/{uid}` document
/// with status `pending`; a company admin later approves it and sets the
/// balance, tier and awards (the dealer can only read those).
class DealerAuthService {
  DealerAuthService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleAuthGateway? google,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _db = firestore ?? FirebaseFirestore.instance,
        recovery = GoogleRecovery(
          role: AccountRole.dealer,
          auth: auth,
          gateway: google,
        );

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// Recovery with a Google account: linking one while signed in, and using
  /// it to set a new password when the old one is forgotten.
  final GoogleRecovery recovery;

  CollectionReference<Map<String, dynamic>> get _dealers =>
      _db.collection(CassiaAccounts.dealersCollection);

  /// Creates the dealer's account and files their application.
  Future<void> apply({
    required String ownerName,
    required String phone,
    required String password,
    String businessName = '',
    String city = '',
    String district = '',
    String shopAddress = '',
    String products = '',
    String notes = '',
  }) async {
    final UserCredential cred;
    try {
      cred = await _auth.createUserWithEmailAndPassword(
        email: CassiaAccounts.dealerEmail(phone),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapSignUp(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    }

    final uid = cred.user!.uid;
    try {
      await cred.user!.updateDisplayName(ownerName);
      final account = DealerAccount(
        uid: uid,
        ownerName: ownerName,
        phone: CassiaAccounts.normalizePhone(phone),
        businessName: businessName,
        city: city,
        district: district,
        shopAddress: shopAddress,
        products: products,
        notes: notes,
      );
      await _dealers.doc(uid).set(account.toApplicationMap());
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  /// Signs an existing dealer in.
  Future<void> login({required String phone, required String password}) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: CassiaAccounts.dealerEmail(phone),
        password: password,
      );
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapSignIn(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  Future<void> signOut() => _auth.signOut();

  /// Changes the dealer's password. Firebase asks the dealer to have signed in
  /// recently, so we first re-confirm the current password, then set the new
  /// one. A wrong current password surfaces as [AccountError.wrongCredentials].
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw const AccountException(AccountError.other);
    }
    try {
      final cred =
          EmailAuthProvider.credential(email: email, password: currentPassword);
      await user.reauthenticateWithCredential(cred);
      await user.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw AccountException(_mapSignIn(e.code));
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  /// Saves the details a dealer entered when they applied (owner name, shop,
  /// location, products, notes). The phone is their login and the status,
  /// ledger, tier and awards belong to the company, so none of those is
  /// touched: a merge write changes only the application fields, and the
  /// Firestore rules refuse anything else from a dealer.
  ///
  /// An approved dealer is also listed publicly in `dealer_directory`, which
  /// farmers search in Find a Dealer. So when [approved] is true the same
  /// details are mirrored there in the same batch, keeping the listing in
  /// step with what the dealer sees on their own page.
  Future<void> updateProfile({
    required String uid,
    required String ownerName,
    required String businessName,
    required String city,
    required String district,
    required String shopAddress,
    required String products,
    required String notes,
    bool approved = false,
  }) async {
    try {
      final batch = _db.batch();
      batch.set(
        _dealers.doc(uid),
        {
          'ownerName': ownerName,
          'businessName': businessName,
          'city': city,
          'district': district,
          'shopAddress': shopAddress,
          'products': products,
          'notes': notes,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      // Only an existing listing is refreshed: the rules let a dealer update
      // their own listing but never create one (approval does that), and a
      // dealer approved before the directory existed has none until the
      // company relists them.
      final listing =
          _db.collection(CassiaAccounts.dealerDirectoryCollection).doc(uid);
      if (approved && (await listing.get()).exists) {
        batch.set(
          listing,
          {
            'ownerName': ownerName,
            'businessName': businessName,
            'town': city,
            'district': district,
            'shopAddress': shopAddress,
            'products': products,
          },
          SetOptions(merge: true),
        );
      }
      await batch.commit();
      final user = _auth.currentUser;
      if (user != null && ownerName.isNotEmpty) {
        await user.updateDisplayName(ownerName);
      }
    } catch (_) {
      throw const AccountException(AccountError.other);
    }
  }

  /// The signed-in dealer's account, kept live.
  Stream<DealerAccount?> watchAccount(String uid) =>
      _dealers.doc(uid).snapshots().map(
            (doc) => doc.exists ? DealerAccount.fromDoc(doc) : null,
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
