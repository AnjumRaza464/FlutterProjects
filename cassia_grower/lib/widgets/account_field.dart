import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_palette.dart';
import 'cassia_ui.dart';

/// Shared building blocks for the dealer portal and the farmer login — the
/// green hero card, the Login/Register-style tab switch, the labelled input
/// field, and the footnote under a form — so both read as one design.

/// The green gradient banner at the top of an account screen: the logo, a
/// small kicker ("FOR FARMERS" / "DEALER PORTAL"), a title and a line of help.
class AccountHero extends StatelessWidget {
  const AccountHero({
    super.key,
    required this.kicker,
    required this.title,
    required this.subtitle,
  });

  final String kicker;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF123E22), Color(0xFF1F5A30)],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        children: [
          const CassiaLogo(height: 48),
          const SizedBox(height: 12),
          Text(
            kicker,
            style: TextStyle(
              color: const Color(0xFFE2BD62),
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: s.spacing(2),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xDDFFFFFF),
              fontSize: 13,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

/// The two-tab switch at the top of a form card (e.g. Login | Register).
class AccountTabs extends StatelessWidget {
  const AccountTabs({
    super.key,
    required this.tabs,
    required this.index,
    required this.onChanged,
  });

  final List<String> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: c.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? c.card : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: i == index
                        ? const [
                            BoxShadow(
                                color: Color(0x1A000000),
                                blurRadius: 8,
                                offset: Offset(0, 3)),
                          ]
                        : null,
                  ),
                  child: Text(
                    tabs[i],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: i == index ? c.green : c.muted,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A labelled input matching the design: a label above a rounded field with a
/// leading emoji and, for secrets, an eye to reveal the text.
class AccountField extends StatefulWidget {
  const AccountField({
    super.key,
    required this.label,
    required this.controller,
    this.hint = '',
    this.leading = '',
    this.keyboardType,
    this.obscure = false,
    this.maxLength,
    this.textInputAction,
    this.onSubmitted,
    this.autofocus = false,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final String hint;
  final String leading;
  final TextInputType? keyboardType;
  final bool obscure;
  final int? maxLength;
  final TextInputAction? textInputAction;
  final VoidCallback? onSubmitted;
  final bool autofocus;
  final int maxLines;

  @override
  State<AccountField> createState() => _AccountFieldState();
}

class _AccountFieldState extends State<AccountField> {
  late bool _hidden = widget.obscure;

  @override
  void didUpdateWidget(AccountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A form may swap one AccountField for another at the same position (the
    // register wizard, the dealer apply steps), and Flutter then reuses this
    // State. Re-sync the hidden flag when the field's obscure-ness changes,
    // so an obscure field's state never leaks into a non-obscure multiline
    // field — which would crash with "obscured fields cannot be multiline".
    if (oldWidget.obscure != widget.obscure) _hidden = widget.obscure;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: TextStyle(
            color: c.ink,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 7),
        Container(
          decoration: BoxDecoration(
            color: c.background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.line),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              if (widget.leading.isNotEmpty) ...[
                Text(widget.leading, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  keyboardType: widget.keyboardType,
                  // Gate on widget.obscure too, so a reused State can never
                  // obscure a field that isn't meant to be (see above).
                  obscureText: widget.obscure && _hidden,
                  autofocus: widget.autofocus,
                  maxLength: widget.maxLength,
                  maxLines: widget.obscure ? 1 : widget.maxLines,
                  textInputAction: widget.textInputAction,
                  onSubmitted:
                      widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
                  style: TextStyle(
                    color: c.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    counterText: '',
                    border: InputBorder.none,
                    hintText: widget.hint,
                    hintStyle: TextStyle(
                      color: c.muted,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              if (widget.obscure)
                GestureDetector(
                  onTap: () => setState(() => _hidden = !_hidden),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 20,
                      color: c.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One option in a [ChoiceChipsField]: the stored [value] and the [label]
/// shown on the pill (usually an emoji plus a name).
typedef ChipChoice = ({String value, String label});

/// A labelled multi-select that reads like the farmer's crop picker: a label
/// above a wrap of tappable pills the user chooses from instead of typing.
/// Used for the dealer's "products you sell", so a dealer gets the same
/// suggest-and-tap experience a farmer gets for their crops.
///
/// When [onAddCustom] is given, a small "type your own" row appears under the
/// pills so the dealer can add a product that isn't in the suggestions; each
/// such custom value shows as its own removable pill.
class ChoiceChipsField extends StatefulWidget {
  const ChoiceChipsField({
    super.key,
    required this.label,
    required this.choices,
    required this.selected,
    required this.onToggle,
    this.hint = '',
    this.onAddCustom,
    this.addHint = '',
    this.addLabel = '',
  });

  final String label;
  final List<ChipChoice> choices;

  /// The chosen values. A pill is highlighted when its value is in here.
  final Set<String> selected;

  /// Called with a choice's value when its pill is tapped (toggle add/remove).
  final ValueChanged<String> onToggle;
  final String hint;

  /// When non-null, shows an input + button to add a free-typed product; the
  /// callback receives the trimmed custom value.
  final ValueChanged<String>? onAddCustom;

  /// Placeholder and button text for the custom-add row (ignored when
  /// [onAddCustom] is null).
  final String addHint;
  final String addLabel;

  @override
  State<ChoiceChipsField> createState() => _ChoiceChipsFieldState();
}

class _ChoiceChipsFieldState extends State<ChoiceChipsField> {
  final _custom = TextEditingController();

  @override
  void dispose() {
    _custom.dispose();
    super.dispose();
  }

  void _add() {
    final value = _custom.text.trim();
    if (value.isEmpty) return;
    widget.onAddCustom?.call(value);
    _custom.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Suggestion values, so a value the dealer also typed isn't drawn twice.
    final known = {for (final ch in widget.choices) ch.value};
    // Values the dealer typed themselves — shown as their own removable pills.
    final custom = widget.selected.where((v) => !known.contains(v)).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label.isNotEmpty)
          Text(
            widget.label,
            style: TextStyle(
              color: c.ink,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        if (widget.hint.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(widget.hint, style: TextStyle(color: c.muted, fontSize: 12)),
        ],
        const SizedBox(height: 9),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final choice in widget.choices)
              SelectableChip(
                label: choice.label,
                selected: widget.selected.contains(choice.value),
                onTap: () => widget.onToggle(choice.value),
              ),
            for (final value in custom)
              SelectableChip(
                label: '🌱 $value',
                selected: true,
                onTap: () => widget.onToggle(value),
                onRemove: () => widget.onToggle(value),
              ),
          ],
        ),
        if (widget.onAddCustom != null) ...[
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: c.background,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.line),
            ),
            padding: const EdgeInsets.only(left: 14, right: 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _custom,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _add(),
                    style: TextStyle(
                      color: c.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: widget.addHint,
                      hintStyle: TextStyle(
                        color: c.muted,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0,
                      ),
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: _add,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: c.green,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      widget.addLabel,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A single rounded pill that fills with the brand green when [selected].
/// When [onRemove] is given, a small ✕ badge appears at the end (used on
/// custom, typed-in values so they can be taken off again).
class SelectableChip extends StatelessWidget {
  const SelectableChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.onRemove,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: EdgeInsets.only(
          left: 14,
          right: onRemove == null ? 14 : 8,
          top: 9,
          bottom: 9,
        ),
        decoration: BoxDecoration(
          color: selected ? c.green : c.background,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: selected ? c.green : c.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: selected ? Colors.white : c.ink,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                letterSpacing: 0,
              ),
            ),
            if (onRemove != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0x3AFFFFFF),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, size: 12, color: Colors.white),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The small padlock line under a form, plus a "Back to farmer app" link for
/// the dealer portal.
class AccountFootnote extends StatelessWidget {
  const AccountFootnote({super.key, required this.text, this.onBack});

  final String text;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.s;
    return Column(
      children: [
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline, size: 14, color: c.muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
            ),
          ],
        ),
        if (onBack != null) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: onBack,
            child: Text(
              '${s.arrow == '→' ? '←' : '→'} ${s.backToFarmerApp}',
              style: TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
