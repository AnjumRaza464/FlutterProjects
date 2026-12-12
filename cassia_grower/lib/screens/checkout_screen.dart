import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../l10n/app_strings.dart';
import '../models/cart_item.dart';
import '../models/seed_order.dart';
import '../services/farmer_details.dart';
import '../services/order_service.dart';
import '../services/suggested_dealer.dart';
import '../state/cart_controller.dart';
import '../state/cart_scope.dart';
import '../theme/app_palette.dart';
import '../widgets/dealer_banner.dart';
import '../widgets/farmer_login_gate.dart';
import '../widgets/removed_notice.dart';
import 'find_dealer_screen.dart';
import 'order_sent_screen.dart';

/// The last step of ordering: the dealer the order goes to, the farmer's
/// contact details, a summary of the cart, and "Send order on WhatsApp".
///
/// Only a signed-in farmer can send an order; anyone else is asked to log in
/// first. Every order goes to a Cassia Seed dealer, never to Cassia Seed
/// directly.
/// The cart attaches the only dealer in the farmer's area by itself (see
/// [CartController.suggestDealer]); checkout tries once more in case that
/// hadn't happened yet. Otherwise the farmer chooses in Find a Dealer, and
/// nothing is sent until they have.
///
/// Sending saves the order to Firestore (for the admin panel and the dealer's
/// own order list) and opens WhatsApp with the order written out, ready for
/// the farmer to send to the dealer. The contact details are remembered on
/// the phone for the next order.
///
/// The farmer doesn't type what they already gave: the form starts with the
/// details of their last order, and anything still empty is filled in from
/// their account (name, phone, and village or town). They can change any of
/// it for this order.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({
    super.key,
    this.orderService,
    this.dealerPicker,
    this.dealerSuggester,
    this.farmerGate,
    this.farmerDetails,
  });

  /// Replaceable in tests; defaults to the real Firestore + WhatsApp service.
  final OrderService? orderService;

  /// Replaceable in tests; defaults to opening Find a Dealer, which needs
  /// Firebase.
  final DealerPicker? dealerPicker;

  /// Replaceable in tests; defaults to the Firebase-backed lookup of the one
  /// dealer in the farmer's area.
  final DealerSuggester? dealerSuggester;

  /// Checks that a farmer is signed in before anything is sent, asking them
  /// to log in when not. Replaceable in tests; defaults to the Firebase-backed
  /// [requireFarmerLogin].
  final FarmerGate? farmerGate;

  /// Finds the signed-in farmer's own details to start the form with.
  /// Replaceable in tests; defaults to the Firebase-backed
  /// [loadFarmerDetailsForOrder].
  final FarmerDetailsLoader? farmerDetails;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late final OrderService _service = widget.orderService ?? OrderService();
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _city = TextEditingController();
  final _note = TextEditingController();

  // One order number for this visit, so trying again after a failure doesn't
  // look like a second order.
  final String _ref = SeedOrder.newRef();

  bool _sending = false;
  bool _failed = false;
  List<CartItem>? _sentItems;

  /// True after the farmer tried to send with no dealer chosen.
  bool _dealerMissing = false;

  AppPalette get _c => context.colors;
  AppStrings get _s => context.s;

  Future<void> _pickDealer() async {
    if (_sending) return;
    final cart = CartScope.read(context);
    final before = cart.dealer?.uid;
    await (widget.dealerPicker ?? pickDealerForOrder)(context);
    if (!mounted) return;
    final after = cart.dealer?.uid;
    if (after == null || after == before) return;
    setState(() => _dealerMissing = false);
  }

  @override
  void initState() {
    super.initState();
    final cart = CartScope.read(context);
    final last = cart.customer;
    _name.text = last.name;
    _phone.text = last.phone;
    _city.text = last.city;
    // Attaches the only dealer in the farmer's area, if the cart hasn't yet
    // (nothing happens when a dealer is already chosen).
    unawaited(_suggestDealer(cart));
    unawaited(_fillFromAccount());
  }

  /// Fills the fields the last order left empty from the farmer's account.
  /// Anything already there (remembered, or typed while this was loading) is
  /// left alone.
  Future<void> _fillFromAccount() async {
    if (_name.text.isNotEmpty &&
        _phone.text.isNotEmpty &&
        _city.text.isNotEmpty) {
      return;
    }
    final CustomerDetails? mine;
    try {
      mine = await (widget.farmerDetails ?? loadFarmerDetailsForOrder)();
    } catch (_) {
      return; // Nothing to offer; the farmer types their details.
    }
    if (mine == null || !mounted) return;
    if (_name.text.isEmpty) _name.text = mine.name;
    if (_phone.text.isEmpty) _phone.text = mine.phone;
    if (_city.text.isEmpty) _city.text = mine.city;
  }

  Future<void> _suggestDealer(CartController cart) async {
    await cart.suggestDealer(widget.dealerSuggester ?? suggestDealerForOrder);
    if (mounted && cart.dealer != null && _dealerMissing) {
      setState(() => _dealerMissing = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _city.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final cart = CartScope.read(context);
    if (_sending || cart.isEmpty) return;
    // No order without a farmer account. The cart already checked, but the
    // farmer may have signed out since, so nothing is saved or sent to
    // WhatsApp until this passes.
    final allowed = await (widget.farmerGate ?? requireFarmerLogin)(context);
    if (!allowed || !mounted || _sending || cart.isEmpty) return;
    final dealer = cart.dealer;
    if (dealer == null) {
      // No order without a dealer: point at the card and open the picker.
      setState(() => _dealerMissing = true);
      await _pickDealer();
      return;
    }
    if (!_form.currentState!.validate()) return;

    final customer = CustomerDetails(
      name: _name.text.trim(),
      phone: _phone.text.trim(),
      city: _city.text.trim(),
      note: _note.text.trim(),
    );
    // The note is about this order only, so it isn't remembered.
    cart.rememberCustomer(CustomerDetails(
      name: customer.name,
      phone: customer.phone,
      city: customer.city,
    ));
    final order = SeedOrder(
      ref: _ref,
      customer: customer,
      items: cart.items,
      dealer: dealer,
    );

    setState(() {
      _sending = true;
      _failed = false;
    });
    final saved = await _service.save(order);
    final opened = await _service.openWhatsApp(order);
    if (!mounted) return;

    // The order counts as sent if it reached the dealer either way: WhatsApp
    // is open with it, or it is confirmed saved for the dealer (and the
    // Cassia Seed team) to pick up.
    if (!opened && saved != SaveOutcome.saved) {
      setState(() {
        _sending = false;
        _failed = true;
      });
      return;
    }

    // Keep showing what was ordered while this page slides away, rather than
    // flashing the emptied cart.
    _sentItems = order.items;
    cart.clear();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => OrderSentScreen(
          order: order,
          whatsAppOpened: opened,
          orderService: _service,
        ),
      ),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _sentItems ?? CartScope.of(context).items;
    return Scaffold(
      appBar: AppBar(title: Text(_s.yourDetails)),
      body: Column(
        children: [
          const RemovedNotice(),
          Expanded(child: items.isEmpty ? _nothingLeft() : _formView(items)),
        ],
      ),
    );
  }

  /// Shown if every variety was withdrawn while the farmer was on this page.
  Widget _nothingLeft() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.shopping_cart_outlined, size: 56, color: _c.muted),
            const SizedBox(height: 12),
            Text(_s.nothingLeftToOrder,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 17, color: _c.ink)),
            const SizedBox(height: 18),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(_s.backToCart),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formView(List<CartItem> items) {
    final cart = CartScope.of(context);
    final dealer = cart.dealer;
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          _dealerSection(dealer),
          const SizedBox(height: 14),
          _field(
            controller: _name,
            label: _s.yourName,
            icon: Icons.person_outline,
            capitalization: TextCapitalization.words,
            validator: (v) => v.isEmpty ? _s.enterName : null,
          ),
          _field(
            controller: _phone,
            label: _s.phoneNumber,
            icon: Icons.call_outlined,
            keyboardType: TextInputType.phone,
            // A phone number is typed left to right in either language.
            textDirection: TextDirection.ltr,
            validator: (v) =>
                CustomerDetails.isValidPhone(v) ? null : _s.enterValidPhone,
          ),
          _field(
            controller: _city,
            label: _s.cityOrVillage,
            icon: Icons.location_on_outlined,
            capitalization: TextCapitalization.words,
            validator: (v) => v.isEmpty ? _s.enterCity : null,
          ),
          _field(
            controller: _note,
            label: _s.noteOptional,
            icon: Icons.notes_outlined,
            maxLines: 3,
            maxLength: 300,
            capitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 6),
          _summary(items),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 15, color: _c.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  dealer == null
                      ? _s.checkoutInfoNoDealer
                      : _s.checkoutInfoDealer(dealer.name),
                  style:
                      TextStyle(color: _c.muted, fontSize: 12, height: 1.4),
                ),
              ),
            ],
          ),
          if (_failed) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _c.danger.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _c.danger.withValues(alpha: 0.5)),
              ),
              child: Text(_s.orderNotSent(AppConfig.phone),
                  style: TextStyle(color: _c.danger, height: 1.4)),
            ),
          ],
          const SizedBox(height: 18),
          // With no dealer yet, the main button asks for one instead of
          // pretending the order can be sent.
          if (dealer == null)
            FilledButton.icon(
              onPressed: _send,
              icon: const Icon(Icons.storefront_outlined),
              label: Text(_s.chooseDealer),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
            )
          else
            FilledButton.icon(
              onPressed: _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.chat),
              label: Text(_sending ? _s.sending : _s.sendOrderOnWhatsApp),
              style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52)),
            ),
        ],
      ),
    );
  }

  /// "Send order to": the dealer this order goes to. The choice lives on the
  /// cart, so the banner, the saved order and the WhatsApp message all follow
  /// it. Until there is one, a card asks the farmer to choose.
  Widget _dealerSection(OrderDealer? dealer) {
    final suggested = CartScope.of(context).dealerSuggested;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_s.sendOrderTo,
            style: TextStyle(fontWeight: FontWeight.w800, color: _c.ink)),
        const SizedBox(height: 8),
        if (dealer == null) ...[
          ChooseDealerCard(onTap: _pickDealer, highlight: _dealerMissing),
          if (_dealerMissing) ...[
            const SizedBox(height: 6),
            Text(_s.chooseDealerFirst,
                style: TextStyle(color: _c.danger, fontSize: 12)),
          ],
        ] else ...[
          DealerBanner(dealer: dealer, onChange: _pickDealer),
          if (suggested) ...[
            const SizedBox(height: 6),
            Text(_s.suggestedDealerNote,
                style: TextStyle(color: _c.muted, fontSize: 12, height: 1.35)),
          ],
        ],
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    TextCapitalization capitalization = TextCapitalization.none,
    TextDirection? textDirection,
    int maxLines = 1,
    int? maxLength,
    String? Function(String value)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        textCapitalization: capitalization,
        textDirection: textDirection,
        maxLines: maxLines,
        maxLength: maxLength,
        validator:
            validator == null ? null : (v) => validator((v ?? '').trim()),
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, color: _c.green),
          filled: true,
          fillColor: _c.card,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _summary(List<CartItem> items) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_s.yourOrder,
              style: TextStyle(fontWeight: FontWeight.w800, color: _c.ink)),
          const SizedBox(height: 8),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      item.packSize.isNotEmpty
                          ? '${item.name} (${item.packSize})'
                          : item.name,
                      style: TextStyle(color: _c.ink),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('× ${item.quantity}',
                      style: TextStyle(
                          fontWeight: FontWeight.w700, color: _c.ink)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
