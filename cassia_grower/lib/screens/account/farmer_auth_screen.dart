import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/crop_choices.dart';
import '../../l10n/app_strings.dart';
import '../../services/account_exception.dart';
import '../../services/account_service.dart';
import '../../services/farmer_auth_service.dart';
import '../../theme/app_palette.dart';
import '../../widgets/account_field.dart';
import '../../widgets/cassia_header.dart';
import '../../widgets/cassia_ui.dart';
import '../../widgets/district_picker.dart';
import '../../widgets/google_recovery_ui.dart';
import 'farmer_profile_screen.dart';

/// The farmer's door: login with a mobile number and secret number (PIN), a
/// step-by-step register, and — once signed in — their own account page.
class FarmerAuthScreen extends StatelessWidget {
  const FarmerAuthScreen({super.key, this.service});

  /// Replaceable in tests; defaults to a Firebase-backed service.
  final FarmerAuthService? service;

  @override
  Widget build(BuildContext context) {
    final auth = service ?? FarmerAuthService();
    return Scaffold(
      appBar: CassiaHeader(onBack: () => Navigator.of(context).maybePop()),
      body: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (CassiaAccounts.roleOf(user) == AccountRole.farmer) {
            return FarmerProfileView(uid: user!.uid, service: auth);
          }
          return _FarmerForms(service: auth);
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- forms

class _FarmerForms extends StatefulWidget {
  const _FarmerForms({required this.service});

  final FarmerAuthService service;

  @override
  State<_FarmerForms> createState() => _FarmerFormsState();
}

class _FarmerFormsState extends State<_FarmerForms> {
  int _tab = 0; // 0 login, 1 register
  int _step = 0; // register step
  bool _busy = false;
  String? _error;

  final _loginPhone = TextEditingController();
  final _loginPin = TextEditingController();

  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _pin = TextEditingController();
  final _pin2 = TextEditingController();
  final _town = TextEditingController();
  final _village = TextEditingController();
  final _crops = <String>{};

  /// Chosen from the shared district list (not typed), so it matches a
  /// dealer's district exactly when the farmer searches in Find a Dealer.
  String _district = '';

  static const _steps = 8;

  @override
  void dispose() {
    for (final c in [
      _loginPhone,
      _loginPin,
      _name,
      _phone,
      _pin,
      _pin2,
      _town,
      _village,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _switchTab(int tab) {
    setState(() {
      _tab = tab;
      _error = null;
      _step = 0;
    });
  }

  String _message(AccountError e, {required bool signUp}) {
    final s = context.s;
    return switch (e) {
      AccountError.alreadyExists => s.accountExistsError,
      AccountError.wrongCredentials => s.wrongMobileOrPin,
      AccountError.network => s.noConnectionBody,
      _ => s.somethingWentWrong,
    };
  }

  Future<void> _login() async {
    final s = context.s;
    // Kept for the link offer below: by then this form has been replaced by
    // the account page, so its own context can no longer open a sheet.
    final navigator = Navigator.of(context);
    if (!CassiaAccounts.isValidMobile(_loginPhone.text)) {
      setState(() => _error = s.enterValidMobile);
      return;
    }
    if (_loginPin.text.trim().length < 6) {
      setState(() => _error = s.pinMustBe6);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service
          .login(phone: _loginPhone.text, pin: _loginPin.text.trim());
      if (mounted) _done(s.welcomeReady);
      await _offerLink(navigator);
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = _message(e.error, signUp: false));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Checks the current register step; returns an error message or null.
  String? _validateStep() {
    final s = context.s;
    switch (_step) {
      case 0:
        if (_name.text.trim().isEmpty) return s.enterYourName;
      case 1:
        if (!CassiaAccounts.isValidMobile(_phone.text)) {
          return s.enterValidMobile;
        }
      case 2:
        if (!RegExp(r'^\d{6}$').hasMatch(_pin.text.trim())) {
          return s.pinMustBe6;
        }
      case 3:
        if (_pin2.text.trim() != _pin.text.trim()) return s.pinsDontMatch;
      case 4:
        if (_district.isEmpty) return s.chooseDistrictError;
      case 5:
        if (_town.text.trim().isEmpty) return s.enterCityTown;
      case 7:
        if (_crops.isEmpty) return s.pickAtLeastOneCrop;
    }
    return null;
  }

  Future<void> _next() async {
    final problem = _validateStep();
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    if (_step < _steps - 1) {
      setState(() {
        _step++;
        _error = null;
      });
      return;
    }
    await _register();
  }

  /// After a sign-in or sign-up, offers to link the farmer's email (their
  /// Google account) so a forgotten secret number can be reset later.
  /// Skipped once one is linked.
  Future<void> _offerLink(NavigatorState navigator) => offerGoogleLink(
        navigator,
        widget.service.recovery,
        kind: SecretKind.pin,
      );

  Future<void> _register() async {
    final s = context.s;
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.service.register(
        name: _name.text.trim(),
        phone: _phone.text,
        pin: _pin.text.trim(),
        district: _district,
        town: _town.text.trim(),
        village: _village.text.trim(),
        crops: _crops.toList(),
      );
      if (mounted) _done(s.welcomeReady);
      await _offerLink(navigator);
    } on AccountException catch (e) {
      if (mounted) {
        setState(() {
          _error = _message(e.error, signUp: true);
          // Send them back to the mobile step to change a taken number.
          if (e.error == AccountError.alreadyExists) _step = 1;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _done(String message) {
    Navigator.of(context).maybePop();
    showToast(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final under = MediaQuery.paddingOf(context).bottom;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 14, 16, under + 24),
      children: [
        AccountHero(
          kicker: s.forFarmers,
          title: s.growWithCassiaTitle,
          subtitle: s.heroTagline,
        ),
        Container(
          decoration: BoxDecoration(
            color: context.colors.card,
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(22)),
            border: Border.all(color: context.colors.line),
          ),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
          child: Column(
            children: [
              AccountTabs(
                tabs: [s.loginLabel, s.registerLabel],
                index: _tab,
                onChanged: _switchTab,
              ),
              const SizedBox(height: 20),
              if (_tab == 0) _loginForm(s) else _registerStep(s),
              if (_error != null) ...[
                const SizedBox(height: 14),
                _ErrorText(_error!),
              ],
            ],
          ),
        ),
        AccountFootnote(text: s.accountProtectedPin),
      ],
    );
  }

  Widget _loginForm(AppStrings s) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(s.welcomeBack,
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: context.colors.ink)),
        const SizedBox(height: 4),
        Text(s.loginFarmerHint,
            style: TextStyle(color: context.colors.muted, fontSize: 13)),
        const SizedBox(height: 18),
        AccountField(
          label: s.mobileNumber,
          controller: _loginPhone,
          hint: s.mobileHint,
          leading: '📱',
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AccountField(
          label: s.secretNumberPin,
          controller: _loginPin,
          hint: s.sixNumbers,
          leading: '🔒',
          keyboardType: TextInputType.number,
          obscure: true,
          maxLength: 6,
          textInputAction: TextInputAction.done,
          onSubmitted: _busy ? null : _login,
        ),
        const SizedBox(height: 4),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: ForgotSecretLink(
            recovery: widget.service.recovery,
            kind: SecretKind.pin,
          ),
        ),
        const SizedBox(height: 12),
        _busy
            ? const _Spinner()
            : BlockButton(label: s.loginLabel, onTap: _login),
        const SizedBox(height: 14),
        Center(
          child: _LinkText(
            lead: s.newFarmer,
            action: s.registerLabel,
            onTap: () => _switchTab(1),
          ),
        ),
      ],
    );
  }

  Widget _registerStep(AppStrings s) {
    final rtl = s.isRtl;
    final titles = [
      s.whatIsYourName,
      s.whatIsYourMobile,
      s.choosePin,
      s.confirmPin,
      s.whichDistrict,
      s.whichTown,
      s.whichVillage,
      s.whichCrops,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Progress(step: _step, total: _steps),
        const SizedBox(height: 18),
        Text(titles[_step],
            style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: context.colors.ink)),
        const SizedBox(height: 14),
        _stepField(s, rtl),
        const SizedBox(height: 22),
        _busy
            ? const _Spinner()
            : BlockButton(
                label: _step == _steps - 1 ? s.createAccount : s.nextLabel,
                onTap: _next,
              ),
        if (_step > 0) ...[
          const SizedBox(height: 10),
          BlockButton(
            label: s.back,
            outlined: true,
            onTap: () => setState(() {
              _step--;
              _error = null;
            }),
          ),
        ],
        const SizedBox(height: 14),
        Center(
          child: _LinkText(
            lead: s.alreadyRegistered,
            action: s.loginLabel,
            onTap: () => _switchTab(0),
          ),
        ),
      ],
    );
  }

  Widget _stepField(AppStrings s, bool rtl) {
    switch (_step) {
      case 0:
        return _labelled(
          s.requiredLabel,
          AccountField(
            label: s.fullName,
            controller: _name,
            hint: s.exampleName,
            leading: '👤',
            textInputAction: TextInputAction.next,
            autofocus: true,
          ),
        );
      case 1:
        return _labelled(
          s.requiredLabel,
          AccountField(
            label: s.mobileNumber,
            controller: _phone,
            hint: s.mobileHint,
            leading: '📱',
            keyboardType: TextInputType.phone,
          ),
        );
      case 2:
        return _labelled(
          s.requiredLabel,
          AccountField(
            label: s.secretNumberPin,
            controller: _pin,
            hint: s.sixNumbers,
            leading: '🔒',
            keyboardType: TextInputType.number,
            obscure: true,
            maxLength: 6,
          ),
        );
      case 3:
        return _labelled(
          s.requiredLabel,
          AccountField(
            label: s.confirmPin,
            controller: _pin2,
            hint: s.sixNumbers,
            leading: '🔒',
            keyboardType: TextInputType.number,
            obscure: true,
            maxLength: 6,
          ),
        );
      case 4:
        return _labelled(
          s.requiredLabel,
          DistrictPickerField(
            value: _district,
            onChanged: (v) => setState(() {
              _district = v;
              _error = null;
            }),
          ),
        );
      case 5:
        return _labelled(
          s.requiredLabel,
          AccountField(
            label: s.cityTown,
            controller: _town,
            hint: s.cityTownHint,
            leading: '🏙️',
          ),
        );
      case 6:
        return _labelled(
          s.optionalLabel,
          AccountField(
            label: s.myVillage,
            controller: _village,
            leading: '🏡',
          ),
        );
      case 7:
      default:
        return ChoiceChipsField(
          label: '',
          hint: s.cropsHint,
          choices: [
            for (final crop in kCropChoices)
              (value: crop.en, label: '${crop.emoji} ${rtl ? crop.ur : crop.en}'),
          ],
          selected: _crops,
          onToggle: (value) => setState(() {
            _crops.contains(value) ? _crops.remove(value) : _crops.add(value);
            _error = null;
          }),
          addHint: s.addCropHint,
          addLabel: s.addLabel,
          onAddCustom: (value) => setState(() {
            _crops.add(value);
            _error = null;
          }),
        );
    }
  }

  Widget _labelled(String tag, Widget field) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tag,
            style: TextStyle(
                color: context.colors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        field,
      ],
    );
  }
}

// ------------------------------------------------------------- small bits

class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.total});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        for (var i = 0; i < total; i++) ...[
          Expanded(
            child: Container(
              height: 5,
              decoration: BoxDecoration(
                color: i <= step ? c.gold : c.line,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          if (i < total - 1) const SizedBox(width: 5),
        ],
      ],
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
