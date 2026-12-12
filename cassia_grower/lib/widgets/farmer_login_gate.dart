import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../screens/account/farmer_auth_screen.dart';
import '../services/account_service.dart';
import '../theme/app_palette.dart';
import 'cassia_ui.dart';

/// Answers "may this person place an order?": true when a farmer is signed
/// in. When nobody is (or a dealer is), it asks them to log in first and
/// answers again once they are back. The cart and checkout take one of these
/// so tests can stand in for the sign-in, which needs Firebase.
typedef FarmerGate = Future<bool> Function(BuildContext context);

/// True when the account signed in on this device is a farmer's.
bool farmerSignedIn() {
  try {
    return CassiaAccounts.roleOf(FirebaseAuth.instance.currentUser) ==
        AccountRole.farmer;
  } catch (_) {
    // Firebase isn't up, so nobody can be signed in.
    return false;
  }
}

/// The real [FarmerGate]. An order can only be placed from a farmer account:
/// a signed-out visitor (or a dealer) gets a sheet that says so and opens the
/// farmer login / register screen. The cart is kept on the phone meanwhile,
/// so they pick up where they stopped.
Future<bool> requireFarmerLogin(BuildContext context) async {
  if (farmerSignedIn()) return true;
  final navigator = Navigator.of(context);
  final page = ModalRoute.of(context);
  final login = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _LoginToOrderSheet(),
  );
  if (login != true || !navigator.mounted) return false;
  await navigator.push(
    MaterialPageRoute<void>(builder: (_) => const FarmerAuthScreen()),
  );
  // Only carry on from the page that asked, never underneath something the
  // sign-in left open on top of it.
  if (page != null && !page.isCurrent) return false;
  return farmerSignedIn();
}

class _LoginToOrderSheet extends StatelessWidget {
  const _LoginToOrderSheet();

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: Text('🔒', style: TextStyle(fontSize: 40))),
            const SizedBox(height: 8),
            Text(s.loginToOrderTitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: c.ink, fontSize: 20, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(s.loginToOrderBody,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.muted, fontSize: 13, height: 1.4)),
            const SizedBox(height: 20),
            BlockButton(
              label: s.farmerLoginLabel,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 10),
            BlockButton(
              label: s.cancel,
              outlined: true,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
