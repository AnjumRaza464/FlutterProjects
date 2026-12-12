import 'package:firebase_auth/firebase_auth.dart';

import '../models/farmer_profile.dart';
import '../models/seed_order.dart';
import 'account_service.dart';
import 'farmer_auth_service.dart';

/// Finds the contact details checkout should start with: the signed-in
/// farmer's own name, phone and place, or null when there are none to offer.
/// The real one ([loadFarmerDetailsForOrder]) reads the farmer's profile;
/// tests stand in their own.
typedef FarmerDetailsLoader = Future<CustomerDetails?> Function();

/// The real [FarmerDetailsLoader]: the details the signed-in farmer gave when
/// they made their account (or changed in their profile since), ready for the
/// order form.
///
/// Anything that stops the lookup (signed out, no profile yet, offline) just
/// means nothing is filled in; the farmer types their details as before.
Future<CustomerDetails?> loadFarmerDetailsForOrder() async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (CassiaAccounts.roleOf(user) != AccountRole.farmer) return null;
    final profile = await FarmerAuthService().loadProfile(user!.uid);
    return profile == null ? null : customerDetailsFrom(profile);
  } catch (_) {
    return null;
  }
}

/// A farmer's profile as the contact details of an order.
///
/// The phone is shown the way farmers write it (`0325 5557303` is kept as
/// `923255557303` on the account, and comes back as `03255557303`). The place
/// is their village and town; a farmer who gave neither gets their district.
CustomerDetails customerDetailsFrom(FarmerProfile profile) {
  final village = profile.village.trim();
  final town = profile.town.trim();
  final place = [
    if (village.isNotEmpty) village,
    if (town.isNotEmpty && town.toLowerCase() != village.toLowerCase()) town,
  ].join(', ');
  return CustomerDetails(
    name: profile.name.trim(),
    phone: _localPhone(profile.phone.trim()),
    city: place.isNotEmpty ? place : profile.district.trim(),
  );
}

/// `923255557303` → `03255557303`; anything else is left as it is.
String _localPhone(String phone) =>
    phone.length == 12 && phone.startsWith('92')
        ? '0${phone.substring(2)}'
        : phone;
