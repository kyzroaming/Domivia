import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/features/account/data/panel_api.dart';
import 'package:hiddify/features/account/notifier/account_notifier.dart';
import 'package:hiddify/features/account/widget/account_page.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAccountNotifier extends AccountNotifier {
  _FakeAccountNotifier(this.account);

  final PanelAccount? account;

  @override
  AsyncValue<PanelAccount?> build() => AsyncData(account);
}

Future<ProviderContainer> _pumpAccountPage(WidgetTester tester, {PanelAccount? account}) async {
  tester.view.physicalSize = const Size(780, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      translationsProvider.overrideWith((ref) => AppLocale.zhCn.build()),
      accountNotifierProvider.overrideWith(() => _FakeAccountNotifier(account)),
    ],
  );
  addTearDown(container.dispose);
  await tester.runAsync(() => container.read(translationsProvider.future));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: AccountPage()),
    ),
  );
  await tester.pump(const Duration(milliseconds: 300));
  return container;
}

void main() {
  testWidgets('signed out shows the email sign-in form and traffic placeholders', (tester) async {
    await _pumpAccountPage(tester);

    for (final text in [
      '账户',
      '未登录',
      '邮箱',
      '密码',
      '邮箱登录',
      '忘记密码',
      '注册账号',
      '剩余流量',
      '已用流量',
      '邀请好友',
      '买流量',
      '绑定电报',
      '客服',
      '扫码添加订阅',
    ]) {
      expect(find.text(text), findsWidgets, reason: text);
    }
    // no invented figures before sign-in
    expect(find.text('-- GB'), findsNWidgets(2));
  });

  testWidgets('signed in shows email, real traffic, refresh and sign out', (tester) async {
    await _pumpAccountPage(
      tester,
      account: const PanelAccount(
        email: 'test@test.com',
        authData: 'Bearer session-token',
        subscribeUrl: 'https://my.kyzroaming.com/api/v1/client/subscribe?token=abc',
        uploadBytes: 100 * 1024 * 1024,
        downloadBytes: 924 * 1024 * 1024,
        transferEnableBytes: 2 * 1024 * 1024 * 1024,
        telegramBound: true,
        planName: 'Domivia 1GB',
        inviteUrl: 'https://my.kyzroaming.com/#/register?code=TESTCODE',
      ),
    );

    expect(find.text('test@test.com'), findsOneWidget);
    expect(find.text('Domivia 1GB'), findsOneWidget);
    // remaining 1 GB, used 1 GB, total 2 GB
    expect(find.text('1.00 GB'), findsNWidgets(2));
    expect(find.text('总流量: 2.00 GB'), findsOneWidget);
    expect(find.text('刷新流量'), findsOneWidget);
    expect(find.text('退出登录'), findsOneWidget);
    // the sign-in form is gone once signed in
    expect(find.text('邮箱登录'), findsNothing);
    expect(find.text('-- GB'), findsNothing);
    // invite expands in place with the link and a copy button, no web panel
    await tester.tap(find.text('邀请好友'));
    await tester.pumpAndSettle();
    expect(find.textContaining('code=TESTCODE'), findsOneWidget);
    expect(find.text('复制链接'), findsOneWidget);
  });
}
