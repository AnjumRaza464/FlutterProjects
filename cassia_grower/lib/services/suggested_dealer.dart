import 'package:firebase_auth/firebase_auth.dart';

import '../models/seed_order.dart';
import 'account_service.dart';
import 'farmer_auth_service.dart';
import 'find_dealer_service.dart';

/// Finds the dealer an order should go to when the farmer hasn't picked one,
/// or null when the farmer has to choose. The cart and checkout take one of
/// these so tests can stand in for the Firebase-backed version.
typedef DealerSuggester = Future<OrderDealer?> Function();

/// The real [DealerSuggester]: when the signed-in farmer's district has
/// exactly one approved dealer, that dealer. With none, or more than one,
/// null — the farmer then picks in Find a Dealer, where the dealers near
/// them are listed first and everyone else below.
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
