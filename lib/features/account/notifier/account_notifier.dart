import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hiddify/core/diagnostics/domivia_diag.dart';
import 'package:hiddify/features/account/data/panel_api.dart';
import 'package:hiddify/features/profile/data/profile_data_providers.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Outcome of a sign-in or refresh, for the account page to toast.
enum AccountSyncResult {
  /// Signed in, traffic fetched, subscription imported and active.
  synced,

  /// Signed in and traffic fetched, but importing the subscription failed;
  /// the user can retry with refresh or scan the QR code.
  subscriptionFailed,
}

final panelApiProvider = Provider<PanelApi>((ref) => PanelApi());

final accountNotifierProvider = NotifierProvider<AccountNotifier, AsyncValue<PanelAccount?>>(AccountNotifier.new);

/// Holds the signed-in panel account.
///
/// The session token and the cached account snapshot live in the platform
/// secure storage (Android Keystore / iOS Keychain), never in plain
/// preferences. On start a cached snapshot shows immediately and refreshes
/// in the background; a network failure keeps the session, an expired
/// session (panel 403) clears it.
class AccountNotifier extends Notifier<AsyncValue<PanelAccount?>> {
  static const _authKey = 'domivia_panel_auth_data';
  static const _cacheKey = 'domivia_panel_account_cache';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  PanelApi get _api => ref.read(panelApiProvider);

  @override
  AsyncValue<PanelAccount?> build() {
    unawaited(_restore());
    return const AsyncLoading();
  }

  Future<void> _restore() async {
    try {
      final authData = await _storage.read(key: _authKey);
      if (authData == null || authData.isEmpty) {
        state = const AsyncData(null);
        return;
      }
      final cached = await _readCache(authData);
      if (cached != null) state = AsyncData(cached);
      await _refresh(authData, fallbackEmail: cached?.email ?? '', importSubscription: false);
    } catch (_) {
      // Secure storage unavailable (e.g. widget tests): behave as signed out
      // rather than wedging the account tab.
      if (state.isLoading) state = const AsyncData(null);
    }
  }

  /// Signs in with email and password, fetches traffic, imports the
  /// subscription and makes it the active profile. Throws
  /// [PanelApiException] with a user-facing message on failure.
  Future<AccountSyncResult> signIn({required String email, required String password}) async {
    final authData = await _api.login(email: email, password: password);
    final account = await _api.fetchAccount(authData: authData, fallbackEmail: email.trim());
    await _save(account);
    state = AsyncData(account);
    final imported = await _importSubscription(account);
    return imported ? AccountSyncResult.synced : AccountSyncResult.subscriptionFailed;
  }

  /// Sends a registration email verification code. Throws
  /// [PanelApiException] on failure (e.g. resend too soon).
  Future<void> sendRegisterCode({required String email}) => _api.sendEmailCode(email: email);

  /// Registers in the app, then signs in with the returned session:
  /// traffic fetched, subscription imported and active, same as [signIn].
  /// Throws [PanelApiException] with the panel message on failure.
  Future<AccountSyncResult> register({
    required String email,
    required String password,
    required String emailCode,
    required String source,
    String inviteCode = '',
  }) async {
    final authData = await _api.register(
      email: email,
      password: password,
      emailCode: emailCode,
      source: source,
      inviteCode: inviteCode,
    );
    final account = await _api.fetchAccount(authData: authData, fallbackEmail: email.trim());
    await _save(account);
    state = AsyncData(account);
    final imported = await _importSubscription(account);
    return imported ? AccountSyncResult.synced : AccountSyncResult.subscriptionFailed;
  }

  /// Resets the password with an email code, in the app.
  Future<void> forgetPassword({required String email, required String emailCode, required String password}) =>
      _api.forgetPassword(email: email, emailCode: emailCode, password: password);

  String get _authData {
    final current = state.value;
    if (current == null) throw const PanelApiException('Not signed in.');
    return current.authData;
  }

  /// Telegram binding, all in the app: deep link, status, code, confirm.
  Future<String?> telegramBindStart() => _api.telegramBindStart(authData: _authData);

  Future<Map<String, dynamic>> telegramBindStatus() => _api.telegramBindStatus(authData: _authData);

  Future<Map<String, dynamic>> telegramSendCode() => _api.telegramSendCode(authData: _authData);

  Future<Map<String, dynamic>> telegramConfirmCode(String code) async {
    final result = await _api.telegramConfirmCode(authData: _authData, code: code);
    // Gift/invite state changed: refresh traffic and invite link.
    await _refresh(_authData, fallbackEmail: state.value?.email ?? '', importSubscription: false);
    return result;
  }

  /// Re-fetches traffic and re-imports the subscription for the current
  /// session. Throws [PanelApiException] on failure.
  Future<AccountSyncResult> refresh() async {
    final current = state.value;
    if (current == null) throw const PanelApiException('Not signed in.');
    final imported = await _refresh(current.authData, fallbackEmail: current.email, importSubscription: true);
    return imported ? AccountSyncResult.synced : AccountSyncResult.subscriptionFailed;
  }

  /// Returns whether the subscription import succeeded.
  Future<bool> _refresh(String authData, {required String fallbackEmail, required bool importSubscription}) async {
    try {
      final account = await _api.fetchAccount(authData: authData, fallbackEmail: fallbackEmail);
      await _save(account);
      state = AsyncData(account);
      if (!importSubscription) return true;
      return await _importSubscription(account);
    } on PanelApiException catch (e) {
      if (_isSessionExpired(e)) {
        await _clear();
        state = const AsyncData(null);
      } else if (state.isLoading) {
        // Offline at startup: keep the token, show the sign-in form; the
        // next start (or a manual sign-in) picks the session up again.
        state = const AsyncData(null);
      }
      rethrow;
    }
  }

  static bool _isSessionExpired(PanelApiException e) =>
      e.message.contains('未登录') || e.message.contains('已过期') || e.message.contains('403');

  Future<bool> _importSubscription(PanelAccount account) async {
    if (account.subscribeUrl.isEmpty) return false;
    try {
      final repo = await ref.read(profileRepositoryProvider.future);
      // No onDuplicate callback: an existing profile with this link is
      // updated in place and activated, a new one is added and activated.
      final result = await repo.upsertRemote(account.subscribeUrl, activate: true).run();
      return result.isRight();
    } catch (_) {
      return false;
    }
  }

  /// Signs out: forgets the session token and cache. The imported profile
  /// stays, so an active connection is not cut; signing in again (any
  /// account) re-imports and activates that account's subscription.
  Future<void> signOut() async {
    await DomiviaDiag.setAccountId(null);
    await _clear();
    state = const AsyncData(null);
  }

  Future<void> _save(PanelAccount account) async {
    await DomiviaDiag.setAccountId(account.accountId);
    await _storage.write(key: _authKey, value: account.authData);
    await _storage.write(
      key: _cacheKey,
      value: jsonEncode({
        'email': account.email,
        'subscribeUrl': account.subscribeUrl,
        'u': account.uploadBytes,
        'd': account.downloadBytes,
        'transferEnable': account.transferEnableBytes,
        'telegramBound': account.telegramBound,
        'telegramConfirmed': account.telegramConfirmed,
        'planName': account.planName,
        'inviteUrl': account.inviteUrl,
        'accountId': account.accountId,
      }),
    );
  }

  Future<PanelAccount?> _readCache(String authData) async {
    try {
      final raw = await _storage.read(key: _cacheKey);
      if (raw == null) return null;
      final map = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return PanelAccount(
        email: map['email'] as String? ?? '',
        authData: authData,
        subscribeUrl: map['subscribeUrl'] as String? ?? '',
        uploadBytes: map['u'] as int? ?? 0,
        downloadBytes: map['d'] as int? ?? 0,
        transferEnableBytes: map['transferEnable'] as int? ?? 0,
        telegramBound: map['telegramBound'] as bool? ?? false,
        telegramConfirmed: map['telegramConfirmed'] as bool? ?? false,
        planName: map['planName'] as String?,
        inviteUrl: map['inviteUrl'] as String?,
        accountId: map['accountId'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _clear() async {
    try {
      await _storage.delete(key: _authKey);
      await _storage.delete(key: _cacheKey);
    } catch (_) {
      // Nothing else to do: the in-memory state is cleared by the caller.
    }
  }
}
