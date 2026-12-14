import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:re_editor/re_editor.dart';
import 'package:re_highlight/languages/latex.dart';
import 'package:re_highlight/styles/atom-one-dark.dart';
import 'package:re_highlight/styles/atom-one-light.dart';

import '../../core/models/project_models.dart';
import '../settings/settings_provider.dart';
import '../synctex/synctex_provider.dart';
import '../workspace/workspace_provider.dart';
import 'latex_autocomplete.dart';
import 'project_index_service.dart';

class EditorPanel extends ConsumerStatefulWidget {
  const EditorPanel({
    super.key,
    required this.onContentEdited,
    required this.onSaveRequested,
    required this.onCompileRequested,
  });

  final VoidCallback onContentEdited;
  final VoidCallback onSaveRequested;
  final VoidCallback onCompileRequested;

  @override
  ConsumerState<EditorPanel> createState() => _EditorPanelState();
}

class _EditorPanelState extends ConsumerState<EditorPanel> {
  final Map<String, CodeLineEditingController> _controllers = {};
  final Map<String, CodeFindController> _findControllers = {};
  final FocusNode _editorFocusNode = FocusNode();
  int _lastHandledJumpId = 0;
  int _lastHandledInsertId = 0;
  int _lastReloadRevision = 0;
  bool _isDraggingOverEditor = false;
  ProjectIndex _cachedIndex = ProjectIndex.empty;
  late final LatexAutocompletePromptsBuilder _promptsBuilder;

  @override
  void initState() {
    super.initState();
    _promptsBuilder = LatexAutocompletePromptsBuilder(
      getIndex: () => _cachedIndex,
    );
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final fc in _findControllers.values) {
      fc.dispose();
    }
    _editorFocusNode.dispose();
    super.dispose();
  }

  CodeLineEditingController _controllerForTab(OpenTab tab) {
    final existing = _controllers[tab.path];
    if (existing != null) {
      return existing;
    }
    final controller = CodeLineEditingController.fromText(tab.content);
    controller.addListener(() {
      final sel = controller.selection;
      ref.read(workspaceProvider.notifier).updateCursorPosition(
            sel.extentIndex + 1,
            sel.extentOffset + 1,
          );
    });
    _controllers[tab.path] = controller;
    _findControllers[tab.path] = CodeFindController(controller);
    return controller;
  }

  void _pruneClosedControllers(List<OpenTab> openTabs) {
    final openPaths = openTabs.map((t) => t.path).toSet();
    final stalePaths =
        _controllers.keys.where((path) => !openPaths.contains(path)).toList();
    for (final path in stalePaths) {
      _findControllers.remove(path)?.dispose();
      _controllers.remove(path)?.dispose();
    }
  }

  void _handleJumpIfNeeded(EditorJumpRequest? request, OpenTab? activeTab) {
    if (request == null ||
        request.id == _lastHandledJumpId ||
        activeTab == null ||
        activeTab.path != request.filePath) {
      return;
    }
    _lastHandledJumpId = request.id;
    final controller = _controllers[activeTab.path];
    if (controller == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final lineCount = controller.lineCount;
      if (lineCount == 0) return;
      final targetIndex = (request.line - 1).clamp(0, lineCount - 1);
      controller.selectLine(targetIndex);
      controller.makeCursorCenterIfInvisible();
      _editorFocusNode.requestFocus();
    });
  }

  void _syncReloadIfNeeded(WorkspaceState workspace) {
    if (workspace.reloadRevision == _lastReloadRevision) return;
    _lastReloadRevision = workspace.reloadRevision;
    for (final tab in workspace.openTabs) {
      final controller = _controllers[tab.path];
      if (controller != null && controller.text != tab.content) {
        controller.text = tab.content;
      }
    }
  }

  void _handleInsertIfNeeded(
    EditorInsertRequest? request,
    OpenTab? activeTab,
  ) {
    if (request == null ||
        request.id == _lastHandledInsertId ||
        activeTab == null) {
      return;
    }
    _lastHandledInsertId = request.id;
    final controller = _controllers[activeTab.path];
    if (controller == null) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller.replaceSelection(request.text);
      ref
          .read(workspaceProvider.notifier)
          .updateFileContent(activeTab.path, controller.text);
      widget.onContentEdited();
      _editorFocusNode.requestFocus();
    });
  }

  void _wrapOrInsert(
    OpenTab activeTab, {
    required String prefix,
    required String suffix,
    String placeholder = '',
  }) {
    final controller = _controllers[activeTab.path];
    if (controller == null) return;
    final selected = controller.selectedText;
    final inner = selected.isNotEmpty ? selected : placeholder;
    controller.replaceSelection('$prefix$inner$suffix');
    ref
        .read(workspaceProvider.notifier)
        .updateFileContent(activeTab.path, controller.text);
    widget.onContentEdited();
    _editorFocusNode.requestFocus();
  }

  Widget _buildFormattingToolbar(BuildContext context, OpenTab activeTab) {
    final theme = Theme.of(context);
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _FormatToolButton(
              icon: Icons.format_bold,
              tooltip: 'Bold (\\textbf{...})',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix: r'\textbf{',
                suffix: '}',
                placeholder: 'bold text',
              ),
            ),
            _FormatToolButton(
              icon: Icons.format_italic,
              tooltip: 'Italic (\\textit{...})',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix: r'\textit{',
                suffix: '}',
                placeholder: 'italic text',
              ),
            ),
            _FormatToolButton(
              icon: Icons.title,
              tooltip: 'Section (\\section{...})',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix: r'\section{',
                suffix: '}\n',
                placeholder: 'Section Title',
              ),
            ),
            VerticalDivider(
              width: 12,
              indent: 6,
              endIndent: 6,
              color: theme.dividerColor,
            ),
            _FormatToolButton(
              icon: Icons.functions,
              tooltip: 'Inline Math (\$...\$)',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix: r'$',
                suffix: r'$',
                placeholder: 'x^2 + y^2 = z^2',
              ),
            ),
            _FormatToolButton(
              icon: Icons.calculate_outlined,
              tooltip: 'Equation Block',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix: '\\begin{equation}\n  ',
                suffix: '\n\\end{equation}\n',
                placeholder: r'E = mc^2',
              ),
            ),
            VerticalDivider(
              width: 12,
              indent: 6,
              endIndent: 6,
              color: theme.dividerColor,
            ),
            _FormatToolButton(
              icon: Icons.format_list_bulleted,
              tooltip: 'Bullet List (itemize)',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix: '\\begin{itemize}\n  \\item ',
                suffix: '\n\\end{itemize}\n',
                placeholder: 'First item',
              ),
            ),
            _FormatToolButton(
              icon: Icons.table_chart_outlined,
              tooltip: 'Insert Table',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix:
                    '\\begin{table}[h]\n  \\centering\n  \\begin{tabular}{ll}\n    \\hline\n    ',
                suffix:
                    ' \\\\\n    \\hline\n    Row 1 & Value 1 \\\\\n    \\hline\n  \\end{tabular}\n  \\caption{Table caption}\n  \\label{tab:example}\n\\end{table}\n',
                placeholder: 'Column A & Column B',
              ),
            ),
            _FormatToolButton(
              icon: Icons.image_outlined,
              tooltip: 'Insert Figure',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix:
                    '\\begin{figure}[h]\n  \\centering\n  \\includegraphics[width=0.8\\linewidth]{',
                suffix:
                    '}\n  \\caption{Figure caption}\n  \\label{fig:example}\n\\end{figure}\n',
                placeholder: 'images/figure.png',
              ),
            ),
            _FormatToolButton(
              icon: Icons.format_quote_outlined,
              tooltip: 'Insert Citation (\\cite{...})',
              onPressed: () => _wrapOrInsert(
                activeTab,
                prefix: r'\cite{',
                suffix: '}',
                placeholder: 'key',
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final darkMode = ref.watch(settingsProvider.select((s) => s.darkMode));
    final projectIndexAsync = ref.watch(projectIndexProvider);
    projectIndexAsync.whenData((idx) => _cachedIndex = idx);
    final theme = Theme.of(context);

    _pruneClosedControllers(workspace.openTabs);
    _syncReloadIfNeeded(workspace);
    final activeTab = workspace.activeTab;

    if (activeTab != null) {
      _controllerForTab(activeTab);
      _handleJumpIfNeeded(workspace.jumpRequest, activeTab);
      _handleInsertIfNeeded(workspace.insertRequest, activeTab);
    }

    return DropTarget(
      onDragEntered: (_) {
        if (workspace.projectDir != null && activeTab != null) {
          setState(() => _isDraggingOverEditor = true);
        }
      },
      onDragExited: (_) {
        if (_isDraggingOverEditor) {
          setState(() => _isDraggingOverEditor = false);
        }
      },
      onDragDone: (details) async {
        setState(() => _isDraggingOverEditor = false);
        if (workspace.projectDir == null || activeTab == null) return;
        final paths = details.files.map((f) => f.path).toList();
        final imported =
            await ref.read(workspaceProvider.notifier).importAssetFiles(paths);
        final service = ref.read(workspaceServiceProvider);
        final imageSnippets = imported
            .where(service.isImageFile)
            .map((rel) => '\\includegraphics[width=0.8\\linewidth]{$rel}')
            .toList();
        if (imageSnippets.isNotEmpty) {
          ref
              .read(workspaceProvider.notifier)
              .requestInsertSnippet(imageSnippets.join('\n'));
        }
      },
      child: Stack(
        children: [
          Container(
            color: theme.colorScheme.surface,
            child: Column(
              children: [
                _buildTabBar(context, workspace, activeTab),
                if (activeTab != null &&
                    p.extension(activeTab.name).toLowerCase() == '.tex')
                  _buildFormattingToolbar(context, activeTab),
                Expanded(
                  child: activeTab == null
                      ? _buildEmptyState(context, workspace)
                      : _buildCodeEditor(context, activeTab, darkMode),
                ),
              ],
            ),
          ),
          if (_isDraggingOverEditor)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    border: Border.all(
                      color: theme.colorScheme.primary,
                      width: 2,
                    ),
                  ),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: theme.colorScheme.primary),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            color: theme.colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Drop image to upload & insert \\includegraphics',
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
            ),
        ],
      ),
    );
  }

  Widget _buildTabBar(
    BuildContext context,
    WorkspaceState workspace,
    OpenTab? activeTab,
  ) {
    final theme = Theme.of(context);

    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: workspace.openTabs.length,
              itemBuilder: (context, index) {
                final tab = workspace.openTabs[index];
                final isActive = tab.path == workspace.activeTabPath;
                return InkWell(
                  onTap: () =>
                      ref.read(workspaceProvider.notifier).selectTab(tab.path),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: isActive
                          ? theme.colorScheme.surface
                          : Colors.transparent,
                      border: Border(
                        right: BorderSide(color: theme.dividerColor),
                        top: BorderSide(
                          color: isActive
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          p.extension(tab.name).toLowerCase() == '.tex'
                              ? Icons.description_outlined
                              : Icons.insert_drive_file_outlined,
                          size: 14,
                          color: isActive
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          tab.name,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight:
                                isActive ? FontWeight.w600 : FontWeight.normal,
                          ),
                        ),
                        if (tab.isDirty) ...[
                          const SizedBox(width: 6),
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => ref
                              .read(workspaceProvider.notifier)
                              .closeTab(tab.path),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close,
                              size: 13,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (activeTab != null) ...[
            IconButton(
              icon: const Icon(Icons.my_location, size: 16),
              tooltip: 'Sync to PDF (Ctrl+J)',
              onPressed: () {
                final found = ref
                    .read(pdfSyncHighlightProvider.notifier)
                    .forwardSearchCurrentCursor();
                if (!found && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'No SyncTeX match for this line. Compile first.',
                      ),
                      duration: Duration(seconds: 2),
                    ),
                  );
                }
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            ),
            IconButton(
              icon: const Icon(Icons.search, size: 16),
              tooltip: 'Find (Ctrl+F)',
              onPressed: () => _findControllers[activeTab.path]?.findMode(),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            ),
            IconButton(
              icon: const Icon(Icons.find_replace, size: 16),
              tooltip: 'Find & Replace (Ctrl+H)',
              onPressed: () => _findControllers[activeTab.path]?.replaceMode(),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            ),
            IconButton(
              icon: Icon(
                Icons.save_outlined,
                size: 16,
                color: activeTab.isDirty ? theme.colorScheme.primary : null,
              ),
              tooltip: 'Save (Ctrl+S)',
              onPressed: activeTab.isDirty ? widget.onSaveRequested : null,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            ),
            const SizedBox(width: 4),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WorkspaceState workspace) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.edit_document,
            size: 44,
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 12),
          Text(
            workspace.projectDir == null
                ? 'No project open'
                : 'Select a file from the sidebar to start editing',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCodeEditor(
    BuildContext context,
    OpenTab activeTab,
    bool darkMode,
  ) {
    final theme = Theme.of(context);
    final controller = _controllerForTab(activeTab);
    final findController = _findControllers[activeTab.path]!;

    final highlightTheme = CodeHighlightTheme(
      languages: {
        'latex': CodeHighlightThemeMode(mode: langLatex),
      },
      theme: darkMode ? atomOneDarkTheme : atomOneLightTheme,
    );

    return CodeAutocomplete(
      viewBuilder: (context, notifier, onSelected) => LatexAutocompleteView(
        notifier: notifier,
        onSelected: onSelected,
      ),
      promptsBuilder: _promptsBuilder,
      child: CodeEditor(
        key: ValueKey(activeTab.path),
        controller: controller,
        findController: findController,
        focusNode: _editorFocusNode,
        wordWrap: true,
        autocompleteSymbols: true,
        onChanged: (value) {
          final newText = controller.text;
          if (newText != activeTab.content) {
            ref
                .read(workspaceProvider.notifier)
                .updateFileContent(activeTab.path, newText);
            widget.onContentEdited();
          }
        },
        style: CodeEditorStyle(
          fontSize: 13.5,
          fontFamily: 'Consolas',
          fontFamilyFallback: const [
            'Cascadia Code',
            'JetBrains Mono',
            'monospace',
          ],
          fontHeight: 1.45,
          backgroundColor: theme.colorScheme.surface,
          textColor: theme.colorScheme.onSurface,
          cursorColor: theme.colorScheme.primary,
          cursorLineColor: theme.colorScheme.primary.withValues(alpha: 0.08),
          selectionColor: theme.colorScheme.primary.withValues(alpha: 0.25),
          codeTheme: highlightTheme,
        ),
        indicatorBuilder:
            (context, editingController, chunkController, notifier) {
          return Row(
            children: [
              DefaultCodeLineNumber(
                controller: editingController,
                notifier: notifier,
                minNumberCount: 3,
                textStyle: TextStyle(
                  fontSize: 12,
                  fontFamily: 'Consolas',
                  color:
                      theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
                focusedTextStyle: TextStyle(
                  fontSize: 12,
                  fontFamily: 'Consolas',
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 8),
            ],
          );
        },
        findBuilder: (context, controller, readOnly) =>
            _EditorFindPanel(controller: controller),
        leadingDivider: VerticalDivider(
          width: 1,
          thickness: 1,
          color: theme.dividerColor,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
    );
  }
}

class _FormatToolButton extends StatelessWidget {
  const _FormatToolButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: 15),
      tooltip: tooltip,
      onPressed: onPressed,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 26),
    );
  }
}

class _EditorFindPanel extends StatelessWidget implements PreferredSizeWidget {
  const _EditorFindPanel({required this.controller});

  final CodeFindController controller;

  @override
  Size get preferredSize {
    final value = controller.value;
    if (value == null) return Size.zero;
    return Size(double.infinity, value.replaceMode ? 80 : 42);
  }

  @override
  Widget build(BuildContext context) {
    final value = controller.value;
    if (value == null) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final result = value.result;
    final matchText = result == null
        ? ''
        : '${result.matches.isEmpty ? 0 : result.index + 1}/${result.matches.length}';
    final isReplace = value.replaceMode;
    final isCaseSensitive = value.option.caseSensitive;
    final isRegex = value.option.regex;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        border: Border(bottom: BorderSide(color: theme.dividerColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 34,
            child: Row(
              children: [
                IconButton(
                  icon: Icon(
                    isReplace
                        ? Icons.keyboard_arrow_down
                        : Icons.chevron_right,
                    size: 16,
                  ),
                  tooltip: 'Toggle Replace',
                  onPressed: controller.toggleMode,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 28),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: controller.findInputController,
                    focusNode: controller.findInputFocusNode,
                    style: const TextStyle(fontSize: 12.5),
                    decoration: const InputDecoration(
                      hintText: 'Find...',
                      contentPadding:
                          EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    ),
                    onSubmitted: (_) => controller.nextMatch(),
                  ),
                ),
                const SizedBox(width: 6),
                _ToggleChipButton(
                  label: 'Aa',
                  tooltip: 'Match Case',
                  active: isCaseSensitive,
                  onTap: controller.toggleCaseSensitive,
                ),
                const SizedBox(width: 4),
                _ToggleChipButton(
                  label: '.*',
                  tooltip: 'Use Regular Expression',
                  active: isRegex,
                  onTap: controller.toggleRegex,
                ),
                const SizedBox(width: 8),
                if (matchText.isNotEmpty)
                  Text(
                    matchText,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_up, size: 17),
                  tooltip: 'Previous match',
                  onPressed: controller.previousMatch,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
                IconButton(
                  icon: const Icon(Icons.keyboard_arrow_down, size: 17),
                  tooltip: 'Next match',
                  onPressed: controller.nextMatch,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  tooltip: 'Close (Esc)',
                  onPressed: controller.close,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 26, minHeight: 26),
                ),
              ],
            ),
          ),
          if (isReplace) ...[
            const SizedBox(height: 4),
            SizedBox(
              height: 34,
              child: Row(
                children: [
                  const SizedBox(width: 28),
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: controller.replaceInputController,
                      focusNode: controller.replaceInputFocusNode,
                      style: const TextStyle(fontSize: 12.5),
                      decoration: const InputDecoration(
                        hintText: 'Replace with...',
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      ),
                      onSubmitted: (_) => controller.replaceMatch(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: result != null && result.matches.isNotEmpty
                        ? controller.replaceMatch
                        : null,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 28),
                    ),
                    child:
                        const Text('Replace', style: TextStyle(fontSize: 12)),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: result != null && result.matches.isNotEmpty
                        ? controller.replaceAllMatches
                        : null,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 28),
                    ),
                    child: const Text(
                      'Replace All',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ToggleChipButton extends StatelessWidget {
  const _ToggleChipButton({
    required this.label,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: active
                ? theme.colorScheme.primary.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: active ? theme.colorScheme.primary : theme.dividerColor,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Consolas',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: active
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
