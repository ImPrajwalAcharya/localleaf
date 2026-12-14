import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../workspace/workspace_provider.dart';

class BibEntry {
  const BibEntry({
    required this.key,
    required this.entryType,
    this.title,
    this.author,
    this.year,
  });

  final String key;
  final String entryType;
  final String? title;
  final String? author;
  final String? year;

  String get subtitle {
    final parts = <String>[
      if (title != null && title!.isNotEmpty) title!,
      if (year != null && year!.isNotEmpty) '($year)',
    ];
    return parts.isEmpty ? '@$entryType' : parts.join(' ');
  }
}

class LabelEntry {
  const LabelEntry({
    required this.name,
    required this.filePath,
    required this.line,
  });

  final String name;
  final String filePath;
  final int line;
}

class ProjectIndex {
  const ProjectIndex({
    this.citations = const [],
    this.labels = const [],
  });

  final List<BibEntry> citations;
  final List<LabelEntry> labels;

  static const empty = ProjectIndex();
}

class ProjectIndexService {
  static final RegExp _labelRegex = RegExp(r'\\label\{([^}\r\n]+)\}');
  static final RegExp _bibHeaderRegex = RegExp(
    r'@([a-zA-Z]+)\s*\{\s*([^,\s]+)\s*,',
    multiLine: true,
  );
  static final RegExp _bibTitleRegex = RegExp(
    r'title\s*=\s*(?:\{((?:[^{}]|\{[^{}]*\})*)\}|"([^"]*)")',
    caseSensitive: false,
  );
  static final RegExp _bibAuthorRegex = RegExp(
    r'author\s*=\s*(?:\{((?:[^{}]|\{[^{}]*\})*)\}|"([^"]*)")',
    caseSensitive: false,
  );
  static final RegExp _bibYearRegex = RegExp(
    r'year\s*=\s*(?:\{?(\d{4})\}?|"(\d{4})")',
    caseSensitive: false,
  );

  static const Set<String> _ignoredDirs = {'.build', '.git', 'node_modules'};

  List<LabelEntry> extractLabels(String content, String filePath) {
    final results = <LabelEntry>[];
    final lines = content.split(RegExp(r'\r?\n'));
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      // Skip commented-out lines.
      final commentIdx = line.indexOf('%');
      final activePart = commentIdx >= 0 ? line.substring(0, commentIdx) : line;
      for (final match in _labelRegex.allMatches(activePart)) {
        final name = match.group(1)?.trim();
        if (name != null && name.isNotEmpty) {
          results.add(
            LabelEntry(
              name: name,
              filePath: filePath,
              line: i + 1,
            ),
          );
        }
      }
    }
    return results;
  }

  List<BibEntry> extractCitations(String bibContent) {
    final matches = _bibHeaderRegex.allMatches(bibContent).toList();
    final entries = <BibEntry>[];
    final seen = <String>{};

    for (var i = 0; i < matches.length; i++) {
      final match = matches[i];
      final type = match.group(1)!.toLowerCase();
      if (type == 'comment' || type == 'preamble' || type == 'string') {
        continue;
      }
      final key = match.group(2)!.trim();
      if (key.isEmpty || !seen.add(key)) continue;

      final blockStart = match.end;
      final blockEnd =
          i + 1 < matches.length ? matches[i + 1].start : bibContent.length;
      final block = bibContent.substring(blockStart, blockEnd);

      final titleMatch = _bibTitleRegex.firstMatch(block);
      final rawTitle = titleMatch?.group(1) ?? titleMatch?.group(2);
      final authorMatch = _bibAuthorRegex.firstMatch(block);
      final rawAuthor = authorMatch?.group(1) ?? authorMatch?.group(2);
      final yearMatch = _bibYearRegex.firstMatch(block);
      final year = yearMatch?.group(1) ?? yearMatch?.group(2);

      entries.add(
        BibEntry(
          key: key,
          entryType: type,
          title: _cleanBibField(rawTitle),
          author: _cleanBibField(rawAuthor),
          year: year,
        ),
      );
    }
    return entries;
  }

  String? _cleanBibField(String? raw) {
    if (raw == null) return null;
    return raw
        .replaceAll(RegExp(r'[{}]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  Future<ProjectIndex> scanProject(
    String projectDir, {
    Map<String, String> openFileOverrides = const {},
  }) async {
    final dir = Directory(projectDir);
    if (!await dir.exists()) return ProjectIndex.empty;

    final citations = <BibEntry>[];
    final labels = <LabelEntry>[];
    final seenKeys = <String>{};
    final seenLabels = <String>{};

    await for (final entity in dir.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: projectDir);
      if (p.split(rel).any(_ignoredDirs.contains)) continue;

      final ext = p.extension(entity.path).toLowerCase();
      if (ext != '.tex' && ext != '.bib') continue;

      String content;
      if (openFileOverrides.containsKey(entity.path)) {
        content = openFileOverrides[entity.path]!;
      } else {
        try {
          content = await entity.readAsString();
        } catch (_) {
          continue;
        }
      }

      if (ext == '.tex') {
        for (final label in extractLabels(content, rel)) {
          if (seenLabels.add(label.name)) {
            labels.add(label);
          }
        }
      } else if (ext == '.bib') {
        for (final entry in extractCitations(content)) {
          if (seenKeys.add(entry.key)) {
            citations.add(entry);
          }
        }
      }
    }

    citations.sort((a, b) => a.key.compareTo(b.key));
    labels.sort((a, b) => a.name.compareTo(b.name));
    return ProjectIndex(citations: citations, labels: labels);
  }
}

final projectIndexServiceProvider = Provider<ProjectIndexService>(
  (ref) => ProjectIndexService(),
);

final projectIndexProvider = FutureProvider<ProjectIndex>((ref) async {
  final workspace = ref.watch(workspaceProvider);
  final projectDir = workspace.projectDir;
  if (projectDir == null) return ProjectIndex.empty;

  final overrides = <String, String>{
    for (final tab in workspace.openTabs) tab.path: tab.content,
  };
  final service = ref.read(projectIndexServiceProvider);
  return service.scanProject(projectDir, openFileOverrides: overrides);
});
