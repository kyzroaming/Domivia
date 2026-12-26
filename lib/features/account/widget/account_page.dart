import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:gap/gap.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/notification/in_app_notification_controller.dart';
import 'package:hiddify/core/router/bottom_sheets/bottom_sheets_notifier.dart';
import 'package:hiddify/features/account/data/panel_api.dart';
import 'package:hiddify/features/account/notifier/account_notifier.dart';
import 'package:hiddify/features/intro/widget/domivia_agreement.dart';
import 'package:hiddify/gen/assets.gen.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The account tab: email sign-in to the Domivia panel, traffic, invite,
/// buying traffic, Telegram binding and customer support.
///
/// Signing in stores the panel session token in secure storage, shows the
/// account's remaining/used traffic and imports the subscription as the
/// active profile, so no QR scan is needed. Scanning a subscription QR
/// stays for third-party subscriptions.
class AccountPage extends HookConsumerWidget {
  const AccountPage({super.key});

  static const _navy = Color(0xFF013A8B);
  static const _cyan = Color(0xFF00F2E4);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationsProvider).requireValue;
    final a = t.pages.account;
    final theme = Theme.of(context);
    final accountState = ref.watch(accountNotifierProvider);
    final account = accountState.value;
    final emailController = useTextEditingController();
    final passwordController = useTextEditingController();
    final codeController = useTextEditingController();
    final sourceController = useTextEditingController();
    final inviteController = useTextEditingController();
    final busy = useState(false);
    final obscurePassword = useState(true);
    final showRegister = useState(false);
    final showForgot = useState(false);
    final tgCodeController = useTextEditingController();
    final bindUrl = useState<String?>(null);
    final bindWaiting = useState(false);
    final agreeTerms = useState(false);
    final codeCountdown = useState(0);
    final codeTimer = useRef<Timer?>(null);
    useEffect(
      () =>
          () => codeTimer.value?.cancel(),
      const [],
    );

    Future<void> openBot() =>
        UriUtils.tryLaunchAppOrWeb(Uri.parse(Constants.telegramChannelAppUrl), Uri.parse(Constants.telegramChannelUrl));

    void toastResult(AccountSyncResult result) {
      final notification = ref.read(inAppNotificationControllerProvider);
      switch (result) {
        case AccountSyncResult.synced:
          notification.showSuccessToast(a.loginSuccess);
        case AccountSyncResult.subscriptionFailed:
          notification.showInfoToast(a.subscriptionFailed);
      }
    }

    Future<void> signIn() async {
      final email = emailController.text.trim();
      final password = passwordController.text;
      if (email.isEmpty || password.isEmpty) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(a.fillEmailPassword);
        return;
      }
      busy.value = true;
      try {
        final result = await ref.read(accountNotifierProvider.notifier).signIn(email: email, password: password);
        passwordController.clear();
        toastResult(result);
      } on PanelApiException catch (e) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(e.message);
      } catch (_) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(a.loginFailed);
      } finally {
        busy.value = false;
      }
    }

    /// Panel messages arrive in the panel's language; map the known ones
    /// to the app language so customers read plain words.
    String friendlyError(PanelApiException e) {
      final m = e.message;
      if (m.contains('Email already exists') || m.contains('邮箱已存在') || m.contains('邮箱已被')) {
        return a.errEmailExists;
      }
      if (m.contains('Incorrect email verification code') || m.contains('验证码错误') || m.contains('验证码不正确')) {
        return a.errCodeWrong;
      }
      if (m.contains('verification code cannot be empty') || m.contains('验证码不能为空')) return a.errCodeEmpty;
      if (m.contains('has been sent') || m.contains('已发送')) return a.errCodeSent;
      if (m.contains('Registration has closed') || m.contains('注册已关闭') || m.contains('关闭注册')) {
        return a.errRegisterClosed;
      }
      if (m.contains('Register frequently') || m.contains('注册频繁') || m.contains('frequently')) {
        return a.errRegisterFrequent;
      }
      if (m.contains('Password must') || m.contains('密码') && m.contains('8')) return a.errPasswordShort;
      if (m.contains('Email format') || m.contains('邮箱格式')) return a.errEmailFormat;
      if (m.contains('whitelist') || m.contains('Whitelist') || m.contains('白名单')) return a.errEmailSuffix;
      if (m.contains('Gmail alias')) return a.errGmailAlias;
      if (m.contains('invitation code') || m.contains('邀请码')) return a.errInviteInvalid;
      if (m.contains('同意使用条款') || m.contains('agree to the Terms')) return a.errAgreeTerms;
      if (m.contains('how you heard') || m.contains('从哪里知道')) return a.errSourceEmpty;
      return m;
    }

    Future<void> sendCode() async {
      final email = emailController.text.trim();
      if (!email.contains('@')) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(a.errEmailFormat);
        return;
      }
      busy.value = true;
      try {
        await ref.read(accountNotifierProvider.notifier).sendRegisterCode(email: email);
        ref.read(inAppNotificationControllerProvider).showSuccessToast(a.codeSent);
        codeCountdown.value = 60;
        codeTimer.value?.cancel();
        codeTimer.value = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (codeCountdown.value <= 1) {
            codeCountdown.value = 0;
            timer.cancel();
          } else {
            codeCountdown.value--;
          }
        });
      } on PanelApiException catch (e) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(friendlyError(e));
      } catch (_) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(a.registerFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> register() async {
      final email = emailController.text.trim();
      final password = passwordController.text;
      final notification = ref.read(inAppNotificationControllerProvider);
      if (!email.contains('@')) return notification.showErrorToast(a.errEmailFormat);
      if (password.length < 8) return notification.showErrorToast(a.errPasswordShort);
      if (codeController.text.trim().length != 6) return notification.showErrorToast(a.errCodeEmpty);
      if (sourceController.text.trim().isEmpty) return notification.showErrorToast(a.errSourceEmpty);
      if (!agreeTerms.value) return notification.showErrorToast(a.errAgreeTerms);
      busy.value = true;
      try {
        final result = await ref
            .read(accountNotifierProvider.notifier)
            .register(
              email: email,
              password: password,
              emailCode: codeController.text.trim(),
              source: sourceController.text.trim(),
              inviteCode: inviteController.text.trim(),
            );
        passwordController.clear();
        codeController.clear();
        showRegister.value = false;
        notification.showSuccessToast(a.registerSuccess);
        if (result == AccountSyncResult.subscriptionFailed) {
          notification.showInfoToast(a.subscriptionFailed);
        }
      } on PanelApiException catch (e) {
        notification.showErrorToast(friendlyError(e));
      } catch (_) {
        notification.showErrorToast(a.registerFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> forgotPassword() async {
      final email = emailController.text.trim();
      final notification = ref.read(inAppNotificationControllerProvider);
      if (!email.contains('@')) return notification.showErrorToast(a.errEmailFormat);
      if (passwordController.text.length < 8) return notification.showErrorToast(a.errPasswordShort);
      if (codeController.text.trim().length != 6) return notification.showErrorToast(a.errCodeEmpty);
      busy.value = true;
      try {
        await ref
            .read(accountNotifierProvider.notifier)
            .forgetPassword(email: email, emailCode: codeController.text.trim(), password: passwordController.text);
        codeController.clear();
        showForgot.value = false;
        notification.showSuccessToast(a.forgotSuccess);
      } on PanelApiException catch (e) {
        notification.showErrorToast(friendlyError(e));
      } catch (_) {
        notification.showErrorToast(a.registerFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> startBind() async {
      final notification = ref.read(inAppNotificationControllerProvider);
      if (account == null) return notification.showErrorToast(a.inviteLoginFirst);
      busy.value = true;
      try {
        final url = await ref.read(accountNotifierProvider.notifier).telegramBindStart();
        bindWaiting.value = true;
        if (url == null) {
          // Already bound: still open our bot directly and send a fresh
          // code there, so the customer lands on the code, not a search.
          try {
            await ref.read(accountNotifierProvider.notifier).telegramSendCode();
          } catch (_) {}
          notification.showInfoToast(a.bindCodeSent);
          await UriUtils.tryLaunchAppOrWeb(
            Uri.parse(Constants.telegramChannelAppUrl),
            Uri.parse(Constants.telegramChannelUrl),
          );
        } else {
          bindUrl.value = url;
          // Straight into the Telegram app bot chat with the bind token;
          // the https link is only the no-Telegram fallback.
          final start = Uri.parse(url).queryParameters["start"];
          await UriUtils.tryLaunchAppOrWeb(
            Uri.parse("tg://resolve?domain=KYZRoaming_bot&start=" + (start ?? "")),
            Uri.parse(url),
          );
        }
      } on PanelApiException catch (e) {
        notification.showErrorToast(friendlyError(e));
      } catch (_) {
        notification.showErrorToast(a.registerFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> checkBind() async {
      final notification = ref.read(inAppNotificationControllerProvider);
      busy.value = true;
      try {
        final st = await ref.read(accountNotifierProvider.notifier).telegramBindStatus();
        if (st['bound'] == true && st['confirmed'] == true) {
          notification.showSuccessToast(a.bindConfirmed);
          await ref.read(accountNotifierProvider.notifier).refresh();
        } else if (st['bound'] == true) {
          notification.showInfoToast(a.bindCodeSent);
        } else if (st['expired'] == true) {
          bindUrl.value = null;
          bindWaiting.value = false;
          notification.showErrorToast(a.bindExpired);
        } else {
          notification.showInfoToast(a.bindNotYet);
        }
      } on PanelApiException catch (e) {
        notification.showErrorToast(friendlyError(e));
      } catch (_) {
        notification.showErrorToast(a.registerFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> resendTgCode() async {
      final notification = ref.read(inAppNotificationControllerProvider);
      busy.value = true;
      try {
        if (account?.telegramBound != true) {
          final st = await ref.read(accountNotifierProvider.notifier).telegramBindStatus();
          if (st['bound'] != true) {
            notification.showInfoToast(a.bindNotYet);
            return;
          }
          notification.showSuccessToast(a.bindCodeSent);
          return;
        }
        await ref.read(accountNotifierProvider.notifier).telegramSendCode();
        notification.showSuccessToast(a.bindCodeSent);
      } on PanelApiException catch (e) {
        notification.showErrorToast(friendlyError(e));
      } catch (_) {
        notification.showErrorToast(a.registerFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> confirmTgCode() async {
      final notification = ref.read(inAppNotificationControllerProvider);
      if (tgCodeController.text.trim().length != 6) return notification.showErrorToast(a.errCodeEmpty);
      busy.value = true;
      try {
        if (account?.telegramBound != true) {
          final st = await ref.read(accountNotifierProvider.notifier).telegramBindStatus();
          if (st['bound'] != true) {
            notification.showInfoToast(a.bindNotYet);
            return;
          }
        }
        await ref.read(accountNotifierProvider.notifier).telegramConfirmCode(tgCodeController.text.trim());
        tgCodeController.clear();
        notification.showSuccessToast(a.bindConfirmed);
      } on PanelApiException catch (e) {
        notification.showErrorToast(friendlyError(e));
      } catch (_) {
        notification.showErrorToast(a.registerFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> refresh() async {
      busy.value = true;
      try {
        toastResult(await ref.read(accountNotifierProvider.notifier).refresh());
      } on PanelApiException catch (e) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(e.message);
      } catch (_) {
        ref.read(inAppNotificationControllerProvider).showErrorToast(a.loginFailed);
      } finally {
        busy.value = false;
      }
    }

    Future<void> signOut() async {
      busy.value = true;
      try {
        await ref.read(accountNotifierProvider.notifier).signOut();
      } finally {
        busy.value = false;
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(a.title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // sign-in card
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: _navy,
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Assets.images.logo.svg(width: 52, height: 52),
                      const Gap(14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Domivia',
                              style: theme.textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              account?.email ?? a.notLoggedIn,
                              style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
                            ),
                            if (account?.planName case final planName?)
                              Text(planName, style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: account == null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              showForgot.value ? a.forgotHint : (showRegister.value ? a.registerHint : a.loginHint),
                              style: theme.textTheme.bodyMedium,
                            ),
                            const Gap(14),
                            TextField(
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: a.email,
                                prefixIcon: const Icon(Icons.mail_outline_rounded),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            const Gap(12),
                            TextField(
                              controller: passwordController,
                              obscureText: obscurePassword.value,
                              autofillHints: const [AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => busy.value ? null : signIn(),
                              decoration: InputDecoration(
                                labelText: a.password,
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    obscurePassword.value ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => obscurePassword.value = !obscurePassword.value,
                                ),
                                border: const OutlineInputBorder(),
                              ),
                            ),
                            if (showRegister.value || showForgot.value) ...[
                              const Gap(12),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: codeController,
                                      keyboardType: TextInputType.number,
                                      maxLength: 6,
                                      decoration: InputDecoration(
                                        labelText: a.emailCode,
                                        prefixIcon: const Icon(Icons.pin_outlined),
                                        border: const OutlineInputBorder(),
                                        counterText: '',
                                      ),
                                    ),
                                  ),
                                  const Gap(10),
                                  SizedBox(
                                    height: 56,
                                    child: OutlinedButton(
                                      onPressed: busy.value || codeCountdown.value > 0 ? null : sendCode,
                                      child: Text(codeCountdown.value > 0 ? '${codeCountdown.value}s' : a.getCode),
                                    ),
                                  ),
                                ],
                              ),
                              if (showRegister.value) ...[
                                const Gap(12),
                                TextField(
                                  controller: sourceController,
                                  maxLength: 200,
                                  decoration: InputDecoration(
                                    labelText: a.sourceLabel,
                                    hintText: a.sourceHint,
                                    prefixIcon: const Icon(Icons.campaign_outlined),
                                    border: const OutlineInputBorder(),
                                    counterText: '',
                                  ),
                                ),
                                const Gap(12),
                                TextField(
                                  controller: inviteController,
                                  decoration: InputDecoration(
                                    labelText: a.inviteCodeLabel,
                                    prefixIcon: const Icon(Icons.card_giftcard_outlined),
                                    border: const OutlineInputBorder(),
                                  ),
                                ),
                                const Gap(6),
                                Row(
                                  children: [
                                    Checkbox(value: agreeTerms.value, onChanged: (v) => agreeTerms.value = v ?? false),
                                    Expanded(child: Text(a.agreeTerms, style: theme.textTheme.bodyMedium)),
                                    TextButton(
                                      onPressed: () =>
                                          showDomiviaAgreementDialog(context, ref.read(localePreferencesProvider)),
                                      child: Text(a.viewTerms),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                            const Gap(14),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: _navy, foregroundColor: Colors.white),
                              onPressed: busy.value
                                  ? null
                                  : (showForgot.value ? forgotPassword : (showRegister.value ? register : signIn)),
                              icon: busy.value
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : Icon(showRegister.value ? Icons.person_add_alt_rounded : Icons.login_rounded),
                              label: Text(
                                showForgot.value ? a.forgotNow : (showRegister.value ? a.registerNow : a.emailLogin),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                TextButton(
                                  onPressed: () {
                                    showForgot.value = false;
                                    showRegister.value = !showRegister.value;
                                  },
                                  child: Text(showRegister.value ? a.backToLogin : a.register),
                                ),
                                TextButton(
                                  onPressed: () {
                                    showRegister.value = false;
                                    showForgot.value = !showForgot.value;
                                  },
                                  child: Text(showForgot.value ? a.backToLogin : a.forgotPassword),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FilledButton.icon(
                              style: FilledButton.styleFrom(backgroundColor: _navy, foregroundColor: Colors.white),
                              onPressed: busy.value ? null : refresh,
                              icon: busy.value
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Icon(Icons.refresh_rounded),
                              label: Text(a.refreshTraffic),
                            ),
                            const Gap(10),
                            OutlinedButton.icon(
                              onPressed: busy.value ? null : signOut,
                              icon: const Icon(Icons.logout_rounded),
                              label: Text(a.signOut),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          const Gap(16),
          // traffic card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _TrafficFigure(
                          label: a.remainingTraffic,
                          value: account == null ? '-- GB' : formatTrafficBytes(account.remainingBytes),
                        ),
                      ),
                      Expanded(
                        child: _TrafficFigure(
                          label: a.usedTraffic,
                          value: account == null ? '-- GB' : formatTrafficBytes(account.usedBytes),
                        ),
                      ),
                    ],
                  ),
                  const Gap(14),
                  LinearProgressIndicator(
                    value: account?.usedRatio ?? 0,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    color: _cyan,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                  ),
                  const Gap(10),
                  Text(
                    account == null
                        ? a.trafficAfterLogin
                        : '${a.totalTraffic}: ${formatTrafficBytes(account.transferEnableBytes)}',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const Gap(16),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                // Invite expands in place: no web panel, no second sign-in.
                ExpansionTile(
                  leading: const Icon(Icons.card_giftcard_rounded, color: _navy),
                  title: Text(a.invite),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (account?.inviteUrl case final inviteUrl? when inviteUrl.isNotEmpty) ...[
                      SelectableText(inviteUrl, style: theme.textTheme.bodyMedium),
                      const Gap(12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: _navy, foregroundColor: Colors.white),
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: inviteUrl));
                          ref.read(inAppNotificationControllerProvider).showSuccessToast(a.inviteCopied);
                        },
                        icon: const Icon(Icons.copy_rounded),
                        label: Text(a.inviteCopy),
                      ),
                    ] else
                      Text(
                        account == null ? a.inviteLoginFirst : a.inviteBindTelegram,
                        style: theme.textTheme.bodyMedium,
                      ),
                  ],
                ),
                const Divider(height: 1),
                ExpansionTile(
                  leading: const Icon(Icons.shopping_cart_outlined, color: _navy),
                  title: Text(a.buyTraffic),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(a.buyPrice, style: theme.textTheme.titleMedium),
                    const Gap(8),
                    Text(a.buyHow, style: theme.textTheme.bodyMedium),
                    const Gap(12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: _navy, foregroundColor: Colors.white),
                      onPressed: openBot,
                      icon: const Icon(Icons.telegram),
                      label: Text(a.buyContact),
                    ),
                  ],
                ),
                const Divider(height: 1),
                ExpansionTile(
                  leading: const Icon(Icons.telegram, color: _navy),
                  title: Text(a.bindTelegram),
                  subtitle: account?.telegramConfirmed == true
                      ? Text(a.bindConfirmed)
                      : (account?.telegramBound == true ? Text(a.bindCodeSent) : null),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (account == null)
                      Text(a.inviteLoginFirst, style: theme.textTheme.bodyMedium)
                    else if (account.telegramConfirmed)
                      Text(a.bindDone, style: theme.textTheme.bodyMedium)
                    else ...[
                      Text(a.bindSteps, style: theme.textTheme.bodyMedium),
                      const Gap(12),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: _navy, foregroundColor: Colors.white),
                        onPressed: busy.value ? null : startBind,
                        icon: const Icon(Icons.telegram),
                        label: Text(a.bindStep1),
                      ),
                      const Gap(10),
                      OutlinedButton.icon(
                        onPressed: busy.value ? null : checkBind,
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: Text(a.bindStep2),
                      ),
                      const Gap(12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: TextField(
                              controller: tgCodeController,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              decoration: InputDecoration(
                                labelText: a.bindCodeLabel,
                                border: const OutlineInputBorder(),
                                counterText: '',
                              ),
                            ),
                          ),
                          const Gap(10),
                          SizedBox(
                            height: 56,
                            child: FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: _navy, foregroundColor: Colors.white),
                              onPressed: busy.value ? null : confirmTgCode,
                              child: Text(a.bindConfirm),
                            ),
                          ),
                        ],
                      ),
                      TextButton(onPressed: busy.value ? null : resendTgCode, child: Text(a.bindResend)),
                    ],
                  ],
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.support_agent_rounded, color: _navy),
                  title: Text(a.customerSupport),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: openBot,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.qr_code_scanner_rounded, color: _navy),
                  title: Text(a.scanSubscription),
                  subtitle: Text(a.scanHint),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => ref.read(bottomSheetsNotifierProvider.notifier).showAddProfile(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrafficFigure extends StatelessWidget {
  const _TrafficFigure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        const Gap(4),
        Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
      ],
    );
  }
}
