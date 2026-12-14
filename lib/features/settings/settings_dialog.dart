import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/project_models.dart';
import '../compiler/compiler_provider.dart';
import '../compiler/tectonic_installer_service.dart';
import 'settings_provider.dart';

class SettingsDialog extends ConsumerStatefulWidget {
  const SettingsDialog({super.key});

  @override
  ConsumerState<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends ConsumerState<SettingsDialog> {
  final Map<LatexEngineType, TextEditingController> _pathControllers = {};

  @override
  void initState() {
    super.initState();
    final settings = ref.read(settingsProvider);
    for (final engine in LatexEngineType.values) {
      _pathControllers[engine] = TextEditingController(
        text: settings.customBinaryPaths[engine] ?? '',
      );
    }
  }

  @override
  void dispose() {
    for (final c in _pathControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final enginesAsync = ref.watch(availableEnginesProvider);
    final installState = ref.watch(tectonicInstallProvider);
    final theme = Theme.of(context);

    return AlertDialog(
      title: const Text('Settings'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Appearance & Compilation',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Dark Theme'),
                value: settings.darkMode,
                onChanged: (v) =>
                    ref.read(settingsProvider.notifier).setDarkMode(v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-Compile on Edit'),
                subtitle: Text(
                  'Recompiles ${settings.autoCompileDelayMs} ms after typing stops',
                ),
                value: settings.autoCompile,
                onChanged: (v) =>
                    ref.read(settingsProvider.notifier).setAutoCompile(v),
              ),
              Row(
                children: [
                  const Text('Auto-compile delay'),
                  Expanded(
                    child: Slider(
                      min: 500,
                      max: 3000,
                      divisions: 10,
                      value: settings.autoCompileDelayMs
                          .clamp(500, 3000)
                          .toDouble(),
                      label: '${settings.autoCompileDelayMs} ms',
                      onChanged: (v) => ref
                          .read(settingsProvider.notifier)
                          .setAutoCompileDelayMs(v.round()),
                    ),
                  ),
                  SizedBox(
                    width: 60,
                    child: Text('${settings.autoCompileDelayMs} ms'),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Automatic Version Snapshots'),
                subtitle: Text(
                  'Saves a Git checkpoint on successful compile (at most once every ${settings.autoSnapshotIntervalMinutes} min)',
                ),
                value: settings.autoSnapshot,
                onChanged: (v) =>
                    ref.read(settingsProvider.notifier).setAutoSnapshot(v),
              ),
              if (settings.autoSnapshot)
                Row(
                  children: [
                    const Text('Snapshot cooldown'),
                    const Spacer(),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 1, label: Text('1m')),
                        ButtonSegment(value: 2, label: Text('2m')),
                        ButtonSegment(value: 5, label: Text('5m')),
                        ButtonSegment(value: 10, label: Text('10m')),
                      ],
                      selected: {settings.autoSnapshotIntervalMinutes},
                      onSelectionChanged: (values) {
                        if (values.isNotEmpty) {
                          ref
                              .read(settingsProvider.notifier)
                              .setAutoSnapshotIntervalMinutes(values.first);
                        }
                      },
                    ),
                  ],
                ),
              const Divider(height: 24),
              Row(
                children: [
                  Text('LaTeX Engines', style: theme.textTheme.titleSmall),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => ref.invalidate(availableEnginesProvider),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Re-detect'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              enginesAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(12),
                  child: LinearProgressIndicator(),
                ),
                error: (e, _) => Text('Error detecting engines: $e'),
                data: (engines) => Column(
                  children: engines.map((info) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                info.available
                                    ? Icons.check_circle
                                    : Icons.cancel_outlined,
                                size: 16,
                                color: info.available
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                info.type.label,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  info.resolvedPath ?? 'Not found on PATH',
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if (info.type == LatexEngineType.tectonic &&
                                  !info.available)
                                FilledButton.tonalIcon(
                                  onPressed: installState.isInstalling
                                      ? null
                                      : () async {
                                          final installedPath = await ref
                                              .read(tectonicInstallProvider
                                                  .notifier)
                                              .install();
                                          if (installedPath != null) {
                                            ref.invalidate(
                                              availableEnginesProvider,
                                            );
                                            await ref
                                                .read(settingsProvider.notifier)
                                                .setSelectedEngine(
                                                  LatexEngineType.tectonic,
                                                );
                                          }
                                        },
                                  icon: const Icon(Icons.download, size: 15),
                                  label: const Text('Install'),
                                ),
                            ],
                          ),
                          if (info.type == LatexEngineType.tectonic &&
                              (installState.isInstalling ||
                                  installState.error != null)) ...[
                            const SizedBox(height: 6),
                            if (installState.isInstalling) ...[
                              LinearProgressIndicator(
                                value: installState.progress,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                installState.statusMessage ??
                                    'Installing Tectonic...',
                                style: theme.textTheme.labelSmall,
                              ),
                            ] else if (installState.error != null)
                              Text(
                                'Install failed: ${installState.error}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                          ],
                          const SizedBox(height: 4),
                          TextField(
                            controller: _pathControllers[info.type],
                            style: const TextStyle(fontSize: 12),
                            decoration: InputDecoration(
                              hintText:
                                  'Optional custom path to ${info.type.executable}',
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                            ),
                            onSubmitted: (value) async {
                              await ref
                                  .read(settingsProvider.notifier)
                                  .setCustomBinaryPath(info.type, value);
                              ref.invalidate(availableEnginesProvider);
                            },
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () async {
            final notifier = ref.read(settingsProvider.notifier);
            for (final entry in _pathControllers.entries) {
              await notifier.setCustomBinaryPath(entry.key, entry.value.text);
            }
            ref.invalidate(availableEnginesProvider);
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save & Close'),
        ),
      ],
    );
  }
}
