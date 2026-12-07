import 'package:material_ui/material_ui.dart';

import '../data/season_guide.dart';
import '../l10n/app_strings.dart';
import '../theme/app_palette.dart';
import '../widgets/cassia_header.dart';
import '../widgets/cassia_ui.dart';
import 'region_detail_screen.dart';

/// The "Season Guide", opened from the home screen's "What to grow now" card.
///
/// It lists Pakistan's growing regions — clusters of districts that share a
/// climate — grouped by province, so a grower can find their own area. They
/// can filter by province with the chips, or type a district to jump straight
/// to the region it belongs to. The data lives in [seasonGuideRegions].
class SeasonGuideScreen extends StatefulWidget {
  const SeasonGuideScreen({super.key, this.onShopCrop});

  /// Opens the Shop filtered to a crop (by its name), from a region's
  /// "Cassia seeds" shortcut. Null leaves the shortcut off.
  final void Function(String cropName)? onShopCrop;

  @override
  State<SeasonGuideScreen> createState() => _SeasonGuideScreenState();
}

class _SeasonGuideScreenState extends State<SeasonGuideScreen> {
  final _search = TextEditingController();

  /// The typed district, lower-cased and trimmed for matching.
  String _query = '';

  /// The chosen province, or null for "All".
  String? _province;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<GrowRegion> get _filtered => [
        for (final r in seasonGuideRegions)
          if ((_province == null || r.provinces.contains(_province)) &&
              r.matches(_query))
            r,
      ];

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final under = MediaQuery.paddingOf(context).bottom;
    final regions = _filtered;

    return Scaffold(
      appBar: CassiaHeader(onBack: () => Navigator.of(context).maybePop()),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, under + 24),
        children: [
          // --- Title ---
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('🌱', style: TextStyle(fontSize: 26)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  s.seasonGuide,
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: context.colors.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            s.seasonGuideSubtitle,
            style: TextStyle(color: context.colors.muted, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 16),

          // --- Search ---
          _SearchField(
            controller: _search,
            hint: s.seasonGuideSearchHint,
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          ),
          const SizedBox(height: 12),

          // --- Province chips ---
          _ProvinceChips(
            selected: _province,
            onSelect: (p) => setState(() => _province = p),
          ),
          const SizedBox(height: 14),

          // --- Regions ---
          if (regions.isEmpty)
            _NoMatches(message: s.seasonGuideNoMatches)
          else
            for (final r in regions)
              _RegionCard(region: r, onShopCrop: widget.onShopCrop),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ search

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsetsDirectional.only(start: 14, end: 2),
            child: Text('🔍', style: TextStyle(fontSize: 16)),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textInputAction: TextInputAction.search,
              style: TextStyle(color: c.ink, fontSize: 15),
              decoration: InputDecoration(
                isCollapsed: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 16),
                hintText: hint,
                hintStyle: TextStyle(color: c.muted, fontSize: 15),
                border: InputBorder.none,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              icon: Icon(Icons.close, size: 18, color: c.muted),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------- chips

class _ProvinceChips extends StatelessWidget {
  const _ProvinceChips({required this.selected, required this.onSelect});

  /// The chosen province, or null for "All".
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return SizedBox(
      height: 38,
      child: DragScroll(
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            _Chip(
              label: s.seasonGuideAll,
              selected: selected == null,
              onTap: () => onSelect(null),
            ),
            for (final p in seasonGuideProvinces)
              _Chip(
                // Province names are geographic data, not translated.
                label: s.data(p),
                selected: selected == p,
                onTap: () => onSelect(p),
              ),
          ],
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: Material(
        color: selected ? c.green : c.card,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(99),
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(99),
              border: Border.all(color: selected ? c.green : c.line),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : c.ink,
                fontWeight: FontWeight.w700,
                fontSize: 13.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ region card

class _RegionCard extends StatelessWidget {
  const _RegionCard({required this.region, this.onShopCrop});

  final GrowRegion region;
  final void Function(String cropName)? onShopCrop;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // The amber used on the header's motto; readable on a white card, and the
    // brighter gold in dark mode.
    final amber = dark ? c.gold : const Color(0xFFA37D2C);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.line),
        boxShadow: const [
          BoxShadow(
              color: Color(0x14000000), blurRadius: 14, offset: Offset(0, 6)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                RegionDetailScreen(region: region, onShopCrop: onShopCrop),
          )),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.data(region.name),
                        style: TextStyle(
                            color: c.ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        s.data(region.provinceLabel),
                        style: TextStyle(
                            color: amber,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: s.spacing(0.3)),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        s.data(region.districtLine),
                        style: TextStyle(
                            color: c.green, fontSize: 14, height: 1.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    s.isRtl ? Icons.chevron_left : Icons.chevron_right,
                    size: 22,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- empty state

class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          const Text('🔍', style: TextStyle(fontSize: 34)),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: c.muted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}
