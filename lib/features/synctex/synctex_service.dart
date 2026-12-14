import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

class SyncTexRecord {
  const SyncTexRecord({
    required this.page,
    required this.tag,
    required this.line,
    required this.xPt,
    required this.yPt,
    required this.widthPt,
    required this.heightPt,
    required this.depthPt,
    required this.isBox,
  });

  final int page;
  final int tag;
  final int line;

  /// Coordinates in PDF points (72 dpi, origin top-left of page).
  final double xPt;
  final double yPt;
  final double widthPt;
  final double heightPt;
  final double depthPt;
  final bool isBox;
}

class SyncTexSourceLocation {
  const SyncTexSourceLocation({
    required this.filePath,
    required this.line,
  });

  final String filePath;
  final int line;
}

class SyncTexPdfLocation {
  const SyncTexPdfLocation({
    required this.page,
    required this.xPt,
    required this.yPt,
    required this.widthPt,
    required this.heightPt,
    required this.id,
  });

  final int page;
  final double xPt;
  final double yPt;
  final double widthPt;
  final double heightPt;
  final int id;
}

class SyncTexData {
  const SyncTexData({
    required this.inputs,
    required this.recordsByPage,
  });

  final Map<int, String> inputs;
  final Map<int, List<SyncTexRecord>> recordsByPage;

  bool get isEmpty => recordsByPage.isEmpty;

  static const empty = SyncTexData(inputs: {}, recordsByPage: {});

  /// Inverse search: map a PDF page point (top-left origin, in PDF points) to source file & line.
  SyncTexSourceLocation? inverseSearch({
    required int page,
    required double xPt,
    required double yPt,
  }) {
    final records = recordsByPage[page];
    if (records == null || records.isEmpty) return null;

    SyncTexRecord? bestContaining;
    double bestContainingArea = double.infinity;

    SyncTexRecord? bestNearest;
    double bestDistance = double.infinity;

    for (final r in records) {
      if (!inputs.containsKey(r.tag) || r.line <= 0) continue;

      final top = r.yPt - r.heightPt;
      final bottom = r.yPt + r.depthPt;
      final left = r.xPt;
      final right = r.xPt + r.widthPt;

      if (r.widthPt > 0 &&
          (r.heightPt + r.depthPt) > 0 &&
          xPt >= left - 4 &&
          xPt <= right + 4 &&
          yPt >= top - 4 &&
          yPt <= bottom + 4) {
        final area = r.widthPt * (r.heightPt + r.depthPt);
        if (area < bestContainingArea) {
          bestContainingArea = area;
          bestContaining = r;
        }
      }

      // Weighted distance: prioritize vertical proximity so clicking a line snaps accurately.
      final centerX = r.xPt + r.widthPt * 0.5;
      final centerY = r.yPt - r.heightPt * 0.3;
      final dx = (xPt - centerX).abs();
      final dy = (yPt - centerY).abs();
      final dist = dy * 4.0 + dx * 0.5 + (r.isBox ? 0.0 : 2.0);
      if (dist < bestDistance) {
        bestDistance = dist;
        bestNearest = r;
      }
    }

    final chosen = bestContaining ?? bestNearest;
    if (chosen == null) return null;
    final filePath = inputs[chosen.tag];
    if (filePath == null) return null;

    return SyncTexSourceLocation(
      filePath: filePath,
      line: chosen.line,
    );
  }

  /// Forward search: map a source file path & 1-based line to a PDF highlight rect.
  SyncTexPdfLocation? forwardSearch({
    required String filePath,
    required int line,
    required int requestId,
    String? projectDir,
  }) {
    final matchingTags = _findMatchingTags(filePath, projectDir: projectDir);
    if (matchingTags.isEmpty) return null;

    // Collect all records for matching tags and find exact or closest line.
    final exactMatches = <SyncTexRecord>[];
    SyncTexRecord? closestRecord;
    int closestLineDelta = 1 << 30;

    for (final pageRecords in recordsByPage.values) {
      for (final r in pageRecords) {
        if (!matchingTags.contains(r.tag)) continue;
        if (r.line == line) {
          exactMatches.add(r);
        } else {
          final delta = (r.line - line).abs();
          if (delta < closestLineDelta) {
            closestLineDelta = delta;
            closestRecord = r;
          }
        }
      }
    }

    final targetRecords = exactMatches.isNotEmpty
        ? exactMatches
        : (closestRecord != null && closestLineDelta <= 15
            ? [closestRecord]
            : <SyncTexRecord>[]);

    if (targetRecords.isEmpty) return null;

    final targetPage = targetRecords.first.page;
    final samePage =
        targetRecords.where((r) => r.page == targetPage).toList();

    var minX = double.infinity;
    var minY = double.infinity;
    var maxX = double.negativeInfinity;
    var maxY = double.negativeInfinity;

    for (final r in samePage) {
      final left = r.xPt;
      final right = r.xPt + math.max(r.widthPt, 40.0);
      final top = r.yPt - math.max(r.heightPt, 10.0);
      final bottom = r.yPt + math.max(r.depthPt, 3.0);
      if (left < minX) minX = left;
      if (top < minY) minY = top;
      if (right > maxX) maxX = right;
      if (bottom > maxY) maxY = bottom;
    }

    return SyncTexPdfLocation(
      page: targetPage,
      xPt: minX.isFinite ? minX : 72,
      yPt: minY.isFinite ? minY : 72,
      widthPt: (maxX - minX).clamp(48.0, 500.0),
      heightPt: (maxY - minY).clamp(14.0, 120.0),
      id: requestId,
    );
  }

  Set<int> _findMatchingTags(String targetPath, {String? projectDir}) {
    final normalizedTarget = _normalizeForCompare(targetPath);
    final targetBasename = p.basename(targetPath).toLowerCase();
    final exactTags = <int>{};
    final basenameTags = <int>{};

    for (final entry in inputs.entries) {
      var candidate = entry.value;
      if (!p.isAbsolute(candidate) && projectDir != null) {
        candidate = p.join(projectDir, candidate);
      }
      final normalizedCandidate = _normalizeForCompare(candidate);
      if (normalizedCandidate == normalizedTarget) {
        exactTags.add(entry.key);
      } else if (p.basename(candidate).toLowerCase() == targetBasename) {
        basenameTags.add(entry.key);
      }
    }

    return exactTags.isNotEmpty ? exactTags : basenameTags;
  }

  String _normalizeForCompare(String path) {
    final normalized = p.normalize(path).replaceAll('\\', '/');
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }
}

class SyncTexService {
  // 1 PDF big point (bp) = 65781.76 TeX scaled points (sp).
  static const double _spPerBp = 65781.76;

  static final RegExp _inputRegex = RegExp(r'^Input:(\d+):(.+)$');
  static final RegExp _pageStartRegex = RegExp(r'^\{(\d+)$');
  static final RegExp _recordRegex = RegExp(
    r'^([hv(\[xkg\$])(\d+),(\d+)(?:,\d+)?:(-?\d+),(-?\d+)(?::(-?\d+),(-?\d+),(-?\d+))?',
  );

  Future<SyncTexData> loadFromFile(String synctexPath) async {
    final file = File(synctexPath);
    if (!await file.exists()) return SyncTexData.empty;

    try {
      final rawBytes = await file.readAsBytes();
      final decodedBytes =
          synctexPath.endsWith('.gz') ? gzip.decode(rawBytes) : rawBytes;
      final content = utf8.decode(decodedBytes, allowMalformed: true);
      return parse(content);
    } catch (_) {
      return SyncTexData.empty;
    }
  }

  SyncTexData parse(String content) {
    final inputs = <int, String>{};
    final recordsByPage = <int, List<SyncTexRecord>>{};

    var unit = 1.0;
    var magnification = 1000.0;
    var currentPage = 0;

    final lines = content.split(RegExp(r'\r?\n'));
    for (final line in lines) {
      if (line.isEmpty) continue;

      if (line.startsWith('Input:')) {
        final m = _inputRegex.firstMatch(line);
        if (m != null) {
          final tag = int.tryParse(m.group(1)!);
          if (tag != null) {
            inputs[tag] = m.group(2)!.trim();
          }
        }
        continue;
      }

      if (line.startsWith('Unit:')) {
        unit = double.tryParse(line.substring(5).trim()) ?? 1.0;
        continue;
      }

      if (line.startsWith('Magnification:')) {
        magnification = double.tryParse(line.substring(14).trim()) ?? 1000.0;
        continue;
      }

      if (line.startsWith('{')) {
        final m = _pageStartRegex.firstMatch(line);
        if (m != null) {
          currentPage = int.tryParse(m.group(1)!) ?? currentPage;
          recordsByPage.putIfAbsent(currentPage, () => []);
        }
        continue;
      }

      if (line.startsWith('}')) {
        currentPage = 0;
        continue;
      }

      if (currentPage <= 0) continue;

      final first = line.codeUnitAt(0);
      // Fast pre-filter for h, v, (, [, x, k, g, $
      if (first != 104 &&
          first != 118 &&
          first != 40 &&
          first != 91 &&
          first != 120 &&
          first != 107 &&
          first != 103 &&
          first != 36) {
        continue;
      }

      final m = _recordRegex.firstMatch(line);
      if (m == null) continue;

      final kind = m.group(1)!;
      final tag = int.tryParse(m.group(2)!);
      final lineNum = int.tryParse(m.group(3)!);
      final hRaw = int.tryParse(m.group(4)!);
      final vRaw = int.tryParse(m.group(5)!);
      if (tag == null || lineNum == null || hRaw == null || vRaw == null) {
        continue;
      }

      final scale = (unit * magnification / 1000.0) / _spPerBp;
      final wRaw = m.group(6) != null ? int.tryParse(m.group(6)!) ?? 0 : 0;
      final htRaw = m.group(7) != null ? int.tryParse(m.group(7)!) ?? 0 : 0;
      final dRaw = m.group(8) != null ? int.tryParse(m.group(8)!) ?? 0 : 0;

      recordsByPage[currentPage]!.add(
        SyncTexRecord(
          page: currentPage,
          tag: tag,
          line: lineNum,
          xPt: hRaw * scale,
          yPt: vRaw * scale,
          widthPt: wRaw * scale,
          heightPt: htRaw * scale,
          depthPt: dRaw * scale,
          isBox: kind == 'h' || kind == '(' || kind == 'v' || kind == '[',
        ),
      );
    }

    return SyncTexData(inputs: inputs, recordsByPage: recordsByPage);
  }
}
