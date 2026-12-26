import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/gen/translations.g.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'locale_preferences.g.dart';

/// Default language follows the system: Simplified Chinese systems get
/// Simplified, Taiwan/Hong Kong/Macau (or Hant script) get Traditional,
/// everything else gets English. A manual choice always overrides this.
AppLocale defaultAppLocale() {
  for (final locale in ui.PlatformDispatcher.instance.locales) {
    if (locale.languageCode != 'zh') continue;
    final country = (locale.countryCode ?? '').toUpperCase();
    final script = locale.scriptCode ?? '';
    if (script == 'Hant' || country == 'TW' || country == 'HK' || country == 'MO') {
      return AppLocale.zhTw;
    }
    return AppLocale.zhCn;
  }
  return AppLocale.en;
}

@Riverpod(keepAlive: true)
class LocalePreferences extends _$LocalePreferences with AppLogger {
  @override
  AppLocale build() {
    final persisted = ref.watch(sharedPreferencesProvider).requireValue.getString("locale");
    if (persisted == null) return defaultAppLocale();
    if (persisted == "zh") {
      return AppLocale.zhCn;
    }
    try {
      return AppLocale.values.byName(persisted);
    } catch (e) {
      loggy.error("error setting locale: [$persisted]", e);
      return defaultAppLocale();
    }
  }

  Future<void> changeLocale(AppLocale value, {bool manual = true}) async {
    state = value;
    final prefs = ref.read(sharedPreferencesProvider).requireValue;
    await prefs.setString("locale", value.name);
    await prefs.setBool("locale_manual", manual);
  }

  bool get isManual => ref.read(sharedPreferencesProvider).requireValue.getBool("locale_manual") ?? false;

  /// First launch: pick language by exit-IP country. A manual choice is
  /// never overridden by IP afterwards.
  Future<void> applyIpLocaleIfNotManual() async {
    if (isManual) return;
    try {
      final country = await fetchIpCountry();
      if (country.isEmpty || isManual) return;
      await changeLocale(localeForCountry(country), manual: false);
    } catch (_) {
      // offline: keep system-language default
    }
  }
}

/// Country (by exit IP, from our own server) -> app language.
/// Mainland China Simplified; Taiwan/Hong Kong/Macau/Singapore Traditional;
/// English-speaking countries English; other countries their own language
/// when the app has that translation, else English.
AppLocale localeForCountry(String country) {
  switch (country.toUpperCase()) {
    case 'CN':
      return AppLocale.zhCn;
    case 'TW':
    case 'HK':
    case 'MO':
    case 'SG':
      return AppLocale.zhTw;
    case 'US':
    case 'GB':
    case 'CA':
    case 'AU':
    case 'NZ':
    case 'IE':
      return AppLocale.en;
    case 'DE':
    case 'AT':
    case 'CH':
      return AppLocale.de;
    case 'ES':
    case 'MX':
    case 'AR':
    case 'CO':
    case 'CL':
    case 'PE':
      return AppLocale.es;
    case 'FR':
    case 'BE':
      return AppLocale.fr;
    case 'BR':
    case 'PT':
      return AppLocale.ptBr;
    case 'RU':
    case 'BY':
      return AppLocale.ru;
    case 'UA':
      return AppLocale.uk;
    case 'TR':
      return AppLocale.tr;
    case 'IR':
      return AppLocale.fa;
    case 'AF':
      return AppLocale.ps;
    case 'ID':
      return AppLocale.id;
    case 'IT':
      return AppLocale.it;
    case 'NL':
      return AppLocale.nl;
    case 'KR':
      return AppLocale.ko;
    case 'TH':
      return AppLocale.th;
    case 'IN':
      return AppLocale.hi;
    case 'PK':
      return AppLocale.ur;
    case 'BD':
      return AppLocale.bn;
    case 'KZ':
      return AppLocale.kk;
    case 'UZ':
      return AppLocale.uz;
    case 'KG':
      return AppLocale.ky;
    case 'TJ':
      return AppLocale.tg;
    case 'TM':
      return AppLocale.tk;
    case 'AZ':
      return AppLocale.az;
    case 'AM':
      return AppLocale.hy;
    case 'MM':
      return AppLocale.my;
    case 'ET':
      return AppLocale.am;
    case 'SA':
    case 'AE':
    case 'EG':
    case 'IQ':
    case 'JO':
    case 'KW':
    case 'QA':
      return AppLocale.ar;
    default:
      return AppLocale.en;
  }
}

/// Asks our own server which country this connection comes from.
/// Returns only a country code; the server stores nothing for this.
Future<String> fetchIpCountry() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
  try {
    final request = await client.getUrl(Uri.parse('https://my.kyzroaming.com/api/domivia-diag/v1/locale'));
    final response = await request.close().timeout(const Duration(seconds: 8));
    final body = await response.transform(utf8.decoder).join();
    final json = jsonDecode(body) as Map<String, dynamic>;
    return (json['country'] as String? ?? '').toUpperCase();
  } finally {
    client.close(force: true);
  }
}
