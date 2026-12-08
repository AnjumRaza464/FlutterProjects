import '../models/cart_item.dart';
import '../models/seed_order.dart';

/// Where an order stands. Stored in the order document's `status` field.
enum OrderStatus {
  /// Just placed by a farmer; nobody has handled it yet.
  placed('new', 'New'),
  confirmed('confirmed', 'Confirmed'),
  delivered('delivered', 'Delivered'),
  cancelled('cancelled', 'Cancelled');

  const OrderStatus(this.value, this.label);

  /// The text stored in Firestore.
  final String value;

  /// The text shown in the panel.
  final String label;

  /// Anything unrecognised counts as new, so it still gets looked at.
  static OrderStatus parse(Object? value) {
    return values.firstWhere((s) => s.value == value, orElse: () => placed);
  }

  /// Whether this status is the end of the road: once an order is delivered
  /// its status never changes again, not by an admin and not by the dealer.
  /// The goods have changed hands, so any later change would only rewrite
  /// what happened. The same rule is in the Firestore rules, so neither the
  /// admin panel nor the dealer's app can do it through the API either.
  bool get isFinal => this == delivered;

  /// Whether an order in this status may be moved to [next].
  bool canMoveTo(OrderStatus next) => next != this && !isFinal;

  /// The statuses an order in this status may be moved to, in menu order.
  List<OrderStatus> get nextOptions => [
    for (final s in values)
      if (canMoveTo(s)) s,
  ];
}

/// An order as the admin panel sees it: what the farmer sent (see
/// [SeedOrder]) plus its document id, status and when it arrived.
class AdminOrder {
  const AdminOrder({
    required this.id,
    required this.order,
    this.status = OrderStatus.placed,
    this.createdAt,
  });

  /// Builds an order from a Firestore document.
  ///
  /// Orders are written by the public app, so this never trusts their shape:
  /// a missing or wrongly-typed field becomes empty rather than breaking the
  /// whole orders list.
  factory AdminOrder.fromMap(
    String id,
    Map<String, dynamic> map, {
    DateTime? createdAt,
  }) {
    final customer = map['customer'];
    final items = map['items'];
    final dealer = map['dealer'];
    // The top-level `dealerUid` is what the rules and queries key on; the
    // `dealer` map is only for display, so it is trusted no further than the
    // id it goes with.
    final dealerUid = _text(map['dealerUid']);
    return AdminOrder(
      id: id,
      status: OrderStatus.parse(map['status']),
      createdAt: createdAt,
      order: SeedOrder(
        ref: _text(map['ref']),
        dealer: dealerUid.isEmpty
            ? null
            : OrderDealer(
                uid: dealerUid,
                name: dealer is Map ? _text(dealer['name']) : '',
                phone: dealer is Map ? _text(dealer['phone']) : '',
                place: dealer is Map ? _text(dealer['place']) : '',
              ),
        customer: customer is Map
            ? CustomerDetails(
                name: _text(customer['name']),
                phone: _text(customer['phone']),
                city: _text(customer['city']),
                note: _text(customer['note']),
              )
            : const CustomerDetails(),
        items: [
          if (items is List)
            for (final item in items)
              if (item is Map)
                CartItem(
                  productId: _text(item['productId']),
                  name: _text(item['name']),
                  crop: _text(item['crop']),
                  packSize: _text(item['packSize']),
                  quantity: CartItem.clampQuantity(
                    item['quantity'] is num
                        ? (item['quantity'] as num).toInt()
                        : 1,
                  ),
                ),
        ],
      ),
    );
  }

  final String id;
  final SeedOrder order;
  final OrderStatus status;

  /// When the server received the order.
  final DateTime? createdAt;

  /// True when the farmer placed this order with a dealer rather than
  /// directly with Cassia Seed.
  bool get viaDealer => order.dealer != null;

  /// The dealer's name for lists and filters. An order written without the
  /// dealer's details still gets a readable label from the id it carries.
  String get dealerLabel {
    final d = order.dealer;
    if (d == null) return '';
    if (d.name.isNotEmpty) return d.name;
    if (d.place.isNotEmpty) return d.place;
    return 'Dealer ${d.uid.length > 6 ? d.uid.substring(0, 6) : d.uid}';
  }

  /// The customer's number in the international form a WhatsApp link needs
  /// ("0300 1234567" → "923001234567"), or '' if it isn't a usable number.
  /// Numbers without a country code are taken to be Pakistani.
  String get whatsAppNumber => internationalNumber(order.customer.phone);

  /// See [whatsAppNumber]; shared so the dealer's order list can use it too.
  static String internationalNumber(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 10) return '';
    if (digits.startsWith('00')) return digits.substring(2);
    if (digits.startsWith('0')) return '92${digits.substring(1)}';
    if (digits.length == 10) return '92$digits';
    return digits;
  }

  static String _text(Object? value) => value is String ? value : '';
}
