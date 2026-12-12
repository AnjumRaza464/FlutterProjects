// Tests for the cart and order flow: the order that gets sent, the cart's
// rules (above all, that a not-available variety can never be ordered, and
// that every order goes to a dealer), and the cart / checkout screens driven
// by a fake order service.

import 'dart:async';
import 'dart:math';

import 'package:cassia_grower/data/local_store.dart';
import 'package:cassia_grower/models/cart_item.dart';
import 'package:cassia_grower/models/farmer_profile.dart';
import 'package:cassia_grower/models/product.dart';
import 'package:cassia_grower/models/seed_order.dart';
import 'package:cassia_grower/screens/cart_screen.dart';
import 'package:cassia_grower/screens/checkout_screen.dart';
import 'package:cassia_grower/screens/find_dealer_screen.dart';
import 'package:cassia_grower/services/farmer_details.dart';
import 'package:cassia_grower/services/order_service.dart';
import 'package:cassia_grower/state/cart_controller.dart';
import 'package:cassia_grower/state/cart_scope.dart';
import 'package:cassia_grower/widgets/cart_button.dart';
import 'package:cassia_grower/widgets/farmer_login_gate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _tomato = Product(
  id: 'tomato',
  name: 'Redo F1',
  crop: 'Tomato',
  cropKey: 'tomato',
  packSize: '10 g',
);
const _okra = Product(
  id: 'okra',
  name: 'Green Okra',
  crop: 'Okra',
  cropKey: 'okra',
);
const _carrot = Product(
  id: 'carrot',
  name: 'Carrot Red',
  crop: 'Carrot',
  cropKey: 'carrot',
  available: false,
);

/// The dealer most checkout tests order from. Every order needs one.
const _dealer = OrderDealer(
  uid: 'dealer-1',
  name: 'Hyd Seeds',
  phone: '0300 7654321',
  place: 'Tando Jam · Hyderabad',
);

/// A second dealer, for tests that change dealer.
const _otherDealer = OrderDealer(
  uid: 'dealer-2',
  name: 'Badin Agro',
  phone: '0300 1112222',
  place: 'Badin',
);

/// The same product after an admin marks it not available.
Product _withdrawn(Product p) => Product(
      id: p.id,
      name: p.name,
      crop: p.crop,
      cropKey: p.cropKey,
      packSize: p.packSize,
      available: false,
    );

/// Records what checkout sends, and succeeds or fails on demand.
class _FakeOrders extends OrderService {
  SaveOutcome saveOutcome = SaveOutcome.saved;
  bool whatsAppOpens = true;
  final List<SeedOrder> saved = [];
  final List<SeedOrder> opened = [];

  @override
  Future<SaveOutcome> save(SeedOrder order) async {
    saved.add(order);
    return saveOutcome;
  }

  @override
  Future<bool> openWhatsApp(SeedOrder order) async {
    opened.add(order);
    return whatsAppOpens;
  }
}

/// The sign-in check for a farmer who is already logged in.
Future<bool> _signedIn(BuildContext context) async => true;

/// A farmer whose account has no details to offer the order form.
Future<CustomerDetails?> _noAccountDetails() async => null;

/// Opens checkout on its own for a signed-in farmer whose account offers
/// [details], with [_dealer] already chosen.
Future<void> _openCheckoutWithAccount(
  WidgetTester tester,
  CartController cart,
  FarmerDetailsLoader details,
) async {
  await tester.binding.setSurfaceSize(const Size(480, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  cart.chooseDealer(_dealer);
  await tester.pumpWidget(_app(
      cart,
      CheckoutScreen(
          orderService: _FakeOrders(),
          dealerSuggester: () async => null,
          farmerGate: _signedIn,
          farmerDetails: details)));
}

Widget _app(CartController cart, Widget home) {
  return CartScope(cart: cart, child: MaterialApp(home: home));
}

/// Opens checkout from the cart on a screen tall enough to show the whole
/// form, and fills in the farmer's details. With a [dealerPicker], checkout is
/// opened directly so the picker (a stand-in for Find a Dealer) can be used.
///
/// Every order needs a dealer, so unless [withDealer] is off the cart gets
/// [_dealer] first. The [dealerSuggester] (checkout's own pick of the only
/// dealer nearby) suggests nothing unless a test gives one.
///
/// Every order also needs a signed-in farmer. The [farmerGate] stands in for
/// the sign-in check and lets everyone through unless a test gives its own.
///
/// The farmer's account offers no details to start the form with (the real
/// lookup needs Firebase), so every test types them.
Future<void> _openCheckout(
  WidgetTester tester,
  CartController cart,
  _FakeOrders orders, {
  String name = 'Ali Khan',
  String phone = '0300 1234567',
  String city = 'Tando Allahyar',
  DealerPicker? dealerPicker,
  DealerSuggester? dealerSuggester,
  FarmerGate? farmerGate,
  bool withDealer = true,
}) async {
  await tester.binding.setSurfaceSize(const Size(480, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  if (withDealer && cart.dealer == null) cart.chooseDealer(_dealer);
  final suggester = dealerSuggester ?? () async => null;
  final gate = farmerGate ?? _signedIn;
  if (dealerPicker == null) {
    await tester.pumpWidget(_app(
        cart,
        CartScreen(
            orderService: orders,
            dealerSuggester: suggester,
            farmerGate: gate,
            farmerDetails: _noAccountDetails)));
    await tester.tap(find.text('Continue'));
  } else {
    await tester.pumpWidget(_app(
        cart,
        CheckoutScreen(
            orderService: orders,
            dealerPicker: dealerPicker,
            dealerSuggester: suggester,
            farmerGate: gate,
            farmerDetails: _noAccountDetails)));
  }
  await tester.pumpAndSettle();
  await tester.enterText(find.widgetWithText(TextFormField, 'Your name'), name);
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Phone number'), phone);
  await tester.enterText(
      find.widgetWithText(TextFormField, 'City or village'), city);
}

Future<void> _tapSend(WidgetTester tester) async {
  await tester.tap(find.text('Send order on WhatsApp'));
  await tester.pumpAndSettle();
}

void main() {
  group('SeedOrder', () {
    const order = SeedOrder(
      ref: 'CS-261121-7K2M',
      customer: CustomerDetails(
        name: 'Ali Khan',
        phone: '0300 1234567',
        city: 'Tando Allahyar',
        note: 'Need it by Friday',
      ),
      items: [
        CartItem(
            productId: 'tomato',
            name: 'Redo F1',
            crop: 'Tomato',
            packSize: '10 g',
            quantity: 2),
        CartItem(productId: 'okra', name: 'Green Okra', quantity: 5),
      ],
    );

    test('the WhatsApp message lists every line and the farmer\'s details',
        () {
      expect(
        order.toWhatsAppMessage(),
        'Assalam-o-Alaikum! I would like to order from Cassia Seed.\n'
        '\n'
        'Order no: CS-261121-7K2M\n'
        '\n'
        '1. Redo F1 (10 g), Tomato × 2\n'
        '2. Green Okra × 5\n'
        '\n'
        'Name: Ali Khan\n'
        'Phone: 0300 1234567\n'
        'City / village: Tando Allahyar\n'
        'Note: Need it by Friday\n'
        '\n'
        'Please confirm price and availability. Thank you.',
      );
    });

    test('an empty note is left out of the message', () {
      const noNote = SeedOrder(
        ref: 'CS-1',
        customer: CustomerDetails(name: 'A', phone: '1', city: 'C'),
        items: [CartItem(productId: 'okra', name: 'Green Okra')],
      );

      expect(noNote.toWhatsAppMessage(), isNot(contains('Note:')));
    });

    test('the Firestore document carries the lines, customer and total', () {
      final map = order.toMap();

      expect(map['ref'], 'CS-261121-7K2M');
      expect(map['totalQuantity'], 7);
      expect((map['customer'] as Map)['phone'], '0300 1234567');
      expect(map['items'], [
        {
          'productId': 'tomato',
          'name': 'Redo F1',
          'crop': 'Tomato',
          'packSize': '10 g',
          'quantity': 2,
        },
        {
          'productId': 'okra',
          'name': 'Green Okra',
          'crop': '',
          'packSize': '',
          'quantity': 5,
        },
      ]);
    });

    test('an order number is the date plus four unambiguous characters', () {
      final ref =
          SeedOrder.newRef(now: DateTime(2026, 11, 21), random: Random(1));

      expect(ref, matches(RegExp(r'^CS-261121-[2-9A-HJ-NP-Z]{4}$')));
    });

    group('placed with a dealer', () {
      const viaDealer = SeedOrder(
        ref: 'CS-1',
        customer: CustomerDetails(name: 'Ali', phone: '0300 1234567', city: 'C'),
        items: [CartItem(productId: 'okra', name: 'Green Okra')],
        dealer: OrderDealer(
            uid: 'dealer-1',
            name: 'Hyd Seeds',
            phone: '0300 9999999',
            place: 'Tando Jam · Hyderabad'),
      );

      test('the document carries the dealer id at the top level', () {
        final map = viaDealer.toMap();

        // `dealerUid` is what the dealer's list queries and the rules check;
        // the `dealer` map is just for display.
        expect(map['dealerUid'], 'dealer-1');
        expect(map['dealer'], {
          'uid': 'dealer-1',
          'name': 'Hyd Seeds',
          'phone': '0300 9999999',
          'place': 'Tando Jam · Hyderabad',
        });
      });

      test('an older order without a dealer has no dealer fields', () {
        final map = order.toMap();

        expect(map.containsKey('dealerUid'), isFalse);
        expect(map.containsKey('dealer'), isFalse);
      });

      test('the WhatsApp message is addressed to the dealer\'s shop', () {
        expect(
          viaDealer.toWhatsAppMessage(),
          startsWith('Assalam-o-Alaikum! I found your shop (Hyd Seeds) on '
              'the Cassia Seed app and would like to place an order.'),
        );
        expect(viaDealer.toWhatsAppMessage(), contains('Order no: CS-1'));
      });
    });
  });

  group('CustomerDetails.isValidPhone', () {
    test('accepts local and international formats', () {
      expect(CustomerDetails.isValidPhone('03001234567'), isTrue);
      expect(CustomerDetails.isValidPhone('0300-1234567'), isTrue);
      expect(CustomerDetails.isValidPhone('+92 300 1234567'), isTrue);
      expect(CustomerDetails.isValidPhone('022-3400398'), isTrue);
    });

    test('rejects numbers that are too short or not numbers', () {
      expect(CustomerDetails.isValidPhone(''), isFalse);
      expect(CustomerDetails.isValidPhone('12345'), isFalse);
      expect(CustomerDetails.isValidPhone('call me later'), isFalse);
    });
  });

  group('CartController', () {
    test('adding the same variety again raises its quantity', () {
      final cart = CartController()
        ..add(_tomato)
        ..add(_tomato, quantity: 2)
        ..add(_okra);

      expect(cart.items, hasLength(2));
      expect(cart.quantityOf('tomato'), 3);
      expect(cart.totalQuantity, 4);
    });

    test('a not-available variety is refused', () {
      final cart = CartController();

      expect(cart.add(_carrot), isFalse);
      expect(cart.isEmpty, isTrue);
    });

    test('setting a quantity to zero removes the line', () {
      final cart = CartController()..add(_tomato, quantity: 3);

      cart.setQuantity('tomato', 0);

      expect(cart.isEmpty, isTrue);
    });

    test('a quantity is capped at the maximum', () {
      final cart = CartController()..add(_tomato);

      cart.setQuantity('tomato', 5000);

      expect(cart.quantityOf('tomato'), CartItem.maxQuantity);
    });

    test('the cart and the farmer\'s details survive a restart', () {
      final store = MemoryStore();
      CartController(store: store)
        ..add(_tomato, quantity: 4)
        ..rememberCustomer(const CustomerDetails(
            name: 'Ali Khan', phone: '03001234567', city: 'Hyderabad'));

      final restarted = CartController(store: store);

      expect(restarted.quantityOf('tomato'), 4);
      expect(restarted.items.single.name, 'Redo F1');
      expect(restarted.customer.name, 'Ali Khan');
      expect(restarted.customer.city, 'Hyderabad');
    });

    test('unreadable saved data starts an empty cart instead of crashing',
        () async {
      final store = MemoryStore();
      await store.write('cart.items.v1', 'not json');
      await store.write('cart.customer.v1', '[1, 2]');
      await store.write('cart.dealer.v1', '"nope"');

      final cart = CartController(store: store);

      expect(cart.isEmpty, isTrue);
      expect(cart.customer.name, '');
      expect(cart.dealer, isNull);
    });

    group('chosen dealer', () {
      const dealer = OrderDealer(uid: 'd1', name: 'Hyd Seeds', phone: '0300');

      test('is kept with the cart across a restart', () {
        final store = MemoryStore();
        CartController(store: store)
          ..add(_tomato)
          ..chooseDealer(dealer);

        final restarted = CartController(store: store);

        expect(restarted.dealer?.uid, 'd1');
        expect(restarted.dealer?.name, 'Hyd Seeds');
      });

      test('choosing null sends the order to Cassia Seed again', () {
        final store = MemoryStore();
        CartController(store: store)
          ..chooseDealer(dealer)
          ..chooseDealer(null);

        expect(CartController(store: store).dealer, isNull);
      });

      test('goes with the cart when it is emptied after an order', () {
        final store = MemoryStore();
        final cart = CartController(store: store)
          ..add(_tomato)
          ..chooseDealer(dealer);

        cart.clear();

        expect(cart.dealer, isNull);
        expect(CartController(store: store).dealer, isNull);
      });

      test('a saved dealer without an id is ignored', () async {
        final store = MemoryStore();
        await store.write('cart.dealer.v1', '{"name": "Ghost"}');

        expect(CartController(store: store).dealer, isNull);
      });
    });

    group('signed-in account', () {
      // The dealer and contact details belong to the account that saved
      // them, so they go when that account is no longer the one signed in.
      const details = CustomerDetails(
          name: 'Ali Khan', phone: '03001234567', city: 'Hyderabad');

      test('signing out forgets the dealer and details, not the seeds', () {
        final store = MemoryStore();
        final accounts = StreamController<String?>(sync: true);
        addTearDown(accounts.close);
        final cart = CartController(store: store)..watchAccount(accounts.stream);
        accounts.add('farmer-1');
        cart
          ..add(_tomato, quantity: 2)
          ..chooseDealer(_dealer)
          ..rememberCustomer(details);

        accounts.add(null);

        expect(cart.dealer, isNull);
        expect(cart.customer.name, '');
        expect(cart.customer.phone, '');
        expect(cart.quantityOf('tomato'), 2);
        final restarted = CartController(store: store);
        expect(restarted.dealer, isNull);
        expect(restarted.customer.name, '');
        expect(restarted.quantityOf('tomato'), 2);
      });

      test('logging in keeps the dealer a visitor chose first', () {
        final accounts = StreamController<String?>(sync: true);
        addTearDown(accounts.close);
        final cart = CartController()..watchAccount(accounts.stream);
        accounts.add(null);
        cart
          ..add(_tomato)
          ..chooseDealer(_dealer);

        accounts.add('farmer-1');

        expect(cart.dealer?.uid, _dealer.uid);
      });

      test('another account signing in forgets them', () {
        final accounts = StreamController<String?>(sync: true);
        addTearDown(accounts.close);
        final cart = CartController()..watchAccount(accounts.stream);
        accounts.add('farmer-1');
        cart
          ..add(_tomato)
          ..chooseDealer(_dealer)
          ..rememberCustomer(details);

        accounts.add('farmer-2');

        expect(cart.dealer, isNull);
        expect(cart.customer.name, '');
      });

      test('the same account after a restart keeps them', () {
        final store = MemoryStore();
        final before = StreamController<String?>(sync: true);
        addTearDown(before.close);
        CartController(store: store)
          ..watchAccount(before.stream)
          ..add(_tomato)
          ..chooseDealer(_dealer)
          ..rememberCustomer(details);
        before.add('farmer-1');

        final after = StreamController<String?>(sync: true);
        addTearDown(after.close);
        final restarted = CartController(store: store)
          ..watchAccount(after.stream);
        after.add('farmer-1');

        expect(restarted.dealer?.uid, _dealer.uid);
        expect(restarted.customer.name, 'Ali Khan');
      });

      test('a sign-out while the app was closed is noticed on restart', () {
        final store = MemoryStore();
        final before = StreamController<String?>(sync: true);
        addTearDown(before.close);
        CartController(store: store)
          ..watchAccount(before.stream)
          ..add(_tomato)
          ..chooseDealer(_dealer)
          ..rememberCustomer(details);
        before.add('farmer-1');

        final after = StreamController<String?>(sync: true);
        addTearDown(after.close);
        final restarted = CartController(store: store)
          ..watchAccount(after.stream);
        after.add(null);

        expect(restarted.dealer, isNull);
        expect(restarted.customer.name, '');
        expect(restarted.quantityOf('tomato'), 1);
      });

      group('saved before accounts were followed', () {
        MemoryStore leftovers() {
          final store = MemoryStore();
          CartController(store: store)
            ..add(_tomato)
            ..chooseDealer(_dealer)
            ..rememberCustomer(details);
          return store;
        }

        test('is forgotten when nobody is signed in', () {
          final accounts = StreamController<String?>(sync: true);
          addTearDown(accounts.close);
          final cart = CartController(store: leftovers())
            ..watchAccount(accounts.stream);

          accounts.add(null);

          expect(cart.dealer, isNull);
          expect(cart.customer.name, '');
          expect(cart.quantityOf('tomato'), 1);
        });

        test('is kept for the account that is signed in', () {
          final accounts = StreamController<String?>(sync: true);
          addTearDown(accounts.close);
          final cart = CartController(store: leftovers())
            ..watchAccount(accounts.stream);

          accounts.add('farmer-1');

          expect(cart.dealer?.uid, _dealer.uid);
          expect(cart.customer.name, 'Ali Khan');
        });
      });

      test('a dealer lookup that ends after signing out is not attached',
          () async {
        final lookup = Completer<OrderDealer?>();
        final accounts = StreamController<String?>(sync: true);
        addTearDown(accounts.close);
        final cart = CartController(dealerSuggester: () => lookup.future)
          ..watchAccount(accounts.stream);
        accounts.add('farmer-1');
        cart.add(_tomato); // starts the lookup for farmer-1

        accounts.add(null);
        lookup.complete(_dealer);
        await pumpEventQueue();

        expect(cart.dealer, isNull);
      });
    });

    group('suggested dealer', () {
      // The cart attaches the only dealer in the farmer's area by itself, the
      // moment the first seed goes in; the farmer can still change it.
      test('is attached when the first seed goes in', () async {
        var asked = 0;
        final cart = CartController(dealerSuggester: () async {
          asked++;
          return _dealer;
        });
        expect(cart.dealer, isNull);

        cart.add(_tomato);
        await Future<void>.delayed(Duration.zero);

        expect(asked, 1);
        expect(cart.dealer?.uid, 'dealer-1');
        expect(cart.dealerSuggested, isTrue);

        // More seeds do not look again; the dealer is already attached.
        cart.add(_okra);
        await Future<void>.delayed(Duration.zero);
        expect(asked, 1);
      });

      test('is not attached when the area has several dealers, or none',
          () async {
        final cart = CartController(dealerSuggester: () async => null)
          ..add(_tomato);
        await Future<void>.delayed(Duration.zero);

        expect(cart.dealer, isNull);
        expect(cart.dealerSuggested, isFalse);
      });

      test('never replaces a dealer the farmer chose', () async {
        final cart = CartController(dealerSuggester: () async => _dealer)
          ..chooseDealer(_otherDealer)
          ..add(_tomato);
        await Future<void>.delayed(Duration.zero);

        expect(cart.dealer?.uid, 'dealer-2');
        expect(cart.dealerSuggested, isFalse);
      });

      test('gives way to a dealer the farmer picks afterwards', () async {
        final cart = CartController(dealerSuggester: () async => _dealer)
          ..add(_tomato);
        await Future<void>.delayed(Duration.zero);
        expect(cart.dealerSuggested, isTrue);

        cart.chooseDealer(_otherDealer);

        expect(cart.dealer?.uid, 'dealer-2');
        expect(cart.dealerSuggested, isFalse);
      });

      test('a choice made while the lookup runs wins', () async {
        final lookup = Completer<OrderDealer?>();
        final cart = CartController(dealerSuggester: () => lookup.future)
          ..add(_tomato)
          ..chooseDealer(_otherDealer);

        lookup.complete(_dealer);
        await Future<void>.delayed(Duration.zero);

        expect(cart.dealer?.uid, 'dealer-2');
        expect(cart.dealerSuggested, isFalse);
      });

      test('one lookup runs at a time, and a failed one just means no pick',
          () async {
        var asked = 0;
        final lookup = Completer<OrderDealer?>();
        final cart = CartController(dealerSuggester: () {
          asked++;
          return lookup.future;
        })
          ..add(_tomato);
        unawaited(cart.suggestDealer());
        unawaited(cart.suggestDealer());
        expect(asked, 1);

        lookup.completeError(StateError('offline'));
        await Future<void>.delayed(Duration.zero);
        expect(cart.dealer, isNull);

        // Asking again later (say, once signed in) is allowed.
        await cart.suggestDealer(() async => _dealer);
        expect(cart.dealer?.uid, 'dealer-1');
        expect(cart.dealerSuggested, isTrue);
      });

      test('is cleared with the cart after an order', () async {
        final cart = CartController(dealerSuggester: () async => _dealer)
          ..add(_tomato);
        await Future<void>.delayed(Duration.zero);

        cart.clear();

        expect(cart.dealer, isNull);
        expect(cart.dealerSuggested, isFalse);
      });
    });

    group('syncWithCatalog', () {
      test('removes a variety that stopped being available, and says so', () {
        final cart = CartController()
          ..add(_tomato)
          ..add(_okra);

        final removed = cart.syncWithCatalog([_withdrawn(_tomato), _okra]);

        expect(removed, ['Redo F1']);
        expect(cart.items.single.productId, 'okra');
        expect(cart.removedNotice, ['Redo F1']);
      });

      test('removes a variety that was deleted from the catalog', () {
        final cart = CartController()
          ..add(_tomato)
          ..add(_okra);

        cart.syncWithCatalog([_okra]);

        expect(cart.items.single.productId, 'okra');
        expect(cart.removedNotice, ['Redo F1']);
      });

      test('leaves the cart alone while the catalog has not loaded', () {
        final cart = CartController()..add(_tomato);

        final removed = cart.syncWithCatalog(const []);

        expect(removed, isEmpty);
        expect(cart.quantityOf('tomato'), 1);
      });

      test('picks up a renamed variety and keeps its quantity', () {
        final cart = CartController()..add(_tomato, quantity: 3);

        cart.syncWithCatalog(const [
          Product(
              id: 'tomato',
              name: 'Redo F1 Plus',
              crop: 'Tomato',
              cropKey: 'tomato',
              packSize: '25 g'),
        ]);

        expect(cart.items.single.name, 'Redo F1 Plus');
        expect(cart.items.single.packSize, '25 g');
        expect(cart.items.single.quantity, 3);
        expect(cart.removedNotice, isEmpty);
      });

      test('the notice stays until it is dismissed', () {
        final cart = CartController()..add(_tomato);
        cart.syncWithCatalog([_withdrawn(_tomato), _okra]);

        cart.dismissRemovedNotice();

        expect(cart.removedNotice, isEmpty);
      });
    });

    test('watchCatalog applies catalog changes as they arrive', () async {
      final catalog = StreamController<List<Product>>();
      addTearDown(catalog.close);
      final cart = CartController()
        ..add(_tomato)
        ..watchCatalog(catalog.stream);
      addTearDown(cart.dispose);

      catalog.add([_withdrawn(_tomato)]);
      await Future<void>.delayed(Duration.zero);

      expect(cart.isEmpty, isTrue);
    });

    test('a failed catalog read leaves the cart as it was', () async {
      final catalog = StreamController<List<Product>>();
      addTearDown(catalog.close);
      final cart = CartController()
        ..add(_tomato)
        ..watchCatalog(catalog.stream);
      addTearDown(cart.dispose);

      catalog.addError(StateError('offline'));
      await Future<void>.delayed(Duration.zero);

      expect(cart.quantityOf('tomato'), 1);
    });
  });

  // Adding to the order from a variety's page is covered in
  // product_sheet_test.dart.

  group('CartButton', () {
    testWidgets('shows how many packs are in the cart', (tester) async {
      final cart = CartController();
      await tester.pumpWidget(_app(
        cart,
        Scaffold(appBar: AppBar(actions: const [CartButton()])),
      ));

      cart
        ..add(_tomato, quantity: 2)
        ..add(_okra);
      await tester.pump();

      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('opens the cart', (tester) async {
      final cart = CartController()..add(_tomato);
      await tester.pumpWidget(_app(
        cart,
        Scaffold(appBar: AppBar(actions: const [CartButton()])),
      ));

      await tester.tap(find.byTooltip('Cart'));
      await tester.pumpAndSettle();

      expect(find.text('Your cart'), findsOneWidget);
      expect(find.text('Redo F1'), findsOneWidget);
    });
  });

  group('CartScreen', () {
    testWidgets('an empty cart says so and offers no checkout',
        (tester) async {
      await tester.pumpWidget(_app(CartController(), const CartScreen()));

      expect(find.text('Your cart is empty'), findsOneWidget);
      expect(find.text('Continue'), findsNothing);
    });

    testWidgets('lists each variety with its details and a total',
        (tester) async {
      final cart = CartController()
        ..add(_tomato, quantity: 2)
        ..add(_okra);
      await tester.pumpWidget(_app(cart, const CartScreen()));

      expect(find.text('Redo F1'), findsOneWidget);
      expect(find.text('Tomato • 10 g'), findsOneWidget);
      expect(find.text('Green Okra'), findsOneWidget);
      expect(find.text('2 varieties • 3 packs'), findsOneWidget);
    });

    testWidgets('asks for a dealer until one is chosen, then offers to change',
        (tester) async {
      final cart = CartController()..add(_tomato);
      var pickerOpened = 0;
      await tester.pumpWidget(_app(
        cart,
        CartScreen(dealerPicker: (context) async {
          pickerOpened++;
          CartScope.read(context).chooseDealer(_dealer);
        }),
      ));

      // No way to send to Cassia Seed directly: the card asks for a dealer.
      expect(find.text('Choose the dealer for your order'), findsOneWidget);
      expect(find.text('Choose a dealer'), findsOneWidget);
      expect(find.text('Your dealer confirms the price on WhatsApp.'),
          findsOneWidget);
      expect(find.textContaining('Cassia Seed directly'), findsNothing);
      expect(find.text('Ordering from'), findsNothing);

      await tester.tap(find.text('Choose a dealer'));
      await tester.pumpAndSettle();

      // The card gives way to the banner, and the price line names the dealer.
      expect(pickerOpened, 1);
      expect(find.text('Choose a dealer'), findsNothing);
      expect(find.text('Ordering from'), findsOneWidget);
      expect(find.text('Hyd Seeds'), findsOneWidget);
      expect(find.text('Hyd Seeds confirms the price on WhatsApp.'),
          findsOneWidget);

      // "Change" picks again; there is no way to drop the dealer.
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      expect(pickerOpened, 2);
      expect(find.byTooltip('Send to Cassia Seed instead'), findsNothing);
      expect(cart.dealer?.uid, 'dealer-1');
    });

    testWidgets('an empty cart does not offer to choose a dealer',
        (tester) async {
      await tester.pumpWidget(_app(CartController(), const CartScreen()));
      expect(find.text('Choose a dealer'), findsNothing);
    });

    testWidgets('shows the only dealer in the farmer\'s area, chosen for them',
        (tester) async {
      // The cart restored with seeds but no dealer yet (the farmer signed in
      // since): opening it attaches the dealer and says it was chosen.
      final cart = CartController()..add(_tomato);
      var pickerOpened = 0;
      await tester.pumpWidget(_app(
        cart,
        CartScreen(
          dealerSuggester: () async => _dealer,
          dealerPicker: (context) async {
            pickerOpened++;
            CartScope.read(context).chooseDealer(_otherDealer);
          },
        ),
      ));
      await tester.pumpAndSettle();

      expect(cart.dealer?.uid, 'dealer-1');
      expect(find.text('Choose the dealer for your order'), findsNothing);
      expect(find.text('Ordering from'), findsOneWidget);
      expect(find.text('Hyd Seeds'), findsOneWidget);
      expect(find.textContaining('The only dealer in your area, chosen for you'),
          findsOneWidget);
      expect(find.text('Hyd Seeds confirms the price on WhatsApp.'),
          findsOneWidget);

      // Change still lets the farmer pick anyone else; the note then goes.
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();

      expect(pickerOpened, 1);
      expect(find.text('Badin Agro'), findsOneWidget);
      expect(find.textContaining('chosen for you'), findsNothing);
    });

    testWidgets('with several dealers nearby the cart asks the farmer',
        (tester) async {
      final cart = CartController()..add(_tomato);
      await tester.pumpWidget(_app(
          cart, CartScreen(dealerSuggester: () async => null)));
      await tester.pumpAndSettle();

      expect(cart.dealer, isNull);
      expect(find.text('Choose the dealer for your order'), findsOneWidget);
      expect(find.text('Ordering from'), findsNothing);
    });

    testWidgets('Continue takes a signed-in farmer on to checkout',
        (tester) async {
      final cart = CartController()
        ..add(_tomato)
        ..chooseDealer(_dealer);
      await tester.pumpWidget(_app(
          cart,
          CartScreen(
              orderService: _FakeOrders(),
              dealerSuggester: () async => null,
              farmerGate: _signedIn)));

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Your details'), findsOneWidget);
    });

    testWidgets('Continue stops anyone who is not logged in as a farmer',
        (tester) async {
      final cart = CartController()
        ..add(_tomato)
        ..chooseDealer(_dealer);
      var asked = 0;
      await tester.pumpWidget(_app(
          cart,
          CartScreen(
              orderService: _FakeOrders(),
              dealerSuggester: () async => null,
              farmerGate: (context) async {
                asked++;
                return false;
              })));

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Asked to log in, and still on the cart with everything in it.
      expect(asked, 1);
      expect(find.text('Your details'), findsNothing);
      expect(find.text('Your cart'), findsOneWidget);
      expect(cart.quantityOf('tomato'), 1);
    });

    testWidgets('a signed-out visitor is told to log in before ordering',
        (tester) async {
      // The real check: nobody is signed in here, so the sheet comes up.
      final cart = CartController()
        ..add(_tomato)
        ..chooseDealer(_dealer);
      await tester.pumpWidget(_app(
          cart,
          CartScreen(
              orderService: _FakeOrders(),
              dealerSuggester: () async => null)));

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.text('Login to place your order'), findsOneWidget);
      expect(find.textContaining('Only a farmer account can place an order'),
          findsOneWidget);
      expect(find.text('Farmer login'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(find.text('Login to place your order'), findsNothing);
      expect(find.text('Your details'), findsNothing);
      expect(cart.quantityOf('tomato'), 1);
    });

    testWidgets('a quantity can be typed for a large order', (tester) async {
      final cart = CartController()..add(_tomato);
      await tester.pumpWidget(_app(cart, const CartScreen()));

      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '50');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(cart.quantityOf('tomato'), 50);
      expect(find.text('1 variety • 50 packs'), findsOneWidget);
    });

    testWidgets('a withdrawn variety disappears and the farmer is told why',
        (tester) async {
      final cart = CartController()
        ..add(_tomato)
        ..add(_okra);
      await tester.pumpWidget(_app(cart, const CartScreen()));

      cart.syncWithCatalog([_withdrawn(_tomato), _okra]);
      await tester.pump();

      expect(find.text('Redo F1'), findsNothing);
      expect(
        find.text('Not available yet, so removed from your cart: Redo F1'),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip('Dismiss'));
      await tester.pump();

      expect(find.textContaining('removed from your cart'), findsNothing);
    });
  });

  group('Checkout', () {
    testWidgets('sending saves the order, opens WhatsApp and empties the cart',
        (tester) async {
      final cart = CartController()
        ..add(_tomato, quantity: 2)
        ..add(_okra);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders);

      await _tapSend(tester);

      final sent = orders.saved.single;
      expect(sent.customer.name, 'Ali Khan');
      expect(sent.customer.phone, '0300 1234567');
      expect(sent.items.map((i) => '${i.name} x${i.quantity}'),
          ['Redo F1 x2', 'Green Okra x1']);
      expect(orders.opened.single.ref, sent.ref);

      expect(find.text('Press send in WhatsApp'), findsOneWidget);
      expect(find.text('Order no: ${sent.ref}'), findsOneWidget);
      expect(cart.isEmpty, isTrue);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.text('Your cart is empty'), findsOneWidget);
    });

    testWidgets('nothing is sent unless a farmer is logged in',
        (tester) async {
      // Signed in when the cart was opened, signed out by the time they send.
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      var signedIn = true;
      var asked = 0;
      await _openCheckout(tester, cart, orders, farmerGate: (context) async {
        asked++;
        return signedIn;
      });
      signedIn = false;
      asked = 0;

      await _tapSend(tester);

      expect(asked, 1);
      expect(orders.saved, isEmpty);
      expect(orders.opened, isEmpty);
      expect(find.text('Send order on WhatsApp'), findsOneWidget);
      expect(cart.quantityOf('tomato'), 1);

      // Once they have logged in, the same order goes through.
      signedIn = true;
      await _tapSend(tester);

      expect(orders.saved, hasLength(1));
      expect(orders.opened, hasLength(1));
      expect(cart.isEmpty, isTrue);
    });

    testWidgets('missing or invalid details stop the order', (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders,
          name: '', phone: '12345', city: ' ');

      await _tapSend(tester);

      expect(find.text('Please enter your name'), findsOneWidget);
      expect(find.text('Please enter a valid phone number'), findsOneWidget);
      expect(find.text('Please enter your city or village'), findsOneWidget);
      expect(orders.saved, isEmpty);
      expect(orders.opened, isEmpty);
      expect(cart.quantityOf('tomato'), 1);
    });

    testWidgets('the farmer\'s details are filled in for their next order',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders);
      await _tapSend(tester);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      cart.add(_okra);
      await tester.pump();
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'Ali Khan'), findsOneWidget);
      expect(
          find.widgetWithText(TextFormField, '0300 1234567'), findsOneWidget);
      expect(
          find.widgetWithText(TextFormField, 'Tando Allahyar'), findsOneWidget);
    });

    group('details from the farmer\'s account', () {
      const mine = CustomerDetails(
          name: 'Sana Memon', phone: '03255557303', city: 'Goth Ali, Badin');

      testWidgets('start the form on a first order', (tester) async {
        final cart = CartController()..add(_tomato);
        await _openCheckoutWithAccount(tester, cart, () async => mine);
        await tester.pumpAndSettle();

        expect(
            find.widgetWithText(TextFormField, 'Sana Memon'), findsOneWidget);
        expect(
            find.widgetWithText(TextFormField, '03255557303'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Goth Ali, Badin'),
            findsOneWidget);
      });

      testWidgets('go out with the order when nothing is changed',
          (tester) async {
        final cart = CartController()..add(_tomato);
        final orders = _FakeOrders();
        await tester.binding.setSurfaceSize(const Size(480, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        cart.chooseDealer(_dealer);
        await tester.pumpWidget(_app(
            cart,
            CheckoutScreen(
                orderService: orders,
                dealerSuggester: () async => null,
                farmerGate: _signedIn,
                farmerDetails: () async => mine)));
        await tester.pumpAndSettle();

        await _tapSend(tester);

        expect(orders.saved.single.customer.name, 'Sana Memon');
        expect(orders.saved.single.customer.phone, '03255557303');
        expect(orders.saved.single.customer.city, 'Goth Ali, Badin');
      });

      testWidgets('only fill what the last order left empty', (tester) async {
        final cart = CartController()
          ..add(_tomato)
          ..rememberCustomer(
              const CustomerDetails(name: 'Ali Khan', phone: '0300 1234567'));
        await _openCheckoutWithAccount(tester, cart, () async => mine);
        await tester.pumpAndSettle();

        expect(find.widgetWithText(TextFormField, 'Ali Khan'), findsOneWidget);
        expect(
            find.widgetWithText(TextFormField, '0300 1234567'), findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Goth Ali, Badin'),
            findsOneWidget);
        expect(find.widgetWithText(TextFormField, 'Sana Memon'), findsNothing);
      });

      testWidgets('never replace what the farmer typed while they loaded',
          (tester) async {
        final lookup = Completer<CustomerDetails?>();
        final cart = CartController()..add(_tomato);
        await _openCheckoutWithAccount(tester, cart, () => lookup.future);
        await tester.pump();
        await tester.enterText(
            find.widgetWithText(TextFormField, 'Your name'), 'Bilal');

        lookup.complete(mine);
        await tester.pumpAndSettle();

        expect(find.widgetWithText(TextFormField, 'Bilal'), findsOneWidget);
        expect(
            find.widgetWithText(TextFormField, '03255557303'), findsOneWidget);
      });

      testWidgets('leave the form empty when the lookup fails', (tester) async {
        final cart = CartController()..add(_tomato);
        await _openCheckoutWithAccount(
            tester, cart, () async => throw StateError('offline'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.widgetWithText(TextFormField, 'Your name'), findsOneWidget);
      });

      test('a profile becomes the phone and place a farmer would write', () {
        final details = customerDetailsFrom(const FarmerProfile(
          uid: 'f1',
          name: ' Sana Memon ',
          phone: '923255557303',
          district: 'Badin',
          town: 'Badin',
          village: 'Goth Ali',
        ));

        expect(details.name, 'Sana Memon');
        expect(details.phone, '03255557303');
        expect(CustomerDetails.isValidPhone(details.phone), isTrue);
        expect(details.city, 'Goth Ali, Badin');
      });

      test('a profile with no village or town falls back to the district', () {
        final details = customerDetailsFrom(const FarmerProfile(
            uid: 'f1', name: 'Sana', phone: '923255557303', district: 'Badin'));

        expect(details.city, 'Badin');
      });

      test('a town that repeats the village is written once', () {
        final details = customerDetailsFrom(const FarmerProfile(
            uid: 'f1',
            name: 'Sana',
            phone: '923255557303',
            town: 'badin',
            village: 'Badin'));

        expect(details.city, 'Badin');
      });
    });

    testWidgets('without WhatsApp, a saved order is still confirmed',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders()..whatsAppOpens = false;
      await _openCheckout(tester, cart, orders);

      await _tapSend(tester);

      expect(find.text('Order received'), findsOneWidget);
      expect(find.textContaining('0300 1234567'), findsOneWidget);
      expect(cart.isEmpty, isTrue);
    });

    testWidgets('an offline order still goes out through WhatsApp',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders()..saveOutcome = SaveOutcome.pending;
      await _openCheckout(tester, cart, orders);

      await _tapSend(tester);

      expect(find.text('Press send in WhatsApp'), findsOneWidget);
      expect(cart.isEmpty, isTrue);
    });

    testWidgets(
        'if nothing got through, the cart is kept and a retry reuses the '
        'order number', (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders()
        ..saveOutcome = SaveOutcome.failed
        ..whatsAppOpens = false;
      await _openCheckout(tester, cart, orders);

      await _tapSend(tester);

      expect(find.textContaining('could not be sent'), findsOneWidget);
      expect(cart.quantityOf('tomato'), 1);

      orders
        ..saveOutcome = SaveOutcome.saved
        ..whatsAppOpens = true;
      await _tapSend(tester);

      expect(find.text('Press send in WhatsApp'), findsOneWidget);
      expect(orders.saved, hasLength(2));
      expect(orders.saved.last.ref, orders.saved.first.ref);
    });

    testWidgets('an unsaved order with no WhatsApp is not called received',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders()
        ..saveOutcome = SaveOutcome.pending
        ..whatsAppOpens = false;
      await _openCheckout(tester, cart, orders);

      await _tapSend(tester);

      expect(find.text('Order received'), findsNothing);
      expect(find.textContaining('could not be sent'), findsOneWidget);
      expect(cart.quantityOf('tomato'), 1);
    });

    testWidgets('an order placed with a dealer goes to that dealer',
        (tester) async {
      const dealer = OrderDealer(
          uid: 'dealer-1', name: 'Hyd Seeds', place: 'Tando Jam · Hyderabad');
      final cart = CartController()
        ..add(_tomato)
        ..chooseDealer(dealer);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders);

      // The farmer is shown where the order is going.
      expect(find.text('Ordering from'), findsOneWidget);
      expect(find.text('Hyd Seeds'), findsOneWidget);
      expect(find.textContaining('Hyd Seeds, a Cassia Seed dealer'),
          findsOneWidget);

      await _tapSend(tester);

      expect(orders.saved.single.dealer?.uid, 'dealer-1');
      expect(orders.opened.single.dealer?.name, 'Hyd Seeds');
      expect(find.textContaining('Hyd Seeds will reply'), findsOneWidget);
      // The choice was for this order only.
      expect(cart.dealer, isNull);
    });

    testWidgets('checkout will not send without a dealer; it asks for one',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      var pickerOpened = 0;
      await _openCheckout(tester, cart, orders,
          withDealer: false, dealerPicker: (context) async => pickerOpened++);

      // Only a dealer is offered; there is no "Cassia Seed directly".
      expect(find.text('Send order to'), findsOneWidget);
      expect(find.text('Choose the dealer for your order'), findsOneWidget);
      expect(find.textContaining('Cassia Seed directly'), findsNothing);
      expect(find.text('Ordering from'), findsNothing);
      expect(find.text('Send order on WhatsApp'), findsNothing);
      expect(find.textContaining('Every order goes to a Cassia Seed dealer'),
          findsOneWidget);

      // The main button asks for a dealer; coming back without one is an
      // error, and nothing was sent.
      await tester.tap(find.widgetWithText(FilledButton, 'Choose a dealer'));
      await tester.pumpAndSettle();

      expect(pickerOpened, 1);
      expect(find.text('Choose a dealer to send your order to.'),
          findsOneWidget);
      expect(orders.saved, isEmpty);
      expect(orders.opened, isEmpty);
      expect(cart.quantityOf('tomato'), 1);
    });

    testWidgets('a dealer can be picked at checkout, after the cart is filled',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      var pickerOpened = 0;
      await _openCheckout(tester, cart, orders, withDealer: false,
          dealerPicker: (context) async {
        // Stands in for Find a Dealer: the farmer taps "Order from this
        // dealer" there, which sets the cart's dealer and comes back.
        pickerOpened++;
        CartScope.read(context).chooseDealer(_dealer);
      });

      await tester.tap(find.text('Choose the dealer for your order'));
      await tester.pumpAndSettle();

      expect(pickerOpened, 1);
      expect(find.text('Ordering from'), findsOneWidget);
      expect(find.text('Hyd Seeds'), findsOneWidget);
      expect(find.textContaining('Hyd Seeds, a Cassia Seed dealer'),
          findsOneWidget);
      // The farmer picked this one, so it is not called our suggestion.
      expect(find.textContaining('chosen for you'), findsNothing);
      // With a dealer chosen, the banner offers to change dealer, and the
      // order can go.
      expect(find.text('Change'), findsOneWidget);
      expect(find.text('Send order on WhatsApp'), findsOneWidget);

      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      expect(pickerOpened, 2);

      await _tapSend(tester);
      expect(orders.saved.single.dealer?.uid, 'dealer-1');
      expect(orders.opened.single.dealer?.name, 'Hyd Seeds');
    });

    testWidgets('checkout picks the only dealer in the farmer\'s area for them',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders,
          withDealer: false,
          dealerPicker: (context) async {},
          dealerSuggester: () async => _dealer);

      // Chosen without the farmer doing anything, and they are told so.
      expect(cart.dealer?.uid, 'dealer-1');
      expect(find.text('Ordering from'), findsOneWidget);
      expect(find.text('Hyd Seeds'), findsOneWidget);
      expect(find.textContaining('The only dealer in your area, chosen for you'),
          findsOneWidget);
      expect(find.text('Change'), findsOneWidget);
      expect(find.text('Choose the dealer for your order'), findsNothing);

      await _tapSend(tester);
      expect(orders.saved.single.dealer?.uid, 'dealer-1');
      expect(orders.opened.single.dealer?.phone, '0300 7654321');
    });

    testWidgets('a dealer the farmer picks replaces the suggested one',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders,
          withDealer: false,
          dealerPicker: (context) async =>
              CartScope.read(context).chooseDealer(_otherDealer),
          dealerSuggester: () async => _dealer);
      expect(find.text('Hyd Seeds'), findsOneWidget);

      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();

      expect(find.text('Badin Agro'), findsOneWidget);
      expect(find.text('Hyd Seeds'), findsNothing);
      expect(find.textContaining('chosen for you'), findsNothing);

      await _tapSend(tester);
      expect(orders.saved.single.dealer?.uid, 'dealer-2');
    });

    testWidgets('with more than one dealer nearby, nothing is picked for them',
        (tester) async {
      // The suggester returns null when the district has several dealers (or
      // none); Find a Dealer then lists the nearby ones first, the rest below.
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders,
          withDealer: false,
          dealerPicker: (context) async {},
          dealerSuggester: () async => null);

      expect(cart.dealer, isNull);
      expect(find.text('Choose the dealer for your order'), findsOneWidget);
      expect(find.text('Ordering from'), findsNothing);
    });

    testWidgets('a suggestion never replaces a dealer already chosen',
        (tester) async {
      final cart = CartController()
        ..add(_tomato)
        ..chooseDealer(_otherDealer);
      final orders = _FakeOrders();
      var asked = 0;
      await _openCheckout(tester, cart, orders,
          dealerPicker: (context) async {},
          dealerSuggester: () async {
            asked++;
            return _dealer;
          });

      expect(asked, 0);
      expect(cart.dealer?.uid, 'dealer-2');
      expect(find.text('Badin Agro'), findsOneWidget);
      expect(find.textContaining('chosen for you'), findsNothing);
    });

    testWidgets('a variety withdrawn during checkout cannot be ordered',
        (tester) async {
      final cart = CartController()..add(_tomato);
      final orders = _FakeOrders();
      await _openCheckout(tester, cart, orders);

      cart.syncWithCatalog([_withdrawn(_tomato), _okra]);
      await tester.pump();

      expect(find.text('Nothing left to order'), findsOneWidget);
      expect(find.text('Send order on WhatsApp'), findsNothing);
      expect(
        find.text('Not available yet, so removed from your cart: Redo F1'),
        findsOneWidget,
      );
    });
  });
}
