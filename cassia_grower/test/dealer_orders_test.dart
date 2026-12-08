// Tests for the dealer's "Orders from farmers" list: what a dealer sees of an
// order placed with their shop, and that the status pill updates it.

import 'package:cassia_grower/admin/admin_order.dart';
import 'package:cassia_grower/data/order_repository.dart';
import 'package:cassia_grower/models/cart_item.dart';
import 'package:cassia_grower/models/seed_order.dart';
import 'package:cassia_grower/screens/account/dealer_orders_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AdminOrder _order(
  String id, {
  required String ref,
  required String name,
  OrderStatus status = OrderStatus.placed,
}) {
  return AdminOrder(
    id: id,
    status: status,
    createdAt: DateTime(2026, 11, 21),
    order: SeedOrder(
      ref: ref,
      dealer: const OrderDealer(uid: 'dealer-1', name: 'Hyd Seeds'),
      customer: CustomerDetails(
        name: name,
        phone: '0300 1234567',
        city: 'Tando Jam',
        note: 'Soon',
      ),
      items: const [
        CartItem(
          productId: 'tomato',
          name: 'Redo F1',
          packSize: '10 g',
          quantity: 2,
        ),
      ],
    ),
  );
}

/// Serves a fixed list and records status changes; never touches Firebase.
class _FakeOrders extends OrderRepository {
  _FakeOrders(this.orders);

  final List<AdminOrder> orders;
  final Map<String, OrderStatus> statusChanges = {};

  @override
  Stream<List<AdminOrder>> watchForDealer(String dealerUid) =>
      Stream.value(orders);

  @override
  Future<void> setStatus(String id, OrderStatus status) async {
    statusChanges[id] = status;
  }
}

Future<void> _show(WidgetTester tester, OrderRepository orders) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [DealerOrdersSection(uid: 'dealer-1', orders: orders)],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('DealerOrdersSection', () {
    testWidgets('shows the farmer, the lines and the status', (tester) async {
      await _show(tester, _FakeOrders([_order('a', ref: 'CS-1', name: 'Ali')]));

      expect(find.text('CS-1'), findsOneWidget);
      expect(find.text('Ali • Tando Jam'), findsOneWidget);
      expect(find.text('0300 1234567'), findsOneWidget);
      expect(find.text('Redo F1 (10 g)'), findsOneWidget);
      expect(find.text('× 2'), findsOneWidget);
      expect(find.text('Soon'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
    });

    testWidgets('says so when no farmer has ordered yet', (tester) async {
      await _show(tester, _FakeOrders([]));

      expect(find.text('No orders yet'), findsOneWidget);
      expect(find.textContaining('your shop'), findsOneWidget);
    });

    testWidgets('filters by status, with a count on each chip', (
      tester,
    ) async {
      await _show(
        tester,
        _FakeOrders([
          _order('a', ref: 'CS-1', name: 'Ali'),
          _order('b', ref: 'CS-2', name: 'Bano', status: OrderStatus.delivered),
          _order('c', ref: 'CS-3', name: 'Chand'),
        ]),
      );

      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('New (2)'), findsOneWidget);
      expect(find.text('Confirmed (0)'), findsOneWidget);
      expect(find.text('Delivered (1)'), findsOneWidget);
      expect(find.text('CS-1'), findsOneWidget);
      expect(find.text('CS-2'), findsOneWidget);

      await tester.tap(find.text('Delivered (1)'));
      await tester.pumpAndSettle();
      expect(find.text('CS-2'), findsOneWidget);
      expect(find.text('CS-1'), findsNothing);
      expect(find.text('CS-3'), findsNothing);

      // A status with nothing in it says so instead of going blank.
      await tester.ensureVisible(find.text('Cancelled (0)'));
      await tester.tap(find.text('Cancelled (0)'));
      await tester.pumpAndSettle();
      expect(find.text('No cancelled orders.'), findsOneWidget);
      expect(find.text('CS-2'), findsNothing);

      await tester.ensureVisible(find.text('All (3)'));
      await tester.tap(find.text('All (3)'));
      await tester.pumpAndSettle();
      expect(find.text('CS-1'), findsOneWidget);
      expect(find.text('CS-2'), findsOneWidget);
      expect(find.text('CS-3'), findsOneWidget);
    });

    testWidgets('the status pill marks an order confirmed', (tester) async {
      final orders = _FakeOrders([_order('a', ref: 'CS-1', name: 'Ali')]);
      await _show(tester, orders);

      await tester.tap(find.byTooltip('Change status'));
      await tester.pumpAndSettle();

      // The current status isn't offered.
      expect(find.text('Mark as New'), findsNothing);

      await tester.tap(find.text('Mark as Confirmed'));
      await tester.pumpAndSettle();

      expect(orders.statusChanges, {'a': OrderStatus.confirmed});
    });

    testWidgets('a delivered order has no status menu at all', (tester) async {
      final orders = _FakeOrders([
        _order('a', ref: 'CS-1', name: 'Ali', status: OrderStatus.delivered),
      ]);
      await _show(tester, orders);

      // The pill is locked: no "Change status" menu, a lock icon, and a
      // tooltip explaining why.
      expect(find.byTooltip('Change status'), findsNothing);
      expect(find.byIcon(Icons.lock_outline), findsOneWidget);
      expect(
        find.byTooltip("Delivered orders can't be changed"),
        findsOneWidget,
      );

      // Tapping the pill opens nothing and changes nothing.
      await tester.tap(find.text('Delivered'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Mark as'), findsNothing);
      expect(orders.statusChanges, isEmpty);
    });

    testWidgets('a read failure shows a gentle note', (tester) async {
      await _show(tester, _FailingOrders());

      expect(find.textContaining('Could not load'), findsOneWidget);
    });
  });
}

class _FailingOrders extends _FakeOrders {
  _FailingOrders() : super([]);

  @override
  Stream<List<AdminOrder>> watchForDealer(String dealerUid) =>
      Stream.error(StateError('permission-denied'));
}
