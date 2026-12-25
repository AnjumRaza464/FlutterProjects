import 'package:material_ui/material_ui.dart';

import '../config/app_config.dart';
import '../data/season_guide.dart';
import '../l10n/app_strings.dart';
import '../services/launchers.dart';
import '../theme/app_colors.dart';
import '../theme/app_palette.dart';
import '../widgets/ai_coming_soon.dart';
import '../widgets/cassia_header.dart';
import '../widgets/cassia_ui.dart';
import 'ai_assistant_screen.dart';

/// The Season Guide's area detail: for one [region] it shows what to sow this
/// month, what comes next month, and the full crop calendar — each crop with
/// its sowing months on a 12-month bar, and a "Cassia seeds" shortcut where
/// Cassia sells it. Reached by tapping a region in [SeasonGuideScreen].
class RegionDetailScreen extends StatelessWidget {
  const RegionDetailScreen({
    super.key,
    required this.region,
    this.onShopCrop,
  });

  final GrowRegion region;

  /// Opens the Shop filtered to a crop (by its name). Null leaves the
  /// "Cassia seeds" shortcut off.
  final void Function(String cropName)? onShopCrop;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final under = MediaQuery.paddingOf(context).bottom;
    final now = DateTime.now();
    final month = now.month;
    final next = month % 12 + 1;

    // Crops in season now, next month (and not already now), and all of them
    // — in the region's own crop order.
    final nowCrops = <String>[];
    final nextCrops = <String>[];
    for (final key in region.crops.keys) {
      final months = region.crops[key]!;
      if (months.contains(month)) {
        nowCrops.add(key);
      } else if (months.contains(next)) {
        nextCrops.add(key);
      }
    }

    final rainfed = region.name.toLowerCase().contains('rainfed');

    return Scaffold(
      appBar: CassiaHeader(onBack: () => Navigator.of(context).maybePop()),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, under + 24),
        children: [
          _Hero(region: region, month: month),

          // --- Sow now ---
          SectionTitle('🌱 ${s.sowNow}'),
          if (nowCrops.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(s.seasonNothingThisMonth,
                  style: TextStyle(color: context.colors.muted, fontSize: 14)),
            )
          else
            for (final key in nowCrops)
              _CropRow(cropKey: key, months: region.crops[key]!,
                  month: month, onShopCrop: onShopCrop),

          // --- Next month ---
          if (nextCrops.isNotEmpty) ...[
            SectionTitle('📅 ${s.nextMonth} · ${monthShort(next)}'),
            for (final key in nextCrops)
              _CropRow(cropKey: key, months: region.crops[key]!,
                  month: month, onShopCrop: onShopCrop),
          ],

          // --- All crops ---
          SectionTitle('🗓️ ${s.allCropsForArea}'),
          for (final key in region.crops.keys)
            _CropRow(cropKey: key, months: region.crops[key]!,
                month: month, onShopCrop: onShopCrop),

          if (rainfed) ...[
            const SizedBox(height: 12),
            Text(s.rainfedNote,
                style: TextStyle(color: context.colors.muted, fontSize: 12)),
          ],

          const SizedBox(height: 18),
          BlockButton(
            label: '📤 ${s.shareOnWhatsApp}',
            outlined: true,
            onTap: () => _share(month),
          ),
          const SizedBox(height: 12),
          BlockButton(
            label: '💬 ${s.askCassiaAboutArea}',
            onTap: () => _ask(context, month),
          ),
          const SizedBox(height: 14),
          Text(s.seasonDisclaimer,
              style: TextStyle(
                  color: context.colors.muted, fontSize: 12, height: 1.4)),
        ],
      ),
    );
  }

  /// Shares the crops to sow this month to any WhatsApp contact.
  void _share(int month) {
    final crops = [
      for (final key in region.crops.keys)
        if (region.crops[key]!.contains(month)) seasonCrops[key]!.name,
    ];
    final body = 'Sow now · ${region.name} (${monthFull(month)}):\n'
        '${crops.isEmpty ? '-' : crops.join(', ')}\n\n'
        'Cassia Seed · Grow with Cassia';
    Launchers.shareOnWhatsApp(body);
  }

  /// Opens Ask Cassia with a ready question about this area — or the
  /// "coming soon" sheet while the AI is not live yet.
  void _ask(BuildContext context, int month) {
    if (AppConfig.aiComingSoon) {
      showAiComingSoon(context, emoji: '💬', title: context.s.askCassia);
      return;
    }
    final where = region.districts.take(3).join(', ');
    final question = 'I am a farmer in ${region.name}, Pakistan ($where). '
        'The month is ${monthFull(month)}. Which crops and vegetables can I '
        'sow now, how should I prepare, and which common problems should I '
        'watch for? Keep it practical.';
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AiAssistantScreen(initialQuestion: question),
    ));
  }
}

// --------------------------------------------------------------------- hero

class _Hero extends StatelessWidget {
  const _Hero({required this.region, required this.month});

  final GrowRegion region;
  final int month;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    // Apr–Sep is the kharif (summer) season; the rest is rabi (winter).
    final kharif = month >= 4 && month <= 9;
    return Container(
      margin: const EdgeInsets.only(top: 2, bottom: 6),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF143D20), AppColors.greenLight, AppColors.gold],
          stops: [0, 0.65, 1],
        ),
        boxShadow: const [
          BoxShadow(
              color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 8)),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  (kharif ? s.kharifSeason : s.rabiSeason).toUpperCase(),
                  style: TextStyle(
                      color: const Color(0xFFF1D98F),
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: s.spacing(1.5)),
                ),
                const SizedBox(height: 4),
                Text(
                  s.data(region.name),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      height: 1.15,
                      fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${monthFull(month)} ${DateTime.now().year}',
                  style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // "Change area" simply goes back to the area list.
          GestureDetector(
            onTap: () => Navigator.of(context).maybePop(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0x26FFFFFF),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(s.changeArea,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- crop row

class _CropRow extends StatelessWidget {
  const _CropRow({
    required this.cropKey,
    required this.months,
    required this.month,
    required this.onShopCrop,
  });

  final String cropKey;
  final List<int> months;

  /// The current month (1–12), highlighted on the bar.
  final int month;
  final void Function(String cropName)? onShopCrop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final crop = seasonCrops[cropKey]!;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.line),
        boxShadow: const [
          BoxShadow(
              color: Color(0x12000000), blurRadius: 12, offset: Offset(0, 5)),
        ],
      ),
      child: Row(
        children: [
          // Emoji in a soft tinted square.
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: dark
                    ? [c.background, c.line]
                    : const [Color(0xFFEAF3E4), Color(0xFFF6ECD0)],
              ),
            ),
            child: Text(crop.emoji, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.data(crop.name),
                    style: TextStyle(
                        color: c.ink,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 1),
                Text('${s.sowingTime}: ${s.data(sowingRange(months))}',
                    style: TextStyle(color: c.muted, fontSize: 12)),
                const SizedBox(height: 7),
                _MonthBar(months: months, month: month),
              ],
            ),
          ),
          if (crop.sold && onShopCrop != null) ...[
            const SizedBox(width: 10),
            _SeedsButton(
              label: s.cassiaSeedsBtn,
              onTap: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                onShopCrop!(crop.name);
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// The 12-month timeline: a dash per month, green where the crop is sown, and
/// a gold ring on the current month.
class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.months, required this.month});

  final List<int> months;
  final int month;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        for (var i = 1; i <= 12; i++) ...[
          if (i > 1) const SizedBox(width: 2),
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: months.contains(i) ? c.greenLight : c.line,
                borderRadius: BorderRadius.circular(3),
                border: i == month
                    ? Border.all(color: c.gold, width: 1.5)
                    : null,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The small green "Cassia seeds" pill that jumps to the Shop.
class _SeedsButton extends StatelessWidget {
  const _SeedsButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.greenLight,
      borderRadius: BorderRadius.circular(99),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: const TextStyle(
                color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
