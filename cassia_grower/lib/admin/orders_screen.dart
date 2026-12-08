import 'package:material_ui/material_ui.dart';

import '../services/launchers.dart';
import '../theme/app_colors.dart';
import 'admin_bar_button.dart';
import 'admin_order.dart';
import 'order_admin_service.dart';

/// Admin view of the orders farmers send from the app: who ordered what, with
/// a status to track each one and quick ways to reply to the customer.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, this.service});

  /// Replaceable in tests; defaults to the real Firestore service.
  final OrderAdminService? service;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late final OrderAdminService _service = widget.service ?? OrderAdminService();
  // Held here so rebuilding the screen doesn't restart the live query.
  late final Stream<List<AdminOrder>> _orders = _service.watchOrders();

  /// The status being shown; null shows every order.
  OrderStatus? _filter;

  /// Whether to show only direct orders, only orders placed with a dealer,
  /// or (null) both.
  bool? _viaDealer;

  /// Show only the orders placed with this dealer (their uid); null shows
  /// every dealer's.
  String? _dealerUid;

  bool _matches(AdminOrder o) =>
      (_filter == null || o.status == _filter) &&
      (_viaDealer == null || o.viaDealer == _viaDealer) &&
      (_dealerUid == null || o.order.dealer?.uid == _dealerUid);

  Future<void> _setStatus(AdminOrder order, OrderStatus status) async {
    try {
      await _service.setStatus(order.id, status);
    } catch (e) {
      _say('Could not update the order: $e');
    }
  }

  Future<void> _confirmDelete(AdminOrder order) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete order?'),
        content: Text(
          'Order ${order.order.ref} from '
          '${order.order.customer.name} will be permanently removed. This '
          'cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _service.delete(order.id);
      _say('Deleted order ${order.order.ref}.');
    } catch (e) {
      _say('Could not delete the order: $e');
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Orders')),
      body: StreamBuilder<List<AdminOrder>>(
        stream: _orders,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _message(
              'Could not load orders.\n\n'
              'Check that the Firestore rules let signed-in admins read the '
              '"orders" collection (see ADMIN.md).\n\n${snapshot.error}',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snapshot.data!;
          final shown = all.where(_matches).toList();

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                children: [
                  _filterBar(all),
                  Expanded(
                    child: shown.isEmpty
                        ? _message(_emptyMessage(all))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: shown.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, i) => _card(shown[i]),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// e.g. "No cancelled dealer orders." for the filters in force.
  String _emptyMessage([List<AdminOrder> all = const []]) {
    if (_filter == null && _viaDealer == null && _dealerUid == null) {
      return 'No orders yet. Orders farmers send from the app will appear '
          'here.';
    }
    final kind = [
      if (_filter != null) _filter!.label.toLowerCase(),
      if (_viaDealer != null && _dealerUid == null)
        _viaDealer! ? 'dealer' : 'direct',
    ].join(' ');
    if (_dealerUid != null) {
      final dealer = all
          .where((o) => o.order.dealer?.uid == _dealerUid)
          .map((o) => o.dealerLabel)
          .firstOrNull;
      return 'No $kind orders for ${dealer ?? 'this dealer'}.'.replaceAll(
        '  ',
        ' ',
      );
    }
    return 'No $kind orders.';
  }

  Widget _message(String text) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.4),
        ),
      ),
    );
  }

  Widget _filterBar(List<AdminOrder> all) {
    int count(OrderStatus s) => all.where((o) => o.status == s).length;
    final viaDealer = all.where((o) => o.viaDealer).length;
    // A Wrap rather than a sideways-scrolling row: on a narrow window the
    // chips drop to a second line instead of hiding off the edge.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _filterChip('All (${all.length})', null),
              for (final s in OrderStatus.values)
                _filterChip('${s.label} (${count(s)})', s),
            ],
          ),
          const SizedBox(height: 8),
          // Where the order went: to a dealer (every new order; the dealer
          // sees those too), or straight to Cassia Seed (older orders only).
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _channelChip('Direct (${all.length - viaDealer})', false),
              _channelChip('Via dealer ($viaDealer)', true),
              if (viaDealer > 0) _dealerPicker(all),
            ],
          ),
        ],
      ),
    );
  }

  /// A drop-down of every dealer who has an order in the list, with how many,
  /// so the admin can see one dealer's orders at a time.
  Widget _dealerPicker(List<AdminOrder> all) {
    // Dealer uid -> label and order count, in alphabetical order.
    final labels = <String, String>{};
    final counts = <String, int>{};
    for (final o in all) {
      final uid = o.order.dealer?.uid;
      if (uid == null) continue;
      labels.putIfAbsent(uid, () => o.dealerLabel);
      counts[uid] = (counts[uid] ?? 0) + 1;
    }
    final uids = labels.keys.toList()
      ..sort(
        (a, b) => labels[a]!.toLowerCase().compareTo(labels[b]!.toLowerCase()),
      );
    // If the chosen dealer's orders have all gone (deleted), fall back to all.
    final value = labels.containsKey(_dealerUid) ? _dealerUid : null;

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(
          color: value == null ? AppColors.line : AppColors.green,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: value,
          isDense: true,
          borderRadius: BorderRadius.circular(12),
          icon: const Icon(Icons.store_mall_directory_outlined, size: 18),
          style: const TextStyle(
            color: AppColors.ink,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          hint: const Text('All dealers'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All dealers'),
            ),
            for (final uid in uids)
              DropdownMenuItem<String?>(
                value: uid,
                child: Text('${labels[uid]} (${counts[uid]})'),
              ),
          ],
          onChanged: (uid) => setState(() {
            _dealerUid = uid;
            // Picking a dealer only makes sense among dealer orders.
            if (uid != null) _viaDealer = true;
          }),
        ),
      ),
    );
  }

  Widget _filterChip(String label, OrderStatus? status) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == status,
      onSelected: (_) => setState(() => _filter = status),
    );
  }

  /// Tapping the selected chip again clears it, so both kinds show.
  Widget _channelChip(String label, bool viaDealer) {
    return FilterChip(
      label: Text(label),
      selected: _viaDealer == viaDealer,
      onSelected: (on) => setState(() {
        _viaDealer = on ? viaDealer : null;
        // Leaving "via dealer" (for direct, or for both) drops the dealer.
        if (_viaDealer != true) _dealerUid = null;
      }),
    );
  }

  Widget _card(AdminOrder o) {
    final customer = o.order.customer;
    final packs = o.order.totalQuantity;
    final whatsApp = o.whatsAppNumber;

    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        o.order.ref.isNotEmpty ? o.order.ref : '(no number)',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: AppColors.ink,
                        ),
                      ),
                      Text(
                        _when(o.createdAt),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                _statusMenu(o),
              ],
            ),
            const SizedBox(height: 10),
            // Who ordered, and who the order went to, side by side so both
            // can be read at a glance.
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _party(
                    label: 'Customer',
                    icon: Icons.person_outline,
                    title: [
                      if (customer.name.isNotEmpty) customer.name,
                      if (customer.city.isNotEmpty) customer.city,
                    ].join(' • '),
                    phone: customer.phone,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _dealerParty(o)),
              ],
            ),
            const Divider(height: 22, color: AppColors.line),
            for (final item in o.order.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        [
                          item.packSize.isNotEmpty
                              ? '${item.name} (${item.packSize})'
                              : item.name,
                          if (item.crop.isNotEmpty) item.crop,
                        ].join(', '),
                        style: const TextStyle(color: AppColors.ink),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '× ${item.quantity}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
            if (o.order.items.isEmpty)
              const Text(
                '(no items)',
                style: TextStyle(color: AppColors.muted),
              ),
            if (customer.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Note: ${customer.note}',
                style: const TextStyle(
                  color: AppColors.muted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  '$packs ${packs == 1 ? 'pack' : 'packs'}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const Spacer(),
                if (whatsApp.isNotEmpty)
                  TextButton.icon(
                    onPressed: () =>
                        Launchers.openWebsite('https://wa.me/$whatsApp'),
                    icon: const Icon(Icons.chat, size: 18),
                    label: const Text('WhatsApp'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.green,
                    ),
                  ),
                if (customer.phone.isNotEmpty)
                  TextButton.icon(
                    onPressed: () => Launchers.dialPhone(customer.phone),
                    icon: const Icon(Icons.call, size: 18),
                    label: const Text('Call'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.green,
                    ),
                  ),
                IconButton(
                  tooltip: 'Delete order',
                  icon: Icon(Icons.delete_outline, color: Colors.red.shade600),
                  onPressed: () => _confirmDelete(o),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// One side of an order: a small heading, a bold name line and a phone
  /// number that can be selected and copied.
  Widget _party({
    required String label,
    required IconData icon,
    required String title,
    String phone = '',
    String detail = '',
    Color color = AppColors.ink,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: AppColors.muted),
            const SizedBox(width: 4),
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          title.isNotEmpty ? title : '(not given)',
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
        if (detail.isNotEmpty)
          Text(
            detail,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
        if (phone.isNotEmpty)
          SelectableText(phone, style: const TextStyle(color: AppColors.ink)),
      ],
    );
  }

  /// Who the order was placed with: the dealer the farmer chose in Find a
  /// Dealer, or Cassia Seed itself.
  Widget _dealerParty(AdminOrder o) {
    final dealer = o.order.dealer;
    if (dealer == null) {
      return _party(
        label: 'Placed with',
        icon: Icons.storefront_outlined,
        title: 'Cassia Seed (direct)',
      );
    }
    return _party(
      label: 'Dealer',
      icon: Icons.storefront_outlined,
      title: '🏪 ${o.dealerLabel}',
      detail: dealer.place,
      phone: dealer.phone,
      color: AppColors.green,
    );
  }

  /// The order's status as a coloured pill; tapping it offers the statuses
  /// it may still move to. A delivered order is final, so its pill has no
  /// menu at all: a lock instead of the arrow, and a tooltip saying why.
  Widget _statusMenu(AdminOrder o) {
    final color = switch (o.status) {
      OrderStatus.placed => AppColors.brown,
      OrderStatus.confirmed => AppColors.green,
      OrderStatus.delivered => AppColors.muted,
      OrderStatus.cancelled => Colors.red.shade700,
    };
    final isFinal = o.status.isFinal;
    final pill = Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            o.status.label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
          if (isFinal)
            Padding(
              padding: const EdgeInsets.only(left: 4, right: 2),
              child: Icon(Icons.lock_outline, color: color, size: 14),
            )
          else
            Icon(Icons.arrow_drop_down, color: color, size: 18),
        ],
      ),
    );
    if (isFinal) {
      return Tooltip(
        message: "Delivered orders can't be changed",
        child: pill,
      );
    }
    return PopupMenuButton<OrderStatus>(
      tooltip: 'Change status',
      onSelected: (status) => _setStatus(o, status),
      itemBuilder: (_) => [
        for (final s in o.status.nextOptions)
          PopupMenuItem(value: s, child: Text('Mark as ${s.label}')),
      ],
      child: pill,
    );
  }

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// e.g. "21 Nov 2026, 6:45 PM" in the admin's own time zone.
  static String _when(DateTime? at) {
    if (at == null) return 'Time not recorded';
    final hour = at.hour % 12 == 0 ? 12 : at.hour % 12;
    final minute = at.minute.toString().padLeft(2, '0');
    final half = at.hour < 12 ? 'AM' : 'PM';
    return '${at.day} ${_months[at.month - 1]} ${at.year}, $hour:$minute $half';
  }
}

/// App-bar button that opens [OrdersScreen], with a badge counting the orders
/// nobody has handled yet.
class OrdersButton extends StatefulWidget {
  const OrdersButton({super.key, this.service});

  final OrderAdminService? service;

  @override
  State<OrdersButton> createState() => _OrdersButtonState();
}

class _OrdersButtonState extends State<OrdersButton> {
  late final OrderAdminService _service = widget.service ?? OrderAdminService();
  late final Stream<List<AdminOrder>> _orders = _service.watchOrders();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<AdminOrder>>(
      stream: _orders,
      builder: (context, snapshot) {
        // If orders can't be read the button still works; the orders screen
        // explains what is wrong.
        final fresh = (snapshot.data ?? const <AdminOrder>[])
            .where((o) => o.status == OrderStatus.placed)
            .length;
        return AdminBarButton(
          icon: Icons.receipt_long_outlined,
          label: 'Orders',
          badgeCount: fresh,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => OrdersScreen(service: _service)),
          ),
        );
      },
    );
  }
}
