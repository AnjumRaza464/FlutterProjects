import 'package:firebase_auth/firebase_auth.dart';

import '../models/seed_order.dart';
import '../state/cart_controller.dart' show DealerSuggester;
import 'account_service.dart';
import 'farmer_auth_service.dart';
import 'find_dealer_service.dart';

export '../state/cart_controller.dart' show DealerSuggester;

/// The real [DealerSuggester]: when the signed-in farmer's district has
/// exactly one approved dealer, that dealer. With none, or more than one,
/// null — the farmer then picks in Find a Dealer, where the dealers near
/// them are listed first and everyone else below.
///
/// The cart runs it as soon as the first seed goes in, and the cart and
/// checkout screens again when they open, so a farmer who signed in after
/// filling the cart still gets their dealer attached.
///
/// Anything that stops the lookup (signed out, no area set yet, offline)
/// just means no suggestion; it never blocks the order.
Future<OrderDealer?> suggestDealerForOrder() async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (CassiaAccounts.roleOf(user) != AccountRole.farmer) return null;
    final profile = await FarmerAuthService().loadProfile(user!.uid);
    final district = profile?.district ?? '';
    if (district.isEmpty) return null;
    final results = await FindDealerService()
        .search(district: district, town: profile?.town ?? '');
    return results.onlyNearby?.toOrderDealer();
  } catch (_) {
    return null;
  }
}
