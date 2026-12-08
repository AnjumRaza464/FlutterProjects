import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/seed_order.dart';
import '../theme/app_palette.dart';

/// "Ordering from `<dealer>`": shown in the cart and at checkout once the
/// farmer has a dealer for the order, so it is never a surprise where the
/// order goes. [onChange], when given, offers to pick a different dealer.
/// There is no way to drop the dealer: every order goes to one.
class DealerBanner extends StatelessWidget {
  const DealerBanner({super.key, required this.dealer, this.onChange});

  final OrderDealer dealer;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: c.green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.green.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Text('🏪', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.orderingFrom,
                    style: TextStyle(color: c.muted, fontSize: 12)),
                const SizedBox(height: 2),
                Text(s.data(dealer.name),
                    style: TextStyle(
                        color: c.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: 15)),
                if (dealer.place.isNotEmpty)
                  Text(s.data(dealer.place),
                      style: TextStyle(color: c.muted, fontSize: 12)),
              ],
            ),
          ),
          if (onChange != null)
            TextButton(
              onPressed: onChange,
              style: TextButton.styleFrom(
                  foregroundColor: c.green,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero),
              child: Text(s.change,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
        ],
      ),
    );
  }
}

/// Shown in place of the [DealerBanner] while no dealer is chosen: every
/// order goes to a dealer, so the farmer has to pick one before sending.
/// [highlight] draws it in the warning colour, after the farmer tried to
/// send without one.
class ChooseDealerCard extends StatelessWidget {
  const ChooseDealerCard({
    super.key,
    required this.onTap,
    this.highlight = false,
  });

  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    final edge = highlight ? c.danger : c.line;
    return Semantics(
      button: true,
      label: s.chooseDealer,
      child: Material(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 10, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: edge, width: highlight ? 1.5 : 1),
            ),
            child: Row(
              children: [
                const Text('🏪', style: TextStyle(fontSize: 20)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.chooseDealerTitle,
                          style: TextStyle(
                              color: c.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(s.chooseDealerBody,
                          style: TextStyle(
                              color: c.muted, fontSize: 12, height: 1.35)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(s.chooseDealer,
                    style: TextStyle(
                        color: c.green,
                        fontWeight: FontWeight.w800,
                        fontSize: 13)),
                Icon(Icons.chevron_right, color: c.green, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
