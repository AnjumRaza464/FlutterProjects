import 'dart:math';

import 'cart_item.dart';

/// Who is ordering, so Cassia Seed can confirm the order with them.
class CustomerDetails {
  const CustomerDetails({
    this.name = '',
    this.phone = '',
    this.city = '',
    this.note = '',
  });

  factory CustomerDetails.fromMap(Map<String, dynamic> map) {
    return CustomerDetails(
      name: (map['name'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      city: (map['city'] ?? '') as String,
      note: (map['note'] ?? '') as String,
    );
  }

  final String name;
  final String phone;
  final String city; // city or village
  final String note; // optional message from the farmer

  /// True for a plausible phone number: 10–13 digits, with an optional
  /// leading "+". Spaces, dashes and brackets are ignored, so "0300-1234567"
  /// and "+92 300 1234567" both pass.
  static bool isValidPhone(String input) {
    final compact = input.replaceAll(RegExp(r'[\s\-()]'), '');
    return RegExp(r'^\+?\d{10,13}$').hasMatch(compact);
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'phone': phone,
        'city': city,
        'note': note,
      };
}

/// The dealer a farmer's order is placed with: chosen in "Find a Dealer", or
/// picked at checkout when the farmer's district has exactly one. Every new
/// order has one; only orders placed before that rule have none.
///
/// Only the `uid` is authoritative (it is what the Firestore rules and the
/// dealer's own order list key on); the name, phone and place are copied in
/// so the order can be shown without a second read of the directory.
class OrderDealer {
  const OrderDealer({
    required this.uid,
    required this.name,
    this.phone = '',
    this.place = '',
  });

  factory OrderDealer.fromMap(Map<String, dynamic> map) {
    return OrderDealer(
      uid: (map['uid'] ?? '') as String,
      name: (map['name'] ?? '') as String,
      phone: (map['phone'] ?? '') as String,
      place: (map['place'] ?? '') as String,
    );
  }

  final String uid;
  final String name;
  final String phone;

  /// "Town · District", for display.
  final String place;

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'phone': phone,
        'place': place,
      };
}

/// An order request: the cart plus the farmer's details and their dealer.
///
/// It is saved to the Firestore `orders` collection (for the admin panel and
/// the dealer's own order list) and sent as a WhatsApp message to the dealer,
/// tied together by [ref]. (Reading an older order without a dealer still
/// works; the message then goes to Cassia Seed.)
class SeedOrder {
  const SeedOrder({
    required this.ref,
    required this.customer,
    required this.items,
    this.dealer,
  });

  /// A short order number the farmer and Cassia Seed can both quote, e.g.
  /// "CS-261121-7K2M" (date, then four random characters).
  static String newRef({DateTime? now, Random? random}) {
    // No 0/O or 1/I, so the code can be read out over the phone.
    const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
    final at = now ?? DateTime.now();
    final rng = random ?? Random();
    String two(int n) => n.toString().padLeft(2, '0');
    final date = '${two(at.year % 100)}${two(at.month)}${two(at.day)}';
    final code = [
      for (var i = 0; i < 4; i++) alphabet[rng.nextInt(alphabet.length)],
    ].join();
    return 'CS-$date-$code';
  }

  final String ref;
  final CustomerDetails customer;
  final List<CartItem> items;

  /// The dealer this order is for. Null only on orders saved before every
  /// order needed a dealer; a new order always has one.
  final OrderDealer? dealer;

  int get totalQuantity => items.fold(0, (sum, item) => sum + item.quantity);

  /// The Firestore document, minus the server-side fields (`createdAt` and
  /// `status`) that the repository adds when saving.
  ///
  /// A dealer order carries the dealer's id at the top level (`dealerUid`),
  /// which is what the dealer's order list queries on and the security rules
  /// check, plus a `dealer` map with the details to show.
  Map<String, dynamic> toMap() => {
        'ref': ref,
        'customer': customer.toMap(),
        'items': [for (final item in items) item.toMap()],
        'totalQuantity': totalQuantity,
        if (dealer != null) 'dealerUid': dealer!.uid,
        if (dealer != null) 'dealer': dealer!.toMap(),
      };

  /// The message pre-filled in WhatsApp for the farmer to send.
  String toWhatsAppMessage() {
    final d = dealer;
    final lines = <String>[
      d == null
          ? 'Assalam-o-Alaikum! I would like to order from Cassia Seed.'
          : 'Assalam-o-Alaikum! I found your shop (${d.name}) on the Cassia '
              'Seed app and would like to place an order.',
      '',
      'Order no: $ref',
      '',
    ];
    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      final pack = item.packSize.isNotEmpty ? ' (${item.packSize})' : '';
      final crop = item.crop.isNotEmpty ? ', ${item.crop}' : '';
      lines.add('${i + 1}. ${item.name}$pack$crop × ${item.quantity}');
    }
    lines
      ..add('')
      ..add('Name: ${customer.name}')
      ..add('Phone: ${customer.phone}')
      ..add('City / village: ${customer.city}');
    if (customer.note.isNotEmpty) lines.add('Note: ${customer.note}');
    lines
      ..add('')
      ..add('Please confirm price and availability. Thank you.');
    return lines.join('\n');
  }
}
