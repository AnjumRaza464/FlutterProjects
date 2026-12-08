// Tests for the admin panel's Orders view: reading order documents written by
// the public app, and the orders screen driven by a fake service.

import 'package:cassia_grower/admin/admin_order.dart';
import 'package:cassia_grower/admin/order_admin_service.dart';
import 'package:cassia_grower/admin/orders_screen.dart';
import 'package:cassia_grower/models/cart_item.dart';
import 'package:cassia_grower/models/seed_order.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AdminOrder _order(
  String id, {
  required String ref,
  required String name,
  String phone = '0300 1234567',
  OrderStatus status = OrderStatus.placed,
  OrderDealer? dealer,
}) {
  return AdminOrder(
    id: id,
    status: status,
    createdAt: DateTime(2026, 11, 21, 18, 45),
    order: SeedOrder(
      ref: ref,
      dealer: dealer,
      customer: CustomerDetails(
        name: name,
        phone: phone,
        city: 'Hyderabad',
        note: 'Before Friday',
      ),
      items: const [
        CartItem(
          productId: 'tomato',
          name: 'Redo F1',
          crop: 'Tomato',
          packSize: '10 g',
          quantity: 2,
        ),
      ],
    ),
  );
}

/// Serves a fixed list of orders and records what the screen changes.
class _FakeOrders extends OrderAdminService {
  _FakeOrders(this.orders);

  final List<AdminOrder> orders;
  final Map<String, OrderStatus> statusChanges = {};
  final List<String> deleted = [];

  @override
  Stream<List<AdminOrder>> watchOrders() => Stream.value(orders);

  @override
  Future<void> setStatus(String id, OrderStatus status) async {
    statusChanges[id] = status;
  }

  @override
  Future<void> delete(String id) async => deleted.add(id);
}

Future<void> _show(WidgetTester tester, _FakeOrders service) async {
  await tester.binding.setSurfaceSize(const Size(900, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: OrdersScreen(service: service)));
  await tester.pumpAndSettle();
}

void main() {
  group('AdminOrder.fromMap', () {
    test('reads an order the way the app writes it', () {
      // The same document SeedOrder.toMap() + OrderRepository produce.
      final written = const SeedOrder(
        ref: 'CS-261121-7K2M',
        customer: CustomerDetails(
          name: 'Ali Khan',
          phone: '0300 1234567',
          city: 'Hyderabad',
        ),
        items: [CartItem(productId: 'tomato', name: 'Redo F1', quantity: 3)],
      ).toMap()..['status'] = 'confirmed';

      final order = AdminOrder.fromMap(
        'doc1',
        written,
        createdAt: DateTime(2026, 11, 21),
      );

      expect(order.id, 'doc1');
      expect(order.status, OrderStatus.confirmed);
      expect(order.order.ref, 'CS-261121-7K2M');
      expect(order.order.customer.name, 'Ali Khan');
      expect(order.order.items.single.name, 'Redo F1');
      expect(order.order.totalQuantity, 3);
    });

    test('a malformed document becomes an empty order instead of crashing', () {
      final order = AdminOrder.fromMap('junk', {
        'ref': 42,
        'status': 'whatever',
        'customer': 'not a map',
        'items': [
          'not a map',
          {'name': 7, 'quantity': 'lots'},
        ],
      });

      expect(order.order.ref, '');
      expect(order.status, OrderStatus.placed);
      expect(order.order.customer.name, '');
      expect(order.order.items.single.name, '');
      expect(order.order.items.single.quantity, 1);
    });

    test('a document with no fields at all still loads', () {
      final order = AdminOrder.fromMap('empty', const {});

      expect(order.order.items, isEmpty);
      expect(order.status, OrderStatus.placed);
      expect(order.viaDealer, isFalse);
    });

    test('reads the dealer an order was placed with', () {
      final written = const SeedOrder(
        ref: 'CS-1',
        customer: CustomerDetails(name: 'Ali', phone: '0300', city: 'Hyd'),
        items: [CartItem(productId: 'okra', name: 'Green Okra')],
        dealer: OrderDealer(
          uid: 'dealer-1',
          name: 'Hyd Seeds',
          place: 'Tando Jam · Hyd',
        ),
      ).toMap();

      final order = AdminOrder.fromMap('doc', written);

      expect(order.viaDealer, isTrue);
      expect(order.order.dealer?.uid, 'dealer-1');
      expect(order.order.dealer?.name, 'Hyd Seeds');
    });

    test('a dealer map without a dealerUid is not trusted', () {
      final order = AdminOrder.fromMap('doc', {
        'dealer': {'name': 'Pretend Shop'},
      });

      expect(order.viaDealer, isFalse);
    });
  });

  group('OrderStatus.canMoveTo', () {
    test('a delivered order is final and cannot move anywhere', () {
      expect(OrderStatus.delivered.isFinal, isTrue);
      for (final next in OrderStatus.values) {
        expect(OrderStatus.delivered.canMoveTo(next), isFalse);
      }
      expect(OrderStatus.delivered.nextOptions, isEmpty);
    });

    test('every other status may move to any other status', () {
      for (final s in [
        OrderStatus.placed,
        OrderStatus.confirmed,
        OrderStatus.cancelled,
      ]) {
        expect(s.isFinal, isFalse);
        expect(s.nextOptions, isNot(contains(s)));
        expect(s.nextOptions, hasLength(OrderStatus.values.length - 1));
        expect(s.canMoveTo(OrderStatus.delivered), isTrue);
      }
    });
  });

  group('AdminOrder.whatsAppNumber', () {
    String numberFor(String phone) =>
        _order('x', ref: 'r', name: 'n', phone: phone).whatsAppNumber;

    test('turns Pakistani local numbers into international ones', () {
      expect(numberFor('0300 1234567'), '923001234567');
      expect(numberFor('0300-1234567'), '923001234567');
      expect(numberFor('3001234567'), '923001234567');
    });

    test('keeps numbers that already have a country code', () {
      expect(numberFor('+92 300 1234567'), '923001234567');
      expect(numberFor('0092 300 1234567'), '923001234567');
    });

    test('is empty for something that is not a phone number', () {
      expect(numberFor('12345'), '');
      expect(numberFor(''), '');
    });
  });

  group('OrdersScreen', () {
    testWidgets('shows who ordered what, and when', (tester) async {
      await _show(
        tester,
        _FakeOrders([_order('a', ref: 'CS-1', name: 'Ali Khan')]),
      );

      expect(find.text('CS-1'), findsOneWidget);
      expect(find.text('21 Nov 2026, 6:45 PM'), findsOneWidget);
      expect(find.text('Ali Khan • Hyderabad'), findsOneWidget);
      expect(find.text('0300 1234567'), findsOneWidget);
      expect(find.text('Redo F1 (10 g), Tomato'), findsOneWidget);
      expect(find.text('× 2'), findsOneWidget);
      expect(find.text('Note: Before Friday'), findsOneWidget);
    });

    testWidgets('says so when there are no orders', (tester) async {
      await _show(tester, _FakeOrders([]));

      expect(find.textContaining('No orders yet'), findsOneWidget);
    });

    testWidgets('filters by status', (tester) async {
      await _show(
        tester,
        _FakeOrders([
          _order('a', ref: 'CS-NEW', name: 'Ali'),
          _order(
            'b',
            ref: 'CS-DONE',
            name: 'Sara',
            status: OrderStatus.delivered,
          ),
        ]),
      );

      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('New (1)'), findsOneWidget);

      await tester.tap(find.text('Delivered (1)'));
      await tester.pumpAndSettle();

      expect(find.text('CS-DONE'), findsOneWidget);
      expect(find.text('CS-NEW'), findsNothing);

      await tester.tap(find.text('Cancelled (0)'));
      await tester.pumpAndSettle();

      expect(find.text('No cancelled orders.'), findsOneWidget);
    });

    testWidgets('shows which dealer an order went to, and filters on it', (
      tester,
    ) async {
      await _show(
        tester,
        _FakeOrders([
          _order('a', ref: 'CS-DIRECT', name: 'Ali'),
          _order(
            'b',
            ref: 'CS-DEALER',
            name: 'Sara',
            dealer: const OrderDealer(
              uid: 'd1',
              name: 'Hyd Seeds',
              place: 'Tando Jam',
            ),
          ),
        ]),
      );

      // Each card says who ordered and who the order went to.
      expect(find.text('CUSTOMER'), findsNWidgets(2));
      expect(find.text('Sara • Hyderabad'), findsOneWidget);
      expect(find.text('DEALER'), findsOneWidget);
      expect(find.text('🏪 Hyd Seeds'), findsOneWidget);
      expect(find.text('Tando Jam'), findsOneWidget);
      expect(find.text('PLACED WITH'), findsOneWidget);
      expect(find.text('Cassia Seed (direct)'), findsOneWidget);
      expect(find.text('Direct (1)'), findsOneWidget);

      await tester.tap(find.text('Via dealer (1)'));
      await tester.pumpAndSettle();

      expect(find.text('CS-DEALER'), findsOneWidget);
      expect(find.text('CS-DIRECT'), findsNothing);

      // Tapping the chip again shows both kinds.
      await tester.tap(find.text('Via dealer (1)'));
      await tester.pumpAndSettle();

      expect(find.text('CS-DIRECT'), findsOneWidget);

      await tester.tap(find.text('Direct (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delivered (0)'));
      await tester.pumpAndSettle();

      expect(find.text('No delivered direct orders.'), findsOneWidget);
    });

    testWidgets('filters by dealer', (tester) async {
      await _show(
        tester,
        _FakeOrders([
          _order('a', ref: 'CS-DIRECT', name: 'Ali'),
          _order(
            'b',
            ref: 'CS-HYD',
            name: 'Sara',
            dealer: const OrderDealer(uid: 'd1', name: 'Hyd Seeds'),
          ),
          _order(
            'c',
            ref: 'CS-SUK',
            name: 'Omar',
            status: OrderStatus.delivered,
            dealer: const OrderDealer(uid: 'd2', name: 'Sukkur Agro'),
          ),
        ]),
      );

      expect(find.text('All dealers'), findsOneWidget);

      await tester.tap(find.text('All dealers'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sukkur Agro (1)').last);
      await tester.pumpAndSettle();

      expect(find.text('CS-SUK'), findsOneWidget);
      expect(find.text('CS-HYD'), findsNothing);
      expect(find.text('CS-DIRECT'), findsNothing);

      // Picking a dealer narrows to dealer orders, and a status on top of it
      // still works.
      await tester.tap(find.text('New (2)'));
      await tester.pumpAndSettle();

      expect(find.text('No new orders for Sukkur Agro.'), findsOneWidget);

      // Switching to direct orders drops the dealer again.
      await tester.tap(find.text('Direct (1)'));
      await tester.pumpAndSettle();

      expect(find.text('CS-DIRECT'), findsOneWidget);
      expect(find.text('All dealers'), findsOneWidget);
    });

    testWidgets('the status pill changes an order\'s status', (tester) async {
      final service = _FakeOrders([_order('a', ref: 'CS-1', name: 'Ali')]);
      await _show(tester, service);

      await tester.tap(find.byTooltip('Change status'));
      await tester.pumpAndSettle();

      // The order's current status isn't offered.
      expect(find.text('Mark as New'), findsNothing);

      await tester.tap(find.text('Mark as Confirmed'));
      await tester.pumpAndSettle();

      expect(service.statusChanges, {'a': OrderStatus.confirmed});
    });

    testWidgets('a delivered order has no status menu at all', (tester) async {
      final service = _FakeOrders([
        _order('a', ref: 'CS-1', name: 'Ali', status: OrderStatus.delivered),
      ]);
      await _show(tester, service);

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
      expect(service.statusChanges, isEmpty);
    });

    testWidgets('deleting asks first', (tester) async {
      final service = _FakeOrders([_order('a', ref: 'CS-1', name: 'Ali')]);
      await _show(tester, service);

      await tester.tap(find.byTooltip('Delete order'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(service.deleted, isEmpty);

      await tester.tap(find.byTooltip('Delete order'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(service.deleted, ['a']);
    });

    testWidgets('a read failure points at the Firestore rules', (tester) async {
      final service = _FailingOrders();
      await _show(tester, service);

      expect(find.textContaining('Could not load orders'), findsOneWidget);
      expect(find.textContaining('Firestore rules'), findsOneWidget);
    });
  });

  group('OrdersButton', () {
    testWidgets('counts the orders nobody has handled yet', (tester) async {
      final service = _FakeOrders([
        _order('a', ref: 'CS-1', name: 'Ali'),
        _order('b', ref: 'CS-2', name: 'Sara'),
        _order('c', ref: 'CS-3', name: 'Omar', status: OrderStatus.confirmed),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(actions: [OrdersButton(service: service)]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byTooltip('Orders'));
      await tester.pumpAndSettle();

      expect(find.text('CS-1'), findsOneWidget);
    });
  });
}

class _FailingOrders extends _FakeOrders {
  _FailingOrders() : super([]);

  @override
  Stream<List<AdminOrder>> watchOrders() =>
      Stream.error(StateError('permission-denied'));
}
