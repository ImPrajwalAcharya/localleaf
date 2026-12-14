import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:localleaf/core/models/project_models.dart';
import 'package:localleaf/features/compiler/latex_compiler_service.dart';
import 'package:localleaf/features/workspace/project_templates.dart';
import 'package:localleaf/features/workspace/workspace_service.dart';
import 'package:path/path.dart' as p;

void main() {
  group('LatexCompilerService.buildCommand', () {
    final service = LatexCompilerService();
    final projectDir = p.join('d:', 'proj', 'sample_paper');
    final rootTex = p.join(projectDir, 'main.tex');

    test('builds latexmk command with isolated .build output directory', () {
      final cmd = service.buildCommand(
        engine: LatexEngineType.latexmk,
        projectDir: projectDir,
        rootTexFile: rootTex,
      );

      expect(cmd.executable, 'latexmk');
      expect(cmd.arguments, contains('-pdf'));
      expect(cmd.arguments, contains('-interaction=nonstopmode'));
      expect(cmd.arguments, contains('-file-line-error'));
      expect(cmd.arguments, contains('-outdir=.build'));
      expect(cmd.arguments.last, 'main.tex');
      expect(cmd.expectedPdfPath, p.join(projectDir, '.build', 'main.pdf'));
    });

    test('builds pdflatex and xelatex commands', () {
      final pdfCmd = service.buildCommand(
        engine: LatexEngineType.pdflatex,
        projectDir: projectDir,
        rootTexFile: rootTex,
      );
      expect(pdfCmd.executable, 'pdflatex');
      expect(pdfCmd.arguments, contains('-output-directory=.build'));

      final xeCmd = service.buildCommand(
        engine: LatexEngineType.xelatex,
        projectDir: projectDir,
        rootTexFile: rootTex,
      );
      expect(xeCmd.executable, 'xelatex');
      expect(xeCmd.arguments, contains('-output-directory=.build'));
    });

    test('builds tectonic command with custom executable path', () {
      final cmd = service.buildCommand(
        engine: LatexEngineType.tectonic,
        projectDir: projectDir,
        rootTexFile: rootTex,
        customExecutablePath: r'C:\tools\tectonic.exe',
      );

      expect(cmd.executable, r'C:\tools\tectonic.exe');
      expect(cmd.arguments, ['-X', 'compile', '--outdir', '.build', '--synctex', 'main.tex']);
      expect(cmd.expectedPdfPath, p.join(projectDir, '.build', 'main.pdf'));
    });

    test('compiles IEEE template with references.bib via pdflatex + bibtex',
        () async {
      final engines = await service.detectEngines(const {});
      final pdfAvail = engines
          .any((e) => e.type == LatexEngineType.pdflatex && e.available);
      if (!pdfAvail) return;

      final tempDir = await Directory.systemTemp.createTemp('localleaf_bib_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final ieeeTemplate =
          kProjectTemplates.firstWhere((t) => t.id == 'ieee');
      final mainTex = await WorkspaceService()
          .createProjectFromTemplate(tempDir.path, ieeeTemplate);

      final result = await service.compile(
        engine: LatexEngineType.pdflatex,
        projectDir: tempDir.path,
        rootTexFile: mainTex,
      );

      expect(result.status, CompileStatus.success, reason: result.rawLog);
      expect(result.pdfBytes, isNotNull);
      expect(result.pdfBytes!.isNotEmpty, isTrue);

      final bblFile = File(p.join(tempDir.path, '.build', 'main.bbl'));
      expect(await bblFile.exists(), isTrue);
      final bblContent = await bblFile.readAsString();
      expect(bblContent, contains('knuth1984tex'));
      expect(bblContent, contains('vaswani2017attention'));
    });
  });
}
