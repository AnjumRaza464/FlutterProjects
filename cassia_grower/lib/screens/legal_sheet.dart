import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_palette.dart';
import '../widgets/cassia_ui.dart';

/// Opens the Privacy Policy / Terms & Conditions, sliding up over the page as
/// the product sheet does. Set [terms] true to open on the Terms tab; the two
/// are the same sheet, so the reader can switch between them without leaving.
Future<void> showLegalSheet(BuildContext context, {bool terms = false}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x88000000),
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (_) => _LegalSheet(startOnTerms: terms),
  );
}

/// The two legal pages behind one header: the reader taps Privacy or Terms to
/// switch, and the body scrolls back to the top each time.
class _LegalSheet extends StatefulWidget {
  const _LegalSheet({required this.startOnTerms});

  final bool startOnTerms;

  @override
  State<_LegalSheet> createState() => _LegalSheetState();
}

class _LegalSheetState extends State<_LegalSheet> {
  // The registered company name shown over the title. A company name, so it is
  // not translated (as the About screen and footer do with it).
  static const _legalName = 'CASSIA SEED (PRIVATE) LIMITED';

  // The brand green used across the sheet's coloured surfaces. Fixed in both
  // themes, like the footer and About header.
  static const _deep = Color(0xFF143D20);

  late bool _terms = widget.startOnTerms;
  final _scroll = ScrollController();

  void _select(bool terms) {
    if (_terms == terms) return;
    setState(() => _terms = terms);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    final media = MediaQuery.of(context);

    final chips = _terms ? s.termsChips : s.privacyChips;
    final sections = _terms ? s.termsSections : s.privacySections;

    return ConstrainedBox(
      // Never the whole screen: a strip of the page stays visible above.
      constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
      child: Material(
        color: c.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(s),
            Flexible(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(
                    16, 16, 16, 20 + media.padding.bottom),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final ch in chips) _Chip(ch)],
                    ),
                    const SizedBox(height: 16),
                    for (var i = 0; i < sections.length; i++) ...[
                      _SectionCard(number: i + 1, section: sections[i]),
                      const SizedBox(height: 12),
                    ],
                    const SizedBox(height: 4),
                    _QuestionsCard(
                      title: s.legalQuestionsTitle,
                      body: s.legalQuestionsBody,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(AppStrings s) {
    final title = _terms ? s.termsConditions : s.privacyPolicy;
    final icon = _terms ? '📄' : '🔒';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_deep, AppColors.greenLight],
        ),
      ),
      child: Column(
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _RoundIcon(
              icon: Icons.close_rounded,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const CassiaLogo.bare(height: 36),
          ),
          const SizedBox(height: 10),
          Text(
            _legalName,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: const Color(0xFFE9CC7D),
              fontWeight: FontWeight.w800,
              fontSize: 12,
              letterSpacing: s.spacing(1.2),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$icon  $title',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 22,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            s.legalUpdated,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12.5),
          ),
          const SizedBox(height: 16),
          _Tabs(
            terms: _terms,
            privacyLabel: s.privacyTab,
            termsLabel: s.termsTab,
            onSelect: _select,
          ),
        ],
      ),
    );
  }
}

/// A small translucent round button — the sheet's close control.
class _RoundIcon extends StatelessWidget {
  const _RoundIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: context.s.close,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0x33FFFFFF),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }
}

/// The Privacy / Terms switch in the header: two halves of one pill, the
/// chosen side raised on white.
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.terms,
    required this.privacyLabel,
    required this.termsLabel,
    required this.onSelect,
  });

  final bool terms;
  final String privacyLabel;
  final String termsLabel;
  final void Function(bool terms) onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0x33000000),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: _tab('🔒', privacyLabel, !terms, () => onSelect(false)),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _tab('📄', termsLabel, terms, () => onSelect(true)),
          ),
        ],
      ),
    );
  }

  Widget _tab(String emoji, String label, bool active, VoidCallback onTap) {
    return Semantics(
      button: true,
      selected: active,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(emoji, style: const TextStyle(fontSize: 14)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: active ? AppColors.green : const Color(0xE6FFFFFF),
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A reassuring highlight pill at the top of a page.
class _Chip extends StatelessWidget {
  const _Chip(this.chip);

  final LegalChip chip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: c.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(chip.emoji, style: const TextStyle(fontSize: 13)),
          const SizedBox(width: 6),
          Text(
            chip.label,
            style: TextStyle(
              color: c.green,
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// One numbered clause: a green badge and title, then the paragraph(s) below.
class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.number, required this.section});

  final int number;
  final LegalSection section;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: raisedBox(context, radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.green,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  section.title,
                  style: TextStyle(
                    color: c.ink,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            section.body,
            style: TextStyle(color: c.muted, fontSize: 13.5, height: 1.55),
          ),
        ],
      ),
    );
  }
}

/// The green closing card — where to go with any questions.
class _QuestionsCard extends StatelessWidget {
  const _QuestionsCard({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF17492A), AppColors.green],
        ),
      ),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xE6FFFFFF),
              fontSize: 13,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
