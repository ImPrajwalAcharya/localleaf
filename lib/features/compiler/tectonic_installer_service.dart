import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class TectonicInstallState {
  const TectonicInstallState({
    this.isInstalling = false,
    this.progress,
    this.statusMessage,
    this.error,
  });

  final bool isInstalling;
  final double? progress;
  final String? statusMessage;
  final String? error;

  static const idle = TectonicInstallState();
}

class TectonicInstallerService {
  static const String _latestReleaseApi =
      'https://api.github.com/repos/tectonic-typesetting/tectonic/releases/latest';

  String get _binaryName => Platform.isWindows ? 'tectonic.exe' : 'tectonic';

  /// Returns the app-managed Tectonic binary path if it exists.
  Future<String?> findManagedOrBundledTectonic() async {
    // 1. Check bundled binary next to the app executable (for release packages).
    final exeDir = p.dirname(Platform.resolvedExecutable);
    final bundledCandidates = [
      p.join(exeDir, _binaryName),
      p.join(exeDir, 'engines', _binaryName),
    ];
    for (final candidate in bundledCandidates) {
      if (await File(candidate).exists()) {
        return candidate;
      }
    }

    // 2. Check app support directory (downloaded via one-click installer).
    try {
      final managed = await managedBinaryPath();
      if (await File(managed).exists()) {
        return managed;
      }
    } catch (_) {}

    return null;
  }

  Future<String> managedBinaryPath() async {
    final supportDir = await getApplicationSupportDirectory();
    return p.join(supportDir.path, 'engines', _binaryName);
  }

  String _assetSuffixForCurrentPlatform() {
    if (Platform.isWindows) {
      return 'x86_64-pc-windows-msvc.zip';
    }
    if (Platform.isMacOS) {
      return 'apple-darwin.tar.gz';
    }
    return 'x86_64-unknown-linux-gnu.tar.gz';
  }

  /// Downloads the latest official Tectonic release and extracts the binary
  /// into LocalLeaf's application support folder.
  Future<String> downloadAndInstall({
    void Function(double? progress, String status)? onProgress,
  }) async {
    onProgress?.call(null, 'Checking latest Tectonic release...');

    final releaseResp = await http.get(
      Uri.parse(_latestReleaseApi),
      headers: const {'Accept': 'application/vnd.github+json'},
    );
    if (releaseResp.statusCode != 200) {
      throw HttpException(
        'GitHub API returned ${releaseResp.statusCode}',
        uri: Uri.parse(_latestReleaseApi),
      );
    }

    final json = jsonDecode(releaseResp.body) as Map<String, dynamic>;
    final assets = (json['assets'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    final suffix = _assetSuffixForCurrentPlatform();
    Map<String, dynamic>? matchedAsset;
    for (final asset in assets) {
      final name = (asset['name'] as String? ?? '').toLowerCase();
      if (name.endsWith(suffix)) {
        matchedAsset = asset;
        break;
      }
    }

    if (matchedAsset == null) {
      throw StateError(
        'Could not find a Tectonic release archive matching "$suffix".',
      );
    }

    final downloadUrl = matchedAsset['browser_download_url'] as String;
    final assetName = matchedAsset['name'] as String;
    onProgress?.call(0.0, 'Downloading $assetName...');

    final client = http.Client();
    final bytes = <int>[];
    try {
      final request = http.Request('GET', Uri.parse(downloadUrl));
      final streamed = await client.send(request);
      if (streamed.statusCode != 200) {
        throw HttpException(
          'Failed to download Tectonic (HTTP ${streamed.statusCode})',
          uri: Uri.parse(downloadUrl),
        );
      }

      final totalBytes = streamed.contentLength ?? 0;
      var received = 0;
      await for (final chunk in streamed.stream) {
        bytes.addAll(chunk);
        received += chunk.length;
        if (totalBytes > 0) {
          final pct = (received / totalBytes).clamp(0.0, 1.0);
          final mb = (received / (1024 * 1024)).toStringAsFixed(1);
          final totalMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
          onProgress?.call(pct, 'Downloading Tectonic ($mb / $totalMb MB)...');
        }
      }
    } finally {
      client.close();
    }

    onProgress?.call(null, 'Extracting $_binaryName...');

    final Archive archive;
    if (assetName.endsWith('.zip')) {
      archive = ZipDecoder().decodeBytes(bytes);
    } else if (assetName.endsWith('.tar.gz')) {
      final tarBytes = GZipDecoder().decodeBytes(bytes);
      archive = TarDecoder().decodeBytes(tarBytes);
    } else {
      throw UnsupportedError('Unsupported archive format: $assetName');
    }

    ArchiveFile? binaryEntry;
    for (final file in archive.files) {
      if (!file.isFile) continue;
      if (p.basename(file.name).toLowerCase() == _binaryName.toLowerCase()) {
        binaryEntry = file;
        break;
      }
    }

    if (binaryEntry == null) {
      throw StateError('Archive did not contain $_binaryName.');
    }

    final destPath = await managedBinaryPath();
    final destFile = File(destPath);
    await destFile.parent.create(recursive: true);
    await destFile.writeAsBytes(binaryEntry.content as List<int>, flush: true);

    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', destPath]);
    }

    onProgress?.call(1.0, 'Tectonic installed!');
    return destPath;
  }
}

final tectonicInstallerServiceProvider = Provider<TectonicInstallerService>(
  (ref) => TectonicInstallerService(),
);

class TectonicInstallNotifier extends Notifier<TectonicInstallState> {
  @override
  TectonicInstallState build() => TectonicInstallState.idle;

  Future<String?> install() async {
    if (state.isInstalling) return null;
    state = const TectonicInstallState(
      isInstalling: true,
      statusMessage: 'Preparing download...',
    );

    try {
      final service = ref.read(tectonicInstallerServiceProvider);
      final installedPath = await service.downloadAndInstall(
        onProgress: (progress, status) {
          state = TectonicInstallState(
            isInstalling: true,
            progress: progress,
            statusMessage: status,
          );
        },
      );
      state = const TectonicInstallState(
        isInstalling: false,
        progress: 1.0,
        statusMessage: 'Tectonic installed successfully',
      );
      return installedPath;
    } catch (e) {
      state = TectonicInstallState(
        isInstalling: false,
        error: e.toString(),
      );
      return null;
    }
  }
}

final tectonicInstallProvider =
    NotifierProvider<TectonicInstallNotifier, TectonicInstallState>(
  TectonicInstallNotifier.new,
);
