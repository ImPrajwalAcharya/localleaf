import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../compiler/compiler_provider.dart';
import '../workspace/workspace_provider.dart';
import 'synctex_service.dart';

final syncTexServiceProvider = Provider<SyncTexService>(
  (ref) => SyncTexService(),
);

final syncTexDataProvider = FutureProvider<SyncTexData>((ref) async {
  final synctexPath = ref.watch(
    compilerProvider.select((c) => c.synctexPath),
  );
  // Also re-load when compilation timestamp updates.
  ref.watch(compilerProvider.select((c) => c.timestamp));

  if (synctexPath == null) return SyncTexData.empty;
  final service = ref.read(syncTexServiceProvider);
  return service.loadFromFile(synctexPath);
});

class PdfSyncHighlightNotifier extends Notifier<SyncTexPdfLocation?> {
  int _counter = 0;

  @override
  SyncTexPdfLocation? build() => null;

  void highlight(SyncTexPdfLocation location) {
    state = location;
  }

  void clear() {
    state = null;
  }

  bool forwardSearchCurrentCursor() {
    final syncData = ref.read(syncTexDataProvider).value;
    if (syncData == null || syncData.isEmpty) return false;

    final workspace = ref.read(workspaceProvider);
    final activeFile = workspace.activeTabPath;
    if (activeFile == null) return false;

    _counter++;
    final location = syncData.forwardSearch(
      filePath: activeFile,
      line: workspace.cursorLine,
      requestId: _counter,
      projectDir: workspace.projectDir,
    );
    if (location == null) return false;
    state = location;
    return true;
  }
}

final pdfSyncHighlightProvider =
    NotifierProvider<PdfSyncHighlightNotifier, SyncTexPdfLocation?>(
  PdfSyncHighlightNotifier.new,
);
