import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multi_split_view/multi_split_view.dart';
import 'package:path/path.dart' as p;

import '../../core/models/project_models.dart';
import '../compiler/compiler_provider.dart';
import '../compiler/tectonic_installer_service.dart';
import '../editor/document_outline_service.dart';
import '../editor/editor_panel.dart';
import '../history/history_dialog.dart';
import '../logs/logs_panel.dart';
import '../preview/pdf_preview_panel.dart';
import '../settings/settings_dialog.dart';
import '../settings/settings_provider.dart';
import '../synctex/synctex_provider.dart';
import '../workspace/file_tree_panel.dart';
import '../workspace/template_picker_dialog.dart';
import '../workspace/workspace_provider.dart';

class _SaveIntent extends Intent {
  const _SaveIntent();
}

class _CompileIntent extends Intent {
  const _CompileIntent();
}

class _CloseTabIntent extends Intent {
  const _CloseTabIntent();
}

class _SyncToPdfIntent extends Intent {
  const _SyncToPdfIntent();
}

class IdeScreen extends ConsumerStatefulWidget {
  const IdeScreen({super.key});

  @override
  ConsumerState<IdeScreen> createState() => _IdeScreenState();
}

class _IdeScreenState extends ConsumerState<IdeScreen> {
  bool _showLogsPanel = false;
  final DocumentOutlineService _outlineService = DocumentOutlineService();
  late final MultiSplitViewController _horizontalSplitController;

  @override
  void initState() {
    super.initState();
    _horizontalSplitController = MultiSplitViewController(
      areas: [
        Area(
          id: 'files',
          size: 230,
          min: 160,
          max: 380,
          builder: (context, area) => const FileTreePanel(),
        ),
        Area(
          id: 'editor',
          flex: 1.05,
          min: 0.2,
          builder: (context, area) => EditorPanel(
            onContentEdited: () =>
                ref.read(compilerProvider.notifier).scheduleAutoCompile(),
            onSaveRequested: _handleSave,
            onCompileRequested: _handleCompile,
          ),
        ),
        Area(
          id: 'preview',
          flex: 0.95,
          min: 0.2,
          builder: (context, area) => const PdfPreviewPanel(),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _horizontalSplitController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final workspace = ref.read(workspaceProvider);
    final activePath = workspace.activeTabPath;
    if (activePath != null) {
      await ref.read(workspaceProvider.notifier).saveFile(activePath);
    } else {
      await ref.read(workspaceProvider.notifier).saveAllFiles();
    }
    if (ref.read(settingsProvider).autoCompile) {
      await ref.read(compilerProvider.notifier).compileCurrentProject();
    }
  }

  Future<void> _handleCompile() async {
    await ref.read(compilerProvider.notifier).compileCurrentProject();
    final result = ref.read(compilerProvider);
    if (result.status == CompileStatus.error && !_showLogsPanel && mounted) {
      setState(() => _showLogsPanel = true);
    }
  }

  Future<void> _openExistingFolder() async {
    final dir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Open LaTeX Project Folder',
    );
    if (dir == null || !mounted) return;
    await _loadProjectAndCompile(dir);
  }

  Future<void> _createNewProject() async {
    final parentDir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select Parent Folder for New LaTeX Project',
    );
    if (parentDir == null || !mounted) return;

    final selection = await showDialog<NewProjectSelection>(
      context: context,
      builder: (_) => const TemplatePickerDialog(),
    );

    if (selection == null || !mounted) return;
    final targetDir = p.join(parentDir, selection.projectName);
    ref.read(compilerProvider.notifier).reset();
    await ref.read(workspaceProvider.notifier).createNewProject(
          targetDir,
          template: selection.template,
        );
    await _handleCompile();
  }

  Future<void> _loadProjectAndCompile(String dir) async {
    if (!await Directory(dir).exists()) return;
    ref.read(compilerProvider.notifier).reset();
    await ref.read(workspaceProvider.notifier).openProject(dir);
    if (ref.read(workspaceProvider).rootTexFile != null) {
      await _handleCompile();
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final compile = ref.watch(compilerProvider);
    final settings = ref.watch(settingsProvider);
    final theme = Theme.of(context);

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.keyS, control: true): _SaveIntent(),
        SingleActivator(LogicalKeyboardKey.enter, control: true):
            _CompileIntent(),
        SingleActivator(LogicalKeyboardKey.keyW, control: true):
            _CloseTabIntent(),
        SingleActivator(LogicalKeyboardKey.keyJ, control: true):
            _SyncToPdfIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _SaveIntent: CallbackAction<_SaveIntent>(
            onInvoke: (_) {
              _handleSave();
              return null;
            },
          ),
          _CompileIntent: CallbackAction<_CompileIntent>(
            onInvoke: (_) {
              _handleCompile();
              return null;
            },
          ),
          _CloseTabIntent: CallbackAction<_CloseTabIntent>(
            onInvoke: (_) {
              final active = ref.read(workspaceProvider).activeTabPath;
              if (active != null) {
                ref.read(workspaceProvider.notifier).closeTab(active);
              }
              return null;
            },
          ),
          _SyncToPdfIntent: CallbackAction<_SyncToPdfIntent>(
            onInvoke: (_) {
              ref
                  .read(pdfSyncHighlightProvider.notifier)
                  .forwardSearchCurrentCursor();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: Column(
              children: [
                _buildToolbar(context, workspace, compile, settings),
                Divider(height: 1, color: theme.dividerColor),
                Expanded(
                  child: workspace.projectDir == null
                      ? _buildWelcomeView(context, settings)
                      : Column(
                          children: [
                            Expanded(
                              child: MultiSplitViewTheme(
                                data: MultiSplitViewThemeData(
                                  dividerThickness: 5,
                                  dividerPainter: DividerPainters.grooved1(
                                    color: theme.dividerColor,
                                    highlightedColor: theme.colorScheme.primary,
                                    thickness: 1.5,
                                    size: 28,
                                  ),
                                ),
                                child: MultiSplitView(
                                  controller: _horizontalSplitController,
                                ),
                              ),
                            ),
                            if (_showLogsPanel)
                              SizedBox(
                                height: 210,
                                child: LogsPanel(
                                  onClose: () =>
                                      setState(() => _showLogsPanel = false),
                                ),
                              ),
                          ],
                        ),
                ),
                _buildStatusBar(context, workspace, compile, settings),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar(
    BuildContext context,
    WorkspaceState workspace,
    CompileResult compile,
    AppSettings settings,
  ) {
    final theme = Theme.of(context);
    final isCompiling = compile.status == CompileStatus.compiling;
    final enginesAsync = ref.watch(availableEnginesProvider);
    final availableMap = <LatexEngineType, bool>{};
    enginesAsync.whenData((list) {
      for (final info in list) {
        availableMap[info.type] = info.available;
      }
    });

    return Container(
      height: 48,
      color: theme.appBarTheme.backgroundColor,
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.asset(
                          'assets/images/logo.png',
                          width: 24,
                          height: 24,
                          filterQuality: FilterQuality.high,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'LocalLeaf',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                      if (workspace.projectName != null) ...[
                        const SizedBox(width: 10),
                        Text(
                          '/',
                          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            workspace.projectName!,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 12),
                      OutlinedButton.icon(
                        onPressed: _createNewProject,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('New'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        onPressed: _openExistingFolder,
                        icon: const Icon(Icons.folder_open, size: 16),
                        label: const Text('Open'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (workspace.allTexFiles.length > 1 &&
                          workspace.projectDir != null) ...[
                        Tooltip(
                          message: 'Main root .tex document',
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: workspace.allTexFiles
                                      .contains(workspace.rootTexFile)
                                  ? workspace.rootTexFile
                                  : null,
                              isDense: true,
                              items: workspace.allTexFiles.map((filePath) {
                                final rel = p.relative(
                                  filePath,
                                  from: workspace.projectDir!,
                                );
                                return DropdownMenuItem(
                                  value: filePath,
                                  child: Text(
                                    rel,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                );
                              }).toList(),
                              onChanged: (value) {
                                if (value != null) {
                                  ref
                                      .read(workspaceProvider.notifier)
                                      .setRootTexFile(value);
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Tooltip(
                        message: 'Select LaTeX compiler engine',
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: theme.dividerColor),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<LatexEngineType>(
                              value: settings.selectedEngine,
                              isDense: true,
                              items: LatexEngineType.values.map((engine) {
                                final isAvail = availableMap[engine];
                                return DropdownMenuItem(
                                  value: engine,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (isAvail != null) ...[
                                        Icon(
                                          isAvail
                                              ? Icons.circle
                                              : Icons.circle_outlined,
                                          size: 8,
                                          color: isAvail
                                              ? theme.colorScheme.primary
                                              : theme.colorScheme.onSurfaceVariant,
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        engine.label,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                              onChanged: (engine) {
                                if (engine != null) {
                                  ref
                                      .read(settingsProvider.notifier)
                                      .setSelectedEngine(engine);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Auto', style: theme.textTheme.labelSmall),
                          Transform.scale(
                            scale: 0.78,
                            child: Switch(
                              value: settings.autoCompile,
                              onChanged: (v) => ref
                                  .read(settingsProvider.notifier)
                                  .setAutoCompile(v),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 6),
                      if (isCompiling)
                        FilledButton.tonalIcon(
                          onPressed: () =>
                              ref.read(compilerProvider.notifier).cancelBuild(),
                          icon: const Icon(Icons.stop, size: 16),
                          label: const Text('Stop'),
                        )
                      else
                        FilledButton.icon(
                          onPressed: workspace.rootTexFile == null
                              ? null
                              : _handleCompile,
                          icon: const Icon(Icons.play_arrow, size: 17),
                          label: const Text('Recompile'),
                        ),
                      const SizedBox(width: 6),
                      if (workspace.projectDir != null) ...[
                        IconButton(
                          icon: const Icon(Icons.cleaning_services_outlined, size: 17),
                          tooltip: 'Clean .build Cache',
                          onPressed: () async {
                            final cleaned = await ref
                                .read(latexCompilerServiceProvider)
                                .cleanBuildCache(workspace.projectDir!);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    cleaned
                                        ? 'Cleared .build cache'
                                        : 'Build cache is already clean',
                                  ),
                                  duration: const Duration(seconds: 2),
                                ),
                              );
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.history, size: 18),
                          tooltip: 'Version History (Local Git)',
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => const HistoryDialog(),
                          ),
                        ),
                      ],
                      IconButton(
                        icon: Icon(
                          Icons.terminal_outlined,
                          size: 18,
                          color:
                              _showLogsPanel ? theme.colorScheme.primary : null,
                        ),
                        tooltip: 'Toggle Problems & Logs Panel',
                        onPressed: () =>
                            setState(() => _showLogsPanel = !_showLogsPanel),
                      ),
                      IconButton(
                        icon: const Icon(Icons.settings_outlined, size: 18),
                        tooltip: 'Settings',
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => const SettingsDialog(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeView(BuildContext context, AppSettings settings) {
    final theme = Theme.of(context);
    final enginesAsync = ref.watch(availableEnginesProvider);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Card(
          elevation: 0,
          color: theme.colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: theme.dividerColor),
          ),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        'assets/images/logo.png',
                        width: 42,
                        height: 42,
                        filterQuality: FilterQuality.high,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LocalLeaf',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Offline-first Overleaf-style LaTeX IDE',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _createNewProject,
                        icon: const Icon(Icons.add),
                        label: const Text('New Starter Project'),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _openExistingFolder,
                        icon: const Icon(Icons.folder_open),
                        label: const Text('Open Project Folder'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                  ],
                ),
                if (settings.recentProjects.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Text(
                    'RECENT PROJECTS',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...settings.recentProjects.take(5).map((dir) {
                    return ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      leading: const Icon(Icons.folder_outlined, size: 18),
                      title: Text(p.basename(dir)),
                      subtitle: Text(
                        dir,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                      onTap: () => _loadProjectAndCompile(dir),
                    );
                  }),
                ],
                const SizedBox(height: 18),
                enginesAsync.when(
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (engines) {
                    final detected = engines
                        .where((e) => e.available)
                        .map((e) => e.type.executable)
                        .toList();
                    if (detected.isNotEmpty) {
                      return Text(
                        'Detected engines: ${detected.join(', ')}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      );
                    }

                    final installState = ref.watch(tectonicInstallProvider);
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.download_for_offline_outlined,
                                size: 18,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'No LaTeX engine detected on this PC',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Install Tectonic (~25 MB) with one click to compile LaTeX offline without MiKTeX or TeX Live.',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          if (installState.isInstalling) ...[
                            LinearProgressIndicator(
                              value: installState.progress,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              installState.statusMessage ??
                                  'Downloading Tectonic...',
                              style: theme.textTheme.labelSmall,
                            ),
                          ] else ...[
                            if (installState.error != null) ...[
                              Text(
                                'Install failed: ${installState.error}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                              const SizedBox(height: 6),
                            ],
                            FilledButton.tonalIcon(
                              onPressed: () async {
                                final path = await ref
                                    .read(tectonicInstallProvider.notifier)
                                    .install();
                                if (path != null) {
                                  await ref
                                      .read(settingsProvider.notifier)
                                      .setSelectedEngine(
                                        LatexEngineType.tectonic,
                                      );
                                  ref.invalidate(availableEnginesProvider);
                                }
                              },
                              icon: const Icon(Icons.download, size: 16),
                              label: const Text('Download & Install Tectonic'),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBar(
    BuildContext context,
    WorkspaceState workspace,
    CompileResult compile,
    AppSettings settings,
  ) {
    final theme = Theme.of(context);

    String statusLabel;
    Color statusColor = theme.colorScheme.onSurfaceVariant;
    switch (compile.status) {
      case CompileStatus.idle:
        statusLabel = 'Ready';
      case CompileStatus.compiling:
        statusLabel = 'Compiling with ${settings.selectedEngine.executable}...';
        statusColor = theme.colorScheme.primary;
      case CompileStatus.success:
        final ms = compile.duration.inMilliseconds;
        statusLabel = 'Compiled in ${(ms / 1000).toStringAsFixed(2)}s';
        statusColor = theme.colorScheme.primary;
      case CompileStatus.error:
        statusLabel = 'Build failed';
        statusColor = theme.colorScheme.error;
      case CompileStatus.cancelled:
        statusLabel = 'Build cancelled';
    }

    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: theme.appBarTheme.backgroundColor,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          Text(
            statusLabel,
            style: theme.textTheme.labelSmall?.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 14),
          InkWell(
            onTap: () => setState(() => _showLogsPanel = !_showLogsPanel),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 13,
                  color: compile.errorCount > 0
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 3),
                Text(
                  '${compile.errorCount}',
                  style: theme.textTheme.labelSmall,
                ),
                const SizedBox(width: 10),
                Icon(
                  Icons.warning_amber_rounded,
                  size: 13,
                  color: compile.warningCount > 0
                      ? Colors.amber.shade600
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 3),
                Text(
                  '${compile.warningCount}',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
          const Spacer(),
          if (workspace.activeTab != null) ...[
            if (p.extension(workspace.activeTab!.name).toLowerCase() ==
                '.tex') ...[
              Text(
                '${_outlineService.countWords(workspace.activeTab!.content)} words',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 14),
            ],
            Text(
              'Ln ${workspace.cursorLine}, Col ${workspace.cursorColumn}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 14),
          ],
          Text(
            settings.selectedEngine.label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
