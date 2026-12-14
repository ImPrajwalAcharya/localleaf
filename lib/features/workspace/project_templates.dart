import 'package:material_ui/material_ui.dart';

import 'starter_template.dart';

class ProjectTemplate {
  const ProjectTemplate({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.files,
  });

  final String id;
  final String name;
  final String description;
  final IconData icon;

  /// Map of relative POSIX-style file paths to initial file contents.
  final Map<String, String> files;
}

const List<ProjectTemplate> kProjectTemplates = [
  ProjectTemplate(
    id: 'starter',
    name: 'Starter Article',
    description: 'Clean single-column article with math and checklist.',
    icon: Icons.article_outlined,
    files: {
      'main.tex': kStarterMainTex,
    },
  ),
  ProjectTemplate(
    id: 'ieee',
    name: 'IEEE Two-Column Paper',
    description: 'Conference-style two-column paper with BibTeX citations.',
    icon: Icons.science_outlined,
    files: {
      'main.tex': _kIeeeMainTex,
      'references.bib': _kSampleBib,
    },
  ),
  ProjectTemplate(
    id: 'resume',
    name: 'Modern Resume / CV',
    description: 'Crisp one-page software engineering resume layout.',
    icon: Icons.badge_outlined,
    files: {
      'main.tex': _kResumeMainTex,
    },
  ),
  ProjectTemplate(
    id: 'thesis',
    name: 'Multi-File Thesis / Report',
    description: 'Structured report with chapters/ folder, labels, and BibTeX.',
    icon: Icons.menu_book_outlined,
    files: {
      'main.tex': _kThesisMainTex,
      'chapters/introduction.tex': _kThesisIntroTex,
      'chapters/methodology.tex': _kThesisMethodTex,
      'references.bib': _kSampleBib,
    },
  ),
];

const String _kSampleBib = r'''@article{knuth1984tex,
  author  = {Donald E. Knuth},
  title   = {The {\TeX}book},
  journal = {Addison-Wesley Professional},
  year    = {1984}
}

@book{lamport1994latex,
  author    = {Leslie Lamport},
  title     = {{\LaTeX}: A Document Preparation System},
  publisher = {Addison-Wesley},
  edition   = {2nd},
  year      = {1994}
}

@inproceedings{vaswani2017attention,
  author    = {Ashish Vaswani and Noam Shazeer and Niki Parmar and Jakob Uszkoreit},
  title     = {Attention Is All You Need},
  booktitle = {Advances in Neural Information Processing Systems (NeurIPS)},
  year      = {2017}
}
''';

const String _kIeeeMainTex = r'''\documentclass[10pt,twocolumn,a4paper]{article}
\usepackage[utf8]{inputenc}
\usepackage[T1]{fontenc}
\usepackage{amsmath,amssymb}
\usepackage{geometry}
\usepackage{hyperref}

\geometry{margin=0.75in, columnsep=0.25in}

\title{\Large\textbf{Local-First Typesetting Architectures for Modern Desktop Systems}}
\author{
  First Author\thanks{Department of Computer Science, University Example} \and
  Second Author\thanks{Systems Engineering Lab}
}
\date{}

\begin{document}
\maketitle

\begin{abstract}
\noindent This two-column conference template demonstrates live compilation, equation numbering, cross-references (\texttt{\textbackslash ref}), and BibTeX citations (\texttt{\textbackslash cite}). Try typing \texttt{\textbackslash cite\{} or \texttt{\textbackslash ref\{} in the editor to trigger autocomplete.
\end{abstract}

\section{Introduction}
\label{sec:intro}
High-quality technical typesetting was pioneered by Knuth~\cite{knuth1984tex} and made widely accessible through \LaTeX{} by Lamport~\cite{lamport1994latex}. Modern neural architectures~\cite{vaswani2017attention} continue to rely on \LaTeX{} for reproducible scientific publishing.

\section{Formulation}
\label{sec:formulation}
Consider the objective function in Equation~\eqref{eq:objective}:
\begin{equation}
  \label{eq:objective}
  \mathcal{L}(\theta) = \frac{1}{N} \sum_{i=1}^{N} \left\| f_\theta(x_i) - y_i \right\|_2^2 + \lambda \|\theta\|_2^2
\end{equation}
As discussed in Section~\ref{sec:intro}, keeping auxiliary build files isolated ensures a clean workspace.

\section{Conclusion}
\label{sec:conclusion}
Double-click any line in this PDF to jump straight to its source line in the editor via SyncTeX.

\bibliographystyle{plain}
\bibliography{references}

\end{document}
''';

const String _kResumeMainTex = r'''\documentclass[10.5pt,a4paper]{article}
\usepackage[utf8]{inputenc}
\usepackage[T1]{fontenc}
\usepackage{geometry}
\usepackage{enumitem}
\usepackage{hyperref}

\geometry{margin=0.65in}
\pagestyle{empty}
\setlist[itemize]{noitemsep, topsep=2pt, leftmargin=1.4em}

\newcommand{\resumeSection}[1]{%
  \vspace{8pt}%
  {\large\textbf{\uppercase{#1}}}\par%
  \vspace{2pt}\hrule\vspace{6pt}%
}

\begin{document}

\begin{center}
  {\LARGE\textbf{Alex Morgan}}\\[4pt]
  San Francisco, CA $\cdot$ \href{mailto:alex@example.com}{alex@example.com} $\cdot$ github.com/alexmorgan
\end{center}

\resumeSection{Summary}
Software Engineer specializing in cross-platform desktop applications, developer tooling, and high-performance rendering pipelines.

\resumeSection{Experience}
\noindent\textbf{Senior Software Engineer} \hfill \textit{2023 -- Present}\\
\textit{Acme Developer Tools}
\begin{itemize}
  \item Architected a local-first Flutter Desktop IDE serving 40,000+ daily active researchers.
  \item Reduced incremental compilation latency by 62\% via background process pooling and in-memory PDF streaming.
  \item Implemented SyncTeX bidirectional navigation and context-aware BibTeX autocompletion.
\end{itemize}

\vspace{6pt}
\noindent\textbf{Software Engineer} \hfill \textit{2020 -- 2023}\\
\textit{Nimbus Systems}
\begin{itemize}
  \item Built distributed document indexing services in Dart and Rust handling 5M+ records.
  \item Designed automated CI/CD verification suites cutting release regressions by 45\%.
\end{itemize}

\resumeSection{Education}
\noindent\textbf{B.S. in Computer Science} \hfill \textit{2016 -- 2020}\\
University of California, Example

\resumeSection{Skills}
\noindent\textbf{Languages:} Dart, C++, Rust, TypeScript, Python, \LaTeX{}\\
\textbf{Frameworks:} Flutter Desktop, Riverpod, PDFium, Git, CMake

\end{document}
''';

const String _kThesisMainTex = r'''\documentclass[11pt,a4paper]{report}
\usepackage[utf8]{inputenc}
\usepackage[T1]{fontenc}
\usepackage{amsmath,amssymb}
\usepackage{geometry}
\usepackage{hyperref}

\geometry{margin=1in}

\title{\textbf{Interactive Desktop Typesetting Systems}\\[0.5em]\large A Multi-File \LaTeX{} Thesis Template}
\author{Your Name}
\date{\today}

\begin{document}

\maketitle
\tableofcontents

\input{chapters/introduction}
\input{chapters/methodology}

\bibliographystyle{plain}
\bibliography{references}

\end{document}
''';

const String _kThesisIntroTex = r'''\chapter{Introduction}
\label{ch:intro}

This multi-file thesis template demonstrates organizing large documents across separate files inside the \texttt{chapters/} directory.

Foundational work on computerized typesetting~\cite{knuth1984tex,lamport1994latex} established the declarative workflow still used across academia today. See Chapter~\ref{ch:method} for the system methodology.
''';

const String _kThesisMethodTex = r'''\chapter{Methodology}
\label{ch:method}

Building on the motivation in Chapter~\ref{ch:intro}, our pipeline compiles documents into an isolated \texttt{.build/} directory and indexes \texttt{.synctex.gz} records for sub-millisecond forward and inverse search.

\begin{equation}
  \label{eq:throughput}
  T_{\text{total}} = T_{\text{parse}} + T_{\text{typeset}} + T_{\text{render}}
\end{equation}

Equation~\eqref{eq:throughput} summarizes the end-to-end latency budget.
''';
