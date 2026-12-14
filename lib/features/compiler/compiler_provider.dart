import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/models/project_models.dart';
import '../history/history_provider.dart';
import '../settings/settings_provider.dart';
import '../workspace/workspace_provider.dart';
import 'latex_compiler_service.dart';

final latexCompilerServiceProvider = Provider<LatexCompilerService>(
  (ref) => LatexCompilerService(),
);

final availableEnginesProvider = FutureProvider<List<EngineInfo>>((ref) async {
  final customPaths = ref.watch(
    settingsProvider.select((s) => s.customBinaryPaths),
  );
  final service = ref.read(latexCompilerServiceProvider);
  return service.detectEngines(customPaths);
});

class CompilerNotifier extends Notifier<CompileResult> {
  Timer? _autoCompileTimer;
  DateTime? _lastAutoSnapshotAt;
  String? _lastAutoSnapshotProjectDir;

  LatexCompilerService get _service => ref.read(latexCompilerServiceProvider);

  @override
  CompileResult build() {
    final service = _service;
    ref.onDispose(() {
      _autoCompileTimer?.cancel();
      service.cancelCurrent();
    });
    return CompileResult.empty;
  }

  void scheduleAutoCompile() {
    final settings = ref.read(settingsProvider);
    if (!settings.autoCompile) return;

    _autoCompileTimer?.cancel();
    _autoCompileTimer = Timer(
      Duration(milliseconds: settings.autoCompileDelayMs),
      () => compileCurrentProject(),
    );
  }

  void cancelAutoCompile() {
    _autoCompileTimer?.cancel();
  }

  void cancelBuild() {
    _autoCompileTimer?.cancel();
    _service.cancelCurrent();
  }

  void reset() {
    _autoCompileTimer?.cancel();
    _service.cancelCurrent();
    state = CompileResult.empty;
  }

  Future<void> compileCurrentProject() async {
    _autoCompileTimer?.cancel();

    final workspace = ref.read(workspaceProvider);
    final projectDir = workspace.projectDir;
    final rootTex = workspace.rootTexFile;
    if (projectDir == null || rootTex == null) return;

    await ref.read(workspaceProvider.notifier).saveAllFiles();

    final settings = ref.read(settingsProvider);
    final engine = settings.selectedEngine;
    final customPath = settings.customBinaryPaths[engine];

    // Preserve previous PDF bytes while compiling so preview doesn't flicker.
    state = CompileResult(
      status: CompileStatus.compiling,
      pdfBytes: state.pdfBytes,
      pdfPath: state.pdfPath,
      synctexPath: state.synctexPath,
      rawLog: state.rawLog,
      diagnostics: state.diagnostics,
      engine: engine,
    );

    final result = await _service.compile(
      engine: engine,
      projectDir: projectDir,
      rootTexFile: rootTex,
      customExecutablePath: customPath,
      onLogUpdate: (liveLog, latestLine) {
        if (state.status != CompileStatus.compiling) return;
        state = CompileResult(
          status: CompileStatus.compiling,
          pdfBytes: state.pdfBytes,
          pdfPath: state.pdfPath,
          synctexPath: state.synctexPath,
          rawLog: liveLog,
          liveProgressText: latestLine ?? state.liveProgressText,
          diagnostics: state.diagnostics,
          engine: engine,
        );
      },
    );

    // If compilation failed and didn't produce a new PDF, keep showing the last good PDF.
    if (result.pdfBytes == null && state.pdfBytes != null) {
      state = CompileResult(
        status: result.status,
        pdfBytes: state.pdfBytes,
        pdfPath: state.pdfPath,
        synctexPath: state.synctexPath,
        rawLog: result.rawLog,
        diagnostics: result.diagnostics,
        duration: result.duration,
        engine: result.engine,
        timestamp: result.timestamp,
      );
    } else {
      state = result;
    }

    if (result.status == CompileStatus.success) {
      unawaited(_maybeAutoSnapshot(projectDir, rootTex));
    }
  }

  Future<void> _maybeAutoSnapshot(String projectDir, String rootTex) async {
    final settings = ref.read(settingsProvider);
    if (!settings.autoSnapshot) return;

    final now = DateTime.now();
    if (_lastAutoSnapshotProjectDir == projectDir &&
        _lastAutoSnapshotAt != null &&
        now.difference(_lastAutoSnapshotAt!) <
            Duration(minutes: settings.autoSnapshotIntervalMinutes)) {
      return;
    }

    final gitService = ref.read(gitHistoryServiceProvider);
    if (!await gitService.isRepository(projectDir)) return;

    final created = await gitService.createSnapshot(
      projectDir,
      '[Auto] Compiled ${p.basename(rootTex)}',
    );
    if (created) {
      _lastAutoSnapshotAt = now;
      _lastAutoSnapshotProjectDir = projectDir;
      ref.invalidate(historySnapshotProvider);
    }
  }
}

final compilerProvider = NotifierProvider<CompilerNotifier, CompileResult>(
  CompilerNotifier.new,
);
