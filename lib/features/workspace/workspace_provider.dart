import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/models/project_models.dart';
import '../history/history_provider.dart';
import '../settings/settings_provider.dart';
import 'project_templates.dart';
import 'workspace_service.dart';

class EditorInsertRequest {
  const EditorInsertRequest({
    required this.text,
    required this.id,
  });

  final String text;
  final int id;
}

class WorkspaceState {
  const WorkspaceState({
    this.projectDir,
    this.fileTree = const [],
    this.rootTexFile,
    this.openTabs = const [],
    this.activeTabPath,
    this.jumpRequest,
    this.insertRequest,
    this.reloadRevision = 0,
    this.cursorLine = 1,
    this.cursorColumn = 1,
    this.isLoading = false,
  });

  final String? projectDir;
  final List<FileNode> fileTree;
  final String? rootTexFile;
  final List<OpenTab> openTabs;
  final String? activeTabPath;
  final EditorJumpRequest? jumpRequest;
  final EditorInsertRequest? insertRequest;
  final int reloadRevision;
  final int cursorLine;
  final int cursorColumn;
  final bool isLoading;

  String? get projectName =>
      projectDir == null ? null : p.basename(projectDir!);

  OpenTab? get activeTab {
    if (activeTabPath == null) return null;
    for (final tab in openTabs) {
      if (tab.path == activeTabPath) return tab;
    }
    return null;
  }

  bool get hasUnsavedChanges => openTabs.any((t) => t.isDirty);

  List<String> get allTexFiles {
    final result = <String>[];
    void walk(List<FileNode> nodes) {
      for (final node in nodes) {
        if (node.isDirectory) {
          walk(node.children);
        } else if (p.extension(node.path).toLowerCase() == '.tex') {
          result.add(node.path);
        }
      }
    }

    walk(fileTree);
    return result;
  }

  WorkspaceState copyWith({
    String? projectDir,
    bool clearProject = false,
    List<FileNode>? fileTree,
    String? rootTexFile,
    bool clearRootTexFile = false,
    List<OpenTab>? openTabs,
    String? activeTabPath,
    bool clearActiveTab = false,
    EditorJumpRequest? jumpRequest,
    EditorInsertRequest? insertRequest,
    int? reloadRevision,
    int? cursorLine,
    int? cursorColumn,
    bool? isLoading,
  }) {
    return WorkspaceState(
      projectDir: clearProject ? null : (projectDir ?? this.projectDir),
      fileTree: fileTree ?? this.fileTree,
      rootTexFile:
          clearRootTexFile ? null : (rootTexFile ?? this.rootTexFile),
      openTabs: openTabs ?? this.openTabs,
      activeTabPath:
          clearActiveTab ? null : (activeTabPath ?? this.activeTabPath),
      jumpRequest: jumpRequest ?? this.jumpRequest,
      insertRequest: insertRequest ?? this.insertRequest,
      reloadRevision: reloadRevision ?? this.reloadRevision,
      cursorLine: cursorLine ?? this.cursorLine,
      cursorColumn: cursorColumn ?? this.cursorColumn,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

final workspaceServiceProvider = Provider<WorkspaceService>(
  (ref) => WorkspaceService(),
);

class WorkspaceNotifier extends Notifier<WorkspaceState> {
  int _jumpCounter = 0;
  int _insertCounter = 0;

  WorkspaceService get _service => ref.read(workspaceServiceProvider);

  @override
  WorkspaceState build() => const WorkspaceState();

  Future<void> openProject(String projectDir) async {
    state = state.copyWith(isLoading: true);
    final tree = await _service.loadFileTree(projectDir);
    final rootTex = await _service.detectRootTexFile(projectDir);

    state = WorkspaceState(
      projectDir: projectDir,
      fileTree: tree,
      rootTexFile: rootTex,
      openTabs: const [],
      activeTabPath: null,
      isLoading: false,
    );

    await ref.read(settingsProvider.notifier).addRecentProject(projectDir);

    if (rootTex != null) {
      await openFile(rootTex);
    }
  }

  Future<void> createNewProject(
    String targetDir, {
    ProjectTemplate? template,
  }) async {
    state = state.copyWith(isLoading: true);
    await _service.createProjectFromTemplate(
      targetDir,
      template ?? kProjectTemplates.first,
    );
    if (ref.read(settingsProvider).autoSnapshot) {
      final git = ref.read(gitHistoryServiceProvider);
      if (await git.isGitAvailable() && !await git.isRepository(targetDir)) {
        try {
          await git.initRepository(targetDir);
        } catch (_) {}
      }
    }
    await openProject(targetDir);
  }

  Future<void> refreshFileTree() async {
    final dir = state.projectDir;
    if (dir == null) return;
    final tree = await _service.loadFileTree(dir);
    state = state.copyWith(fileTree: tree);
  }

  Future<void> reloadFromDisk() async {
    final dir = state.projectDir;
    if (dir == null) return;
    final tree = await _service.loadFileTree(dir);
    final refreshedTabs = <OpenTab>[];
    for (final tab in state.openTabs) {
      if (await File(tab.path).exists()) {
        final content = await _service.readTextFile(tab.path);
        refreshedTabs.add(
          tab.copyWith(content: content, savedContent: content),
        );
      }
    }
    final nextActive = refreshedTabs.any((t) => t.path == state.activeTabPath)
        ? state.activeTabPath
        : (refreshedTabs.isNotEmpty ? refreshedTabs.first.path : null);
    state = state.copyWith(
      fileTree: tree,
      openTabs: refreshedTabs,
      activeTabPath: nextActive,
      clearActiveTab: nextActive == null,
      reloadRevision: state.reloadRevision + 1,
    );
  }

  void requestInsertSnippet(String snippet) {
    if (state.activeTabPath == null) return;
    _insertCounter++;
    state = state.copyWith(
      insertRequest: EditorInsertRequest(
        text: snippet,
        id: _insertCounter,
      ),
    );
  }

  Future<List<String>> importAssetFiles(List<String> sourcePaths) async {
    final dir = state.projectDir;
    if (dir == null || sourcePaths.isEmpty) return const [];
    final imported = await _service.importAssets(dir, sourcePaths);
    await refreshFileTree();
    return imported;
  }

  Future<void> openFile(String filePath) async {
    if (!_service.isTextEditable(filePath)) return;

    final existing = state.openTabs.where((t) => t.path == filePath);
    if (existing.isNotEmpty) {
      state = state.copyWith(activeTabPath: filePath);
      return;
    }

    if (!await File(filePath).exists()) return;
    final content = await _service.readTextFile(filePath);
    final tab = OpenTab(
      path: filePath,
      name: p.basename(filePath),
      content: content,
      savedContent: content,
    );
    state = state.copyWith(
      openTabs: [...state.openTabs, tab],
      activeTabPath: filePath,
    );
  }

  void selectTab(String filePath) {
    if (state.activeTabPath == filePath) return;
    state = state.copyWith(activeTabPath: filePath);
  }

  void closeTab(String filePath) {
    final index = state.openTabs.indexWhere((t) => t.path == filePath);
    if (index == -1) return;

    final updated = [...state.openTabs]..removeAt(index);
    String? nextActive = state.activeTabPath;
    if (state.activeTabPath == filePath) {
      if (updated.isEmpty) {
        nextActive = null;
      } else {
        final nextIndex = index >= updated.length ? updated.length - 1 : index;
        nextActive = updated[nextIndex].path;
      }
    }

    state = state.copyWith(
      openTabs: updated,
      activeTabPath: nextActive,
      clearActiveTab: nextActive == null,
    );
  }

  void updateFileContent(String filePath, String content) {
    final updated = state.openTabs.map((tab) {
      if (tab.path == filePath) {
        return tab.copyWith(content: content);
      }
      return tab;
    }).toList();
    state = state.copyWith(openTabs: updated);
  }

  Future<void> saveFile(String filePath) async {
    final tabIndex = state.openTabs.indexWhere((t) => t.path == filePath);
    if (tabIndex == -1) return;
    final tab = state.openTabs[tabIndex];
    if (!tab.isDirty) return;

    await _service.writeTextFile(tab.path, tab.content);
    final updated = [...state.openTabs];
    updated[tabIndex] = tab.copyWith(savedContent: tab.content);
    state = state.copyWith(openTabs: updated);
  }

  Future<void> saveAllFiles() async {
    final updated = <OpenTab>[];
    for (final tab in state.openTabs) {
      if (tab.isDirty) {
        await _service.writeTextFile(tab.path, tab.content);
        updated.add(tab.copyWith(savedContent: tab.content));
      } else {
        updated.add(tab);
      }
    }
    state = state.copyWith(openTabs: updated);
  }

  void setRootTexFile(String filePath) {
    state = state.copyWith(rootTexFile: filePath);
  }

  void updateCursorPosition(int line, int column) {
    if (state.cursorLine == line && state.cursorColumn == column) return;
    state = state.copyWith(cursorLine: line, cursorColumn: column);
  }

  Future<void> jumpToLocation(String filePath, int line) async {
    String resolvedPath = filePath;
    if (!p.isAbsolute(filePath) && state.projectDir != null) {
      resolvedPath = p.normalize(p.join(state.projectDir!, filePath));
    }
    if (!await File(resolvedPath).exists()) {
      // Fall back to root tex file if relative path could not be resolved.
      if (state.rootTexFile != null) {
        resolvedPath = state.rootTexFile!;
      } else {
        return;
      }
    }
    await openFile(resolvedPath);
    _jumpCounter++;
    state = state.copyWith(
      jumpRequest: EditorJumpRequest(
        filePath: resolvedPath,
        line: line < 1 ? 1 : line,
        id: _jumpCounter,
      ),
    );
  }

  Future<void> createFile(String parentDir, String fileName) async {
    final path = await _service.createFile(parentDir, fileName);
    await refreshFileTree();
    if (_service.isTextEditable(path)) {
      await openFile(path);
    }
    if (state.rootTexFile == null && p.extension(path).toLowerCase() == '.tex') {
      state = state.copyWith(rootTexFile: path);
    }
  }

  Future<void> createFolder(String parentDir, String folderName) async {
    await _service.createFolder(parentDir, folderName);
    await refreshFileTree();
  }

  Future<void> renameEntity(String oldPath, String newName) async {
    final newPath = await _service.renameEntity(oldPath, newName);
    final updatedTabs = state.openTabs.map((tab) {
      if (tab.path == oldPath) {
        return tab.copyWith(path: newPath, name: p.basename(newPath));
      }
      return tab;
    }).toList();

    final nextActive =
        state.activeTabPath == oldPath ? newPath : state.activeTabPath;
    final nextRoot =
        state.rootTexFile == oldPath ? newPath : state.rootTexFile;

    state = state.copyWith(
      openTabs: updatedTabs,
      activeTabPath: nextActive,
      rootTexFile: nextRoot,
    );
    await refreshFileTree();
  }

  Future<bool> moveEntity(String sourcePath, String destinationDir) async {
    final newPath = await _service.moveEntity(sourcePath, destinationDir);
    if (newPath == null) return false;

    String remapPath(String currentPath) {
      if (currentPath == sourcePath) return newPath;
      if (p.isWithin(sourcePath, currentPath)) {
        final rel = p.relative(currentPath, from: sourcePath);
        return p.join(newPath, rel);
      }
      return currentPath;
    }

    final updatedTabs = state.openTabs.map((tab) {
      final mapped = remapPath(tab.path);
      if (mapped != tab.path) {
        return tab.copyWith(path: mapped, name: p.basename(mapped));
      }
      return tab;
    }).toList();

    final nextActive = state.activeTabPath != null
        ? remapPath(state.activeTabPath!)
        : null;
    final nextRoot =
        state.rootTexFile != null ? remapPath(state.rootTexFile!) : null;

    state = state.copyWith(
      openTabs: updatedTabs,
      activeTabPath: nextActive,
      rootTexFile: nextRoot,
    );
    await refreshFileTree();
    return true;
  }

  Future<void> deleteEntity(String targetPath) async {
    await _service.deleteEntity(targetPath);
    final updatedTabs = state.openTabs
        .where(
          (tab) =>
              tab.path != targetPath && !p.isWithin(targetPath, tab.path),
        )
        .toList();

    String? nextActive = state.activeTabPath;
    if (nextActive != null &&
        (nextActive == targetPath || p.isWithin(targetPath, nextActive))) {
      nextActive = updatedTabs.isNotEmpty ? updatedTabs.first.path : null;
    }

    String? nextRoot = state.rootTexFile;
    if (nextRoot != null &&
        (nextRoot == targetPath || p.isWithin(targetPath, nextRoot))) {
      nextRoot = state.projectDir != null
          ? await _service.detectRootTexFile(state.projectDir!)
          : null;
    }

    state = state.copyWith(
      openTabs: updatedTabs,
      activeTabPath: nextActive,
      clearActiveTab: nextActive == null,
      rootTexFile: nextRoot,
      clearRootTexFile: nextRoot == null,
    );
    await refreshFileTree();
  }
}

final workspaceProvider = NotifierProvider<WorkspaceNotifier, WorkspaceState>(
  WorkspaceNotifier.new,
);
