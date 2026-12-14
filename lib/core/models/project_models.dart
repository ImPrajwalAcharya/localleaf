import 'dart:typed_data';

class FileNode {
  const FileNode({
    required this.path,
    required this.name,
    required this.isDirectory,
    this.children = const [],
  });

  final String path;
  final String name;
  final bool isDirectory;
  final List<FileNode> children;
}

class OpenTab {
  const OpenTab({
    required this.path,
    required this.name,
    required this.content,
    required this.savedContent,
  });

  final String path;
  final String name;
  final String content;
  final String savedContent;

  bool get isDirty => content != savedContent;

  OpenTab copyWith({
    String? path,
    String? name,
    String? content,
    String? savedContent,
  }) {
    return OpenTab(
      path: path ?? this.path,
      name: name ?? this.name,
      content: content ?? this.content,
      savedContent: savedContent ?? this.savedContent,
    );
  }
}

enum LatexEngineType {
  latexmk('latexmk', 'latexmk (pdfLaTeX)', 'Automatic multi-pass via MiKTeX / TeX Live'),
  pdflatex('pdflatex', 'pdfLaTeX', 'Standard fast TeX engine'),
  xelatex('xelatex', 'XeLaTeX', 'Unicode & system fonts support'),
  tectonic('tectonic', 'Tectonic', 'Self-contained modern TeX engine');

  const LatexEngineType(this.executable, this.label, this.description);

  final String executable;
  final String label;
  final String description;
}

class EngineInfo {
  const EngineInfo({
    required this.type,
    required this.available,
    this.resolvedPath,
  });

  final LatexEngineType type;
  final bool available;
  final String? resolvedPath;
}

enum DiagnosticSeverity {
  error,
  warning,
  info,
}

class LatexDiagnostic {
  const LatexDiagnostic({
    required this.severity,
    required this.message,
    this.filePath,
    this.line,
    this.rawLine,
  });

  final DiagnosticSeverity severity;
  final String message;
  final String? filePath;
  final int? line;
  final String? rawLine;
}

enum CompileStatus {
  idle,
  compiling,
  success,
  error,
  cancelled,
}

class CompileResult {
  const CompileResult({
    required this.status,
    this.pdfBytes,
    this.pdfPath,
    this.synctexPath,
    this.rawLog = '',
    this.liveProgressText,
    this.diagnostics = const [],
    this.duration = Duration.zero,
    this.engine,
    this.timestamp,
  });

  final CompileStatus status;
  final Uint8List? pdfBytes;
  final String? pdfPath;
  final String? synctexPath;
  final String rawLog;
  final String? liveProgressText;
  final List<LatexDiagnostic> diagnostics;
  final Duration duration;
  final LatexEngineType? engine;
  final DateTime? timestamp;

  int get errorCount =>
      diagnostics.where((d) => d.severity == DiagnosticSeverity.error).length;

  int get warningCount =>
      diagnostics.where((d) => d.severity == DiagnosticSeverity.warning).length;

  static const empty = CompileResult(status: CompileStatus.idle);
}

class EditorJumpRequest {
  const EditorJumpRequest({
    required this.filePath,
    required this.line,
    required this.id,
  });

  final String filePath;
  final int line;
  final int id;
}

class AppSettings {
  const AppSettings({
    this.selectedEngine = LatexEngineType.pdflatex,
    this.autoCompile = true,
    this.autoCompileDelayMs = 1200,
    this.autoSnapshot = true,
    this.autoSnapshotIntervalMinutes = 2,
    this.darkMode = true,
    this.customBinaryPaths = const {},
    this.recentProjects = const [],
  });

  final LatexEngineType selectedEngine;
  final bool autoCompile;
  final int autoCompileDelayMs;
  final bool autoSnapshot;
  final int autoSnapshotIntervalMinutes;
  final bool darkMode;
  final Map<LatexEngineType, String> customBinaryPaths;
  final List<String> recentProjects;

  AppSettings copyWith({
    LatexEngineType? selectedEngine,
    bool? autoCompile,
    int? autoCompileDelayMs,
    bool? autoSnapshot,
    int? autoSnapshotIntervalMinutes,
    bool? darkMode,
    Map<LatexEngineType, String>? customBinaryPaths,
    List<String>? recentProjects,
  }) {
    return AppSettings(
      selectedEngine: selectedEngine ?? this.selectedEngine,
      autoCompile: autoCompile ?? this.autoCompile,
      autoCompileDelayMs: autoCompileDelayMs ?? this.autoCompileDelayMs,
      autoSnapshot: autoSnapshot ?? this.autoSnapshot,
      autoSnapshotIntervalMinutes:
          autoSnapshotIntervalMinutes ?? this.autoSnapshotIntervalMinutes,
      darkMode: darkMode ?? this.darkMode,
      customBinaryPaths: customBinaryPaths ?? this.customBinaryPaths,
      recentProjects: recentProjects ?? this.recentProjects,
    );
  }
}
