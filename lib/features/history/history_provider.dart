import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../workspace/workspace_provider.dart';
import 'git_history_service.dart';

final gitHistoryServiceProvider = Provider<GitHistoryService>(
  (ref) => GitHistoryService(),
);

final historySnapshotProvider = FutureProvider<GitRepoSnapshot>((ref) async {
  final projectDir = ref.watch(workspaceProvider.select((s) => s.projectDir));
  if (projectDir == null) return GitRepoSnapshot.notInitialized;
  final service = ref.read(gitHistoryServiceProvider);
  return service.loadSnapshot(projectDir);
});
