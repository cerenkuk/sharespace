import 'package:google_sign_in/google_sign_in.dart';

class GoogleIdentityClient {
  static Future<void>? _initializing;
  static String? _clientId;
  static Future<String> token(String clientId) async {
    if (_clientId != null && _clientId != clientId) {
      throw Exception(
          'Google yapılandırması değişti. Uygulamayı yeniden başlat.');
    }
    _clientId = clientId;
    _initializing ??=
        GoogleSignIn.instance.initialize(serverClientId: clientId);
    try {
      await _initializing;
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw Exception('Google girişi bu platformda desteklenmiyor.');
      }
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw Exception('Google kimliği alınamadı.');
      }
      return idToken;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw Exception('Google girişi iptal edildi.');
      }
      throw Exception(
          'Google girişi tamamlanamadı. İnternetini ve seçtiğin hesabı kontrol et.');
    }
  }

  static Future<void> signOut() async {
    if (_initializing == null) return;
    try {
      await _initializing;
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }
}
