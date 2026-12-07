import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../admin/admin_order.dart';
import '../../data/crop_choices.dart';
import '../../data/order_repository.dart';
import '../../l10n/app_strings.dart';
import '../../models/farmer_profile.dart';
import '../../services/account_exception.dart';
import '../../services/farmer_auth_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_palette.dart';
import '../../widgets/account_field.dart';
import '../../widgets/cassia_ui.dart';
import '../../widgets/district_picker.dart';

/// The signed-in farmer's own account page: their details (which they can
/// edit), the orders they have placed, a button to change their secret number,
/// and sign out. Shown by [FarmerAuthScreen] once a farmer is signed in.
class FarmerProfileView extends StatefulWidget {
  const FarmerProfileView({
    super.key,
    required this.uid,
    required this.service,
    this.orders,
  });

  final String uid;
  final FarmerAuthService service;

  /// Replaceable in tests; defaults to a Firebase-backed repository.
  final OrderRepository? orders;

  @override
  State<FarmerProfileView> createState() => _FarmerProfileViewState();
}

class _FarmerProfileViewState extends State<FarmerProfileView> {
  late final OrderRepository _orders = widget.orders ?? OrderRepository();

  bool _editing = false;
  bool _saving = false;
  String? _error;

  final _name = TextEditingController();
  final _town = TextEditingController();
  final _village = TextEditingController();
  String _district = '';
  final _crops = <String>{};

  @override
  void dispose() {
    _name.dispose();
    _town.dispose();
    _village.dispose();
    super.dispose();
  }

  /// Fills the edit fields from the farmer's current profile, then opens the
  /// form.
  void _startEditing(FarmerProfile? profile) {
    _name.text = profile?.name ?? '';
    _town.text = profile?.town ?? '';
    _village.text = profile?.village ?? '';
    _district = profile?.district ?? '';
    _crops
      ..clear()
      ..addAll(profile?.crops ?? const []);
    setState(() {
      _editing = true;
      _error = null;
    });
  }

  void _cancelEditing() {
    setState(() {
      _editing = false;
      _error = null;
    });
  }

  Future<void> _save() async {
    final s = context.s;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = s.enterYourName);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.updateProfile(
        uid: widget.uid,
        name: _name.text.trim(),
        district: _district,
        town: _town.text.trim(),
        village: _village.text.trim(),
        crops: _crops.toList(),
      );
      if (!mounted) return;
      setState(() => _editing = false);
      showToast(context, s.profileUpdated);
    } on AccountException {
      if (mounted) setState(() => _error = s.somethingWentWrong);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    final s = context.s;
    await widget.service.signOut();
    if (!mounted) return;
    Navigator.of(context).maybePop();
    showToast(context, s.signedOut);
  }

  Future<void> _changePin() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChangePinSheet(service: widget.service),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final under = MediaQuery.paddingOf(context).bottom;

    return StreamBuilder<FarmerProfile?>(
      stream: widget.service.watchProfile(widget.uid),
      builder: (context, snapshot) {
        final profile = snapshot.data;
        final user = FirebaseAuth.instance.currentUser;
        final name = profile?.name.isNotEmpty == true
            ? profile!.name
            : (user?.displayName ?? '');
        final phone =
            profile?.phone ?? (user?.email?.split('@').first ?? '');

        return ListView(
          padding: EdgeInsets.fromLTRB(16, 14, 16, under + 24),
          children: [
            _hero(context, name, phone),
            const SizedBox(height: 18),
            if (_editing)
              _editForm(s)
            else
              _details(context, profile),
            const SizedBox(height: 8),
            SectionTitle(s.myOrders),
            _OrdersList(uid: widget.uid, orders: _orders),
            SectionTitle(s.accountSection),
            BlockButton(
              label: s.changeSecretNumber,
              outlined: true,
              onTap: _changePin,
            ),
            const SizedBox(height: 10),
            BlockButton(
              label: s.signOut,
              outlined: true,
              onTap: _signOut,
            ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------------ hero

  Widget _hero(BuildContext context, String name, String phone) {
    final s = context.s;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF123E22), Color(0xFF1F5A30)],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        children: [
          const Text('🧑‍🌾', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 8),
          Text(
            name.isEmpty ? s.myFarmerAccount : name,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800),
          ),
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text('📱 ${s.data(phone)}',
                style:
                    const TextStyle(color: Color(0xDDFFFFFF), fontSize: 13)),
          ],
        ],
      ),
    );
  }

  // --------------------------------------------------------------- details

  Widget _details(BuildContext context, FarmerProfile? profile) {
    final s = context.s;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((profile?.district ?? '').isNotEmpty)
          _infoRow(context, '📍', s.myDistrict, profile!.district),
        if ((profile?.town ?? '').isNotEmpty)
          _infoRow(context, '🏙️', s.cityTown, profile!.town),
        if ((profile?.village ?? '').isNotEmpty)
          _infoRow(context, '🏡', s.myVillage, profile!.village),
        if (profile != null && profile.crops.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(s.myCrops,
              style: TextStyle(
                  color: c.muted, fontSize: 13, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final crop in profile.crops)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: c.line),
                  ),
                  child: Text(cropLabel(crop, rtl: s.isRtl),
                      style: TextStyle(
                          color: c.ink, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        BlockButton(
          label: s.editProfile,
          outlined: true,
          onTap: () => _startEditing(profile),
        ),
      ],
    );
  }

  Widget _infoRow(
      BuildContext context, String emoji, String label, String value) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.line),
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: c.muted, fontSize: 13)),
            const Spacer(),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style:
                      TextStyle(color: c.ink, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------- edit form

  Widget _editForm(AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AccountField(
          label: s.fullName,
          controller: _name,
          hint: s.exampleName,
          leading: '👤',
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 14),
        // The phone number is the farmer's login, so it is shown but not
        // editable here.
        _lockedPhone(s),
        const SizedBox(height: 14),
        Text(s.myDistrict,
            style: TextStyle(
                color: context.colors.ink,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        DistrictPickerField(
          value: _district,
          onChanged: (v) => setState(() {
            _district = v;
            _error = null;
          }),
        ),
        const SizedBox(height: 14),
        AccountField(
          label: s.cityTown,
          controller: _town,
          hint: s.cityTownHint,
          leading: '🏙️',
        ),
        const SizedBox(height: 14),
        AccountField(
          label: s.myVillage,
          controller: _village,
          leading: '🏡',
        ),
        const SizedBox(height: 16),
        Text(s.myCrops,
            style: TextStyle(
                color: context.colors.ink,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final crop in kCropChoices)
              _CropChip(
                label: '${crop.emoji} ${s.isRtl ? crop.ur : crop.en}',
                selected: _crops.contains(crop.en),
                onTap: () => setState(() {
                  _crops.contains(crop.en)
                      ? _crops.remove(crop.en)
                      : _crops.add(crop.en);
                }),
              ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          _ErrorText(_error!),
        ],
        const SizedBox(height: 18),
        if (_saving)
          const _Spinner()
        else ...[
          BlockButton(label: s.saveChanges, onTap: _save),
          const SizedBox(height: 10),
          BlockButton(
            label: s.cancel,
            outlined: true,
            onTap: _cancelEditing,
          ),
        ],
      ],
    );
  }

  Widget _lockedPhone(AppStrings s) {
    final c = context.colors;
    final phone = FirebaseAuth.instance.currentUser?.email?.split('@').first ??
        '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.mobileNumber,
            style: TextStyle(
                color: c.ink, fontSize: 13, fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Container(
          decoration: BoxDecoration(
            color: c.background,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.line),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              const Text('📱', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(s.data(phone),
                    style: TextStyle(
                        color: c.muted,
                        fontSize: 15,
                        fontWeight: FontWeight.w600)),
              ),
              Icon(Icons.lock_outline, size: 16, color: c.muted),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(s.loginNumberNote,
            style: TextStyle(color: c.muted, fontSize: 11)),
      ],
    );
  }
}

// ----------------------------------------------------------------- orders

/// The farmer's orders, read live. While the Firestore rules that let a farmer
/// read their own orders are not yet deployed, the stream errors — this shows
/// a gentle note rather than a red screen.
class _OrdersList extends StatelessWidget {
  const _OrdersList({required this.uid, required this.orders});

  final String uid;
  final OrderRepository orders;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return StreamBuilder<List<AdminOrder>>(
      stream: orders.watchForFarmer(uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _note(context, s.ordersUnavailable);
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
          return _note(context, s.noOrdersYet, hint: s.noOrdersHint);
        }
        return Column(
          children: [
            for (final order in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _OrderCard(order: order),
              ),
          ],
        );
      },
    );
  }

  Widget _note(BuildContext context, String title, {String? hint}) {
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
          Text('🧾',
              style: TextStyle(fontSize: 28, color: c.muted)),
          const SizedBox(height: 6),
          Text(title,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.ink, fontWeight: FontWeight.w700)),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.muted, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final AdminOrder order;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(14),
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
                child: Text(
                  s.data(order.order.ref),
                  style: TextStyle(
                      color: c.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 15),
                ),
              ),
              _StatusChip(status: order.status),
            ],
          ),
          if (order.createdAt != null) ...[
            const SizedBox(height: 2),
            Text(s.data(_formatDate(order.createdAt!)),
                style: TextStyle(color: c.muted, fontSize: 12)),
          ],
          const SizedBox(height: 10),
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
                  Text('× ${item.quantity}',
                      style: TextStyle(
                          color: c.ink, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _formatDate(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year}';
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final (label, color) = switch (status) {
      OrderStatus.placed => (s.orderStatusNew, AppColors.gold),
      OrderStatus.confirmed => (s.orderStatusConfirmed, AppColors.green),
      OrderStatus.delivered => (s.orderStatusDelivered, AppColors.green),
      OrderStatus.cancelled =>
        (s.orderStatusCancelled, context.colors.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}

// --------------------------------------------------------- change PIN sheet

class _ChangePinSheet extends StatefulWidget {
  const _ChangePinSheet({required this.service});

  final FarmerAuthService service;

  @override
  State<_ChangePinSheet> createState() => _ChangePinSheetState();
}

class _ChangePinSheetState extends State<_ChangePinSheet> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final s = context.s;
    final current = _current.text.trim();
    final next = _next.text.trim();
    if (current.length < 6) {
      setState(() => _error = s.pinMustBe6);
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(next)) {
      setState(() => _error = s.pinMustBe6);
      return;
    }
    if (_confirm.text.trim() != next) {
      setState(() => _error = s.pinsDontMatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.changePin(currentPin: current, newPin: next);
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(context, s.pinChanged);
    } on AccountException catch (e) {
      if (mounted) {
        setState(() => _error = e.error == AccountError.wrongCredentials
            ? s.currentPinWrong
            : s.somethingWentWrong);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    final under = MediaQuery.paddingOf(context).bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        decoration: BoxDecoration(
          color: c.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(18, 10, 18, under + 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 5,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: c.line,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Text(s.changeSecretNumber,
                style: TextStyle(
                    color: c.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(s.changePinHint,
                style: TextStyle(color: c.muted, fontSize: 13)),
            const SizedBox(height: 18),
            AccountField(
              label: s.currentSecretNumber,
              controller: _current,
              hint: s.sixNumbers,
              leading: '🔒',
              keyboardType: TextInputType.number,
              obscure: true,
              maxLength: 6,
            ),
            const SizedBox(height: 14),
            AccountField(
              label: s.newSecretNumber,
              controller: _next,
              hint: s.sixNumbers,
              leading: '🔑',
              keyboardType: TextInputType.number,
              obscure: true,
              maxLength: 6,
            ),
            const SizedBox(height: 14),
            AccountField(
              label: s.confirmNewSecretNumber,
              controller: _confirm,
              hint: s.sixNumbers,
              leading: '🔑',
              keyboardType: TextInputType.number,
              obscure: true,
              maxLength: 6,
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _ErrorText(_error!),
            ],
            const SizedBox(height: 20),
            if (_busy)
              const _Spinner()
            else
              BlockButton(label: s.saveChanges, onTap: _submit),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- small bits

class _CropChip extends StatelessWidget {
  const _CropChip(
      {required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? c.green : c.background,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: selected ? c.green : c.line),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : c.ink,
            fontWeight: FontWeight.w700,
            fontSize: 13,
            letterSpacing: 0,
          ),
        ),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(Icons.error_outline, size: 18, color: context.colors.danger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  color: context.colors.danger,
                  fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.6),
        ),
      ),
    );
  }
}
