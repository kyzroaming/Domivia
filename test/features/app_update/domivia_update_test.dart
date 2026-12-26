import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/app_update/data/domivia_update_manifest.dart';
import 'package:hiddify/features/app_update/model/install_kind.dart';

void main() {
  group('Domivia update manifest', () {
    final manifest = {
      'version': '2026.12.27',
      'buildNumber': 202612270,
      'publishedAt': '2026-12-27T09:00:00Z',
      'changelog': '真登录上线',
      'assets': [
        {
          'name': 'domivia-android-2026-12-27.apk',
          'url': 'https://my.kyzroaming.com/app-update/domivia-android-2026-12-27.apk',
          'size': 74596606,
          'sha256': 'a' * 64,
        },
      ],
    };

    test('parses version, build number, asset and digest', () {
      final release = DomiviaUpdateManifest.parse(manifest)!;
      expect(release.version, '2026.12.27');
      expect(release.buildNumber, '202612270');
      expect(release.preRelease, isFalse);
      expect(release.changelog, '真登录上线');
      final asset = release.assets.single;
      expect(asset.name, 'domivia-android-2026-12-27.apk');
      expect(asset.size, 74596606);
      expect(asset.digest, 'sha256:${'a' * 64}');
    });

    test('android install picks the date-named apk asset', () {
      final release = DomiviaUpdateManifest.parse(manifest)!;
      final asset = InstallKind.androidApk.assetIn(release, abis: ['arm64-v8a']);
      expect(asset?.name, 'domivia-android-2026-12-27.apk');
    });

    test('no version or no assets is no release', () {
      expect(DomiviaUpdateManifest.parse({'assets': []}), isNull);
      expect(DomiviaUpdateManifest.parse({'version': '2026.12.27', 'assets': []}), isNull);
    });
  });
}
