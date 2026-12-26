import 'package:hiddify/core/localization/translations.dart';

/// Why a proxy with [reason] is not secure, in the user's words. Only the advanced config
/// editor shows this; Domivia shows no "Insecure" mark on a node row, its details or the
/// home widget (the connection parameters themselves are unchanged).
String insecureReasonText(Translations t, String reason) {
  final s = t.pages.proxies.insecure;
  return switch (reason) {
    'plaintext' => s.plaintext,
    'no_cipher' => s.noCipher,
    'weak_cipher' => s.weakCipher,
    'tls_insecure' => s.tlsInsecure,
    _ => s.unknown(reason: reason),
  };
}
