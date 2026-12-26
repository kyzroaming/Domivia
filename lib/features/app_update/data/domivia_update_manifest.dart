import 'package:hiddify/core/model/environment.dart';
import 'package:hiddify/features/app_update/model/remote_version_entity.dart';

/// The Domivia update manifest served by our own panel host:
/// `https://my.kyzroaming.com/app-update/latest.json`
///
/// ```json
/// {
///   "version": "2026.12.26",
///   "buildNumber": 202612260,
///   "publishedAt": "2026-12-26T09:00:00Z",
///   "changelog": "…",
///   "assets": [
///     {"name": "domivia-android-2026-12-26.apk",
///      "url": "https://my.kyzroaming.com/app-update/domivia-android-2026-12-26.apk",
///      "size": 74596606, "sha256": "<hex>"}
///   ]
/// }
/// ```
///
/// The version is the build date; the build number is the Android
/// versionCode (YYYYMMDD plus a same-day sequence digit) and is what
/// decides whether an update is newer. The SHA-256 is verified after
/// download, before the system installer opens.
abstract class DomiviaUpdateManifest {
  static RemoteVersionEntity? parse(Map<String, dynamic> json) {
    final version = json['version'];
    if (version is! String || version.isEmpty) return null;
    final buildNumber = switch (json['buildNumber']) {
      final int v => '$v',
      final String v => v,
      _ => '',
    };
    final assets = [
      for (final asset in json['assets'] as List? ?? const [])
        if (asset case {'name': final String name, 'url': final String url})
          ReleaseAsset(
            name: name,
            url: url,
            size: (asset['size'] as num?)?.toInt() ?? 0,
            digest: switch (asset['sha256']) {
              final String sha when sha.length == 64 => 'sha256:${sha.toLowerCase()}',
              _ => asset['digest'] is String ? asset['digest'] as String : null,
            },
          ),
    ];
    if (assets.isEmpty) return null;
    return RemoteVersionEntity(
      version: version,
      buildNumber: buildNumber,
      releaseTag: 'v$version',
      preRelease: json['preRelease'] == true,
      url: json['url'] is String ? json['url'] as String : 'https://my.kyzroaming.com/app-update/',
      publishedAt: DateTime.tryParse(json['publishedAt'] as String? ?? '') ?? DateTime.now(),
      flavor: Environment.prod,
      assets: assets,
      changelog: json['changelog'] is String ? json['changelog'] as String : null,
    );
  }
}
