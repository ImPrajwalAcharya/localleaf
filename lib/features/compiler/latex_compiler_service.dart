import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../core/models/project_models.dart';
import 'latex_log_parser.dart';
import 'tectonic_installer_service.dart';

class CompilerCommand {
  const CompilerCommand({
    required this.executable,
    required this.arguments,
    required this.workingDirectory,
    required this.expectedPdfPath,
  });

  final String executable;
  final List<String> arguments;
  final String workingDirectory;
  final String expectedPdfPath;
}

class LatexCompilerService {
  LatexCompilerService({
    LatexLogParser? parser,
    TectonicInstallerService? tectonicInstaller,
  })  : _parser = parser ?? LatexLogParser(),
        _tectonicInstaller = tectonicInstaller ?? TectonicInstallerService();

  final LatexLogParser _parser;
  final TectonicInstallerService _tectonicInstaller;
  Process? _activeProcess;
  bool _cancelRequested = false;

  static const String buildDirName = '.build';

  CompilerCommand buildCommand({
    required LatexEngineType engine,
    required String projectDir,
    required String rootTexFile,
    String? customExecutablePath,
  }) {
    final executable = (customExecutablePath != null &&
            customExecutablePath.trim().isNotEmpty)
        ? customExecutablePath.trim()
        : engine.executable;

    final relativeTex = p.relative(rootTexFile, from: projectDir);
    final stem = p.basenameWithoutExtension(rootTexFile);
    final buildDir = p.join(projectDir, buildDirName);
    final expectedPdfPath = p.join(buildDir, '$stem.pdf');

    late final List<String> args;
    switch (engine) {
      case LatexEngineType.latexmk:
        args = [
          '-pdf',
          '-interaction=nonstopmode',
          '-file-line-error',
          '-synctex=1',
          '-outdir=$buildDirName',
          relativeTex,
        ];
      case LatexEngineType.pdflatex:
        args = [
          '-interaction=nonstopmode',
          '-file-line-error',
          '-synctex=1',
          '-output-directory=$buildDirName',
          relativeTex,
        ];
      case LatexEngineType.xelatex:
        args = [
          '-interaction=nonstopmode',
          '-file-line-error',
          '-synctex=1',
          '-output-directory=$buildDirName',
          relativeTex,
        ];
      case LatexEngineType.tectonic:
        args = [
          '-X',
          'compile',
          '--outdir',
          buildDirName,
          '--synctex',
          relativeTex,
        ];
    }

    return CompilerCommand(
      executable: executable,
      arguments: args,
      workingDirectory: projectDir,
      expectedPdfPath: expectedPdfPath,
    );
  }

  Future<List<EngineInfo>> detectEngines(
    Map<LatexEngineType, String> customPaths,
  ) async {
    final results = <EngineInfo>[];
    for (final engine in LatexEngineType.values) {
      final custom = customPaths[engine];
      if (custom != null && custom.trim().isNotEmpty) {
        final exists = await File(custom.trim()).exists();
        results.add(
          EngineInfo(
            type: engine,
            available: exists,
            resolvedPath: exists ? custom.trim() : null,
          ),
        );
        continue;
      }

      var resolved = await _findExecutableOnPath(engine.executable);
      if (engine == LatexEngineType.tectonic && resolved == null) {
        resolved = await _tectonicInstaller.findManagedOrBundledTectonic();
      }
      if (engine == LatexEngineType.latexmk && resolved != null) {
        final perlPath = await _findExecutableOnPath('perl');
        if (perlPath == null) {
          results.add(
            EngineInfo(
              type: engine,
              available: false,
              resolvedPath: '$resolved (requires Perl)',
            ),
          );
          continue;
        }
      }
      results.add(
        EngineInfo(
          type: engine,
          available: resolved != null,
          resolvedPath: resolved,
        ),
      );
    }
    return results;
  }

  Future<String?> _findExecutableOnPath(String executable) async {
    try {
      final lookupCmd = Platform.isWindows ? 'where' : 'which';
      final result = await Process.run(lookupCmd, [executable]);
      if (result.exitCode == 0) {
        final output = (result.stdout as String).trim();
        if (output.isNotEmpty) {
          return output.split(RegExp(r'\r?\n')).first.trim();
        }
      }
    } catch (_) {}
    return null;
  }

  void cancelCurrent() {
    if (_activeProcess != null) {
      _cancelRequested = true;
      _activeProcess?.kill();
    }
  }

  Future<bool> cleanBuildCache(String projectDir) async {
    cancelCurrent();
    final buildDir = Directory(p.join(projectDir, buildDirName));
    if (await buildDir.exists()) {
      await buildDir.delete(recursive: true);
      return true;
    }
    return false;
  }

  Future<int> _runSingleProcess({
    required String executable,
    required List<String> arguments,
    required String workingDirectory,
    required StringBuffer logBuffer,
    Map<String, String>? environment,
    void Function(String chunk)? onOutputChunk,
  }) async {
    final header = '\$ $executable ${arguments.join(' ')}\n\n';
    logBuffer.write(header);
    onOutputChunk?.call(header);

    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: workingDirectory,
      environment: environment,
    );
    _activeProcess = process;

    final stdoutFuture = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach((chunk) {
      logBuffer.write(chunk);
      onOutputChunk?.call(chunk);
    });
    final stderrFuture = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .forEach((chunk) {
      logBuffer.write(chunk);
      onOutputChunk?.call(chunk);
    });

    final exitCode = await process.exitCode;
    await Future.wait([stdoutFuture, stderrFuture]);

    if (_activeProcess == process) {
      _activeProcess = null;
    }
    logBuffer.writeln('');
    return exitCode;
  }

  bool _needsAnotherPass(String passOutput) {
    return passOutput.contains('Rerun to get cross-references right') ||
        passOutput.contains('Label(s) may have changed') ||
        passOutput.contains('There were undefined references') ||
        passOutput.contains('There were undefined citations') ||
        passOutput.contains('Rerun to get outlines right');
  }

  Future<void> _syncBibAssetsToBuildDir(
    String projectDir,
    String buildDirPath,
  ) async {
    final root = Directory(projectDir);
    if (!await root.exists()) return;

    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: projectDir);
      final segments = p.split(rel);
      if (segments.contains(buildDirName) || segments.contains('.git')) {
        continue;
      }
      final ext = p.extension(entity.path).toLowerCase();
      if (ext != '.bib' && ext != '.bst') continue;

      final destPath = p.join(buildDirPath, rel);
      final destFile = File(destPath);
      await destFile.parent.create(recursive: true);
      await entity.copy(destPath);
    }
  }

  Future<CompileResult> compile({
    required LatexEngineType engine,
    required String projectDir,
    required String rootTexFile,
    String? customExecutablePath,
    void Function(String rawLog, String? latestLine)? onLogUpdate,
  }) async {
    cancelCurrent();
    _cancelRequested = false;

    final stopwatch = Stopwatch()..start();
    final buildDir = Directory(p.join(projectDir, buildDirName));
    if (!await buildDir.exists()) {
      await buildDir.create(recursive: true);
    }

    var effectiveCustomPath = customExecutablePath;
    if (engine == LatexEngineType.tectonic &&
        (effectiveCustomPath == null || effectiveCustomPath.trim().isEmpty)) {
      final onPath = await _findExecutableOnPath(engine.executable);
      if (onPath == null) {
        effectiveCustomPath =
            await _tectonicInstaller.findManagedOrBundledTectonic();
      }
    }

    final command = buildCommand(
      engine: engine,
      projectDir: projectDir,
      rootTexFile: rootTexFile,
      customExecutablePath: effectiveCustomPath,
    );

    final stem = p.basenameWithoutExtension(rootTexFile);
    final synctexFilePath = p.join(buildDir.path, '$stem.synctex.gz');
    final logBuffer = StringBuffer();
    DateTime lastEmit = DateTime.fromMillisecondsSinceEpoch(0);

    void handleChunk(String chunk) {
      if (onLogUpdate == null) return;
      final now = DateTime.now();
      if (now.difference(lastEmit).inMilliseconds < 180) return;
      lastEmit = now;

      final lines = chunk
          .split(RegExp(r'\r?\n'))
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      final latestLine = lines.isNotEmpty ? lines.last : null;
      onLogUpdate(logBuffer.toString(), latestLine);
    }

    try {
      final pass1Buffer = StringBuffer();
      var exitCode = await _runSingleProcess(
        executable: command.executable,
        arguments: command.arguments,
        workingDirectory: command.workingDirectory,
        logBuffer: pass1Buffer,
        onOutputChunk: (chunk) {
          logBuffer.write(chunk);
          handleChunk(chunk);
        },
      );

      // For pdflatex / xelatex, automatically handle BibTeX / Biber and multi-pass refs.
      if (!_cancelRequested &&
          (engine == LatexEngineType.pdflatex ||
              engine == LatexEngineType.xelatex)) {
        var ranBibTool = false;
        final bcfFile = File(p.join(buildDir.path, '$stem.bcf'));
        final auxFile = File(p.join(buildDir.path, '$stem.aux'));

        if (await bcfFile.exists()) {
          // biblatex + biber workflow
          final biberExe = await _findExecutableOnPath('biber');
          if (biberExe != null && !_cancelRequested) {
            await _syncBibAssetsToBuildDir(projectDir, buildDir.path);
            await _runSingleProcess(
              executable: biberExe,
              arguments: [stem],
              workingDirectory: buildDir.path,
              logBuffer: logBuffer,
            );
            ranBibTool = true;
          }
        } else if (await auxFile.exists()) {
          // classic BibTeX workflow
          final auxContent = await auxFile.readAsString();
          if (auxContent.contains(r'\bibdata{')) {
            final bibtexExe = await _findExecutableOnPath('bibtex');
            if (bibtexExe != null && !_cancelRequested) {
              await _syncBibAssetsToBuildDir(projectDir, buildDir.path);
              final sep = Platform.isWindows ? ';' : ':';
              final existingBibInputs = Platform.environment['BIBINPUTS'] ?? '';
              final bibInputs = existingBibInputs.isEmpty
                  ? '$projectDir$sep'
                  : '$projectDir$sep$existingBibInputs';
              await _runSingleProcess(
                executable: bibtexExe,
                arguments: [stem],
                workingDirectory: buildDir.path,
                logBuffer: logBuffer,
                environment: {'BIBINPUTS': bibInputs},
              );
              ranBibTool = true;
            }
          }
        }

        if (!_cancelRequested &&
            (ranBibTool ||
                (exitCode == 0 && _needsAnotherPass(pass1Buffer.toString())))) {
          final pass2Buffer = StringBuffer();
          exitCode = await _runSingleProcess(
            executable: command.executable,
            arguments: command.arguments,
            workingDirectory: command.workingDirectory,
            logBuffer: pass2Buffer,
          );
          logBuffer.write(pass2Buffer.toString());

          if (!_cancelRequested &&
              (ranBibTool ||
                  (exitCode == 0 &&
                      _needsAnotherPass(pass2Buffer.toString())))) {
            final pass3Buffer = StringBuffer();
            exitCode = await _runSingleProcess(
              executable: command.executable,
              arguments: command.arguments,
              workingDirectory: command.workingDirectory,
              logBuffer: pass3Buffer,
            );
            logBuffer.write(pass3Buffer.toString());
          }
        }
      }

      stopwatch.stop();
      final rawLog = logBuffer.toString();

      if (_cancelRequested) {
        return CompileResult(
          status: CompileStatus.cancelled,
          rawLog: rawLog,
          duration: stopwatch.elapsed,
          engine: engine,
          timestamp: DateTime.now(),
        );
      }

      final diagnostics = _parser.parse(
        rawLog,
        defaultFilePath: p.relative(rootTexFile, from: projectDir),
      );

      final pdfFile = File(command.expectedPdfPath);
      Uint8List? pdfBytes;
      if (await pdfFile.exists()) {
        pdfBytes = await pdfFile.readAsBytes();
      }

      final synctexExists = await File(synctexFilePath).exists();

      return CompileResult(
        status: (exitCode == 0 && pdfBytes != null)
            ? CompileStatus.success
            : CompileStatus.error,
        pdfBytes: pdfBytes,
        pdfPath: pdfBytes != null ? command.expectedPdfPath : null,
        synctexPath: synctexExists ? synctexFilePath : null,
        rawLog: rawLog,
        diagnostics: diagnostics,
        duration: stopwatch.elapsed,
        engine: engine,
        timestamp: DateTime.now(),
      );
    } on ProcessException catch (e) {
      stopwatch.stop();
      _activeProcess = null;
      final message =
          'Failed to start "${command.executable}": ${e.message}. '
          'Verify it is installed or configure its path in Settings.';
      return CompileResult(
        status: CompileStatus.error,
        rawLog: '${logBuffer.toString()}\n$message',
        diagnostics: [
          LatexDiagnostic(
            severity: DiagnosticSeverity.error,
            message: message,
          ),
        ],
        duration: stopwatch.elapsed,
        engine: engine,
        timestamp: DateTime.now(),
      );
    }
  }
}
