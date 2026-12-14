import 'package:flutter_test/flutter_test.dart';
import 'package:localleaf/core/models/project_models.dart';
import 'package:localleaf/features/compiler/latex_log_parser.dart';

void main() {
  group('LatexLogParser', () {
    final parser = LatexLogParser();

    test('parses file-line-error lines from MiKTeX / TeX Live', () {
      const log = '''
This is pdfTeX, Version 3.141592653
./main.tex:24: Undefined control sequence.
l.24 \\badcommand
sections/intro.tex:12: LaTeX Error: Environment foo undefined.
''';

      final diagnostics = parser.parse(log, defaultFilePath: 'main.tex');
      expect(diagnostics.length, 2);

      expect(diagnostics[0].severity, DiagnosticSeverity.error);
      expect(diagnostics[0].filePath, 'main.tex');
      expect(diagnostics[0].line, 24);
      expect(diagnostics[0].message, 'Undefined control sequence.');

      expect(diagnostics[1].severity, DiagnosticSeverity.error);
      expect(diagnostics[1].filePath, 'sections/intro.tex');
      expect(diagnostics[1].line, 12);
      expect(diagnostics[1].message, 'LaTeX Error: Environment foo undefined.');
    });

    test('parses classic TeX bang errors with line context', () {
      const log = '''
! Missing \$ inserted.
<inserted text>
                \$
l.42 Some math x^2
''';

      final diagnostics = parser.parse(log, defaultFilePath: 'main.tex');
      expect(diagnostics.length, 1);
      expect(diagnostics[0].severity, DiagnosticSeverity.error);
      expect(diagnostics[0].filePath, 'main.tex');
      expect(diagnostics[0].line, 42);
      expect(diagnostics[0].message, r'Missing $ inserted.');
    });

    test('parses LaTeX and Overfull box warnings', () {
      const log = '''
LaTeX Warning: Reference `eq:missing' on page 1 undefined on input line 18.
Overfull \\hbox (12.34pt too wide) in paragraph at lines 30--33
''';

      final diagnostics = parser.parse(log, defaultFilePath: 'main.tex');
      expect(diagnostics.length, 2);

      expect(diagnostics[0].severity, DiagnosticSeverity.warning);
      expect(diagnostics[0].line, 18);

      expect(diagnostics[1].severity, DiagnosticSeverity.warning);
      expect(diagnostics[1].line, 30);
    });

    test('deduplicates repeated multi-pass diagnostics', () {
      const log = '''
./main.tex:10: Undefined control sequence.
./main.tex:10: Undefined control sequence.
''';

      final diagnostics = parser.parse(log, defaultFilePath: 'main.tex');
      expect(diagnostics.length, 1);
    });
  });
}
