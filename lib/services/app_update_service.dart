import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import '../core/app_release.dart';

const appReleasesUrl =
    'https://api.github.com/repos/sasogu/radar-local/releases?per_page=10';

/// Finds, downloads and hands new APKs to the Android package installer.
/// Only Android sideloaded builds use it; the installer itself refuses an
/// APK signed with a different key than the installed app.
class AppUpdateService {
  static const _channel = MethodChannel('org.daizan.radar_local/installer');

  static bool get supported => Platform.isAndroid;

  Future<String> currentVersion() async =>
      (await PackageInfo.fromPlatform()).version;

  /// Returns the newest installable release, or null if the app is current.
  Future<AppRelease?> check() async {
    if (!supported) return null;
    final client = http.Client();
    try {
      final response = await client
          .get(
            Uri.parse(appReleasesUrl),
            headers: const {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final abi = await _channel.invokeMethod<String>('abi') ?? '';
      return newestRelease(
        jsonDecode(response.body) as List<dynamic>,
        current: await currentVersion(),
        abi: abi,
      );
    } finally {
      client.close();
    }
  }

  /// Downloads the APK, checks its SHA-256 against the release's
  /// `SHA256SUMS` and returns the file ready to install.
  Future<File> download(
    AppRelease release, {
    void Function(double fraction)? onProgress,
  }) async {
    final client = http.Client();
    final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final file = File('${dir.path}/${release.apkName}');
    try {
      final sumsResponse = await client
          .get(release.sumsUrl)
          .timeout(const Duration(seconds: 20));
      if (sumsResponse.statusCode != 200) {
        throw HttpException('HTTP ${sumsResponse.statusCode}');
      }
      final expected = checksumFor(sumsResponse.body, release.apkName);
      if (expected == null) {
        throw const FormatException('Checksum missing');
      }
      final streamed = await client
          .send(http.Request('GET', release.apkUrl))
          .timeout(const Duration(seconds: 20));
      if (streamed.statusCode != 200) {
        throw HttpException('HTTP ${streamed.statusCode}');
      }
      final total = streamed.contentLength ?? release.apkSize;
      final sink = file.openWrite();
      final hash = Sha256().newHashSink();
      var received = 0;
      try {
        await for (final chunk in streamed.stream.timeout(
          const Duration(seconds: 30),
        )) {
          received += chunk.length;
          if (received > 200 * 1024 * 1024) {
            throw const FormatException('APK too large');
          }
          sink.add(chunk);
          hash.add(chunk);
          if (total > 0) onProgress?.call(received / total);
        }
      } finally {
        await sink.close();
      }
      hash.close();
      final actual = (await hash.hash()).bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      if (actual != expected) {
        throw const FormatException('Checksum mismatch');
      }
      return file;
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    } finally {
      client.close();
    }
  }

  /// Whether Android lets this app open the package installer.
  Future<bool> canInstall() async =>
      await _channel.invokeMethod<bool>('canInstall') ?? false;

  /// Opens the system screen to allow installing apps from Radar Local.
  Future<void> openInstallPermission() =>
      _channel.invokeMethod<void>('openInstallPermission');

  Future<void> install(File apk) =>
      _channel.invokeMethod<void>('install', {'path': apk.path});
}
