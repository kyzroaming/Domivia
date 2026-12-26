import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Domivia diagnostics: background-only, always on, no settings toggle.
///
/// Sends ONLY crash / connection-failure / slow-speed diagnostic events to
/// our own server. Never sends visited sites, subscription links, UUIDs,
/// passwords or tokens; strings are scrubbed here and again on the server.
/// No third-party analytics or crash service is involved.
class DomiviaDiag {
  DomiviaDiag._();

  static const endpoint = String.fromEnvironment(
    'domivia_diag_endpoint',
    defaultValue: 'https://my.kyzroaming.com/api/domivia-diag/v1/events',
  );

  /// Build date shown to support instead of a version number, e.g. 2026-12-25.
  static const appBuild = String.fromEnvironment('domivia_build_date', defaultValue: '2026-12-25');

  static const _queueKey = 'domivia_diag_queue';
  static const _installKey = 'domivia_install_id';
  static const _accountKey = 'domivia_panel_account_id';
  static const _sentCrashesKey = 'domivia_diag_sent_crashes';
  static const _maxQueue = 100;

  static SharedPreferences? _prefs;
  static String _appVersion = '';
  static String? _deviceModel;
  static bool _flushing = false;
  static Timer? _timer;

  static bool get enabled => true; // always on; disclosed in the first-run agreement

  static Future<void> init(SharedPreferences prefs, {required String appVersion}) async {
    _prefs = prefs;
    _appVersion = appVersion;
    if (prefs.getString(_installKey) == null) {
      await prefs.setString(_installKey, _randomId());
    }
    if (!kIsWeb && Platform.isAndroid) {
      try {
        _deviceModel = await const MethodChannel(
          'com.hiddify.app/platform',
        ).invokeMethod<String>('device_model').timeout(const Duration(seconds: 2));
      } catch (_) {
        _deviceModel = null;
      }
    }
    unawaited(flush());
  }

  static String _randomId() {
    final r = Random.secure();
    return List.generate(24, (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[r.nextInt(36)]).join();
  }

  static String? get _installId => _prefs?.getString(_installKey);
  static String? get _accountId => _prefs?.getString(_accountKey);

  /// Called by the panel login (when it lands) so events can be analysed per
  /// account. Stores only the numeric account id, never a password or token.
  static Future<void> setAccountId(String? accountId) async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (accountId == null || accountId.isEmpty) {
      await prefs.remove(_accountKey);
    } else {
      await prefs.setString(_accountKey, accountId);
    }
  }

  static String scrub(String? value, int limit) {
    if (value == null) return '';
    var text = value.length > limit ? value.substring(0, limit) : value;
    text = text.replaceAll(RegExp(r'https?://\S+', caseSensitive: false), '[url]');
    text = text.replaceAll(
      RegExp(r'\b[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\b', caseSensitive: false),
      '[uuid]',
    );
    text = text.replaceAll(RegExp(r'\b[\w.+-]+@[\w-]+\.[\w.]+\b'), '[email]');
    text = text.replaceAll(
      RegExp(r'(token|password|passwd|secret|authorization)\s*[:=]\s*\S+', caseSensitive: false),
      r'$1=[redacted]',
    );
    text = text.replaceAll(RegExp(r'\b[0-9a-f]{32,}\b', caseSensitive: false), '[hex]');
    // visited sites must never leave the device: bare domains and IPs go too
    text = text.replaceAll(
      RegExp(
        r'\b(?:[a-z0-9-]+\.)+(?:com|net|org|io|cn|co|me|tv|cc|xyz|top|site|online|app|dev|info|biz|gov|edu|mil|int|ru|de|jp|kr|tw|hk|sg|uk|us|ca|au|fr|it|nl|es|br|in|id|my|th|vn|ph)\b',
        caseSensitive: false,
      ),
      '[domain]',
    );
    text = text.replaceAll(RegExp(r'\b(?:\d{1,3}\.){3}\d{1,3}\b'), '[ip]');
    return text;
  }

  static String nodeTypeOf(String? outboundType) {
    final t = (outboundType ?? '').toLowerCase();
    if (t.contains('hysteria') || t.contains('tuic') || t.contains('udp')) return 'udp';
    if (t.contains('vless') || t.contains('vmess') || t.contains('trojan') || t.contains('tcp')) return 'tcp';
    return 'unknown';
  }

  static void crash(String message, StackTrace? stack, {String stage = 'dart'}) {
    _enqueue({
      'type': 'crash',
      'stage': stage,
      'message': scrub(message, 1000),
      'stack': scrub(stack?.toString(), 12000),
    });
  }

  static void connectFail({
    required String stage,
    required String errorCode,
    String? message,
    String? outboundType,
    int? durationMs,
  }) {
    _enqueue({
      'type': 'connect_fail',
      'stage': stage,
      'error_code': scrub(errorCode, 60),
      'message': scrub(message, 1000),
      'node_type': nodeTypeOf(outboundType),
      if (durationMs != null) 'duration_ms': durationMs,
    });
  }

  static void slow({String? outboundType, int? latencyMs, double? downloadMbps, String stage = 'url_test'}) {
    _enqueue({
      'type': 'slow',
      'stage': stage,
      'node_type': nodeTypeOf(outboundType),
      if (latencyMs != null) 'latency_ms': latencyMs,
      if (downloadMbps != null) 'download_mbps': downloadMbps,
    });
  }

  static void _enqueue(Map<String, Object?> event) {
    final prefs = _prefs;
    final full = <String, Object?>{...event, 'event_time': DateTime.now().toUtc().toIso8601String()};
    if (prefs == null) {
      // Before init (very early crash): keep in memory until init flushes.
      _early.add(full);
      return;
    }
    final queue = prefs.getStringList(_queueKey) ?? <String>[];
    queue.add(jsonEncode(full));
    while (queue.length > _maxQueue) {
      queue.removeAt(0);
    }
    unawaited(prefs.setStringList(_queueKey, queue).then((_) => flush()));
  }

  static final _early = <Map<String, Object?>>[];

  /// Uploads crash files left by previous runs (native/ANR/exit included),
  /// once each. [workingDir] is the app working directory.
  static Future<void> uploadPreviousCrashes(String workingDir) async {
    final prefs = _prefs;
    if (prefs == null || kIsWeb) return;
    try {
      final dir = Directory('$workingDir/app_crashes');
      if (!await dir.exists()) return;
      final sent = (prefs.getStringList(_sentCrashesKey) ?? <String>[]).toSet();
      final files = await dir.list().where((e) => e is File).cast<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final file in files) {
        final name = file.uri.pathSegments.last;
        if (sent.contains(name)) continue;
        final text = await file.readAsString();
        final kind = name.replaceAll('.txt', '').split('-').last;
        _enqueue({
          'type': 'crash',
          'stage': kind,
          'message': scrub(text.split('\n').first, 1000),
          'stack': scrub(text, 12000),
        });
        sent.add(name);
      }
      await prefs.setStringList(_sentCrashesKey, sent.toList().take(50).toList());
    } catch (_) {
      // diagnostics must never break the app
    }
  }

  static const reportEndpoint = String.fromEnvironment(
    'domivia_report_endpoint',
    defaultValue: 'https://my.kyzroaming.com/api/domivia-diag/v1/report',
  );

  /// One-tap problem report: recent app + core log lines (scrubbed here and
  /// again on the server), posted to our own server, which forwards it to
  /// the support Telegram bot. True only when the server confirms the bot
  /// received it. Works without Telegram installed on the phone.
  static Future<bool> sendReport(String workingDir) async {
    try {
      final lines = <String>[];
      for (final (label, path) in [('app', '$workingDir/app.log'), ('core', '$workingDir/data/box.log')]) {
        final tail = await _tailLines(path, 120);
        if (tail.isNotEmpty) lines.add('--- $label log ---\n$tail');
      }
      final log = scrub(lines.join('\n'), 48000);
      final payload = {
        'install_id': _installId,
        if (_accountId != null) 'account_id': _accountId,
        'app_build': appBuild,
        'app_version': _appVersion,
        'os': kIsWeb ? 'web' : Platform.operatingSystem,
        'os_version': kIsWeb ? '' : Platform.operatingSystemVersion,
        if (_deviceModel != null) 'device_model': _deviceModel,
        'log': log.isEmpty ? '(no log lines)' : log,
      };
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      try {
        final request = await client.postUrl(Uri.parse(reportEndpoint));
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(payload)));
        final response = await request.close().timeout(const Duration(seconds: 30));
        final body = await utf8.decoder.bind(response).join();
        if (response.statusCode != 200) return false;
        final decoded = jsonDecode(body);
        return decoded is Map && decoded['ok'] == true && decoded['telegram'] == true;
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return false;
    }
  }

  static Future<String> _tailLines(String path, int maxLines) async {
    try {
      final file = File(path);
      if (!await file.exists()) return '';
      final length = await file.length();
      const maxBytes = 32 * 1024;
      final start = length > maxBytes ? length - maxBytes : 0;
      final bytes = await file.openRead(start).fold(<int>[], (a, b) => a..addAll(b));
      final text = utf8.decode(bytes, allowMalformed: true);
      final lines = text.split('\n');
      return lines.skip(lines.length > maxLines ? lines.length - maxLines : 0).join('\n').trim();
    } catch (_) {
      return '';
    }
  }

  static Future<void> flush() async {
    final prefs = _prefs;
    if (prefs == null || _flushing) return;
    _flushing = true;
    try {
      if (_early.isNotEmpty) {
        final queue = prefs.getStringList(_queueKey) ?? <String>[];
        queue.addAll(_early.map(jsonEncode));
        _early.clear();
        await prefs.setStringList(_queueKey, queue);
      }
      final queue = prefs.getStringList(_queueKey) ?? <String>[];
      if (queue.isEmpty) return;
      final batch = queue.take(20).toList();
      final payload = {
        'install_id': _installId,
        if (_accountId != null) 'account_id': _accountId,
        'app_build': appBuild,
        'app_version': _appVersion,
        'os': kIsWeb ? 'web' : Platform.operatingSystem,
        'os_version': kIsWeb ? '' : Platform.operatingSystemVersion,
        if (_deviceModel != null) 'device_model': _deviceModel,
        'events': batch.map((e) => jsonDecode(e)).toList(),
      };
      final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
      try {
        final request = await client.postUrl(Uri.parse(endpoint));
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(payload)));
        final response = await request.close().timeout(const Duration(seconds: 10));
        await response.drain<void>();
        if (response.statusCode == 200) {
          final rest = queue.skip(batch.length).toList();
          await prefs.setStringList(_queueKey, rest);
          if (rest.isNotEmpty) {
            _timer?.cancel();
            _timer = Timer(const Duration(seconds: 5), flush);
          }
        }
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      // offline is fine: events stay queued for the next launch/flush
    } finally {
      _flushing = false;
    }
  }
}
