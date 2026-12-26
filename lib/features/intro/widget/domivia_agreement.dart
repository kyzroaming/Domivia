import 'package:hiddify/core/localization/translations.dart';
import 'package:material_ui/material_ui.dart';

/// Domivia full agreement text shown in the app.
///
/// The eight Terms lines are the panel's live 2026-12-24 version, followed by
/// the diagnostic-log privacy notice. The same text is shown on the
/// first-run screen and from About, so there is no external link that can
/// point at the wrong page.
class _AgreementText {
  const _AgreementText({
    required this.title,
    required this.version,
    required this.termsTitle,
    required this.terms,
    required this.privacyTitle,
    required this.privacy,
    required this.closing,
    required this.close,
  });

  final String title;
  final String version;
  final String termsTitle;
  final List<String> terms;
  final String privacyTitle;
  final List<String> privacy;
  final String closing;
  final String close;
}

_AgreementText _agreementText(AppLocale locale) => switch (locale) {
  AppLocale.zhCn => const _AgreementText(
    title: '用户协议与隐私说明',
    version: '条款版本 2026-12-24',
    termsTitle: '使用条款',
    terms: [
      '本服务只供正常合法网页使用，适合银行、AI、办公、系统更新和应急，不支持视频和音乐。',
      '严禁违法、诈骗、黑客攻击、盗版、色情、赌博、批量注册、发垃圾邮件和端口扫描等滥用行为。',
      '视频、音乐、色情、黑客、盗版、赌博等站点和高风险端口已被屏蔽，试图绕过屏蔽同样属于违规。',
      '违规立即封号，剩余流量作废；收到滥用投诉时，我们会配合核查并封禁涉事账号。',
      '每人每年限注册一个账号，不限速，限 10 台设备，免费和付费流量永不过期、可以叠加。',
      '纯净 IP 只降低平台风控概率，不保证任何平台审核通过。',
      '我们只记录账号、流量总量和时间，不记录你访问了什么网站。',
      '点击同意即表示你接受以上条款，条款版本 2026-12-24。',
    ],
    privacyTitle: '隐私说明（诊断日志）',
    privacy: [
      '为了修故障，这个软件会在后台自动收集诊断日志，发到我们自己的服务器：崩溃日志、连不上的记录、速度慢和延迟记录、机型和系统版本、你的账号编号。',
      '我们用这些日志分析为什么连不上、为什么慢，按账号帮你排查问题。',
      '不收集你访问了什么网站。不卖数据，不给第三方。',
    ],
    closing: '点下面同意后才能开始使用。不同意请退出软件。',
    close: '关闭',
  ),
  AppLocale.zhTw => const _AgreementText(
    title: '用戶協議與隱私說明',
    version: '條款版本 2026-12-24',
    termsTitle: '使用條款',
    terms: [
      '本服務只供正常合法網頁使用，適合銀行、AI、辦公、系統更新和應急，不支援視頻和音樂。',
      '嚴禁違法、詐騙、黑客攻擊、盜版、色情、賭博、批量註冊、發垃圾郵件和端口掃描等濫用行為。',
      '視頻、音樂、色情、黑客、盜版、賭博等站點和高風險端口已被屏蔽，試圖繞過屏蔽同樣屬於違規。',
      '違規立即封號，剩餘流量作廢；收到濫用投訴時，我們會配合核查並封禁涉事帳號。',
      '每人每年限註冊一個帳號，不限速，限 10 台設備，免費和付費流量永不過期、可以疊加。',
      '純淨 IP 只降低平台風控概率，不保證任何平台審核通過。',
      '我們只記錄帳號、流量總量和時間，不記錄你訪問了什麼網站。',
      '點擊同意即表示你接受以上條款，條款版本 2026-12-24。',
    ],
    privacyTitle: '隱私說明（診斷日誌）',
    privacy: [
      '為了修故障，這個軟件會在後台自動收集診斷日誌，發到我們自己的伺服器：崩潰日誌、連不上的記錄、速度慢和延遲記錄、機型和系統版本、你的帳號編號。',
      '我們用這些日誌分析為什麼連不上、為什麼慢，按帳號幫你排查問題。',
      '不收集你訪問了什麼網站。不賣數據，不給第三方。',
    ],
    closing: '點下面同意後才能開始使用。不同意請退出軟件。',
    close: '關閉',
  ),
  _ => const _AgreementText(
    title: 'Terms and Privacy notice',
    version: 'Terms version 2026-12-24',
    termsTitle: 'Terms of Use',
    terms: [
      'This service is for normal, legal web use only: banking, AI tools, office work, system updates, and emergencies. No video or music streaming.',
      'Illegal activity, fraud, hacking, piracy, porn, gambling, bulk registration, spam, and port scanning are prohibited.',
      'Video, music, porn, hacking, piracy, and gambling sites and high-risk ports are blocked. Trying to bypass the blocking is also a violation.',
      'Violations mean an immediate ban and forfeited remaining traffic. On an abuse complaint we will investigate and ban the account involved.',
      'One account per person per year, no speed limit, 10 devices. Free and paid traffic never expire and stack.',
      'A clean IP only lowers risk flags; it does not guarantee approval by any platform.',
      'We record only your account, traffic totals, and timestamps, not which websites you visit.',
      'By agreeing you accept these terms, version 2026-12-24.',
    ],
    privacyTitle: 'Privacy notice (diagnostic logs)',
    privacy: [
      'To fix problems, this app automatically collects diagnostic logs in the background and sends them to our own server: crash logs, connection failures, slow-speed and latency records, device model and system version, and your account number.',
      'We use these logs to find why connections fail or run slow, and to troubleshoot per account.',
      'We do not collect which websites you visit. We never sell data or share it with third parties.',
    ],
    closing: 'Tap Agree below to start using the app. If you do not agree, please exit the app.',
    close: 'Close',
  ),
};

/// The full agreement, readable in place. The parent screen scrolls, so the
/// whole text can be read before the agree checkbox is ticked.
class DomiviaAgreementText extends StatelessWidget {
  const DomiviaAgreementText({super.key, required this.locale, this.showClosing = true});

  final AppLocale locale;
  final bool showClosing;

  @override
  Widget build(BuildContext context) {
    final text = _agreementText(locale);
    final theme = Theme.of(context);
    final body = theme.textTheme.bodyMedium?.copyWith(height: 1.55);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text.title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(text.version, style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        Text(text.termsTitle, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (var i = 0; i < text.terms.length; i++) ...[
          Text('${i + 1}. ${text.terms[i]}', style: body),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        Text(text.privacyTitle, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        for (final line in text.privacy) ...[Text(line, style: body), const SizedBox(height: 8)],
        if (showClosing) ...[
          const SizedBox(height: 4),
          Text(text.closing, style: body?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ],
    );
  }
}

/// Shows the same full agreement in a scrollable dialog (used from About).
Future<void> showDomiviaAgreementDialog(BuildContext context, AppLocale locale) {
  final text = _agreementText(locale);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(text.title),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(child: DomiviaAgreementText(locale: locale, showClosing: false)),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(text.close))],
    ),
  );
}
