import 'package:dio/dio.dart';
import 'package:hiddify/core/model/constants.dart';

/// A signed-in Domivia panel account, as the account tab shows it.
///
/// [authData] is the panel session token (`Bearer ...`); it is only ever kept
/// in the platform secure storage, never in plain preferences, and never
/// logged. The subscription link carries its own token, so it is not stored
/// either: it is fetched fresh from the panel after sign-in.
class PanelAccount {
  const PanelAccount({
    required this.email,
    required this.authData,
    required this.subscribeUrl,
    required this.uploadBytes,
    required this.downloadBytes,
    required this.transferEnableBytes,
    this.telegramBound = false,
    this.telegramConfirmed = false,
    this.planName,
    this.inviteUrl,
    this.accountId,
  });

  final String email;
  final String authData;
  final String subscribeUrl;
  final int uploadBytes;
  final int downloadBytes;
  final int transferEnableBytes;
  final bool telegramBound;

  /// Bound and code-confirmed: monthly gift and invite link are active.
  final bool telegramConfirmed;
  final String? planName;

  /// Personal invite link from panel info (`kyz_invite_url`), present after
  /// Telegram is bound and confirmed; null before that.
  final String? inviteUrl;

  /// Numeric panel account id, for diagnostics/support only.
  final String? accountId;

  int get usedBytes => uploadBytes + downloadBytes;

  int get remainingBytes {
    final remaining = transferEnableBytes - usedBytes;
    return remaining < 0 ? 0 : remaining;
  }

  /// Used share of the allowance, 0..1; 0 when there is no allowance yet.
  double get usedRatio => transferEnableBytes <= 0 ? 0 : (usedBytes / transferEnableBytes).clamp(0.0, 1.0);
}

class PanelApiException implements Exception {
  const PanelApiException(this.message);

  /// The panel's own message when it sent one (e.g. wrong email or password),
  /// otherwise a short network description. Safe to show to the user.
  final String message;

  @override
  String toString() => message;
}

/// Talks to the Domivia panel (xboard) at [Constants.panelUrl].
///
/// Verified against the live panel on 2026-12-26:
/// - `POST /api/v1/passport/auth/login` {email, password} ->
///   data {token, auth_data: "Bearer ...", is_admin}; wrong credentials
///   answer 400 with a message, and no captcha is configured.
/// - `GET /api/v1/user/getSubscribe` with `Authorization: Bearer ...` ->
///   data {u, d, transfer_enable, subscribe_url, email, plan, ...}.
/// - `GET /api/v1/user/info` with the same header ->
///   data {email, transfer_enable, telegram_id, plan_id, ...}.
/// - `POST /api/v1/passport/comm/sendEmailVerify` {email} -> data true;
///   the 6-digit code is valid 5 minutes, resend blocked for 60 seconds.
/// - `POST /api/v1/passport/auth/register` {email, password, email_code,
///   kyz_source, kyz_terms_agree, kyz_terms_version, invite_code?} ->
///   same auth data as login, so registration signs in immediately.
/// Without a token the user endpoints answer 403 "not signed in".
class PanelApi {
  PanelApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: Constants.panelUrl,
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 20),
              headers: const {'Accept': 'application/json'},
              // Panel failures carry a JSON message worth showing; do not
              // let Dio throw it away as a generic HTTP error.
              validateStatus: (status) => status != null && status < 500,
            ),
          );

  final Dio _dio;

  /// Signs in and returns the session token (`Bearer ...`).
  Future<String> login({required String email, required String password}) async {
    final data = await _request(
      () => _dio.post<dynamic>('/api/v1/passport/auth/login', data: {'email': email.trim(), 'password': password}),
    );
    final authData = data['auth_data'];
    if (authData is! String || authData.isEmpty) {
      throw const PanelApiException('Sign-in failed. Please try again.');
    }
    return authData;
  }

  /// Sends a 6-digit email verification code for registration.
  Future<void> sendEmailCode({required String email}) async {
    await _requestAny(() => _dio.post<dynamic>('/api/v1/passport/comm/sendEmailVerify', data: {'email': email.trim()}));
  }

  /// Registers a new account in the app and returns the session token
  /// (`Bearer ...`), exactly like [login]. [source] is how the customer
  /// heard about us (required in the UI, same as the web panel);
  /// [inviteCode] is optional.
  Future<String> register({
    required String email,
    required String password,
    required String emailCode,
    required String source,
    String inviteCode = '',
  }) async {
    final data = await _request(
      () => _dio.post<dynamic>(
        '/api/v1/passport/auth/register',
        data: {
          'email': email.trim(),
          'password': password,
          'email_code': emailCode.trim(),
          'kyz_source': source.trim(),
          'kyz_terms_agree': '1',
          'kyz_terms_version': '2026-12-24',
          if (inviteCode.trim().isNotEmpty) 'invite_code': inviteCode.trim(),
        },
      ),
    );
    final authData = data['auth_data'];
    if (authData is! String || authData.isEmpty) {
      throw const PanelApiException('Registration failed. Please try again.');
    }
    return authData;
  }

  /// Resets the password with an email code (same code as registration).
  Future<void> forgetPassword({required String email, required String emailCode, required String password}) async {
    await _requestAny(
      () => _dio.post<dynamic>(
        '/api/v1/passport/auth/forget',
        data: {'email': email.trim(), 'email_code': emailCode.trim(), 'password': password},
      ),
    );
  }

  Options _auth(String authData) => Options(headers: {'Authorization': authData});

  /// Starts Telegram binding: returns the bot deep link to open
  /// (`t.me/KYZRoaming_bot?start=bind_...`), or null when already bound.
  Future<String?> telegramBindStart({required String authData}) async {
    final data = await _request(() => _dio.post<dynamic>('/api/v1/user/telegram/bind-start', options: _auth(authData)));
    return _string(data['url']);
  }

  /// Binding state after the customer tapped Start in Telegram.
  /// Keys: bound, confirmed, waiting, expired, code_sent.
  Future<Map<String, dynamic>> telegramBindStatus({required String authData}) =>
      _request(() => _dio.post<dynamic>('/api/v1/user/telegram/bind-status', options: _auth(authData)));

  /// (Re)sends the 6-digit confirmation code to the bound Telegram.
  Future<Map<String, dynamic>> telegramSendCode({required String authData}) =>
      _request(() => _dio.post<dynamic>('/api/v1/user/telegram/send-code', options: _auth(authData)));

  /// Confirms the Telegram code; grants the monthly gift on success.
  Future<Map<String, dynamic>> telegramConfirmCode({required String authData, required String code}) => _request(
    () =>
        _dio.post<dynamic>('/api/v1/user/telegram/confirm-code', data: {'code': code.trim()}, options: _auth(authData)),
  );

  /// Fetches traffic and the subscription link for a signed-in session.
  /// [fallbackEmail] is what the user typed, used only if the panel answer
  /// somehow carries no email.
  Future<PanelAccount> fetchAccount({required String authData, String fallbackEmail = ''}) async {
    final options = Options(headers: {'Authorization': authData});
    final subscribe = await _request(() => _dio.get<dynamic>('/api/v1/user/getSubscribe', options: options));
    // Telegram binding and plan live on info; a failure there must not lose
    // the traffic figures, so it is best-effort.
    Map<String, dynamic> info = const {};
    try {
      info = await _request(() => _dio.get<dynamic>('/api/v1/user/info', options: options));
    } on PanelApiException {
      info = const {};
    }
    return parseAccount(authData: authData, subscribe: subscribe, info: info, fallbackEmail: fallbackEmail);
  }

  static PanelAccount parseAccount({
    required String authData,
    required Map<String, dynamic> subscribe,
    Map<String, dynamic> info = const {},
    String fallbackEmail = '',
  }) {
    final email = _string(subscribe['email']) ?? _string(info['email']) ?? fallbackEmail;
    final plan = subscribe['plan'];
    return PanelAccount(
      email: email,
      authData: authData,
      subscribeUrl: _absoluteSubscribeUrl(_string(subscribe['subscribe_url']) ?? ''),
      uploadBytes: _int(subscribe['u']),
      downloadBytes: _int(subscribe['d']),
      transferEnableBytes: _int(subscribe['transfer_enable'] ?? info['transfer_enable']),
      telegramBound: info['telegram_id'] != null,
      telegramConfirmed: info['tg_confirmed'] == true || info['tg_confirmed'] == 1,
      planName: plan is Map ? _string(plan['name']) : null,
      inviteUrl: _string(info['kyz_invite_url']),
      accountId: _id(info['id'] ?? subscribe['id']),
    );
  }

  static String _absoluteSubscribeUrl(String url) {
    if (url.isEmpty || url.startsWith('http://') || url.startsWith('https://')) return url;
    return Uri.parse(Constants.panelUrl).resolve(url).toString();
  }

  static String? _string(Object? value) => value is String && value.isNotEmpty ? value : null;

  static String? _id(Object? value) => switch (value) {
    final int v when v > 0 => '$v',
    final String v when v.isNotEmpty => v,
    _ => null,
  };

  static int _int(Object? value) => switch (value) {
    final int v => v,
    final num v => v.toInt(),
    final String v => int.tryParse(v) ?? 0,
    _ => 0,
  };

  Future<Map<String, dynamic>> _request(Future<Response<dynamic>> Function() send) async {
    final data = await _requestAny(send);
    if (data is Map) return data.cast<String, dynamic>();
    throw const PanelApiException('Request failed. Please try again.');
  }

  /// Like [_request] but returns the raw `data` payload, for endpoints
  /// that answer `data: true` (sendEmailVerify).
  Future<dynamic> _requestAny(Future<Response<dynamic>> Function() send) async {
    final Response<dynamic> response;
    try {
      response = await send();
    } on DioException catch (e) {
      throw PanelApiException(_networkMessage(e));
    }
    final body = response.data;
    if (body is Map) {
      final map = body.cast<String, dynamic>();
      if (map['status'] == 'success') return map['data'];
      final message = map['message'];
      if (message is String && message.isNotEmpty) throw PanelApiException(message);
    }
    throw PanelApiException('Request failed (${response.statusCode}). Please try again.');
  }

  static String _networkMessage(DioException e) => switch (e.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => 'Connection timed out. Check your network and try again.',
    DioExceptionType.connectionError => 'Cannot reach the server. Check your network and try again.',
    _ => 'Network error. Please try again.',
  };
}

/// Formats a byte count the way the traffic card shows it, e.g. `812 MB`,
/// `1.25 GB`. Traffic allowances are sold in GB, so GB keeps two decimals.
String formatTrafficBytes(int bytes) {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(bytes >= 100 * mb ? 0 : 1)} MB';
  if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(0)} KB';
  return '$bytes B';
}
