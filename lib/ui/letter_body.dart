/// Formats a received plain-text body without changing its stored source.
/// Quoted text is kept: a quote can be the sender's entire message.
String cleanLetterBody(String body) {
  final quotePrefix = RegExp(r'^[ \t]*(?:>[ \t]*)+');
  return body
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n')
      .map((line) => line.replaceFirst(quotePrefix, '').trimRight())
      .join('\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// Rebuild quoted previews before flattening, preserving other custom summaries.
String letterPreview(Map<String, dynamic> letter) {
  final preview = letter['preview'] as String? ?? '';
  if (letter['direction'] == 'sent') return preview;
  final body = letter['body'] as String?;
  return cleanLetterBody(
    body != null && RegExp(r'(^|[\r\n])[ \t]*>').hasMatch(body)
        ? body
        : preview,
  ).replaceAll(RegExp(r'\s+'), ' ');
}
