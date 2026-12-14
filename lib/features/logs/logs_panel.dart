import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/project_models.dart';
import '../compiler/compiler_provider.dart';
import '../workspace/workspace_provider.dart';

class LogsPanel extends ConsumerStatefulWidget {
  const LogsPanel({
    super.key,
    required this.onClose,
  });

  final VoidCallback onClose;

  @override
  ConsumerState<LogsPanel> createState() => _LogsPanelState();
}

class _LogsPanelState extends ConsumerState<LogsPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compile = ref.watch(compilerProvider);
    final theme = Theme.of(context);

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border(
          top: BorderSide(color: theme.dividerColor),
        ),
      ),
      child: Column(
        children: [
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: theme.dividerColor)),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 240,
                  child: TabBar(
                    controller: _tabController,
                    isScrollable: false,
                    indicatorSize: TabBarIndicatorSize.tab,
                    labelStyle: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    tabs: [
                      Tab(text: 'Problems (${compile.diagnostics.length})'),
                      const Tab(text: 'Raw Log'),
                    ],
                  ),
                ),
                const Spacer(),
                if (compile.rawLog.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.copy, size: 15),
                    tooltip: 'Copy Raw Log',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: compile.rawLog));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Compiler log copied to clipboard'),
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                  ),
                IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  tooltip: 'Hide Panel',
                  onPressed: widget.onClose,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildProblemsList(context, compile),
                _buildRawLog(context, compile),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProblemsList(BuildContext context, CompileResult compile) {
    final theme = Theme.of(context);
    if (compile.diagnostics.isEmpty) {
      return Center(
        child: Text(
          compile.status == CompileStatus.idle
              ? 'No compilation run yet.'
              : 'No errors or warnings detected.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: compile.diagnostics.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: theme.dividerColor),
      itemBuilder: (context, index) {
        final diag = compile.diagnostics[index];
        final isError = diag.severity == DiagnosticSeverity.error;
        final color = isError ? theme.colorScheme.error : Colors.amber.shade600;
        final location = [
          if (diag.filePath != null) diag.filePath!,
          if (diag.line != null) 'line ${diag.line}',
        ].join(': ');

        return InkWell(
          onTap: (diag.filePath != null || diag.line != null)
              ? () {
                  ref.read(workspaceProvider.notifier).jumpToLocation(
                        diag.filePath ?? '',
                        diag.line ?? 1,
                      );
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isError ? Icons.error_outline : Icons.warning_amber_rounded,
                  size: 16,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        diag.message,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (location.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            location,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                if (diag.line != null)
                  Icon(
                    Icons.arrow_forward_ios,
                    size: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildRawLog(BuildContext context, CompileResult compile) {
    final theme = Theme.of(context);
    if (compile.rawLog.isEmpty) {
      return Center(
        child: Text(
          'No compiler output yet.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(10),
      child: SelectableText(
        compile.rawLog,
        style: TextStyle(
          fontFamily: 'Consolas',
          fontSize: 12,
          height: 1.4,
          color: theme.colorScheme.onSurface,
        ),
      ),
    );
  }
}
