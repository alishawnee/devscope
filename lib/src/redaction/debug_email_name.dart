/// The name before an email's `@`, as a pattern: whole from where its run of
/// characters starts. Starting inside a run it takes 64 characters at most,
/// so a file or a signature kept as one long word is not read again from
/// each of them.
const String debugEmailName =
    r'(?:(?<![A-Za-z0-9._%+\-])[A-Za-z0-9._%+\-]+|[A-Za-z0-9._%+\-]{1,64})';
