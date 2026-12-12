import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/crop_choices.dart';
import '../../data/order_repository.dart';
import '../../l10n/app_strings.dart';
import '../../models/dealer_account.dart';
import '../../services/account_exception.dart';
import '../../services/account_service.dart';
import '../../services/dealer_auth_service.dart';
import '../../services/launchers.dart';
import '../../theme/app_palette.dart';
import '../../widgets/account_field.dart';
import '../../widgets/cassia_header.dart';
import '../../widgets/cassia_ui.dart';
import '../../widgets/district_picker.dart';
import '../../widgets/google_recovery_ui.dart';
import 'dealer_orders_section.dart';

/// The dealer side: sign in or apply for a dealership, and — once signed in —
/// the dealer's dashboard with their ledger, tier and awards (all read-only,
/// set by the company) and the orders farmers have placed with them. Reached
/// from the "Dealership" card on Home.
class DealerPortalScreen extends StatelessWidget {
  const DealerPortalScreen({super.key, this.service, this.orders});

  /// Replaceable in tests; defaults to a Firebase-backed service.
  final DealerAuthService? service;

  /// Replaceable in tests; defaults to a Firebase-backed repository.
  final OrderRepository? orders;

  @override
  Widget build(BuildContext context) {
    final auth = service ?? DealerAuthService();
    return Scaffold(
      appBar: CassiaHeader(onBack: () => Navigator.of(context).maybePop()),
      body: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (CassiaAccounts.roleOf(user) == AccountRole.dealer) {
            return _DealerDashboard(
                uid: user!.uid, service: auth, orders: orders);
          }
          return _DealerForms(service: auth);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- forms

class _DealerForms extends StatefulWidget {
  const _DealerForms({required this.service});

  final DealerAuthService service;

  @override
  State<_DealerForms> createState() => _DealerFormsState();
}

class _DealerFormsState extends State<_DealerForms> {
  int _tab = 0; // 0 sign in, 1 apply
  int _step = 0; // apply step (0 or 1)
  bool _busy = false;
  String? _error;

  final _inPhone = TextEditingController();
  final _inPass = TextEditingController();

  final _owner = TextEditingController();
  final _phone = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  final _business = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();

  /// Products the dealer sells, chosen from the shared crop/seed list by
  /// tapping pills — the same suggest-and-select a farmer gets for their crops,
  /// so what a dealer lists matches the names farmers search by.
  final _products = <String>{};

  /// Chosen from the shared district list (not typed), so it matches a
  /// farmer's district exactly when they search in Find a Dealer.
  String _district = '';

  @override
  void dispose() {
    for (final c in [
      _inPhone,
      _inPass,
      _owner,
      _phone,
      _pass,
      _pass2,
      _business,
      _city,
      _address,
      _notes,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _switchTab(int tab) {
    setState(() {
      _tab = tab;
      _step = 0;
      _error = null;
    });
  }

  String _message(AccountError e, {required bool signUp}) {
    final s = context.s;
    return switch (e) {
      AccountError.alreadyExists => s.accountExistsError,
      AccountError.wrongCredentials => s.wrongMobileOrPassword,
      AccountError.network => s.noConnectionBody,
      _ => s.somethingWentWrong,
    };
  }

  /// After a sign-in or an application, offers to link the dealer's email
  /// (their Google account) so a forgotten password can be reset later.
  /// Skipped once one is linked.
  Future<void> _offerLink(NavigatorState navigator) => offerGoogleLink(
        navigator,
        widget.service.recovery,
        kind: SecretKind.password,
      );

  Future<void> _signIn() async {
    final s = context.s;
    // Kept for the link offer below: by then this form has been replaced by
    // the dashboard, so its own context can no longer open a sheet.
    final navigator = Navigator.of(context);
    if (!CassiaAccounts.isValidMobile(_inPhone.text)) {
      setState(() => _error = s.enterValidMobile);
      return;
    }
    if (_inPass.text.isEmpty) {
      setState(() => _error = s.somethingWentWrong);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.login(phone: _inPhone.text, password: _inPass.text);
      // The StreamBuilder in DealerPortalScreen swaps to the dashboard.
      await _offerLink(navigator);
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = _message(e.error, signUp: false));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _validateStep1() {
    final s = context.s;
    if (_owner.text.trim().isEmpty) return s.enterYourName;
    if (!CassiaAccounts.isValidMobile(_phone.text)) return s.enterValidMobile;
    if (_pass.text.length < 8) return s.passwordTooShort;
    if (_pass2.text != _pass.text) return s.passwordsDontMatch;
    return null;
  }

  Future<void> _continueApply() async {
    final problem = _validateStep1();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _step = 1;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final s = context.s;
    if (_business.text.trim().isEmpty) {
      setState(() => _error = s.enterBusinessName);
      return;
    }
    if (_district.isEmpty) {
      setState(() => _error = s.chooseDistrictError);
      return;
    }
    if (_city.text.trim().isEmpty) {
      setState(() => _error = s.enterCityTown);
      return;
    }
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.apply(
        ownerName: _owner.text.trim(),
        phone: _phone.text,
        password: _pass.text,
        businessName: _business.text.trim(),
        city: _city.text.trim(),
        district: _district,
        shopAddress: _address.text.trim(),
        products: _products.join(', '),
        notes: _notes.text.trim(),
      );
      // On success the StreamBuilder swaps to the dashboard (pending state).
      await _offerLink(navigator);
    } on AccountException catch (e) {
      if (mounted) {
        setState(() {
          _error = _message(e.error, signUp: true);
          if (e.error == AccountError.alreadyExists) _step = 0;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final under = MediaQuery.paddingOf(context).bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, under + 24),
      children: [
        AccountHero(
          kicker: s.dealerPortal,
          title: s.cassiaDealership,
          subtitle: s.dealershipTagline,
        ),
        Container(
          decoration: BoxDecoration(
            color: c.card,
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(22)),
            border: Border.all(color: c.line),
          ),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
          child: Column(
            children: [
              AccountTabs(
                tabs: [s.signInLabel, s.applyAsDealer],
                index: _tab,
                onChanged: _switchTab,
              ),
              const SizedBox(height: 20),
              if (_tab == 0) _signInForm(s) else _applyForm(s),
              if (_error != null) ...[
                const SizedBox(height: 14),
                _ErrorText(_error!),
              ],
            ],
          ),
        ),
        AccountFootnote(
          text: s.secureAccessDealers,
          onBack: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }

  Widget _signInForm(AppStrings s) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.welcomeBack,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: c.ink)),
        const SizedBox(height: 4),
        Text(s.signInDealerAccount,
            style: TextStyle(color: c.muted, fontSize: 13)),
        const SizedBox(height: 18),
        AccountField(
          label: s.mobileNumber,
          controller: _inPhone,
          hint: s.mobileHint,
          leading: '📱',
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AccountField(
          label: s.password,
          controller: _inPass,
          hint: s.yourPassword,
          leading: '🔒',
          obscure: true,
          textInputAction: TextInputAction.done,
          onSubmitted: _busy ? null : _signIn,
        ),
        const SizedBox(height: 4),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: ForgotSecretLink(
            recovery: widget.service.recovery,
            kind: SecretKind.password,
          ),
        ),
        const SizedBox(height: 12),
        _busy
            ? const _Spinner()
            : BlockButton(label: s.signInLabel, onTap: _signIn),
        const SizedBox(height: 14),
        Center(
          child: _LinkText(
            lead: s.notDealerYet,
            action: s.applyNow,
            onTap: () => _switchTab(1),
          ),
        ),
      ],
    );
  }

  Widget _applyForm(AppStrings s) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.createYourAccount,
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: c.ink)),
        const SizedBox(height: 4),
        Text(_step == 0 ? s.dealerStep1 : s.dealerStep2,
            style: TextStyle(color: c.muted, fontSize: 13)),
        const SizedBox(height: 18),
        if (_step == 0) ...[
          AccountField(
              label: s.ownerName,
              controller: _owner,
              hint: s.fullName,
              leading: '👤'),
          const SizedBox(height: 14),
          AccountField(
              label: s.mobileNumber,
              controller: _phone,
              hint: s.mobileHint,
              leading: '📱',
              keyboardType: TextInputType.phone),
          const SizedBox(height: 14),
          AccountField(
              label: s.password,
              controller: _pass,
              hint: s.atLeast8,
              leading: '🔒',
              obscure: true),
          const SizedBox(height: 14),
          AccountField(
              label: s.confirmPassword,
              controller: _pass2,
              hint: s.repeatPassword,
              leading: '🔒',
              obscure: true),
          const SizedBox(height: 20),
          BlockButton(label: s.continueLabel, onTap: _continueApply),
        ] else ...[
          AccountField(
              label: s.businessName, controller: _business, leading: '🏪'),
          const SizedBox(height: 14),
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
              controller: _city,
              hint: s.cityTownHint,
              leading: '🏙️'),
          const SizedBox(height: 14),
          AccountField(
              label: s.shopAddress,
              controller: _address,
              leading: '🧭',
              maxLines: 2),
          const SizedBox(height: 14),
          ChoiceChipsField(
            label: s.productsYouSell,
            hint: s.productsHint,
            choices: [
              for (final crop in kCropChoices)
                (
                  value: crop.en,
                  label: '${crop.emoji} ${s.isRtl ? crop.ur : crop.en}',
                ),
            ],
            selected: _products,
            onToggle: (value) => setState(() {
              _products.contains(value)
                  ? _products.remove(value)
                  : _products.add(value);
              _error = null;
            }),
            addHint: s.addProductHint,
            addLabel: s.addLabel,
            onAddCustom: (value) => setState(() {
              _products.add(value);
              _error = null;
            }),
          ),
          const SizedBox(height: 14),
          AccountField(
              label: s.notesOptional,
              controller: _notes,
              leading: '📝',
              maxLines: 2),
          const SizedBox(height: 20),
          _busy
              ? const _Spinner()
              : BlockButton(label: s.submitApplication, onTap: _submit),
          const SizedBox(height: 10),
          BlockButton(
            label: s.back,
            outlined: true,
            onTap: () => setState(() {
              _step = 0;
              _error = null;
            }),
          ),
        ],
        const SizedBox(height: 14),
        Center(
          child: _LinkText(
            lead: s.alreadyDealer,
            action: s.signInLabel,
            onTap: () => _switchTab(0),
          ),
        ),
      ],
    );
  }
}

// ----------------------------------------------------------- dashboard

class _DealerDashboard extends StatefulWidget {
  const _DealerDashboard(
      {required this.uid, required this.service, this.orders});

  final String uid;
  final DealerAuthService service;
  final OrderRepository? orders;

  @override
  State<_DealerDashboard> createState() => _DealerDashboardState();
}

class _DealerDashboardState extends State<_DealerDashboard> {
  // "Edit profile": the same in-place form a farmer gets on their account
  // page, for the details the dealer typed when they applied.
  bool _editing = false;
  bool _saving = false;
  String? _error;

  final _owner = TextEditingController();
  final _business = TextEditingController();
  final _city = TextEditingController();
  final _address = TextEditingController();
  final _notes = TextEditingController();
  String _district = '';

  /// Products are stored as one comma-separated string (what the apply form
  /// writes), so they are split back into pills here and joined on save.
  final _products = <String>{};

  @override
  void dispose() {
    for (final c in [_owner, _business, _city, _address, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Fills the form from the dealer's current account, then opens it.
  void _startEditing(DealerAccount a) {
    _owner.text = a.ownerName;
    _business.text = a.businessName;
    _city.text = a.city;
    _address.text = a.shopAddress;
    _notes.text = a.notes;
    _district = a.district;
    _products
      ..clear()
      ..addAll(a.products
          .split(',')
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty));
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

  /// Same checks as the application form: a shop needs an owner, a name, a
  /// district (so farmers can find it) and a town.
  Future<void> _save(DealerAccount a) async {
    final s = context.s;
    if (_owner.text.trim().isEmpty) {
      setState(() => _error = s.enterYourName);
      return;
    }
    if (_business.text.trim().isEmpty) {
      setState(() => _error = s.enterBusinessName);
      return;
    }
    if (_district.isEmpty) {
      setState(() => _error = s.chooseDistrictError);
      return;
    }
    if (_city.text.trim().isEmpty) {
      setState(() => _error = s.enterCityTown);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.updateProfile(
        uid: widget.uid,
        ownerName: _owner.text.trim(),
        businessName: _business.text.trim(),
        city: _city.text.trim(),
        district: _district,
        shopAddress: _address.text.trim(),
        products: _products.join(', '),
        notes: _notes.text.trim(),
        approved: a.isApproved,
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

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final under = MediaQuery.paddingOf(context).bottom;

    return StreamBuilder<DealerAccount?>(
      stream: widget.service.watchAccount(widget.uid),
      builder: (context, snapshot) {
        if (!snapshot.hasData && snapshot.connectionState != ConnectionState.active) {
          return const _Spinner();
        }
        final account = snapshot.data;
        final user = FirebaseAuth.instance.currentUser;
        final name = account?.ownerName.isNotEmpty == true
            ? account!.ownerName
            : (user?.displayName ?? s.cassiaDealership);

        return ListView(
          padding: EdgeInsets.fromLTRB(16, 14, 16, under + 24),
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2B2318), Color(0xFF3C3220)],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  const Text('🤝', style: TextStyle(fontSize: 40)),
                  const SizedBox(height: 8),
                  Text(name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w800)),
                  if (account?.businessName.isNotEmpty == true) ...[
                    const SizedBox(height: 2),
                    Text(account!.businessName,
                        style: const TextStyle(
                            color: Color(0xDDFFFFFF), fontSize: 13)),
                  ],
                  const SizedBox(height: 10),
                  if (account != null) _StatusPill(status: account.status),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (account == null)
              const _Spinner()
            else ...[
              if (account.isPending)
                _notice(context, '⏳', s.applicationPending)
              else if (account.status == DealerStatus.rejected)
                _notice(context, '⚠️', s.applicationRejected)
              else ...[
                ..._ledger(context, s, account),
                // Orders farmers placed with this shop in Find a Dealer. Only
                // an approved dealer is listed there, so only one can have any.
                const SizedBox(height: 8),
                SectionTitle(s.ordersFromFarmers),
                DealerOrdersSection(uid: widget.uid, orders: widget.orders),
              ],
              const SizedBox(height: 18),
              // The details the dealer entered when they applied — the dealer
              // side of "see everything you put in" — with an Edit profile
              // button that opens them as a form, like a farmer's page. The
              // ledger, tier and awards stay read-only (company-set).
              if (_editing)
                _editForm(s, account)
              else ...[
                _detailsCard(context, s, account),
                const SizedBox(height: 14),
                BlockButton(
                  label: s.editProfile,
                  outlined: true,
                  onTap: () => _startEditing(account),
                ),
              ],
              const SizedBox(height: 14),
              // Link an email (a Google account), so a forgotten password can
              // be reset without the old one.
              GoogleRecoveryCard(
                recovery: widget.service.recovery,
                kind: SecretKind.password,
              ),
              const SizedBox(height: 14),
              BlockButton(
                label: s.changePassword,
                outlined: true,
                onTap: () => _changePassword(context),
              ),
            ],
            const SizedBox(height: 26),
            BlockButton(
              label: s.signOut,
              outlined: true,
              onTap: () async {
                await widget.service.signOut();
                if (context.mounted) {
                  Navigator.of(context).maybePop();
                  showToast(context, s.signedOut);
                }
              },
            ),
          ],
        );
      },
    );
  }

  List<Widget> _ledger(BuildContext context, AppStrings s, DealerAccount a) {
    final rupees = _money(a.outstandingBalance);
    final purchases = _money(a.totalPurchases);
    return [
      Row(
        children: [
          Expanded(
            child: _StatCard(
              label: s.outstandingBalance,
              value: a.outstandingBalance == 0 ? '—' : rupees,
              emoji: '💰',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _StatCard(
              label: s.totalPurchases,
              value: a.totalPurchases == 0 ? '—' : purchases,
              emoji: '📦',
            ),
          ),
        ],
      ),
      if (a.tier.isNotEmpty) ...[
        const SizedBox(height: 14),
        _chipCard(context, s.tierLabel, [a.tier]),
      ],
      if (a.awards.isNotEmpty) ...[
        const SizedBox(height: 14),
        _chipCard(context, s.awardsLabel, a.awards),
      ],
      if (a.perks.isNotEmpty) ...[
        const SizedBox(height: 14),
        _chipCard(context, s.perksLabel, a.perks),
      ],
      const SizedBox(height: 18),
      BlockButton(
        label: s.requestStatement,
        onTap: () => Launchers.sendOnWhatsApp(
          'Assalam-o-Alaikum! I am a Cassia dealer'
          '${a.businessName.isNotEmpty ? ' (${a.businessName})' : ''}'
          '. Please share my latest account statement.',
        ),
      ),
    ];
  }

  Future<void> _changePassword(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ChangePasswordSheet(service: widget.service),
    );
  }

  // ------------------------------------------------------------- edit form

  Widget _editForm(AppStrings s, DealerAccount a) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.editProfile,
            style: TextStyle(
                color: c.ink, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        AccountField(
          label: s.ownerName,
          controller: _owner,
          hint: s.fullName,
          leading: '👤',
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 14),
        // The phone number is the dealer's login, so it is shown but not
        // editable here.
        _lockedPhone(s, a.phone),
        const SizedBox(height: 14),
        AccountField(
          label: s.businessName,
          controller: _business,
          leading: '🏪',
        ),
        const SizedBox(height: 14),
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
          controller: _city,
          hint: s.cityTownHint,
          leading: '🏙️',
        ),
        const SizedBox(height: 14),
        AccountField(
          label: s.shopAddress,
          controller: _address,
          leading: '🧭',
          maxLines: 2,
        ),
        const SizedBox(height: 14),
        ChoiceChipsField(
          label: s.productsYouSell,
          hint: s.productsHint,
          choices: [
            for (final crop in kCropChoices)
              (
                value: crop.en,
                label: '${crop.emoji} ${s.isRtl ? crop.ur : crop.en}',
              ),
          ],
          selected: _products,
          onToggle: (value) => setState(() {
            _products.contains(value)
                ? _products.remove(value)
                : _products.add(value);
          }),
          addHint: s.addProductHint,
          addLabel: s.addLabel,
          onAddCustom: (value) => setState(() => _products.add(value)),
        ),
        const SizedBox(height: 14),
        AccountField(
          label: s.notesOptional,
          controller: _notes,
          leading: '📝',
          maxLines: 2,
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          _ErrorText(_error!),
        ],
        const SizedBox(height: 18),
        if (_saving)
          const _Spinner()
        else ...[
          BlockButton(label: s.saveChanges, onTap: () => _save(a)),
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

  Widget _lockedPhone(AppStrings s, String phone) {
    final c = context.colors;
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

  /// The details the dealer entered when they applied (read-only). The owner
  /// and business name are already in the hero above, so this fills in the
  /// rest. Empty fields are left out.
  Widget _detailsCard(BuildContext context, AppStrings s, DealerAccount a) {
    final c = context.colors;
    final rows = <(String, String, String)>[
      ('📱', s.mobileNumber, a.phone),
      ('📍', s.myDistrict, a.district),
      ('🏙️', s.cityTown, a.city),
      ('🧭', s.shopAddress, a.shopAddress),
      ('🌱', s.productsYouSell, a.products),
      ('📝', s.notesLabel, a.notes),
    ].where((r) => r.$3.trim().isNotEmpty).toList();
    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.myDetails,
              style: TextStyle(
                  color: c.muted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          for (final row in rows) _detailRow(context, row.$1, row.$2, row.$3),
        ],
      ),
    );
  }

  Widget _detailRow(
      BuildContext context, String emoji, String label, String value) {
    final c = context.colors;
    final s = context.s;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(color: c.muted, fontSize: 13)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(s.data(value),
                textAlign: TextAlign.end,
                style: TextStyle(color: c.ink, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _notice(BuildContext context, String emoji, String text) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: Column(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 34)),
          const SizedBox(height: 8),
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.ink, fontSize: 14, height: 1.4)),
        ],
      ),
    );
  }

  Widget _chipCard(BuildContext context, String title, List<String> items) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: TextStyle(
                  color: c.muted, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in items)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: c.background,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: c.line),
                  ),
                  child: Text('🏅 $item',
                      style: TextStyle(
                          color: c.ink, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Rupees with thousands separators. Prices are otherwise never shown in the
  /// app, but a dealer's own ledger is money the company told them directly.
  static String _money(num value) {
    final whole = value.round().toString();
    final buf = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) buf.write(',');
      buf.write(whole[i]);
    }
    return 'Rs $buf';
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final DealerStatus status;

  @override
  Widget build(BuildContext context) {
    final (bg, label) = switch (status) {
      DealerStatus.approved => (const Color(0xFF2F7A3F), 'Approved'),
      DealerStatus.pending => (const Color(0xFFB8860B), 'Pending'),
      DealerStatus.rejected => (const Color(0xFF9B3B2E), 'Not approved'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(label,
          style: const TextStyle(
              color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard(
      {required this.label, required this.value, required this.emoji});

  final String label;
  final String value;
  final String emoji;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 8),
          Text(value,
              style: TextStyle(
                  color: c.ink, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: c.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

// --------------------------------------------------------- change password

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet({required this.service});

  final DealerAuthService service;

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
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
    final current = _current.text;
    final next = _next.text;
    if (current.isEmpty) {
      setState(() => _error = s.somethingWentWrong);
      return;
    }
    if (next.length < 8) {
      setState(() => _error = s.passwordTooShort);
      return;
    }
    if (_confirm.text != next) {
      setState(() => _error = s.passwordsDontMatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service
          .changePassword(currentPassword: current, newPassword: next);
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(context, s.passwordChanged);
    } on AccountException catch (e) {
      if (mounted) {
        setState(() => _error = e.error == AccountError.wrongCredentials
            ? s.currentPasswordWrong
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
            Text(s.changePassword,
                style: TextStyle(
                    color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(s.changePasswordHint,
                style: TextStyle(color: c.muted, fontSize: 13)),
            const SizedBox(height: 18),
            AccountField(
              label: s.currentPassword,
              controller: _current,
              hint: s.yourPassword,
              leading: '🔒',
              obscure: true,
            ),
            const SizedBox(height: 14),
            AccountField(
              label: s.newPassword,
              controller: _next,
              hint: s.atLeast8,
              leading: '🔑',
              obscure: true,
            ),
            const SizedBox(height: 14),
            AccountField(
              label: s.confirmPassword,
              controller: _confirm,
              hint: s.repeatPassword,
              leading: '🔑',
              obscure: true,
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              _ErrorText(_error!),
            ],
            const SizedBox(height: 20),
            if (_busy)
              const _Spinner()
            else
              BlockButton(label: s.changePassword, onTap: _submit),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- small bits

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
                  color: context.colors.danger, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

class _LinkText extends StatelessWidget {
  const _LinkText(
      {required this.lead, required this.action, required this.onTap});

  final String lead;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
                text: '$lead ', style: TextStyle(color: c.muted, fontSize: 13)),
            TextSpan(
              text: action,
              style: TextStyle(
                  color: c.green, fontWeight: FontWeight.w800, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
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
