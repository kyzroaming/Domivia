import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:fpdart/fpdart.dart';
import 'package:hiddify/core/model/constants.dart';
import 'package:hiddify/core/model/environment.dart';
import 'package:hiddify/core/utils/exception_handler.dart';
import 'package:hiddify/features/app_update/data/domivia_update_manifest.dart';
import 'package:hiddify/features/app_update/data/github_release_parser.dart';
import 'package:hiddify/features/app_update/model/app_update_failure.dart';
import 'package:hiddify/features/app_update/model/release_order.dart';
import 'package:hiddify/features/app_update/model/remote_version_entity.dart';
import 'package:hiddify/hiddifycore/generated/v2/hcore/hcore.pb.dart';
import 'package:hiddify/utils/utils.dart';
import 'package:version/version.dart';

abstract interface class AppUpdateRepository {
  TaskEither<AppUpdateFailure, RemoteVersionEntity> getLatestVersion({
    bool includePreReleases = false,
    Release release = Release.general,
  });
}

/// Domivia updates, two sources:
///
/// 1. Primary: our own panel host manifest
///    (https://my.kyzroaming.com/app-update/latest.json), fetched directly.
/// 2. Fallback: GitHub releases of kyzroaming/Domivia, fetched through the
///    core like other GitHub files. The repository may not exist yet; a
///    404 there simply means no fallback release, and the fallback starts
///    working by itself once the repository and a release exist.
///
/// The primary wins when it answers; the fallback is only asked when the
/// primary cannot be reached or its manifest does not parse.
class AppUpdateRepositoryImpl with ExceptionHandler, InfraLogger implements AppUpdateRepository {
  AppUpdateRepositoryImpl({required this.fetch, Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 15),
              headers: const {'Accept': 'application/json'},
            ),
          );

  /// Downloads a URL of GitHub in the core (fetchFromGithub); throws GithubUnreachable when no way
  /// reached it.
  final Future<FetchUrlResponse> Function(String url) fetch;

  final Dio _dio;

  @override
  TaskEither<AppUpdateFailure, RemoteVersionEntity> getLatestVersion({
    bool includePreReleases = false,
    Release release = Release.general,
  }) {
    return exceptionHandler(() async {
      if (!release.allowCustomUpdateChecker) {
        throw Exception("custom update checkers are not supported");
      }
      final primary = await _fromPanelManifest();
      if (primary != null && (includePreReleases || !primary.preRelease)) {
        return right(primary);
      }
      final fallback = await _fromGithubReleases(includePreReleases: includePreReleases);
      if (fallback != null) return right(fallback);
      if (primary != null) return right(primary);
      return left(const AppUpdateFailure.unexpected());
    }, AppUpdateFailure.unexpected);
  }

  Future<RemoteVersionEntity?> _fromPanelManifest() async {
    try {
      final response = await _dio.get<dynamic>(Constants.appUpdateManifestUrl);
      final data = response.data;
      final map = switch (data) {
        final Map m => m.cast<String, dynamic>(),
        final String s => (jsonDecode(s) as Map).cast<String, dynamic>(),
        _ => null,
      };
      if (map == null) return null;
      return DomiviaUpdateManifest.parse(map);
    } catch (error) {
      loggy.warning("panel update manifest unavailable, trying GitHub fallback", error);
      return null;
    }
  }

  Future<RemoteVersionEntity?> _fromGithubReleases({required bool includePreReleases}) async {
    try {
      final response = await fetch(Constants.githubReleasesApiUrl);
      if (response.statusCode != 200) {
        loggy.warning("failed to fetch latest version info: HTTP ${response.statusCode}");
        return null;
      }
      final data = jsonDecode(utf8.decode(response.body));
      if (data is! List) {
        loggy.warning("latest version info is not a list of releases");
        return null;
      }
      final releases = [
        for (final json in data)
          if (GithubReleaseParser.parse((json as Map).cast<String, dynamic>()) case final parsed?)
            if (includePreReleases || !parsed.preRelease) parsed,
      ];
      if (releases.isEmpty) return null;
      // the newest by version, not by the order GitHub lists them in
      return releases.reduce((a, b) => _version(b) > _version(a) ? b : a);
    } catch (error) {
      loggy.warning("GitHub update fallback unavailable", error);
      return null;
    }
  }

  static Version _version(RemoteVersionEntity release) => releaseOrder(release.version, release.suffix);
}
