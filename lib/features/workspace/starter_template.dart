const String kStarterMainTex = r'''\documentclass[11pt,a4paper]{article}
\usepackage[utf8]{inputenc}
\usepackage[T1]{fontenc}
\usepackage{amsmath,amssymb}
\usepackage{geometry}
\usepackage{hyperref}

\geometry{margin=1in}

\title{\textbf{Welcome to LocalLeaf}}
\author{Your Name}
\date{\today}

\begin{document}

\maketitle

\begin{abstract}
LocalLeaf is a fast, local Overleaf-style \LaTeX{} editor built with Flutter Desktop. Edit this file on the left and watch the compiled PDF update live on the right.
\end{abstract}

\section{Introduction}
Press \texttt{Ctrl+Enter} to compile immediately, or keep \textbf{Auto-compile} enabled to rebuild automatically after you stop typing.

\section{Mathematics Example}
Euler's identity connects five fundamental mathematical constants:
\begin{equation}
  e^{i\pi} + 1 = 0
\end{equation}

And here is the Gaussian integral:
\begin{equation}
  \int_{-\infty}^{\infty} e^{-x^2}\,dx = \sqrt{\pi}
\end{equation}

\section{Quick Checklist}
\begin{itemize}
  \item Create and organize \texttt{.tex}, \texttt{.bib}, and image files in the sidebar.
  \item Switch between \texttt{latexmk}, \texttt{pdflatex}, \texttt{xelatex}, and \texttt{tectonic}.
  \item Click any error or warning in the bottom panel to jump directly to its line.
\end{itemize}

\end{document}
''';
