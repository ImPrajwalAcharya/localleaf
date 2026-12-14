import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:localleaf/features/history/git_history_service.dart';
import 'package:localleaf/features/workspace/workspace_service.dart';
import 'package:path/path.dart' as p;

void main() {
  group('GitHistoryService', () {
    final service = GitHistoryService();

    test('parseUnifiedDiff classifies headers, hunks, added, removed, context',
        () {
      const raw = '''
diff --git a/main.tex b/main.tex
--- a/main.tex
+++ b/main.tex
@@ -1,3 +1,3 @@
 \\section{Intro}
-Old sentence.
+New sentence.
 \\end{document}
''';

      final lines = service.parseUnifiedDiff(raw);
      expect(lines[0].kind, DiffLineKind.fileHeader);
      expect(lines[1].kind, DiffLineKind.fileHeader);
      expect(lines[2].kind, DiffLineKind.fileHeader);
      expect(lines[3].kind, DiffLineKind.hunk);
      expect(lines[4].kind, DiffLineKind.context);
      expect(lines[5].kind, DiffLineKind.removed);
      expect(lines[6].kind, DiffLineKind.added);
    });

    test('initializes repo, commits snapshots, diffs, and restores', () async {
      if (!await service.isGitAvailable()) return;

      final tempDir = await Directory.systemTemp.createTemp('localleaf_git_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final mainTex = File(p.join(tempDir.path, 'main.tex'));
      await mainTex.writeAsString('Version 1\n');

      await service.initRepository(tempDir.path);
      final snap1 = await service.loadSnapshot(tempDir.path);
      expect(snap1.isRepo, isTrue);
      expect(snap1.commits.length, 1);

      await mainTex.writeAsString('Version 2\n');
      final created = await service.createSnapshot(tempDir.path, 'Second rev');
      expect(created, isTrue);

      final snap2 = await service.loadSnapshot(tempDir.path);
      expect(snap2.commits.length, 2);
      expect(snap2.commits.first.message, 'Second rev');

      final diff = await service.getCommitDiff(
        tempDir.path,
        snap2.commits.first.hash,
      );
      expect(diff, contains('-Version 1'));
      expect(diff, contains('+Version 2'));

      // Restore back to Version 1 commit
      await service.restoreCommit(tempDir.path, snap2.commits.last.hash);
      expect((await mainTex.readAsString()).trim(), 'Version 1');
    });
  });

  group('WorkspaceService.importAssets', () {
    final workspaceService = WorkspaceService();

    test('copies images into images/ and deduplicates collisions', () async {
      final projectDir =
          await Directory.systemTemp.createTemp('localleaf_proj_');
      final srcDir = await Directory.systemTemp.createTemp('localleaf_src_');
      addTearDown(() async {
        if (await projectDir.exists()) await projectDir.delete(recursive: true);
        if (await srcDir.exists()) await srcDir.delete(recursive: true);
      });

      final imgFile = File(p.join(srcDir.path, 'plot.png'));
      await imgFile.writeAsBytes([137, 80, 78, 71]);

      final first =
          await workspaceService.importAssets(projectDir.path, [imgFile.path]);
      expect(first, ['images/plot.png']);

      final second =
          await workspaceService.importAssets(projectDir.path, [imgFile.path]);
      expect(second, ['images/plot_1.png']);
    });

    test('moves files between folders and back to root, preventing invalid moves',
        () async {
      final projectDir =
          await Directory.systemTemp.createTemp('localleaf_move_');
      addTearDown(() async {
        if (await projectDir.exists()) await projectDir.delete(recursive: true);
      });

      final folderA = await workspaceService.createFolder(projectDir.path, 'a');
      final folderB = await workspaceService.createFolder(projectDir.path, 'b');
      final fileInRoot =
          await workspaceService.createFile(projectDir.path, 'chapter.tex');

      // Cannot move into current parent or into itself
      expect(workspaceService.canMoveEntity(fileInRoot, projectDir.path), isFalse);
      expect(workspaceService.canMoveEntity(folderA, folderA), isFalse);

      // Move root -> a/
      final movedToA = await workspaceService.moveEntity(fileInRoot, folderA);
      expect(movedToA, p.join(folderA, 'chapter.tex'));
      expect(await File(movedToA!).exists(), isTrue);

      // Move a/ -> b/
      final movedToB = await workspaceService.moveEntity(movedToA, folderB);
      expect(movedToB, p.join(folderB, 'chapter.tex'));
      expect(await File(movedToB!).exists(), isTrue);

      // Move b/ -> project root
      final movedToRoot =
          await workspaceService.moveEntity(movedToB, projectDir.path);
      expect(movedToRoot, p.join(projectDir.path, 'chapter.tex'));
      expect(await File(movedToRoot!).exists(), isTrue);

      // Move folder a/ into b/ and ensure b/ cannot be moved into its own child a/
      final movedFolderA = await workspaceService.moveEntity(folderA, folderB);
      expect(movedFolderA, p.join(folderB, 'a'));
      expect(workspaceService.canMoveEntity(folderB, movedFolderA!), isFalse);
    });
  });
}
