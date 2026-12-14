import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../../core/models/project_models.dart';
import '../compiler/compiler_provider.dart';
import '../synctex/synctex_provider.dart';
import '../synctex/synctex_service.dart';
import '../workspace/workspace_provider.dart';

class PdfPreviewPanel extends ConsumerStatefulWidget {
  const PdfPreviewPanel({super.key});

  @override
  ConsumerState<PdfPreviewPanel> createState() => _PdfPreviewPanelState();
}

class _PdfPreviewPanelState extends ConsumerState<PdfPreviewPanel> {
  final PdfViewerController _controller = PdfViewerController();
  int _currentPage = 1;
  int _pageCount = 0;
  double? _savedZoom;
  int _buildCounter = 0;
  DateTime? _lastPdfTimestamp;
  int _lastHandledHighlightId = 0;
  Timer? _highlightClearTimer;

  @override
  void dispose() {
    _highlightClearTimer?.cancel();
    super.dispose();
  }

  void _handleForwardHighlight(SyncTexPdfLocation? highlight) {
    if (highlight == null || highlight.id == _lastHandledHighlightId) return;
    _lastHandledHighlightId = highlight.id;

    if (_controller.isReady) {
      unawaited(
        _controller.goToPage(
          pageNumber: highlight.page.clamp(1, _pageCount > 0 ? _pageCount : 1),
          duration: const Duration(milliseconds: 220),
        ),
      );
    }

    _highlightClearTimer?.cancel();
    _highlightClearTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) {
        ref.read(pdfSyncHighlightProvider.notifier).clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final compile = ref.watch(compilerProvider);
    final syncData = ref.watch(syncTexDataProvider).value ?? SyncTexData.empty;
    final highlight = ref.watch(pdfSyncHighlightProvider);
    final theme = Theme.of(context);

    if (compile.timestamp != null &&
        compile.timestamp != _lastPdfTimestamp &&
        compile.pdfBytes != null) {
      if (_controller.isReady) {
        _savedZoom = _controller.currentZoom;
      }
      _lastPdfTimestamp = compile.timestamp;
      _buildCounter++;
    }

    if (highlight != null && highlight.id != _lastHandledHighlightId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _handleForwardHighlight(highlight);
      });
    }

    return Container(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Column(
        children: [
          _buildHeader(context, compile, !syncData.isEmpty),
          Expanded(
            child: Stack(
              children: [
                if (compile.pdfBytes == null)
                  _buildPlaceholder(context, compile)
                else
                  PdfViewer.data(
                    compile.pdfBytes!,
                    key: ValueKey('pdf_$_buildCounter'),
                    sourceName: 'localleaf_build_$_buildCounter.pdf',
                    controller: _controller,
                    initialPageNumber: _currentPage,
                    params: PdfViewerParams(
                      scrollByMouseWheel: 1.0,
                      scrollByArrowKey: 60.0,
                      backgroundColor: theme.brightness == Brightness.dark
                          ? const Color(0xFF2B3038)
                          : const Color(0xFFE3E7EE),
                      pageDropShadow: const BoxShadow(
                        color: Colors.black26,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                      pageOverlaysBuilder: (context, pageRect, page) {
                        final overlays = <Widget>[
                          if (!syncData.isEmpty)
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onDoubleTapDown: (details) {
                                  final scaleX = page.width / pageRect.width;
                                  final scaleY = page.height / pageRect.height;
                                  final xPt =
                                      details.localPosition.dx * scaleX;
                                  final yPt =
                                      details.localPosition.dy * scaleY;
                                  final target = syncData.inverseSearch(
                                    page: page.pageNumber,
                                    xPt: xPt,
                                    yPt: yPt,
                                  );
                                  if (target != null) {
                                    ref
                                        .read(workspaceProvider.notifier)
                                        .jumpToLocation(
                                          target.filePath,
                                          target.line,
                                        );
                                  }
                                },
                              ),
                            ),
                        ];

                        if (highlight != null &&
                            highlight.page == page.pageNumber &&
                            page.width > 0 &&
                            page.height > 0) {
                          final left =
                              (highlight.xPt / page.width) * pageRect.width;
                          final top =
                              (highlight.yPt / page.height) * pageRect.height;
                          final width = (highlight.widthPt / page.width) *
                              pageRect.width;
                          final height = (highlight.heightPt / page.height) *
                              pageRect.height;
                          overlays.add(
                            Positioned(
                              left: left.clamp(0.0, pageRect.width - 12),
                              top: top.clamp(0.0, pageRect.height - 12),
                              width: width.clamp(24.0, pageRect.width),
                              height: height.clamp(12.0, pageRect.height),
                              child: IgnorePointer(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.primary
                                        .withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(3),
                                    border: Border.all(
                                      color: theme.colorScheme.primary,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }

                        return overlays;
                      },
                      onPageChanged: (pageNumber) {
                        if (pageNumber != null && mounted) {
                          setState(() => _currentPage = pageNumber);
                        }
                      },
                      onViewerReady: (document, controller) {
                        if (!mounted) return;
                        setState(() {
                          _pageCount = document.pages.length;
                          if (_currentPage > _pageCount && _pageCount > 0) {
                            _currentPage = _pageCount;
                          }
                        });
                        if (_savedZoom != null && _savedZoom! > 0) {
                          controller.setZoom(
                            controller.centerPosition,
                            _savedZoom!,
                          );
                        }
                      },
                    ),
                  ),
                if (compile.status == CompileStatus.compiling)
                  Positioned(
                    top: 10,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: theme.dividerColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 260),
                            child: Text(
                              compile.liveProgressText ?? 'Compiling...',
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    CompileResult compile,
    bool hasSyncTex,
  ) {
    final theme = Theme.of(context);
    final hasPdf = compile.pdfBytes != null;

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        border: Border(
          bottom: BorderSide(color: theme.dividerColor),
        ),
      ),
      child: Row(
        children: [
          Text(
            'PDF PREVIEW',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (hasSyncTex) ...[
            const SizedBox(width: 8),
            Tooltip(
              message:
                  'SyncTeX active: Double-click PDF to jump to code, or press Ctrl+J in editor',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'SyncTeX',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ),
          ],
          const Spacer(),
          if (hasPdf) ...[
            if (_pageCount > 0)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  'Page $_currentPage / $_pageCount',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            IconButton(
              icon: const Icon(Icons.zoom_out, size: 16),
              tooltip: 'Zoom Out',
              onPressed: () {
                if (_controller.isReady) _controller.zoomDown();
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
            IconButton(
              icon: const Icon(Icons.zoom_in, size: 16),
              tooltip: 'Zoom In',
              onPressed: () {
                if (_controller.isReady) _controller.zoomUp();
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
            IconButton(
              icon: const Icon(Icons.download_outlined, size: 16),
              tooltip: 'Export PDF As...',
              onPressed: () => _exportPdfAs(compile),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
            if (compile.pdfPath != null)
              IconButton(
                icon: const Icon(Icons.open_in_new, size: 15),
                tooltip: 'Open PDF in System Viewer',
                onPressed: () => _openExternally(compile.pdfPath!),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPlaceholder(BuildContext context, CompileResult compile) {
    final theme = Theme.of(context);
    final isError = compile.status == CompileStatus.error;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.picture_as_pdf_outlined,
              size: 46,
              color: isError
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.45),
            ),
            const SizedBox(height: 12),
            Text(
              isError
                  ? 'Compilation failed — check Problems below'
                  : 'Press Compile (Ctrl+Enter) to preview PDF',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportPdfAs(CompileResult compile) async {
    final bytes = compile.pdfBytes;
    if (bytes == null) return;
    final defaultName = compile.pdfPath != null
        ? p.basename(compile.pdfPath!)
        : 'document.pdf';

    final savePath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export PDF As',
      fileName: defaultName,
      type: FileType.custom,
      allowedExtensions: const ['pdf'],
    );
    if (savePath == null) return;

    final finalPath =
        savePath.toLowerCase().endsWith('.pdf') ? savePath : '$savePath.pdf';
    await File(finalPath).writeAsBytes(bytes, flush: true);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Exported PDF to ${p.basename(finalPath)}'),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _openExternally(String pdfPath) async {
    try {
      if (Platform.isWindows) {
        await Process.start('cmd', ['/c', 'start', '', pdfPath]);
      } else if (Platform.isMacOS) {
        await Process.start('open', [pdfPath]);
      } else {
        await Process.start('xdg-open', [pdfPath]);
      }
    } catch (_) {}
  }
}
