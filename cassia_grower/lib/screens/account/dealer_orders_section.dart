import 'package:material_ui/material_ui.dart';

import '../../admin/admin_order.dart';
import '../../data/order_repository.dart';
import '../../l10n/app_strings.dart';
import '../../services/launchers.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_palette.dart';
import '../../widgets/cassia_ui.dart';
import '../shop_screen.dart' show ShopChip;

/// The orders farmers placed with the signed-in dealer through "Find a
/// Dealer", newest first, on the dealer's dashboard.
///
/// A dealer sees only the orders that carry their own id (the Firestore rules
/// enforce it) and can mark each one confirmed, delivered or cancelled —
/// the same statuses the company uses in the admin panel, so both sides read
/// an order the same way. Everything else about an order is read-only.
class DealerOrdersSection extends StatefulWidget {
  const DealerOrdersSection({super.key, required this.uid, this.orders});

  final String uid;

  /// Replaceable in tests; defaults to a Firebase-backed repository.
  final OrderRepository? orders;

  @override
  State<DealerOrdersSection> createState() => _DealerOrdersSectionState();
}

class _DealerOrdersSectionState extends State<DealerOrdersSection> {
  late final OrderRepository _orders = widget.orders ?? OrderRepository();
  // Held here so rebuilding the dashboard doesn't restart the live query.
  late final Stream<List<AdminOrder>> _stream = _orders.watchForDealer(
    widget.uid,
  );

  /// The status being shown; null shows every order.
  OrderStatus? _filter;

  Future<void> _setStatus(AdminOrder order, OrderStatus status) async {
    final s = context.s;
    try {
      await _orders.setStatus(order.id, status);
      if (mounted) showToast(context, s.orderUpdated);
    } catch (_) {
      if (mounted) showToast(context, s.couldNotUpdateOrder);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return StreamBuilder<List<AdminOrder>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _Note(title: s.ordersUnavailable);
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          );
        }
        final list = snapshot.data ?? const <AdminOrder>[];
        if (list.isEmpty) {
          return _Note(title: s.noOrdersYet, hint: s.noDealerOrdersHint);
        }
        final shown = _filter == null
            ? list
            : list.where((o) => o.status == _filter).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _filterRow(s, list),
            const SizedBox(height: 12),
            if (shown.isEmpty)
              _Note(title: s.noOrdersWithStatus(orderStatusLabel(s, _filter!)))
            else
              for (final order in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _DealerOrderCard(order: order, onStatus: _setStatus),
                ),
          ],
        );
      },
    );
  }

  /// One chip per status with how many orders are in it, so a dealer with a
  /// long list can look at just the new ones (or the delivered ones) at a
  /// time. The same statuses and counts the company sees in the admin panel.
  Widget _filterRow(AppStrings s, List<AdminOrder> all) {
    int count(OrderStatus status) =>
        all.where((o) => o.status == status).length;
    // Scrolls sideways rather than wrapping: five chips with counts don't fit
    // across a phone, and the Shop's filter row already works this way.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          ShopChip(
            label: '${s.allOrdersFilter} (${all.length})',
            selected: _filter == null,
            onTap: () => setState(() => _filter = null),
          ),
          for (final status in OrderStatus.values)
            ShopChip(
              label: '${orderStatusLabel(s, status)} (${count(status)})',
              selected: _filter == status,
              onTap: () => setState(() => _filter = status),
            ),
        ],
      ),
    );
  }
}

/// The label a farmer or dealer sees for an order status, in their language.
String orderStatusLabel(AppStrings s, OrderStatus status) => switch (status) {
  OrderStatus.placed => s.orderStatusNew,
  OrderStatus.confirmed => s.orderStatusConfirmed,
  OrderStatus.delivered => s.orderStatusDelivered,
  OrderStatus.cancelled => s.orderStatusCancelled,
};

Color orderStatusColor(BuildContext context, OrderStatus status) =>
    switch (status) {
      OrderStatus.placed => AppColors.gold,
      OrderStatus.confirmed => AppColors.green,
      OrderStatus.delivered => AppColors.green,
      OrderStatus.cancelled => context.colors.danger,
    };

class _DealerOrderCard extends StatelessWidget {
  const _DealerOrderCard({required this.order, required this.onStatus});

  final AdminOrder order;
  final void Function(AdminOrder order, OrderStatus status) onStatus;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final customer = order.order.customer;
    final whatsApp = order.whatsAppNumber;

    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 8),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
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
                      s.data(order.order.ref),
                      style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    if (order.createdAt != null)
                      Text(
                        s.data(_formatDate(order.createdAt!)),
                        style: TextStyle(color: c.muted, fontSize: 12),
                      ),
                  ],
                ),
              ),
              _StatusMenu(order: order, onStatus: onStatus),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            [
              if (customer.name.isNotEmpty) customer.name,
              if (customer.city.isNotEmpty) customer.city,
            ].join(' • '),
            style: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
          ),
          if (customer.phone.isNotEmpty)
            Text(
              s.data(customer.phone),
              style: TextStyle(color: c.ink, fontSize: 13),
            ),
          Divider(height: 20, color: c.line),
          for (final item in order.order.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      item.packSize.isNotEmpty
                          ? '${item.name} (${s.data(item.packSize)})'
                          : item.name,
                      style: TextStyle(color: c.ink, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '× ${item.quantity}',
                    style: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          if (customer.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              customer.note,
              style: TextStyle(
                color: c.muted,
                fontSize: 13,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
          if (customer.phone.isNotEmpty) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                if (whatsApp.isNotEmpty)
                  TextButton.icon(
                    onPressed: () =>
                        Launchers.openWebsite('https://wa.me/$whatsApp'),
                    icon: const Icon(Icons.chat, size: 18),
                    label: Text(s.whatsAppLabel),
                    style: TextButton.styleFrom(foregroundColor: c.green),
                  ),
                TextButton.icon(
                  onPressed: () => Launchers.dialPhone(customer.phone),
                  icon: const Icon(Icons.call, size: 18),
                  label: Text(s.callLabel),
                  style: TextButton.styleFrom(foregroundColor: c.green),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }
}

/// The order's status as a coloured pill; tapping it offers the statuses it
/// may still move to. A delivered order is final, so its pill has no menu:
/// a lock instead of the arrow, and a tooltip saying why.
class _StatusMenu extends StatelessWidget {
  const _StatusMenu({required this.order, required this.onStatus});

  final AdminOrder order;
  final void Function(AdminOrder order, OrderStatus status) onStatus;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final color = orderStatusColor(context, order.status);
    final isFinal = order.status.isFinal;
    final pill = Container(
      padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            orderStatusLabel(s, order.status),
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (isFinal)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, end: 2),
              child: Icon(Icons.lock_outline, color: color, size: 14),
            )
          else
            Icon(Icons.arrow_drop_down, color: color, size: 18),
        ],
      ),
    );
    if (isFinal) {
      return Tooltip(message: s.deliveredOrderLocked, child: pill);
    }
    return PopupMenuButton<OrderStatus>(
      tooltip: s.changeStatus,
      onSelected: (status) => onStatus(order, status),
      // Only the statuses this order may still move to.
      itemBuilder: (_) => [
        for (final status in order.status.nextOptions)
          PopupMenuItem(
            value: status,
            child: Text(s.markAs(orderStatusLabel(s, status))),
          ),
      ],
      child: pill,
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          Text('🧾', style: TextStyle(fontSize: 28, color: c.muted)),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.ink, fontWeight: FontWeight.w700),
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.muted, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}
