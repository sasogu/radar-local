/// A published app version on GitHub that the device could install.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.apkName,
    required this.apkUrl,
    required this.apkSize,
    required this.sumsUrl,
    required this.pageUrl,
    this.notes = '',
  });

  /// Version without the leading `v` of the tag, e.g. `0.2.0-beta.10`.
  final String version;
  final String apkName;
  final Uri apkUrl;
  final int apkSize;
  final Uri sumsUrl;
  final Uri pageUrl;
  final String notes;
}

/// Compares two semantic versions (`1.2.3-beta.4`), ignoring build metadata
/// after `+`. A version without a pre-release tag ranks above the same
/// version with one, as in SemVer. Returns <0, 0 or >0.
int compareVersions(String a, String b) {
  List<String> split(String v) {
    final clean = v.trim().replaceFirst(RegExp('^v'), '').split('+').first;
    final dash = clean.indexOf('-');
    return dash < 0
        ? [clean, '']
        : [clean.substring(0, dash), clean.substring(dash + 1)];
  }

  int compareIds(String x, String y) {
    final nx = int.tryParse(x), ny = int.tryParse(y);
    if (nx != null && ny != null) return nx.compareTo(ny);
    if (nx != null) return -1;
    if (ny != null) return 1;
    return x.compareTo(y);
  }

  final [coreA, preA] = split(a);
  final [coreB, preB] = split(b);
  final partsA = coreA.split('.'), partsB = coreB.split('.');
  for (var i = 0; i < 3; i++) {
    final x = i < partsA.length ? int.tryParse(partsA[i]) ?? 0 : 0;
    final y = i < partsB.length ? int.tryParse(partsB[i]) ?? 0 : 0;
    if (x != y) return x.compareTo(y);
  }
  if (preA.isEmpty || preB.isEmpty) {
    return preA.isEmpty && preB.isEmpty ? 0 : (preA.isEmpty ? 1 : -1);
  }
  final idsA = preA.split('.'), idsB = preB.split('.');
  for (var i = 0; i < idsA.length && i < idsB.length; i++) {
    final c = compareIds(idsA[i], idsB[i]);
    if (c != 0) return c;
  }
  return idsA.length.compareTo(idsB.length);
}

bool _trustedHost(Uri uri) =>
    uri.scheme == 'https' &&
    (uri.host == 'github.com' || uri.host.endsWith('.githubusercontent.com'));

/// Picks the newest release from the GitHub API `releases` list that is
/// newer than [current] and has an APK for this device. Prefers the arm64
/// build on arm64 devices (smaller) and falls back to the universal APK.
AppRelease? newestRelease(
  List<dynamic> releases, {
  required String current,
  required String abi,
}) {
  AppRelease? best;
  for (final item in releases) {
    if (item is! Map<String, dynamic>) continue;
    if (item['draft'] == true) continue;
    final tag = item['tag_name'];
    if (tag is! String || !tag.startsWith('v')) continue;
    final version = tag.substring(1);
    if (compareVersions(version, current) <= 0) continue;
    if (best != null && compareVersions(version, best.version) <= 0) continue;
    final assets = (item['assets'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
    Map<String, dynamic>? named(bool Function(String) test) {
      for (final asset in assets) {
        final name = asset['name'];
        final url = Uri.tryParse('${asset['browser_download_url']}');
        if (name is String && url != null && _trustedHost(url) && test(name)) {
          return asset;
        }
      }
      return null;
    }

    final arm64 = abi == 'arm64-v8a'
        ? named((n) => n.endsWith('-arm64.apk'))
        : null;
    final apk =
        arm64 ??
        named(
          (n) =>
              n.endsWith('.apk') &&
              !RegExp(r'-(arm64|armeabi|x86)[^/]*\.apk$').hasMatch(n),
        );
    final sums = named((n) => n == 'SHA256SUMS');
    final page = Uri.tryParse('${item['html_url']}');
    if (apk == null || sums == null || page == null) continue;
    best = AppRelease(
      version: version,
      apkName: apk['name'] as String,
      apkUrl: Uri.parse('${apk['browser_download_url']}'),
      apkSize: (apk['size'] as num?)?.toInt() ?? 0,
      sumsUrl: Uri.parse('${sums['browser_download_url']}'),
      pageUrl: page,
      notes: (item['body'] as String?) ?? '',
    );
  }
  return best;
}

/// Finds the hex SHA-256 for [fileName] in a `sha256sum` output.
String? checksumFor(String sums, String fileName) {
  for (final line in sums.split('\n')) {
    final match = RegExp(r'^([0-9a-fA-F]{64})\s+\*?(.+?)\s*$').firstMatch(line);
    if (match != null && match.group(2) == fileName) {
      return match.group(1)!.toLowerCase();
    }
  }
  return null;
}
