import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../models/seed_order.dart';
import '../theme/app_palette.dart';

/// "Ordering from `<dealer>`": shown in the cart and at checkout when the farmer
/// picked a dealer in Find a Dealer, so it is never a surprise where the order
/// goes. [onRemove] switches the order back to Cassia Seed; [onChange], when
/// given, offers to pick a different dealer.
class DealerBanner extends StatelessWidget {
  const DealerBanner({
    super.key,
    required this.dealer,
    this.onRemove,
    this.onChange,
  });

  final OrderDealer dealer;
  final VoidCallback? onRemove;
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
          if (onRemove != null)
            IconButton(
              tooltip: s.sendToCassiaInstead,
              icon: Icon(Icons.close, color: c.muted),
              onPressed: onRemove,
            ),
        ],
      ),
    );
  }
}
