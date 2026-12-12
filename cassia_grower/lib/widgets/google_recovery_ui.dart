import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../services/account_exception.dart';
import '../services/google_recovery.dart';
import '../theme/app_palette.dart';
import 'account_field.dart';
import 'cassia_ui.dart';

/// Which secret an account signs in with. A farmer has a 6-digit secret number
/// (PIN), a dealer a password of 8 or more characters; the recovery screens
/// are the same for both apart from their wording and this rule.
enum SecretKind { pin, password }

/// The wording to show for a failed Google step, or null when there is
/// nothing to say (the person simply closed Google's account chooser).
String? _googleError(AppStrings s, AccountError error) => switch (error) {
      AccountError.cancelled => null,
      AccountError.googleInUse => s.emailInUseError,
      AccountError.noLinkedAccount => s.noEmailLinked,
      AccountError.network => s.noConnectionBody,
      _ => s.somethingWentWrong,
    };

// ------------------------------------------------------------ account card

/// The "recover with your email" card on a farmer's or dealer's own account
/// page.
///
/// Until a Google account is linked it explains why to and offers the button;
/// afterwards it shows which address will recover this account.
class GoogleRecoveryCard extends StatefulWidget {
  const GoogleRecoveryCard({
    super.key,
    required this.recovery,
    required this.kind,
  });

  final GoogleRecovery recovery;
  final SecretKind kind;

  @override
  State<GoogleRecoveryCard> createState() => _GoogleRecoveryCardState();
}

class _GoogleRecoveryCardState extends State<GoogleRecoveryCard> {
  bool _busy = false;
  String? _error;

  Future<void> _link() async {
    final s = context.s;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.recovery.link();
      if (mounted) showToast(context, s.emailLinked);
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = _googleError(s, e.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final pin = widget.kind == SecretKind.pin;
    final email = widget.recovery.linkedEmail;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.line),
      ),
      child: email != null
          ? _linked(s, c, email, pin)
          : _notLinked(s, c, pin),
    );
  }

  Widget _linked(AppStrings s, AppPalette c, String email, bool pin) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('✅', style: TextStyle(fontSize: 20)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.emailLinked,
                  style: TextStyle(
                      color: c.ink, fontSize: 15, fontWeight: FontWeight.w800)),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 2),
                // An e-mail address always reads left to right.
                Text(email,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                        color: c.green,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: 6),
              Text(pin ? s.emailLinkedNotePin : s.emailLinkedNotePassword,
                  style: TextStyle(color: c.muted, fontSize: 12, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _notLinked(AppStrings s, AppPalette c, bool pin) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('🛡️ ${s.protectYourAccount}',
            style: TextStyle(
                color: c.ink, fontSize: 15, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(pin ? s.linkEmailBodyPin : s.linkEmailBodyPassword,
            style: TextStyle(color: c.muted, fontSize: 13, height: 1.4)),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorText(_error!),
        ],
        const SizedBox(height: 14),
        if (_busy)
          const _Spinner()
        else
          BlockButton(label: s.linkEmail, onTap: _link),
      ],
    );
  }
}

// --------------------------------------------------------- offer after login

/// Right after a sign-in or sign-up, offers to link a Google account if this
/// account has none yet — the moment the person is most likely to say yes.
/// Does nothing when one is already linked.
///
/// Takes the [navigator] rather than a context: the form that started the
/// sign-in is replaced by the account page as soon as it succeeds, so its own
/// context is gone by the time this runs.
Future<void> offerGoogleLink(
  NavigatorState navigator,
  GoogleRecovery recovery, {
  required SecretKind kind,
}) async {
  if (!navigator.mounted || !recovery.canLink) return;
  await showModalBottomSheet<void>(
    context: navigator.context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _LinkSheet(recovery: recovery, kind: kind),
  );
}

class _LinkSheet extends StatefulWidget {
  const _LinkSheet({required this.recovery, required this.kind});

  final GoogleRecovery recovery;
  final SecretKind kind;

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _link() async {
    final s = context.s;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.recovery.link();
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(context, s.emailLinked);
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = _googleError(s, e.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final pin = widget.kind == SecretKind.pin;

    return _SheetFrame(
      children: [
        const Center(child: Text('🛡️', style: TextStyle(fontSize: 40))),
        const SizedBox(height: 8),
        Text(s.protectYourAccount,
            style: TextStyle(
                color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(pin ? s.linkEmailBodyPin : s.linkEmailBodyPassword,
            style: TextStyle(color: c.muted, fontSize: 13, height: 1.4)),
        if (_error != null) ...[
          const SizedBox(height: 14),
          _ErrorText(_error!),
        ],
        const SizedBox(height: 20),
        if (_busy)
          const _Spinner()
        else ...[
          BlockButton(label: s.linkEmail, onTap: _link),
          const SizedBox(height: 10),
          BlockButton(
            label: s.laterLabel,
            outlined: true,
            onTap: () => Navigator.of(context).pop(),
          ),
        ],
      ],
    );
  }
}

// ------------------------------------------------------------ forgot secret

/// The "Forgot secret number?" / "Forgot password?" line under a login form.
/// Tapping it opens the reset-with-email sheet.
class ForgotSecretLink extends StatelessWidget {
  const ForgotSecretLink({
    super.key,
    required this.recovery,
    required this.kind,
  });

  final GoogleRecovery recovery;
  final SecretKind kind;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final label =
        kind == SecretKind.pin ? s.forgotSecretNumber : s.forgotPassword;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showForgotSecretSheet(context, recovery, kind: kind),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(label,
              style: TextStyle(
                  color: context.colors.green,
                  fontWeight: FontWeight.w800,
                  fontSize: 13)),
        ),
      ),
    );
  }
}

/// Opens the reset sheet: sign in with the linked Google account, then choose
/// a new secret number / password.
Future<void> showForgotSecretSheet(
  BuildContext context,
  GoogleRecovery recovery, {
  required SecretKind kind,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    // Half-way through, the person is signed in but has not yet set a new
    // secret. A stray tap outside or a swipe must not drop them there, so the
    // sheet closes only by its own buttons (or Back, which cancels cleanly).
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (_) => _ForgotSheet(recovery: recovery, kind: kind),
  );
}

class _ForgotSheet extends StatefulWidget {
  const _ForgotSheet({required this.recovery, required this.kind});

  final GoogleRecovery recovery;
  final SecretKind kind;

  @override
  State<_ForgotSheet> createState() => _ForgotSheetState();
}

class _ForgotSheetState extends State<_ForgotSheet> {
  final _next = TextEditingController();
  final _confirm = TextEditingController();

  /// False while asking for the Google account; true once Google has signed
  /// the person in and the sheet is asking for the new secret.
  bool _signedIn = false;

  /// True once the new secret is saved, so closing no longer signs out.
  bool _finished = false;

  bool _busy = false;
  String? _error;

  bool get _pin => widget.kind == SecretKind.pin;

  @override
  void dispose() {
    // Closed half-way (Cancel, the Back button): do not leave them signed in
    // to an account whose secret they still do not know.
    if (_signedIn && !_finished) widget.recovery.abandonReset();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _signInWithGoogle() async {
    final s = context.s;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.recovery.signInToReset();
      if (mounted) {
        setState(() => _signedIn = true);
      } else {
        // The sheet was closed while Google's chooser was open.
        await widget.recovery.abandonReset();
      }
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = _googleError(s, e.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Checks the new secret; returns an error message or null.
  String? _validate(AppStrings s) {
    if (_pin) {
      final next = _next.text.trim();
      if (!RegExp(r'^\d{6}$').hasMatch(next)) return s.pinMustBe6;
      if (_confirm.text.trim() != next) return s.pinsDontMatch;
    } else {
      if (_next.text.length < 8) return s.passwordTooShort;
      if (_confirm.text != _next.text) return s.passwordsDontMatch;
    }
    return null;
  }

  Future<void> _save() async {
    final s = context.s;
    final problem = _validate(s);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.recovery
          .setNewSecret(_pin ? _next.text.trim() : _next.text);
      _finished = true;
      if (!mounted) return;
      Navigator.of(context).pop();
      showToast(context, _pin ? s.pinChanged : s.passwordChanged);
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = _googleError(s, e.error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return _SheetFrame(
      children: _signedIn ? _newSecretStep(s) : _googleStep(s),
    );
  }

  List<Widget> _googleStep(AppStrings s) {
    final c = context.colors;
    return [
      Text(_pin ? s.forgotSecretNumber : s.forgotPassword,
          style: TextStyle(
              color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(_pin ? s.forgotPinBody : s.forgotPasswordBody,
          style: TextStyle(color: c.muted, fontSize: 13, height: 1.4)),
      if (_error != null) ...[
        const SizedBox(height: 14),
        _ErrorText(_error!),
      ],
      const SizedBox(height: 20),
      if (_busy)
        const _Spinner()
      else ...[
        BlockButton(label: s.resetWithEmail, onTap: _signInWithGoogle),
        const SizedBox(height: 10),
        BlockButton(
          label: s.cancel,
          outlined: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    ];
  }

  List<Widget> _newSecretStep(AppStrings s) {
    final c = context.colors;
    return [
      Text(_pin ? s.chooseNewSecretNumber : s.chooseNewPassword,
          style: TextStyle(
              color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 18),
      if (_pin) ...[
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
      ] else ...[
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
      ],
      if (_error != null) ...[
        const SizedBox(height: 14),
        _ErrorText(_error!),
      ],
      const SizedBox(height: 20),
      if (_busy)
        const _Spinner()
      else ...[
        BlockButton(label: s.saveChanges, onTap: _save),
        const SizedBox(height: 10),
        BlockButton(
          label: s.cancel,
          outlined: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    ];
  }
}

// ------------------------------------------------------------- small bits

/// The rounded bottom-sheet body the account sheets share: a grab handle, then
/// [children], lifted clear of the keyboard and the phone's bottom edge.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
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
        child: SingleChildScrollView(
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
              ...children,
            ],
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
                  color: context.colors.danger, fontWeight: FontWeight.w600)),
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
