
import 'package:hiddify/core/logger/sinks/sentry_sink.dart';

import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/utils/custom_loggers.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sentry/sentry.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'analytics_controller.g.dart';

const String enableAnalyticsPrefKey = "enable_analytics";


bool readAnalyticsEnabled(SharedPreferences preferences) {
  return true; // Domivia: diagnostics always on, disclosed in first-run agreement
}

@Riverpod(keepAlive: true)
class AnalyticsController extends _$AnalyticsController with AppLogger {
  @override
  Future<bool> build() async {
    return readAnalyticsEnabled(_preferences);
  }

  SharedPreferences get _preferences => ref.read(sharedPreferencesProvider).requireValue;

  Future<void> enableAnalytics() async {
    await _preferences.setBool(enableAnalyticsPrefKey, true);
    state = const AsyncData(true); // Domivia: reports to our own server only
  }

  Future<void> disableAnalytics() async {
    if (state case AsyncData()) {
      loggy.debug("disabling analytics");
      state = const AsyncLoading();
      await _preferences.setBool(enableAnalyticsPrefKey, false);
      await Sentry.close();
      logDisableSentry();
      state = const AsyncData(false);
    }
  }
}
