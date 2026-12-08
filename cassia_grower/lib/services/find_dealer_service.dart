import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/dealer_listing.dart';

/// The outcome of a dealer search: the dealers close to the farmer
/// ([near]) and everyone else in the directory ([rest]).
///
/// The screen shows [near] first (suggested as "near you"), and always offers
/// [rest] below so the farmer can reach out to any dealer — this is what keeps
/// the screen useful even when there is no dealer in their own district.
typedef DealerResults = ({List<DealerListing> near, List<DealerListing> rest});

extension DealerResultsX on DealerResults {
  /// The one dealer in the farmer's own district, when there is exactly one.
  /// Checkout picks that dealer for the order automatically; with two or
  /// more nearby (or none), the farmer chooses from the full list instead.
  DealerListing? get onlyNearby => near.length == 1 ? near.single : null;
}

/// Finds dealers for a farmer, reading the public `dealer_directory`
/// collection (approved dealers only — see [DealerAdminService]).
///
/// It returns *all* approved dealers, split into two groups so the screen can
/// guide the farmer without hiding anyone:
///  1. **Near you** — dealers in the farmer's own **district**. District is a
///     canonical, picked-from-a-list value on both sides, so the match is
///     exact and reliable. Within the district, dealers in the same **town**
///     (e.g. both "Tando Jam") are listed first.
///  2. **Everyone else** — the remaining dealers, sorted by name. These are
///     always offered too, so a farmer with no local dealer can still choose
///     and contact one themselves.
class FindDealerService {
  FindDealerService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _directory =>
      _db.collection('dealer_directory');

  /// All approved dealers, split into [DealerResults.near] (the farmer's own
  /// [district], same [town] first) and [DealerResults.rest] (everyone else,
  /// by name). The directory is small, so we read it once and split in memory
  /// rather than running a district-filtered query.
  Future<DealerResults> search({
    required String district,
    String town = '',
  }) async {
    final snap = await _directory.limit(200).get();
    final all = [for (final doc in snap.docs) DealerListing.fromDoc(doc)];

    final wantedDistrict = district.trim();
    final wantedTown = DealerListing.normalizePlace(town);

    final near = <DealerListing>[];
    final rest = <DealerListing>[];
    for (final d in all) {
      if (wantedDistrict.isNotEmpty && d.district == wantedDistrict) {
        near.add(d);
      } else {
        rest.add(d);
      }
    }

    int byName(DealerListing a, DealerListing b) =>
        a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());

    near.sort((a, b) {
      if (wantedTown.isNotEmpty) {
        final aSame = DealerListing.normalizePlace(a.town) == wantedTown;
        final bSame = DealerListing.normalizePlace(b.town) == wantedTown;
        if (aSame != bSame) return aSame ? -1 : 1;
      }
      return byName(a, b);
    });
    rest.sort(byName);

    return (near: near, rest: rest);
  }
}
