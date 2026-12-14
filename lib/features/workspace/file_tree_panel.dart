import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/models/project_models.dart';
import '../editor/document_outline_service.dart';
import 'workspace_provider.dart';

class FileTreePanel extends ConsumerStatefulWidget {
  const FileTreePanel({super.key});

  @override
  ConsumerState<FileTreePanel> createState() => _FileTreePanelState();
}

class _FileTreePanelState extends ConsumerState<FileTreePanel> {
  final Set<String> _collapsedDirs = {};
  final DocumentOutlineService _outlineService = DocumentOutlineService();
  bool _isDragging = false;
  bool _outlineExpanded = true;

  Future<void> _importViaPicker() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      dialogTitle: 'Import Images or Files into Project',
    );
    if (result == null || !mounted) return;
    final paths = result.paths.whereType<String>().toList();
    await _handleImportedPaths(paths);
  }

  Future<void> _handleImportedPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    final imported =
        await ref.read(workspaceProvider.notifier).importAssetFiles(paths);
    if (!mounted || imported.isEmpty) return;

    final service = ref.read(workspaceServiceProvider);
    final firstImage = imported.where(service.isImageFile).firstOrNull;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          imported.length == 1
              ? 'Imported ${imported.first}'
              : 'Imported ${imported.length} files',
        ),
        action: firstImage != null
            ? SnackBarAction(
                label: 'Insert \\includegraphics',
                onPressed: () {
                  ref.read(workspaceProvider.notifier).requestInsertSnippet(
                        '\\includegraphics[width=0.8\\linewidth]{$firstImage}',
                      );
                },
              )
            : null,
      ),
    );
  }

  void _showImagePreview(String filePath, String projectDir) {
    final rel = p.relative(filePath, from: projectDir).replaceAll('\\', '/');
    final snippet = '\\includegraphics[width=0.8\\linewidth]{$rel}';

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(p.basename(filePath)),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, maxHeight: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.file(
                    File(filePath),
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                snippet,
                style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: snippet));
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.copy, size: 15),
            label: const Text('Copy Snippet'),
          ),
          FilledButton.icon(
            onPressed: () {
              ref
                  .read(workspaceProvider.notifier)
                  .requestInsertSnippet(snippet);
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
            label: const Text('Insert at Cursor'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleMoveEntity(
    FileNode dragged,
    String destinationDir,
  ) async {
    try {
      await ref
          .read(workspaceProvider.notifier)
          .moveEntity(dragged.path, destinationDir);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not move "${dragged.name}": $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final theme = Theme.of(context);
    final service = ref.read(workspaceServiceProvider);

    return DropTarget(
      onDragEntered: (_) {
        if (workspace.projectDir != null) {
          setState(() => _isDragging = true);
        }
      },
      onDragExited: (_) {
        if (_isDragging) setState(() => _isDragging = false);
      },
      onDragDone: (details) async {
        setState(() => _isDragging = false);
        if (workspace.projectDir == null) return;
        final paths = details.files.map((f) => f.path).toList();
        await _handleImportedPaths(paths);
      },
      child: Stack(
        children: [
          Container(
            color: theme.colorScheme.surfaceContainer,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DragTarget<FileNode>(
                  onWillAcceptWithDetails: (details) =>
                      workspace.projectDir != null &&
                      service.canMoveEntity(
                        details.data.path,
                        workspace.projectDir!,
                      ),
                  onAcceptWithDetails: (details) {
                    if (workspace.projectDir != null) {
                      _handleMoveEntity(details.data, workspace.projectDir!);
                    }
                  },
                  builder: (context, candidateData, rejectedData) {
                    final isHoveringRoot = candidateData.isNotEmpty;
                    return Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: isHoveringRoot
                            ? theme.colorScheme.primary.withValues(alpha: 0.18)
                            : null,
                        border: Border(
                          bottom: BorderSide(
                            color: isHoveringRoot
                                ? theme.colorScheme.primary
                                : theme.dividerColor,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            isHoveringRoot ? 'MOVE TO ROOT' : 'FILES',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: isHoveringRoot
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const Spacer(),
                          if (workspace.projectDir != null) ...[
                            IconButton(
                              icon: const Icon(
                                Icons.upload_file_outlined,
                                size: 16,
                              ),
                              tooltip: 'Import Images / Files',
                              onPressed: _importViaPicker,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 26,
                                minHeight: 26,
                              ),
                            ),
                            IconButton(
                              icon:
                                  const Icon(Icons.note_add_outlined, size: 16),
                              tooltip: 'New File',
                              onPressed: () => _promptCreateEntity(
                                workspace.projectDir!,
                                false,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 26,
                                minHeight: 26,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.create_new_folder_outlined,
                                size: 16,
                              ),
                              tooltip: 'New Folder',
                              onPressed: () => _promptCreateEntity(
                                workspace.projectDir!,
                                true,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 26,
                                minHeight: 26,
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.refresh, size: 16),
                              tooltip: 'Refresh File Tree',
                              onPressed: () => ref
                                  .read(workspaceProvider.notifier)
                                  .refreshFileTree(),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 26,
                                minHeight: 26,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
                Expanded(
                  child: workspace.projectDir == null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'Open or create a project to view files.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        )
                      : DragTarget<FileNode>(
                          onWillAcceptWithDetails: (details) =>
                              service.canMoveEntity(
                            details.data.path,
                            workspace.projectDir!,
                          ),
                          onAcceptWithDetails: (details) => _handleMoveEntity(
                            details.data,
                            workspace.projectDir!,
                          ),
                          builder: (context, candidateData, rejectedData) {
                            final isHoveringRoot = candidateData.isNotEmpty;
                            return Container(
                              decoration: isHoveringRoot
                                  ? BoxDecoration(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.08),
                                      border: Border.all(
                                        color: theme.colorScheme.primary,
                                        width: 1.5,
                                      ),
                                    )
                                  : null,
                              child: workspace.fileTree.isEmpty
                                  ? Center(
                                      child: Text(
                                        'Folder is empty',
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: theme
                                              .colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    )
                                  : ListView(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      children: _buildTreeWidgets(
                                        workspace.fileTree,
                                        0,
                                        workspace,
                                      ),
                                    ),
                            );
                          },
                        ),
                ),
                if (workspace.activeTab != null &&
                    p.extension(workspace.activeTab!.name).toLowerCase() ==
                        '.tex')
                  _buildOutlineSection(context, workspace.activeTab!),
              ],
            ),
          ),
          if (_isDragging)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.16),
                    border: Border.all(
                      color: theme.colorScheme.primary,
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_upload_outlined,
                          size: 36,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Drop images or files\nto import',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOutlineSection(BuildContext context, OpenTab activeTab) {
    final theme = Theme.of(context);
    final items = _outlineService.extractOutline(activeTab.content);

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() => _outlineExpanded = !_outlineExpanded),
            child: Container(
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Icon(
                    _outlineExpanded
                        ? Icons.keyboard_arrow_down
                        : Icons.chevron_right,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'OUTLINE',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${items.length}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_outlineExpanded)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: items.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: Text(
                        'No sections yet',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      padding: const EdgeInsets.only(bottom: 6),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return InkWell(
                          onTap: () => ref
                              .read(workspaceProvider.notifier)
                              .jumpToLocation(activeTab.path, item.line),
                          child: Padding(
                            padding: EdgeInsets.only(
                              left: 12.0 + item.level * 10.0,
                              right: 8,
                              top: 4,
                              bottom: 4,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  item.level == 0
                                      ? Icons.bookmark_outline
                                      : Icons.tag,
                                  size: 12,
                                  color: theme.colorScheme.primary
                                      .withValues(alpha: 0.8),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: item.level <= 1
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                                Text(
                                  ':${item.line}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildTreeWidgets(
    List<FileNode> nodes,
    int depth,
    WorkspaceState workspace,
  ) {
    final widgets = <Widget>[];
    for (final node in nodes) {
      final isCollapsed = _collapsedDirs.contains(node.path);
      final isActive = workspace.activeTabPath == node.path;
      final isRootTex = workspace.rootTexFile == node.path;

      widgets.add(
        _FileTreeItem(
          node: node,
          depth: depth,
          isCollapsed: isCollapsed,
          isActive: isActive,
          isRootTex: isRootTex,
          onTap: () {
            if (node.isDirectory) {
              setState(() {
                if (isCollapsed) {
                  _collapsedDirs.remove(node.path);
                } else {
                  _collapsedDirs.add(node.path);
                }
              });
            } else if (ref
                    .read(workspaceServiceProvider)
                    .isImageFile(node.path) &&
                workspace.projectDir != null) {
              _showImagePreview(node.path, workspace.projectDir!);
            } else {
              ref.read(workspaceProvider.notifier).openFile(node.path);
            }
          },
          onNewFile: node.isDirectory
              ? () => _promptCreateEntity(node.path, false)
              : null,
          onNewFolder: node.isDirectory
              ? () => _promptCreateEntity(node.path, true)
              : null,
          onSetAsRoot: !node.isDirectory &&
                  p.extension(node.path).toLowerCase() == '.tex'
              ? () => ref
                  .read(workspaceProvider.notifier)
                  .setRootTexFile(node.path)
              : null,
          onRename: () => _promptRename(node),
          onDelete: () => _confirmDelete(node),
          canAcceptDrop: node.isDirectory
              ? (dragged) => ref
                  .read(workspaceServiceProvider)
                  .canMoveEntity(dragged.path, node.path)
              : null,
          onDropReceived: node.isDirectory
              ? (dragged) => _handleMoveEntity(dragged, node.path)
              : null,
        ),
      );

      if (node.isDirectory && !isCollapsed) {
        widgets.addAll(_buildTreeWidgets(node.children, depth + 1, workspace));
      }
    }
    return widgets;
  }

  Future<void> _promptCreateEntity(String parentDir, bool isFolder) async {
    final controller = TextEditingController(
      text: isFolder ? '' : 'section.tex',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isFolder ? 'New Folder' : 'New File'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            hintText: isFolder ? 'Folder name' : 'File name (e.g. chapter1.tex)',
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (name == null || name.isEmpty) return;
    final notifier = ref.read(workspaceProvider.notifier);
    if (isFolder) {
      await notifier.createFolder(parentDir, name);
    } else {
      await notifier.createFile(parentDir, name);
    }
  }

  Future<void> _promptRename(FileNode node) async {
    final controller = TextEditingController(text: node.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename'),
        content: TextField(
          controller: controller,
          autofocus: true,
          onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (newName == null || newName.isEmpty || newName == node.name) return;
    await ref.read(workspaceProvider.notifier).renameEntity(node.path, newName);
  }

  Future<void> _confirmDelete(FileNode node) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete ${node.isDirectory ? 'Folder' : 'File'}'),
        content: Text('Delete "${node.name}" from disk? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(workspaceProvider.notifier).deleteEntity(node.path);
    }
  }
}

class _FileTreeItem extends StatelessWidget {
  const _FileTreeItem({
    required this.node,
    required this.depth,
    required this.isCollapsed,
    required this.isActive,
    required this.isRootTex,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
    this.onNewFile,
    this.onNewFolder,
    this.onSetAsRoot,
    this.canAcceptDrop,
    this.onDropReceived,
  });

  final FileNode node;
  final int depth;
  final bool isCollapsed;
  final bool isActive;
  final bool isRootTex;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final VoidCallback? onNewFile;
  final VoidCallback? onNewFolder;
  final VoidCallback? onSetAsRoot;
  final bool Function(FileNode dragged)? canAcceptDrop;
  final ValueChanged<FileNode>? onDropReceived;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = p.extension(node.name).toLowerCase();

    IconData icon;
    Color iconColor = theme.colorScheme.onSurfaceVariant;
    if (node.isDirectory) {
      icon = isCollapsed ? Icons.folder_outlined : Icons.folder_open_outlined;
      iconColor = Colors.amber.shade600;
    } else if (ext == '.tex') {
      icon = Icons.description_outlined;
      iconColor = theme.colorScheme.primary;
    } else if (ext == '.bib') {
      icon = Icons.menu_book_outlined;
      iconColor = Colors.orange.shade400;
    } else if ({'.png', '.jpg', '.jpeg', '.svg', '.pdf'}.contains(ext)) {
      icon = Icons.image_outlined;
      iconColor = Colors.lightBlue.shade400;
    } else {
      icon = Icons.insert_drive_file_outlined;
    }

    Widget buildRow({required bool isDropHovered}) {
      return GestureDetector(
        onSecondaryTapDown: (details) =>
            _showContextMenu(context, details.globalPosition),
        child: InkWell(
          onTap: onTap,
          child: Container(
            height: 28,
            padding: EdgeInsets.only(left: 10.0 + depth * 14.0, right: 6),
            decoration: BoxDecoration(
              color: isDropHovered
                  ? theme.colorScheme.primary.withValues(alpha: 0.24)
                  : (isActive
                      ? theme.colorScheme.primary.withValues(alpha: 0.16)
                      : null),
              border: isDropHovered
                  ? Border.all(color: theme.colorScheme.primary, width: 1)
                  : null,
            ),
            child: Row(
              children: [
                if (node.isDirectory)
                  Icon(
                    isCollapsed
                        ? Icons.chevron_right
                        : Icons.keyboard_arrow_down,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  )
                else
                  const SizedBox(width: 16),
                const SizedBox(width: 2),
                Icon(icon, size: 15, color: iconColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    node.name,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: isActive || isRootTex
                          ? FontWeight.w600
                          : FontWeight.normal,
                      color: isActive
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (isRootTex)
                  Tooltip(
                    message: 'Main root .tex document',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color:
                            theme.colorScheme.primary.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'MAIN',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final draggable = Draggable<FileNode>(
      data: node,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Material(
        elevation: 6,
        borderRadius: BorderRadius.circular(6),
        color: theme.colorScheme.surfaceContainerHigh,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: theme.colorScheme.primary),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 6),
              Text(
                node.name,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(
        opacity: 0.35,
        child: buildRow(isDropHovered: false),
      ),
      child: buildRow(isDropHovered: false),
    );

    if (!node.isDirectory || onDropReceived == null) {
      return draggable;
    }

    return DragTarget<FileNode>(
      onWillAcceptWithDetails: (details) =>
          canAcceptDrop?.call(details.data) ?? false,
      onAcceptWithDetails: (details) => onDropReceived!(details.data),
      builder: (context, candidateData, rejectedData) {
        if (candidateData.isEmpty) return draggable;
        return buildRow(isDropHovered: true);
      },
    );
  }

  Future<void> _showContextMenu(BuildContext context, Offset position) async {
    final items = <PopupMenuEntry<String>>[
      if (onNewFile != null)
        const PopupMenuItem(value: 'new_file', child: Text('New File')),
      if (onNewFolder != null)
        const PopupMenuItem(value: 'new_folder', child: Text('New Folder')),
      if (onSetAsRoot != null)
        const PopupMenuItem(
          value: 'set_root',
          child: Text('Set as Main .tex File'),
        ),
      const PopupMenuItem(value: 'rename', child: Text('Rename')),
      const PopupMenuItem(value: 'delete', child: Text('Delete')),
    ];

    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: items,
    );

    switch (selected) {
      case 'new_file':
        onNewFile?.call();
      case 'new_folder':
        onNewFolder?.call();
      case 'set_root':
        onSetAsRoot?.call();
      case 'rename':
        onRename();
      case 'delete':
        onDelete();
    }
  }
}
