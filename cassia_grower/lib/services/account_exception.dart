/// Why a sign-in or sign-up failed, in terms the UI can show the farmer in
/// their own language (the services never build user-facing text themselves).
enum AccountError {
  /// A sign-up where the mobile number is already registered.
  alreadyExists,

  /// A sign-in where the number or the secret number / password was wrong.
  wrongCredentials,

  /// The phone had no internet.
  network,

  /// The person closed the Google account chooser without picking one. Not a
  /// failure to report — the screen just goes back to where it was.
  cancelled,

  /// Linking: the chosen Google account already belongs to another Cassia
  /// account (a Google account can recover only one).
  googleInUse,

  /// Reset: the chosen Google account was never linked to an account of this
  /// kind, so it cannot be used to reset its secret number / password.
  noLinkedAccount,

  /// Anything else — a server error, an unexpected state.
  other,
}

class AccountException implements Exception {
  const AccountException(this.error);

  final AccountError error;

  @override
  String toString() => 'AccountException($error)';
}
