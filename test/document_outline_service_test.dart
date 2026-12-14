import 'package:flutter_test/flutter_test.dart';
import 'package:localleaf/features/editor/document_outline_service.dart';

void main() {
  group('DocumentOutlineService', () {
    final service = DocumentOutlineService();

    test('extracts chapters, sections, and subsections while ignoring comments',
        () {
      const tex = r'''
\documentclass{report}
\begin{document}
\chapter{Introduction}
% \section{Ignored Comment Section}
\section{Background}
\subsection*{Related \textbf{Work}}
\subsubsection{Details}
\end{document}
''';

      final items = service.extractOutline(tex);
      expect(items.length, 4);
      expect(items[0].title, 'Introduction');
      expect(items[0].level, 0);
      expect(items[0].line, 3);

      expect(items[1].title, 'Background');
      expect(items[1].level, 1);
      expect(items[1].line, 5);

      expect(items[2].title, 'Related Work');
      expect(items[2].level, 2);

      expect(items[3].title, 'Details');
      expect(items[3].level, 3);
    });

    test('counts prose words excluding preamble, comments, and labels', () {
      const tex = r'''
\documentclass{article}
\usepackage{amsmath}
\begin{document}
\section{Hello World}
\label{sec:hello}
% This comment has five words
This is a \textbf{simple} test~\cite{knuth1984tex}.
\end{document}
''';

      // "Hello" "World" "This" "is" "a" "simple" "test" = 7 words
      expect(service.countWords(tex), 7);
    });
  });
}
