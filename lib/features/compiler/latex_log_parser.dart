import '../../core/models/project_models.dart';

class LatexLogParser {
  // Matches `-file-line-error` lines such as:
  //   ./main.tex:24: Undefined control sequence.
  //   C:\proj\main.tex:10: Missing $ inserted.
  //   sections/intro.tex:5: LaTeX Error: Environment foo undefined.
  static final RegExp _fileLineErrorRegex = RegExp(
    r'^(?:error:\s*)?((?:[a-zA-Z]:[\\/])?[^\s:]+\.(?:tex|sty|cls|bib|ltx)):(\d+):\s*(.+)$',
  );

  // Matches classic TeX error lines starting with `! `
  static final RegExp _bangErrorRegex = RegExp(r'^!\s+(.+)$');

  // Matches TeX line context `l.42 ...`
  static final RegExp _lineContextRegex = RegExp(r'^l\.(\d+)\s*(.*)$');

  // Matches LaTeX / Package / Class warnings
  static final RegExp _latexWarningRegex = RegExp(
    r'^(?:LaTeX|Package\s+\S+|Class\s+\S+)\s+Warning:\s*(.+)$',
  );

  static final RegExp _inputLineRegex = RegExp(r'on input line (\d+)');

  // Matches Overfull / Underfull hbox/vbox warnings
  static final RegExp _boxWarningRegex = RegExp(
    r'^((?:Overfull|Underfull)\s+\\[hv]box\b.+?)(?:at lines? (\d+)(?:--\d+)?)?\.?$',
  );

  // Matches Tectonic generic errors `error: ...`
  static final RegExp _tectonicErrorRegex = RegExp(r'^error:\s*(.+)$');

  List<LatexDiagnostic> parse(String logOutput, {String? defaultFilePath}) {
    final lines = logOutput.split(RegExp(r'\r?\n'));
    final diagnostics = <LatexDiagnostic>[];
    final seen = <String>{};

    void addUnique(LatexDiagnostic diag) {
      final key =
          '${diag.severity.name}|${diag.filePath ?? ''}|${diag.line ?? ''}|${diag.message}';
      if (seen.add(key)) {
        diagnostics.add(diag);
      }
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trimRight();
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;

      final fileLineMatch = _fileLineErrorRegex.firstMatch(trimmed);
      if (fileLineMatch != null) {
        final rawFile = fileLineMatch.group(1)!;
        final lineNum = int.tryParse(fileLineMatch.group(2)!);
        final msg = fileLineMatch.group(3)!.trim();
        addUnique(
          LatexDiagnostic(
            severity: DiagnosticSeverity.error,
            filePath: _normalizePathToken(rawFile),
            line: lineNum,
            message: msg,
            rawLine: line,
          ),
        );
        continue;
      }

      final bangMatch = _bangErrorRegex.firstMatch(trimmed);
      if (bangMatch != null) {
        final msg = bangMatch.group(1)!.trim();
        int? lineNum;
        for (var j = i + 1; j < lines.length && j <= i + 6; j++) {
          final ctxMatch = _lineContextRegex.firstMatch(lines[j].trim());
          if (ctxMatch != null) {
            lineNum = int.tryParse(ctxMatch.group(1)!);
            break;
          }
        }
        addUnique(
          LatexDiagnostic(
            severity: DiagnosticSeverity.error,
            filePath: defaultFilePath,
            line: lineNum,
            message: msg,
            rawLine: line,
          ),
        );
        continue;
      }

      final warningMatch = _latexWarningRegex.firstMatch(trimmed);
      if (warningMatch != null) {
        var msg = warningMatch.group(1)!.trim();
        int? lineNum = _extractInputLine(msg);
        if (lineNum == null && i + 1 < lines.length) {
          final nextLine = lines[i + 1].trim();
          final nextLineNum = _extractInputLine(nextLine);
          if (nextLineNum != null) {
            lineNum = nextLineNum;
            msg = '$msg $nextLine';
          }
        }
        addUnique(
          LatexDiagnostic(
            severity: DiagnosticSeverity.warning,
            filePath: defaultFilePath,
            line: lineNum,
            message: msg,
            rawLine: line,
          ),
        );
        continue;
      }

      final boxMatch = _boxWarningRegex.firstMatch(trimmed);
      if (boxMatch != null) {
        final msg = boxMatch.group(1)!.trim();
        final lineNum =
            boxMatch.group(2) != null ? int.tryParse(boxMatch.group(2)!) : null;
        addUnique(
          LatexDiagnostic(
            severity: DiagnosticSeverity.warning,
            filePath: defaultFilePath,
            line: lineNum,
            message: msg,
            rawLine: line,
          ),
        );
        continue;
      }

      final tectonicMatch = _tectonicErrorRegex.firstMatch(trimmed);
      if (tectonicMatch != null) {
        addUnique(
          LatexDiagnostic(
            severity: DiagnosticSeverity.error,
            filePath: defaultFilePath,
            message: tectonicMatch.group(1)!.trim(),
            rawLine: line,
          ),
        );
        continue;
      }

      if (trimmed.startsWith('Sorry, but ') &&
          trimmed.contains('did not succeed')) {
        var detail = trimmed;
        for (var j = i + 1; j < lines.length && j <= i + 4; j++) {
          final next = lines[j].trim();
          if (next.isNotEmpty) {
            detail = next;
            break;
          }
        }
        addUnique(
          LatexDiagnostic(
            severity: DiagnosticSeverity.error,
            message: detail,
            rawLine: line,
          ),
        );
      }
    }

    return diagnostics;
  }

  int? _extractInputLine(String text) {
    final match = _inputLineRegex.firstMatch(text);
    return match != null ? int.tryParse(match.group(1)!) : null;
  }

  String _normalizePathToken(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('./') || cleaned.startsWith(r'.\')) {
      cleaned = cleaned.substring(2);
    }
    return cleaned;
  }
}
