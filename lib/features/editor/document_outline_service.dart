class OutlineItem {
  const OutlineItem({
    required this.title,
    required this.level,
    required this.line,
  });

  final String title;

  /// 0 = part/chapter, 1 = section, 2 = subsection, 3 = subsubsection
  final int level;
  final int line;
}

class DocumentOutlineService {
  static final RegExp _headingRegex = RegExp(
    r'\\(part|chapter|section|subsection|subsubsection)\*?(?:\[[^\]]*\])?\{((?:[^{}\r\n]|\{[^{}\r\n]*\})+)\}',
  );

  List<OutlineItem> extractOutline(String texContent) {
    final items = <OutlineItem>[];
    final lines = texContent.split(RegExp(r'\r?\n'));

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final commentIdx = _findUnescapedComment(line);
      final active = commentIdx >= 0 ? line.substring(0, commentIdx) : line;

      final match = _headingRegex.firstMatch(active);
      if (match == null) continue;

      final cmd = match.group(1)!;
      final rawTitle = match.group(2)!.trim();
      final cleanTitle = rawTitle
          .replaceAllMapped(
            RegExp(r'\\[a-zA-Z]+\*?\{([^}]*)\}'),
            (m) => m.group(1) ?? '',
          )
          .replaceAll(RegExp(r'[{}]'), '')
          .trim();

      final level = switch (cmd) {
        'part' || 'chapter' => 0,
        'section' => 1,
        'subsection' => 2,
        _ => 3,
      };

      items.add(
        OutlineItem(
          title: cleanTitle.isEmpty ? rawTitle : cleanTitle,
          level: level,
          line: i + 1,
        ),
      );
    }

    return items;
  }

  /// Counts prose words in a LaTeX document (excluding preamble, comments, and commands).
  int countWords(String texContent) {
    var body = texContent;
    final beginDoc = body.indexOf(r'\begin{document}');
    if (beginDoc >= 0) {
      body = body.substring(beginDoc + r'\begin{document}'.length);
    }
    final endDoc = body.indexOf(r'\end{document}');
    if (endDoc >= 0) {
      body = body.substring(0, endDoc);
    }

    // Strip line comments
    final cleanedLines = body.split(RegExp(r'\r?\n')).map((line) {
      final idx = _findUnescapedComment(line);
      return idx >= 0 ? line.substring(0, idx) : line;
    }).join(' ');

    // Remove environments that don't contribute prose words (labels, citations, etc.)
    var text = cleanedLines
        .replaceAll(
          RegExp(
            r'\\(?:label|ref|eqref|pageref|cite[a-zA-Z]*|parencite|textcite|usepackage|bibliographystyle|bibliography|addbibresource|includegraphics|input|include|begin|end)\*?(?:\[[^\]]*\])?\{[^}]*\}',
          ),
          ' ',
        )
        // Strip remaining LaTeX commands like \textbf, \emph, etc. while keeping their braced text
        .replaceAll(RegExp(r'\\[a-zA-Z@]+\*?'), ' ')
        // Strip non-word LaTeX punctuation/braces/math delimiters
        .replaceAll(RegExp(r'[{}[\]$\\~^_&%#]'), ' ');

    final words = RegExp(r"[A-Za-z0-9]+(?:[-'][A-Za-z0-9]+)*").allMatches(text);
    return words.length;
  }

  int _findUnescapedComment(String line) {
    for (var i = 0; i < line.length; i++) {
      if (line.codeUnitAt(i) == 37) {
        // '%'
        var backslashes = 0;
        var j = i - 1;
        while (j >= 0 && line.codeUnitAt(j) == 92) {
          backslashes++;
          j--;
        }
        if (backslashes.isEven) return i;
      }
    }
    return -1;
  }
}
