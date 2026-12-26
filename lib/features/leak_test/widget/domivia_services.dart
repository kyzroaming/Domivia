import 'dart:async';
import 'dart:io';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/gen/translations.g.dart';
import 'package:material_ui/material_ui.dart';

/// Domivia service availability: probed slowly in the background, serially,
/// from app start. Any HTTP answer (200/301/403/405...) means reachable.
/// Streaming is policy-blocked to protect IP purity and is shown as such.
enum DomiviaServiceState { checking, available, notMeasured, denied }

class DomiviaService {
  const DomiviaService(this.name, this.url, {this.denied = false, this.note});
  final String name;
  final String url;
  final bool denied;
  final String? note;
}

const domiviaAiServices = [
  DomiviaService('ChatGPT', 'https://chatgpt.com'),
  DomiviaService('Gemini', 'https://gemini.google.com'),
  DomiviaService('Claude', 'https://claude.ai'),
  DomiviaService('Grok', 'https://grok.com'),
  DomiviaService('Copilot', 'https://copilot.microsoft.com'),
  DomiviaService('Meta AI', 'https://www.meta.ai'),
  DomiviaService('Perplexity', 'https://www.perplexity.ai'),
  DomiviaService('NotebookLM', 'https://notebooklm.google.com'),
  DomiviaService('Antigravity', 'https://antigravity.google'),
  DomiviaService('Character.AI', 'https://character.ai'),
];

const domiviaSocialServices = [
  DomiviaService('WhatsApp', 'https://www.whatsapp.com', note: 'domain reachable; call ports separate'),
  DomiviaService('Telegram', 'https://telegram.org'),
  DomiviaService('Messenger', 'https://www.messenger.com'),
  DomiviaService('Snapchat', 'https://www.snapchat.com'),
  DomiviaService('Instagram', 'https://www.instagram.com'),
  DomiviaService('Discord', 'https://discord.com'),
  DomiviaService('Signal', 'https://signal.org'),
  DomiviaService('FaceTime/iMessage', 'https://www.apple.com/facetime'),
  DomiviaService('Zoom', 'https://zoom.us'),
  DomiviaService('Teams', 'https://teams.microsoft.com'),
];

const domiviaBankServices = [
  DomiviaService('Chase', 'https://www.chase.com'),
  DomiviaService('Bank of America', 'https://www.bankofamerica.com'),
  DomiviaService('Citi', 'https://www.citi.com'),
  DomiviaService('Wells Fargo', 'https://www.wellsfargo.com'),
  DomiviaService('U.S. Bank', 'https://www.usbank.com'),
  DomiviaService('Capital One', 'https://www.capitalone.com'),
  DomiviaService('PNC', 'https://www.pnc.com'),
  DomiviaService('Truist', 'https://www.truist.com'),
  DomiviaService('American Express', 'https://www.americanexpress.com'),
  DomiviaService('Discover', 'https://www.discover.com'),
];

const domiviaStreamingServices = [
  DomiviaService('Netflix', 'https://www.netflix.com', denied: true),
  DomiviaService('YouTube', 'https://www.youtube.com', denied: true),
  DomiviaService('Disney+', 'https://www.disneyplus.com', denied: true),
  DomiviaService('Hulu', 'https://www.hulu.com', denied: true),
  DomiviaService('Max', 'https://www.max.com', denied: true),
  DomiviaService('Prime Video', 'https://www.primevideo.com', denied: true),
  DomiviaService('Spotify', 'https://open.spotify.com', denied: true),
  DomiviaService('Apple TV+', 'https://tv.apple.com', denied: true),
  DomiviaService('Paramount+', 'https://www.paramountplus.com', denied: true),
  DomiviaService('Peacock', 'https://www.peacocktv.com', denied: true),
];

class DomiviaServiceChecker {
  DomiviaServiceChecker._();
  static final states = <String, DomiviaServiceState>{};
  static final _listeners = <VoidCallback>[];
  static bool _started = false;

  static void addListener(VoidCallback cb) => _listeners.add(cb);
  static void removeListener(VoidCallback cb) => _listeners.remove(cb);
  static void _notify() {
    for (final cb in List.of(_listeners)) {
      cb();
    }
  }

  /// Serial background probing with spacing: gentle on battery/bandwidth.
  static void start() {
    if (_started) return;
    _started = true;
    unawaited(_run());
  }

  static Future<void> _run() async {
    final all = [...domiviaAiServices, ...domiviaSocialServices, ...domiviaBankServices];
    for (final service in all) {
      states[service.name] = DomiviaServiceState.checking;
      _notify();
      var ok = await _probe(service.url);
      if (!ok) {
        await Future<void>.delayed(const Duration(seconds: 3));
        ok = await _probe(service.url); // one retry
      }
      states[service.name] = ok ? DomiviaServiceState.available : DomiviaServiceState.notMeasured;
      _notify();
      await Future<void>.delayed(const Duration(seconds: 2));
    }
  }

  static Future<bool> _probe(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
      );
      final response = await request.close().timeout(const Duration(seconds: 20));
      await response.drain<void>().timeout(const Duration(seconds: 5));
      return response.statusCode > 0; // any answer = reachable
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}

class DomiviaServicesView extends ConsumerStatefulWidget {
  const DomiviaServicesView({super.key});
  @override
  ConsumerState<DomiviaServicesView> createState() => _State();
}

class _State extends ConsumerState<DomiviaServicesView> {
  @override
  void initState() {
    super.initState();
    DomiviaServiceChecker.start();
    DomiviaServiceChecker.addListener(_refresh);
  }

  @override
  void dispose() {
    DomiviaServiceChecker.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localePreferencesProvider);
    String tr(String zh, String tw, String en) => switch (locale) {
      AppLocale.zhCn => zh,
      AppLocale.zhTw => tw,
      _ => en,
    };
    Widget section(String title, List<DomiviaService> services) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Text(title, style: Theme.of(context).textTheme.labelLarge),
          ),
          for (final s in services) _row(s, tr),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        section('AI', domiviaAiServices),
        section(tr('社交通讯', '社交通訊', 'Social'), domiviaSocialServices),
        section(tr('美国银行', '美國銀行', 'US Banks'), domiviaBankServices),
        section(tr('流媒体（已屏蔽）', '流媒體（已屏蔽）', 'Streaming (blocked)'), domiviaStreamingServices),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            tr(
              '流媒体为保护 IP 纯净已屏蔽，不是故障。社交类测的是官方网站可达；WhatsApp 通话端口已开。',
              '流媒體為保護 IP 純淨已屏蔽，不是故障。社交類測的是官方網站可達；WhatsApp 通話端口已開。',
              'Streaming is blocked to protect IP purity, not a fault. Social checks test official-site reachability; WhatsApp call ports are open.',
            ),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _row(DomiviaService s, String Function(String, String, String) tr) {
    final state = s.denied
        ? DomiviaServiceState.denied
        : DomiviaServiceChecker.states[s.name] ?? DomiviaServiceState.checking;
    final (label, color, icon) = switch (state) {
      DomiviaServiceState.available => (tr('可用', '可用', 'Available'), Colors.green, Icons.check_circle_rounded),
      DomiviaServiceState.denied => (tr('已屏蔽', '已屏蔽', 'Denied'), Colors.green, Icons.shield_rounded),
      DomiviaServiceState.notMeasured => (
        tr('没测出来，稍后重试', '沒測出來，稍後重試', 'Not measured, retry later'),
        Colors.grey,
        Icons.help_rounded,
      ),
      DomiviaServiceState.checking => (tr('检测中', '檢測中', 'Checking'), Colors.grey, Icons.hourglass_top_rounded),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(s.name)),
          Text(label, style: TextStyle(color: color)),
        ],
      ),
    );
  }
}
