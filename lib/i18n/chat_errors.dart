import '../api/chat_api.dart';
import '../auth/chat_auth.dart';
import 'chat_l10n.dart';

/// Turns an exception from the API layer into text for a snackbar or an inline error.
/// Known server codes get a translated message; other server errors show the server's text.
String describeError(Object error, ChatL10n l10n) {
  if (error is ChatNetworkException) return l10n.t('err_network');
  if (error is UnauthorizedException) {
    return l10n.t(error.accessDenied ? 'err_access_denied' : 'session_expired');
  }
  if (error is TelegramUnauthorizedException) {
    return l10n.t('tg_connect_subtitle');
  }
  if (error is ChatApiException) {
    final key = switch (error.code) {
      'too_large' => 'file_too_large',
      'e2ee_no_files' => 'e2ee_no_files',
      'e2ee_state_mismatch' => 'e2ee_state_changed',
      'no_key' => 'e2ee_no_key_yet',
      'too_long' => 'e2ee_too_long',
      'passphrase_too_short' => 'e2ee_passphrase_short',
      'e2ee_unavailable' => 'e2ee_unavailable',
      'webrtc_required' => 'call_join_browser',
      _ => '',
    };
    if (key.isNotEmpty) return l10n.t(key);
    if (error.message.isNotEmpty) return error.message;
  }
  return l10n.t('err_generic');
}
