import 'package:flutter_test/flutter_test.dart';
import 'package:radar_local/core/app_release.dart';

Map<String, dynamic> release(
  String tag,
  List<String> assets, {
  bool draft = false,
}) => {
  'tag_name': tag,
  'draft': draft,
  'html_url': 'https://github.com/sasogu/radar-local/releases/tag/$tag',
  'body': 'Notes $tag',
  'assets': [
    for (final name in assets)
      {
        'name': name,
        'size': 100,
        'browser_download_url':
            'https://github.com/sasogu/radar-local/releases/download/$tag/$name',
      },
  ],
};

void main() {
  test('compares semantic versions with pre-releases', () {
    expect(compareVersions('0.2.0-beta.10', '0.2.0-beta.9'), greaterThan(0));
    expect(compareVersions('v0.2.0-beta.9', '0.2.0-beta.9+19'), 0);
    expect(compareVersions('0.2.0', '0.2.0-beta.12'), greaterThan(0));
    expect(compareVersions('0.3.0-beta.1', '0.2.0'), greaterThan(0));
    expect(compareVersions('0.2.0-beta', '0.2.0-beta.1'), lessThan(0));
    expect(compareVersions('0.2.0-alpha.5', '0.2.0-beta.1'), lessThan(0));
  });

  test('picks the newest release and the arm64 APK when it fits', () {
    final list = [
      release('v0.2.0-beta.11', [
        'radar-local-v0.2.0-beta.11.apk',
        'SHA256SUMS',
      ], draft: true),
      release('v0.2.0-beta.10', [
        'radar-local-v0.2.0-beta.10.apk',
        'radar-local-v0.2.0-beta.10-arm64.apk',
        'SHA256SUMS',
      ]),
      release('v0.2.0-beta.9', ['radar-local-v0.2.0-beta.9.apk', 'SHA256SUMS']),
    ];
    final arm = newestRelease(list, current: '0.2.0-beta.9', abi: 'arm64-v8a')!;
    expect(arm.version, '0.2.0-beta.10');
    expect(arm.apkName, 'radar-local-v0.2.0-beta.10-arm64.apk');
    final x86 = newestRelease(list, current: '0.2.0-beta.9', abi: 'x86_64')!;
    expect(x86.apkName, 'radar-local-v0.2.0-beta.10.apk');
    expect(
      newestRelease(list, current: '0.2.0-beta.10', abi: 'arm64-v8a'),
      isNull,
    );
  });

  test('skips releases without checksums or from other hosts', () {
    final noSums = release('v0.3.0', ['radar-local-v0.3.0.apk']);
    final foreign = release('v0.3.0', ['radar-local-v0.3.0.apk', 'SHA256SUMS']);
    (foreign['assets'] as List).first['browser_download_url'] =
        'https://example.com/x.apk';
    expect(
      newestRelease([noSums, foreign], current: '0.2.0', abi: 'arm64-v8a'),
      isNull,
    );
  });

  test('reads checksums from sha256sum output', () {
    final sums =
        '${'a' * 64}  radar-local-v1.apk\n${'B' * 64} *radar-local-v1-arm64.apk\n';
    expect(checksumFor(sums, 'radar-local-v1.apk'), 'a' * 64);
    expect(checksumFor(sums, 'radar-local-v1-arm64.apk'), 'b' * 64);
    expect(checksumFor(sums, 'other.apk'), isNull);
  });
}
