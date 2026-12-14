import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../compiler/compiler_provider.dart';
import '../workspace/workspace_provider.dart';
import 'git_history_service.dart';
import 'history_provider.dart';

class HistoryDialog extends ConsumerStatefulWidget {
  const HistoryDialog({super.key});

  @override
  ConsumerState<HistoryDialog> createState() => _HistoryDialogState();
}

class _HistoryDialogState extends ConsumerState<HistoryDialog> {
  final TextEditingController _messageController = TextEditingController();
  String? _selectedCommitHash; // null means "Working Changes"
  List<DiffLine> _diffLines = const [];
  bool _loadingDiff = false;
  bool _busyAction = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDiffForSelection(null);
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadDiffForSelection(String? commitHash) async {
    final projectDir = ref.read(workspaceProvider).projectDir;
    if (projectDir == null) return;

    setState(() {
      _selectedCommitHash = commitHash;
      _loadingDiff = true;
    });

    final service = ref.read(gitHistoryServiceProvider);
    final rawDiff = commitHash == null
        ? await service.getWorkingDiff(projectDir)
        : await service.getCommitDiff(projectDir, commitHash);
    final lines = service.parseUnifiedDiff(rawDiff);

    if (mounted) {
      setState(() {
        _diffLines = lines;
        _loadingDiff = false;
      });
    }
  }

  Future<void> _initGitRepo() async {
    final projectDir = ref.read(workspaceProvider).projectDir;
    if (projectDir == null) return;

    setState(() => _busyAction = true);
    try {
      await ref.read(workspaceProvider.notifier).saveAllFiles();
      await ref.read(gitHistoryServiceProvider).initRepository(projectDir);
      ref.invalidate(historySnapshotProvider);
      await _loadDiffForSelection(null);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to initialize Git: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _saveSnapshot() async {
    final projectDir = ref.read(workspaceProvider).projectDir;
    if (projectDir == null) return;

    setState(() => _busyAction = true);
    try {
      await ref.read(workspaceProvider.notifier).saveAllFiles();
      final created = await ref
          .read(gitHistoryServiceProvider)
          .createSnapshot(projectDir, _messageController.text);
      if (created) {
        _messageController.clear();
        ref.invalidate(historySnapshotProvider);
        await _loadDiffForSelection(null);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Snapshot saved to local Git history'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No changes to snapshot'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _restoreSelectedCommit(GitCommitInfo commit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore Snapshot?'),
        content: Text(
          'Restore project files to "${commit.message}" (${commit.shortHash})?\n\n'
          'Your Git history will be preserved, and restored files will appear as working changes.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final projectDir = ref.read(workspaceProvider).projectDir;
    if (projectDir == null) return;

    setState(() => _busyAction = true);
    try {
      await ref
          .read(gitHistoryServiceProvider)
          .restoreCommit(projectDir, commit.hash);
      await ref.read(workspaceProvider.notifier).reloadFromDisk();
      ref.invalidate(historySnapshotProvider);
      await _loadDiffForSelection(null);
      await ref.read(compilerProvider.notifier).compileCurrentProject();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restored snapshot ${commit.shortHash}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Restore failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshotAsync = ref.watch(historySnapshotProvider);
    final theme = Theme.of(context);

    return Dialog(
      insetPadding: const EdgeInsets.all(28),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 680),
        child: Column(
          children: [
            Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainer,
                border: Border(bottom: BorderSide(color: theme.dividerColor)),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(12)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.history,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Version History (Local Git)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.refresh, size: 18),
                    tooltip: 'Refresh History',
                    onPressed: () {
                      ref.invalidate(historySnapshotProvider);
                      _loadDiffForSelection(_selectedCommitHash);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: snapshotAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text('Error loading Git: $e')),
                data: (snapshot) {
                  if (!snapshot.gitInstalled) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Git was not found on your system PATH. Install Git to enable local version history.',
                        ),
                      ),
                    );
                  }

                  if (!snapshot.isRepo) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.history_toggle_off,
                            size: 48,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Version history is not enabled for this project yet.',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'LocalLeaf will initialize a local Git repository and create a .gitignore for TeX build files.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: _busyAction ? null : _initGitRepo,
                            icon: const Icon(Icons.play_arrow, size: 18),
                            label: const Text('Enable Version History'),
                          ),
                        ],
                      ),
                    );
                  }

                  return _buildHistoryBody(context, snapshot);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryBody(BuildContext context, GitRepoSnapshot snapshot) {
    final theme = Theme.of(context);
    GitCommitInfo? selectedCommit;
    if (_selectedCommitHash != null) {
      for (final c in snapshot.commits) {
        if (c.hash == _selectedCommitHash) {
          selectedCommit = c;
          break;
        }
      }
    }

    return Row(
      children: [
        // Left timeline & snapshot creator
        SizedBox(
          width: 310,
          child: Container(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainer,
              border: Border(right: BorderSide(color: theme.dividerColor)),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _messageController,
                        style: const TextStyle(fontSize: 12.5),
                        decoration: const InputDecoration(
                          hintText: 'Snapshot label (e.g. Added methods)',
                          contentPadding: EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                        ),
                        onSubmitted: (_) => _saveSnapshot(),
                      ),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: _busyAction ? null : _saveSnapshot,
                        icon: const Icon(Icons.bookmark_add_outlined, size: 16),
                        label: Text(
                          snapshot.changedFiles.isEmpty
                              ? 'Save Snapshot'
                              : 'Save Snapshot (${snapshot.changedFiles.length} changed)',
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: theme.dividerColor),
                Expanded(
                  child: ListView(
                    children: [
                      ListTile(
                        dense: true,
                        selected: _selectedCommitHash == null,
                        selectedTileColor: theme.colorScheme.primary
                            .withValues(alpha: 0.14),
                        leading: Icon(
                          Icons.edit_note,
                          size: 18,
                          color: snapshot.changedFiles.isNotEmpty
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        title: const Text('Uncommitted Changes'),
                        subtitle: Text(
                          snapshot.changedFiles.isEmpty
                              ? 'Working tree clean'
                              : '${snapshot.changedFiles.length} file(s) modified',
                          style: theme.textTheme.labelSmall,
                        ),
                        onTap: () => _loadDiffForSelection(null),
                      ),
                      Divider(height: 1, color: theme.dividerColor),
                      ...snapshot.commits.map((commit) {
                        final isSelected = _selectedCommitHash == commit.hash;
                        final isAuto = commit.message.startsWith('[Auto]');
                        final displayMessage = isAuto
                            ? commit.message.replaceFirst('[Auto]', '').trim()
                            : commit.message;
                        final dateStr =
                            '${commit.date.year}-${commit.date.month.toString().padLeft(2, '0')}-${commit.date.day.toString().padLeft(2, '0')} '
                            '${commit.date.hour.toString().padLeft(2, '0')}:${commit.date.minute.toString().padLeft(2, '0')}';
                        return ListTile(
                          dense: true,
                          selected: isSelected,
                          selectedTileColor: theme.colorScheme.primary
                              .withValues(alpha: 0.14),
                          leading: Icon(
                            isAuto ? Icons.schedule : Icons.bookmark_outline,
                            size: 18,
                            color: isSelected
                                ? theme.colorScheme.primary
                                : (isAuto
                                    ? theme.colorScheme.onSurfaceVariant
                                    : theme.colorScheme.primary),
                          ),
                          title: Row(
                            children: [
                              if (isAuto) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: theme
                                        .colorScheme.surfaceContainerHigh,
                                    borderRadius: BorderRadius.circular(3),
                                    border:
                                        Border.all(color: theme.dividerColor),
                                  ),
                                  child: Text(
                                    'AUTO',
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Text(
                                  displayMessage,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            '${commit.shortHash} • $dateStr',
                            style: theme.textTheme.labelSmall,
                          ),
                          onTap: () => _loadDiffForSelection(commit.hash),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // Right diff viewer
        Expanded(
          child: Column(
            children: [
              Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  border: Border(bottom: BorderSide(color: theme.dividerColor)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        selectedCommit == null
                            ? 'Working Tree Diff'
                            : '${selectedCommit.shortHash} — ${selectedCommit.message}',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (selectedCommit != null)
                      OutlinedButton.icon(
                        onPressed: _busyAction
                            ? null
                            : () => _restoreSelectedCommit(selectedCommit!),
                        icon: const Icon(Icons.restore, size: 15),
                        label: const Text('Restore Snapshot'),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: _loadingDiff
                    ? const Center(child: CircularProgressIndicator())
                    : _diffLines.isEmpty
                        ? Center(
                            child: Text(
                              _selectedCommitHash == null
                                  ? 'No uncommitted changes.'
                                  : 'No text diff for this snapshot.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        : Container(
                            color: theme.colorScheme.surface,
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              itemCount: _diffLines.length,
                              itemBuilder: (context, index) {
                                final line = _diffLines[index];
                                return _DiffLineRow(line: line);
                              },
                            ),
                          ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DiffLineRow extends StatelessWidget {
  const _DiffLineRow({required this.line});

  final DiffLine line;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    Color? bgColor;
    Color textColor = theme.colorScheme.onSurface;
    FontWeight fontWeight = FontWeight.normal;

    switch (line.kind) {
      case DiffLineKind.added:
        bgColor = isDark
            ? const Color(0xFF1E3A28)
            : const Color(0xFFE6FFEC);
        textColor = isDark ? const Color(0xFF7EE787) : const Color(0xFF116329);
      case DiffLineKind.removed:
        bgColor = isDark
            ? const Color(0xFF3E1F24)
            : const Color(0xFFFFEBE9);
        textColor = isDark ? const Color(0xFFFF7B72) : const Color(0xFF82071E);
      case DiffLineKind.hunk:
        bgColor = theme.colorScheme.primary.withValues(alpha: 0.1);
        textColor = theme.colorScheme.primary;
        fontWeight = FontWeight.w600;
      case DiffLineKind.fileHeader:
        bgColor = theme.colorScheme.surfaceContainerHigh;
        fontWeight = FontWeight.w700;
      case DiffLineKind.context:
        break;
    }

    return Container(
      width: double.infinity,
      color: bgColor,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1.5),
      child: SelectableText(
        line.text,
        style: TextStyle(
          fontFamily: 'Consolas',
          fontSize: 12,
          height: 1.35,
          color: textColor,
          fontWeight: fontWeight,
        ),
      ),
    );
  }
}
