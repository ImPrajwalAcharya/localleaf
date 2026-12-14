import 'dart:io';

import 'package:path/path.dart' as p;

import '../../core/models/project_models.dart';
import 'project_templates.dart';
import 'starter_template.dart';

class WorkspaceService {
  static const Set<String> _ignoredDirs = {
    '.build',
    '.git',
    '.vscode',
    '.idea',
    'node_modules',
  };

  static const Set<String> _ignoredExtensions = {
    '.aux',
    '.log',
    '.out',
    '.toc',
    '.fls',
    '.fdb_latexmk',
    '.gz',
    '.bbl',
    '.blg',
    '.nav',
    '.snm',
    '.vrb',
    '.lof',
    '.lot',
    '.bcf',
    '.run.xml',
  };

  Future<List<FileNode>> loadFileTree(String rootDir) async {
    final dir = Directory(rootDir);
    if (!await dir.exists()) {
      return const [];
    }
    return _scanDirectory(dir);
  }

  Future<List<FileNode>> _scanDirectory(Directory dir) async {
    final entities = await dir.list(followLinks: false).toList();
    final nodes = <FileNode>[];

    for (final entity in entities) {
      final name = p.basename(entity.path);
      if (name.startsWith('.') && _ignoredDirs.contains(name)) {
        continue;
      }
      if (entity is Directory) {
        if (_ignoredDirs.contains(name)) continue;
        final children = await _scanDirectory(entity);
        nodes.add(
          FileNode(
            path: entity.path,
            name: name,
            isDirectory: true,
            children: children,
          ),
        );
      } else if (entity is File) {
        if (name == '.DS_Store') continue;
        final ext = p.extension(name).toLowerCase();
        if (_ignoredExtensions.contains(ext) ||
            name.endsWith('.synctex.gz') ||
            name.endsWith('.run.xml')) {
          continue;
        }
        nodes.add(
          FileNode(
            path: entity.path,
            name: name,
            isDirectory: false,
          ),
        );
      }
    }

    nodes.sort((a, b) {
      if (a.isDirectory != b.isDirectory) {
        return a.isDirectory ? -1 : 1;
      }
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return nodes;
  }

  Future<String> createStarterProject(String targetDir) async {
    return createProjectFromTemplate(targetDir, kProjectTemplates.first);
  }

  Future<String> createProjectFromTemplate(
    String targetDir,
    ProjectTemplate template,
  ) async {
    final dir = Directory(targetDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    for (final entry in template.files.entries) {
      final segments = entry.key.split('/');
      final filePath = p.joinAll([targetDir, ...segments]);
      final file = File(filePath);
      if (!await file.exists()) {
        await file.create(recursive: true);
        await file.writeAsString(entry.value);
      }
    }

    final mainTexPath = p.join(targetDir, 'main.tex');
    final mainTexFile = File(mainTexPath);
    if (!await mainTexFile.exists()) {
      await mainTexFile.writeAsString(kStarterMainTex);
    }
    return mainTexPath;
  }

  Future<String?> detectRootTexFile(String rootDir) async {
    final mainCandidate = p.join(rootDir, 'main.tex');
    if (await File(mainCandidate).exists()) {
      return mainCandidate;
    }

    final texFiles = <File>[];
    final dir = Directory(rootDir);
    if (!await dir.exists()) return null;

    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is File && p.extension(entity.path).toLowerCase() == '.tex') {
        final rel = p.relative(entity.path, from: rootDir);
        final segments = p.split(rel);
        if (segments.any((s) => _ignoredDirs.contains(s))) continue;
        texFiles.add(entity);
      }
    }

    if (texFiles.isEmpty) return null;

    // Prefer top-level files first.
    texFiles.sort((a, b) {
      final depthA = p.split(p.relative(a.path, from: rootDir)).length;
      final depthB = p.split(p.relative(b.path, from: rootDir)).length;
      if (depthA != depthB) return depthA.compareTo(depthB);
      return a.path.compareTo(b.path);
    });

    for (final file in texFiles) {
      try {
        final content = await file.readAsString();
        if (content.contains(r'\documentclass')) {
          return file.path;
        }
      } catch (_) {}
    }

    return texFiles.first.path;
  }

  Future<String> readTextFile(String filePath) async {
    return File(filePath).readAsString();
  }

  Future<void> writeTextFile(String filePath, String content) async {
    await File(filePath).writeAsString(content);
  }

  Future<String> createFile(String parentDir, String fileName) async {
    final fullPath = p.join(parentDir, fileName);
    final file = File(fullPath);
    if (!await file.exists()) {
      await file.create(recursive: true);
    }
    return fullPath;
  }

  Future<String> createFolder(String parentDir, String folderName) async {
    final fullPath = p.join(parentDir, folderName);
    final dir = Directory(fullPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return fullPath;
  }

  Future<String> renameEntity(String oldPath, String newName) async {
    final parent = p.dirname(oldPath);
    final newPath = p.join(parent, newName);
    final type = await FileSystemEntity.type(oldPath);
    if (type == FileSystemEntityType.directory) {
      await Directory(oldPath).rename(newPath);
    } else if (type == FileSystemEntityType.file) {
      await File(oldPath).rename(newPath);
    }
    return newPath;
  }

  bool canMoveEntity(String sourcePath, String destinationDir) {
    final normSource = p.normalize(sourcePath);
    final normDest = p.normalize(destinationDir);
    if (normSource == normDest) return false;
    if (p.normalize(p.dirname(normSource)) == normDest) return false;
    if (p.isWithin(normSource, normDest)) return false;
    return true;
  }

  Future<String?> moveEntity(String sourcePath, String destinationDir) async {
    if (!canMoveEntity(sourcePath, destinationDir)) return null;

    final name = p.basename(sourcePath);
    final newPath = p.join(destinationDir, name);
    final destType = await FileSystemEntity.type(newPath);
    if (destType != FileSystemEntityType.notFound) {
      throw FileSystemException(
        'An item named "$name" already exists in destination',
        newPath,
      );
    }

    final type = await FileSystemEntity.type(sourcePath);
    if (type == FileSystemEntityType.directory) {
      await Directory(sourcePath).rename(newPath);
    } else if (type == FileSystemEntityType.file) {
      await File(sourcePath).rename(newPath);
    } else {
      return null;
    }
    return newPath;
  }

  Future<void> deleteEntity(String targetPath) async {
    final type = await FileSystemEntity.type(targetPath);
    if (type == FileSystemEntityType.directory) {
      await Directory(targetPath).delete(recursive: true);
    } else if (type == FileSystemEntityType.file) {
      await File(targetPath).delete();
    }
  }

  bool isImageFile(String filePath) {
    const imageExts = {'.png', '.jpg', '.jpeg', '.gif', '.webp', '.bmp'};
    return imageExts.contains(p.extension(filePath).toLowerCase());
  }

  /// Copies dropped or picked files into the project (images go into `images/`).
  /// Returns POSIX-style relative paths for easy use in LaTeX `\includegraphics`.
  Future<List<String>> importAssets(
    String projectDir,
    List<String> sourcePaths,
  ) async {
    final importedRelPaths = <String>[];

    for (final srcPath in sourcePaths) {
      final srcFile = File(srcPath);
      if (!await srcFile.exists()) continue;

      final isImg = isImageFile(srcPath);
      final targetDirPath =
          isImg ? p.join(projectDir, 'images') : projectDir;
      final targetDir = Directory(targetDirPath);
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }

      final baseName = p.basename(srcPath);
      final stem = p.basenameWithoutExtension(baseName);
      final ext = p.extension(baseName);

      var destPath = p.join(targetDirPath, baseName);
      // Avoid overwriting an existing file unless it's the exact same file.
      if (p.normalize(destPath) != p.normalize(srcPath)) {
        var counter = 1;
        while (await File(destPath).exists()) {
          destPath = p.join(targetDirPath, '${stem}_$counter$ext');
          counter++;
        }
        await srcFile.copy(destPath);
      }

      final rel = p.relative(destPath, from: projectDir).replaceAll('\\', '/');
      importedRelPaths.add(rel);
    }

    return importedRelPaths;
  }

  bool isTextEditable(String filePath) {
    const textExts = {
      '.tex',
      '.bib',
      '.cls',
      '.sty',
      '.bst',
      '.txt',
      '.md',
      '.json',
      '.yaml',
      '.yml',
      '.csv',
      '.cfg',
      '.def',
      '.dtx',
      '.ins',
    };
    return textExts.contains(p.extension(filePath).toLowerCase());
  }
}
