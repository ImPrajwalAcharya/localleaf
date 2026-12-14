import 'dart:io';

import 'package:path/path.dart' as p;

class GitCommitInfo {
  const GitCommitInfo({
    required this.hash,
    required this.shortHash,
    required this.message,
    required this.author,
    required this.date,
  });

  final String hash;
  final String shortHash;
  final String message;
  final String author;
  final DateTime date;
}

enum DiffLineKind {
  fileHeader,
  hunk,
  added,
  removed,
  context,
}

class DiffLine {
  const DiffLine({
    required this.kind,
    required this.text,
  });

  final DiffLineKind kind;
  final String text;
}

class GitRepoSnapshot {
  const GitRepoSnapshot({
    required this.gitInstalled,
    required this.isRepo,
    this.changedFiles = const [],
    this.commits = const [],
  });

  final bool gitInstalled;
  final bool isRepo;
  final List<String> changedFiles;
  final List<GitCommitInfo> commits;

  static const notInitialized = GitRepoSnapshot(
    gitInstalled: true,
    isRepo: false,
  );
}

class GitHistoryService {
  static const String _defaultGitIgnore = '''
# LocalLeaf build artifacts
.build/
*.aux
*.log
*.out
*.toc
*.fls
*.fdb_latexmk
*.synctex.gz
*.bbl
*.blg
*.nav
*.snm
*.vrb
*.pdf
''';

  Future<bool> isGitAvailable() async {
    try {
      final result = await Process.run('git', ['--version']);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isRepository(String projectDir) async {
    final gitDir = Directory(p.join(projectDir, '.git'));
    if (await gitDir.exists()) return true;
    try {
      final result = await Process.run(
        'git',
        ['rev-parse', '--is-inside-work-tree'],
        workingDirectory: projectDir,
      );
      return result.exitCode == 0 &&
          (result.stdout as String).trim() == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<void> initRepository(String projectDir) async {
    final initRes = await Process.run(
      'git',
      ['init'],
      workingDirectory: projectDir,
    );
    if (initRes.exitCode != 0) {
      throw ProcessException('git', ['init'], '${initRes.stderr}');
    }

    final gitignoreFile = File(p.join(projectDir, '.gitignore'));
    if (!await gitignoreFile.exists()) {
      await gitignoreFile.writeAsString(_defaultGitIgnore);
    }

    await _ensureCommitIdentity(projectDir);
    await createSnapshot(projectDir, 'Initial LocalLeaf snapshot');
  }

  Future<void> _ensureCommitIdentity(String projectDir) async {
    final nameCheck = await Process.run(
      'git',
      ['config', 'user.name'],
      workingDirectory: projectDir,
    );
    if (nameCheck.exitCode != 0 ||
        (nameCheck.stdout as String).trim().isEmpty) {
      await Process.run(
        'git',
        ['config', 'user.name', 'LocalLeaf User'],
        workingDirectory: projectDir,
      );
    }

    final emailCheck = await Process.run(
      'git',
      ['config', 'user.email'],
      workingDirectory: projectDir,
    );
    if (emailCheck.exitCode != 0 ||
        (emailCheck.stdout as String).trim().isEmpty) {
      await Process.run(
        'git',
        ['config', 'user.email', 'user@localleaf.local'],
        workingDirectory: projectDir,
      );
    }
  }

  Future<GitRepoSnapshot> loadSnapshot(String projectDir) async {
    final gitInstalled = await isGitAvailable();
    if (!gitInstalled) {
      return const GitRepoSnapshot(gitInstalled: false, isRepo: false);
    }

    final repo = await isRepository(projectDir);
    if (!repo) {
      return GitRepoSnapshot.notInitialized;
    }

    final changedFiles = await _getChangedFiles(projectDir);
    final commits = await _getCommits(projectDir);

    return GitRepoSnapshot(
      gitInstalled: true,
      isRepo: true,
      changedFiles: changedFiles,
      commits: commits,
    );
  }

  Future<List<String>> _getChangedFiles(String projectDir) async {
    final result = await Process.run(
      'git',
      ['status', '--porcelain'],
      workingDirectory: projectDir,
    );
    if (result.exitCode != 0) return const [];
    final output = (result.stdout as String).trimRight();
    if (output.isEmpty) return const [];
    return output
        .split(RegExp(r'\r?\n'))
        .where((line) => line.trim().isNotEmpty)
        .toList();
  }

  Future<List<GitCommitInfo>> _getCommits(String projectDir) async {
    const separator = '\x1f';
    final result = await Process.run(
      'git',
      [
        'log',
        '-n',
        '50',
        '--pretty=format:%H$separator%h$separator%s$separator%an$separator%aI',
      ],
      workingDirectory: projectDir,
    );
    if (result.exitCode != 0) return const [];
    final output = (result.stdout as String).trim();
    if (output.isEmpty) return const [];

    final commits = <GitCommitInfo>[];
    for (final line in output.split(RegExp(r'\r?\n'))) {
      final parts = line.split(separator);
      if (parts.length < 5) continue;
      commits.add(
        GitCommitInfo(
          hash: parts[0],
          shortHash: parts[1],
          message: parts[2],
          author: parts[3],
          date: DateTime.tryParse(parts[4]) ?? DateTime.now(),
        ),
      );
    }
    return commits;
  }

  Future<bool> createSnapshot(String projectDir, String message) async {
    await _ensureCommitIdentity(projectDir);
    await Process.run('git', ['add', '-A'], workingDirectory: projectDir);

    final status = await _getChangedFiles(projectDir);
    if (status.isEmpty) return false;

    final commitMsg = message.trim().isEmpty
        ? 'Snapshot ${DateTime.now().toIso8601String().substring(0, 16).replaceAll('T', ' ')}'
        : message.trim();

    final result = await Process.run(
      'git',
      ['commit', '-m', commitMsg],
      workingDirectory: projectDir,
    );
    return result.exitCode == 0;
  }

  Future<String> getWorkingDiff(String projectDir) async {
    final diffResult = await Process.run(
      'git',
      ['diff', 'HEAD'],
      workingDirectory: projectDir,
    );
    final diffText = diffResult.exitCode == 0 ? (diffResult.stdout as String) : '';

    // Also list untracked files so user sees newly added files before committing.
    final untrackedResult = await Process.run(
      'git',
      ['ls-files', '--others', '--exclude-standard'],
      workingDirectory: projectDir,
    );
    final untracked = untrackedResult.exitCode == 0
        ? (untrackedResult.stdout as String)
            .split(RegExp(r'\r?\n'))
            .where((l) => l.trim().isNotEmpty)
            .toList()
        : <String>[];

    if (untracked.isEmpty) return diffText;

    final buffer = StringBuffer(diffText);
    if (diffText.isNotEmpty && !diffText.endsWith('\n')) {
      buffer.writeln();
    }
    for (final file in untracked) {
      buffer.writeln('diff --git a/$file b/$file');
      buffer.writeln('+++ b/$file (new untracked file)');
    }
    return buffer.toString();
  }

  Future<String> getCommitDiff(String projectDir, String commitHash) async {
    final result = await Process.run(
      'git',
      ['show', '--stat', '--patch', '--format=', commitHash],
      workingDirectory: projectDir,
    );
    if (result.exitCode != 0) return '';
    return result.stdout as String;
  }

  Future<void> restoreCommit(String projectDir, String commitHash) async {
    // Restore working tree files from the chosen commit without rewriting history.
    final result = await Process.run(
      'git',
      ['checkout', commitHash, '--', '.'],
      workingDirectory: projectDir,
    );
    if (result.exitCode != 0) {
      throw ProcessException(
        'git',
        ['checkout', commitHash, '--', '.'],
        '${result.stderr}',
      );
    }
  }

  List<DiffLine> parseUnifiedDiff(String rawDiff) {
    if (rawDiff.trim().isEmpty) return const [];
    final lines = rawDiff.split(RegExp(r'\r?\n'));
    final parsed = <DiffLine>[];

    for (final line in lines) {
      if (line.startsWith('diff --git') ||
          line.startsWith('--- ') ||
          line.startsWith('+++ ') ||
          line.startsWith('index ')) {
        parsed.add(DiffLine(kind: DiffLineKind.fileHeader, text: line));
      } else if (line.startsWith('@@')) {
        parsed.add(DiffLine(kind: DiffLineKind.hunk, text: line));
      } else if (line.startsWith('+')) {
        parsed.add(DiffLine(kind: DiffLineKind.added, text: line));
      } else if (line.startsWith('-')) {
        parsed.add(DiffLine(kind: DiffLineKind.removed, text: line));
      } else {
        parsed.add(DiffLine(kind: DiffLineKind.context, text: line));
      }
    }
    return parsed;
  }
}
