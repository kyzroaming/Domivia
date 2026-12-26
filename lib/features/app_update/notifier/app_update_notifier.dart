import 'package:hiddify/core/app_info/app_info_provider.dart';
import 'package:hiddify/core/localization/locale_preferences.dart';
import 'package:hiddify/core/model/environment.dart';
import 'package:hiddify/core/preferences/general_preferences.dart';
import 'package:hiddify/core/preferences/preferences_provider.dart';
import 'package:hiddify/core/utils/preferences_utils.dart';
import 'package:hiddify/features/app_update/data/app_update_data_providers.dart';
import 'package:hiddify/features/app_update/model/app_update_failure.dart';
import 'package:hiddify/features/app_update/model/release_order.dart';
import 'package:hiddify/features/app_update/model/remote_version_entity.dart';
import 'package:hiddify/features/app_update/notifier/app_update_state.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:upgrader/upgrader.dart';

part 'app_update_notifier.g.dart';

/// The store's own update prompt, where a store lookup works: Google Play, and the App Store on
/// iOS. Null elsewhere: outside a store the app checks its releases itself (AppUpdateNotifier),
/// the Mac App Store and the Microsoft Store update their apps on their own, and a Mac App Store
/// lookup by bundle id would find the iOS app, which has the same one.
@riverpod
Upgrader? upgrader(Ref ref) {
  final release = ref.watch(appInfoProvider).requireValue.release;
  final store = switch (release) {
    Release.googlePlay when PlatformUtils.isAndroid => UpgraderPlayStore(),
    Release.appStore when PlatformUtils.isIOS => UpgraderAppStore(),
    _ => null,
  };
  if (store == null) return null;
  return Upgrader(
    storeController: UpgraderStoreController(onAndroid: () => store, oniOS: () => store),
    messages: UpgraderMessages(code: ref.watch(localePreferencesProvider).languageCode),
  );
}

@Riverpod(keepAlive: true)
class AppUpdateNotifier extends _$AppUpdateNotifier with AppLogger {
  @override
  AppUpdateState build() => const AppUpdateState.initial();

  PreferencesEntry<String?, dynamic> get _ignoreReleasePref => PreferencesEntry(
    preferences: ref.read(sharedPreferencesProvider).requireValue,
    key: 'ignored_release_version',
    defaultValue: null,
  );

  Future<AppUpdateState> check() async {
    loggy.debug("checking for update");
    state = const AppUpdateState.checking();
    final appInfo = ref.read(appInfoProvider).requireValue;
    if (!appInfo.release.allowCustomUpdateChecker) {
      loggy.debug("custom update checkers are not allowed for [${appInfo.release.name}] release");
      return state = const AppUpdateState.disabled();
    }
    return ref
        .read(appUpdateRepositoryProvider)
        .getLatestVersion(includePreReleases: ref.read(Preferences.betaUpdates))
        .match(
          (err) {
            loggy.warning("failed to get latest version", err);
            return state = AppUpdateState.error(err);
          },
          (remote) {
            try {
              // Domivia versions are build dates; the build number
              // (Android versionCode) decides, so a same-day rebuild with
              // a higher sequence digit still counts as newer.
              final remoteBuild = int.tryParse(remote.buildNumber) ?? 0;
              final currentBuild = int.tryParse(appInfo.buildNumber) ?? 0;
              final latestVersion = releaseOrder(remote.version, remote.suffix);
              final currentVersion = releaseOrder(appInfo.version, appInfo.beta);
              final isNewer = remoteBuild > 0 && currentBuild > 0
                  ? remoteBuild > currentBuild
                  : latestVersion > currentVersion;
              if (isNewer) {
                if (remote.fullVersion == _ignoreReleasePref.read()) {
                  loggy.debug("ignored release [${remote.fullVersion}]");
                  return state = AppUpdateStateIgnored(remote);
                }
                loggy.debug("new version available: $remote");
                return state = AppUpdateState.available(remote);
              }
              loggy.info("already using latest version[$currentVersion], remote: [${remote.fullVersion}]");
              return state = const AppUpdateState.notAvailable();
            } catch (error, stackTrace) {
              loggy.warning("error parsing versions", error, stackTrace);
              return state = AppUpdateState.error(AppUpdateFailure.unexpected(error, stackTrace));
            }
          },
        )
        .run();
  }

  PreferencesEntry<int, dynamic> get _lastCheckPref => PreferencesEntry(
    preferences: ref.read(sharedPreferencesProvider).requireValue,
    key: 'last_update_check',
    defaultValue: 0,
  );

  /// Domivia: automatic checks run on every start and then every 6 hours
  /// while the app stays open. Customers do not have to remember to tap
  /// "check for updates"; the About button stays as a manual fallback.
  static const _checkEvery = Duration(hours: 6);

  /// The release this copy can update to. [startup] checks always run (no
  /// throttle can hide a same-day rebuild); periodic checks are throttled to
  /// once per [_checkEvery]. A check that failed does not count.
  Future<RemoteVersionEntity?> autoCheck({bool startup = false}) async {
    if (!ref.read(appInfoProvider).requireValue.release.allowCustomUpdateChecker) return null;
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _lastCheckPref.read();
    if (!startup && now - last < _checkEvery.inMilliseconds) return null;
    await _lastCheckPref.write(now);
    switch (await check()) {
      case AppUpdateStateAvailable(:final versionInfo) || AppUpdateStateIgnored(:final versionInfo):
        return versionInfo;
      case AppUpdateStateError():
        await _lastCheckPref.write(last);
        return null;
      case _:
        return null;
    }
  }

  Future<void> ignoreRelease(RemoteVersionEntity version) async {
    loggy.debug("ignoring release [${version.fullVersion}]");
    await _ignoreReleasePref.write(version.fullVersion);
    state = AppUpdateStateIgnored(version);
  }
}
