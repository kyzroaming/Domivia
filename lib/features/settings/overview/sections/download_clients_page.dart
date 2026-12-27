import 'package:flutter/services.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/core/localization/translations.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Domivia download page: every platform in one place, so a customer can
/// get the client for another device from inside the app. Android is out
/// now with two links (domestic: our Singapore host, always the latest
/// build; abroad: the GitHub Release page, always the latest release).
/// The other platforms are listed as coming soon, with no fake links.
class _DownloadText {
  const _DownloadText({
    required this.title,
    required this.android,
    required this.domestic,
    required this.domesticMsg,
    required this.abroad,
    required this.abroadMsg,
    required this.apple,
    required this.windows,
    required this.mac,
    required this.linux,
    required this.comingSoon,
    required this.sourceCode,
    required this.sourceMsg,
    required this.copied,
  });

  final String title;
  final String android;
  final String domestic;
  final String domesticMsg;
  final String abroad;
  final String abroadMsg;
  final String apple;
  final String windows;
  final String mac;
  final String linux;
  final String comingSoon;
  final String sourceCode;
  final String sourceMsg;
  final String copied;
}

_DownloadText _downloadText(AppLocale locale) => switch (locale) {
  AppLocale.zhCn => const _DownloadText(
    title: '下载客户端',
    android: '安卓 Android（现可下载）',
    domestic: '国内下载',
    domesticMsg: '新加坡服务器链接，永远是最新版，装好后自动更新',
    abroad: '海外下载',
    abroadMsg: 'GitHub 发布页链接，永远是最新版',
    apple: '苹果 iPhone / iPad',
    windows: 'Windows',
    mac: 'Mac',
    linux: 'Linux',
    comingSoon: '敬请期待',
    sourceCode: '源码公开',
    sourceMsg: '全部源码公开，任何人都可以查看核对',
    copied: '链接已复制',
  ),
  AppLocale.zhTw => const _DownloadText(
    title: '下載客戶端',
    android: '安卓 Android（現可下載）',
    domestic: '國內下載',
    domesticMsg: '新加坡伺服器連結，永遠是最新版，裝好後自動更新',
    abroad: '國外下載',
    abroadMsg: 'GitHub 發布頁連結，永遠是最新版',
    apple: '蘋果 iPhone / iPad',
    windows: 'Windows',
    mac: 'Mac',
    linux: 'Linux',
    comingSoon: '敬請期待',
    sourceCode: '源碼公開',
    sourceMsg: '全部源碼公開，任何人都可以查看核對',
    copied: '連結已複製',
  ),
  _ => const _DownloadText(
    title: 'Download clients',
    android: 'Android (available now)',
    domestic: 'Download in China',
    domesticMsg: 'Singapore server link, always the latest build, auto-updates after install',
    abroad: 'Download abroad',
    abroadMsg: 'GitHub Release page link, always the latest release',
    apple: 'iPhone / iPad',
    windows: 'Windows',
    mac: 'Mac',
    linux: 'Linux',
    comingSoon: 'Coming soon',
    sourceCode: 'Open source',
    sourceMsg: 'Full source code is public, anyone can inspect it',
    copied: 'Link copied',
  ),
};

class DownloadClientsPage extends HookConsumerWidget {
  const DownloadClientsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = _downloadText(ref.watch(localePreferencesProvider));

    Widget linkTile({
      required IconData icon,
      required String title,
      required String subtitle,
      required String url,
    }) {
      return ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.open_in_new_rounded),
        onTap: () async {
          await UriUtils.tryLaunch(Uri.parse(url));
        },
        onLongPress: () async {
          await Clipboard.setData(ClipboardData(text: url));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text.copied)));
          }
        },
      );
    }

    Widget comingSoonTile(IconData icon, String title) {
      return ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(text.comingSoon),
        enabled: false,
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(text.title)),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(text.android, style: Theme.of(context).textTheme.titleMedium),
          ),
          linkTile(
            icon: Icons.download_rounded,
            title: text.domestic,
            subtitle: text.domesticMsg,
            url: Constants.androidDomesticDownloadUrl,
          ),
          linkTile(
            icon: Icons.public_rounded,
            title: text.abroad,
            subtitle: text.abroadMsg,
            url: Constants.githubLatestReleaseUrl,
          ),
          const Divider(),
          comingSoonTile(Icons.phone_iphone_rounded, text.apple),
          comingSoonTile(Icons.window_rounded, text.windows),
          comingSoonTile(Icons.laptop_mac_rounded, text.mac),
          comingSoonTile(Icons.computer_rounded, text.linux),
          const Divider(),
          linkTile(
            icon: Icons.code_rounded,
            title: text.sourceCode,
            subtitle: text.sourceMsg,
            url: Constants.githubUrl,
          ),
        ],
      ),
    );
  }
}

/// Settings entry title for the download page, same three languages.
String downloadClientsTitle(AppLocale locale) => _downloadText(locale).title;
