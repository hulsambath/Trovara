import 'package:flutter/material.dart';
import 'package:trovara/core/services/notes/text_parser_service.dart';
import 'package:trovara/models/note.dart';

/// Pure text formatting helpers for search result previews and query highlighting.
class SearchTextHelper {
  const SearchTextHelper._();

  /// Builds a single-line preview snippet for [note] given the active [query].
  ///
  /// When [query] is empty or absent from the plain text, returns the first 120
  /// characters. When [query] matches, centres a 100-character window around
  /// the first match so the highlighted text is visible.
  static String previewFor(Note note, String query) {
    final full = TextParserService.parseQuillContent(note.contentJson);
    final q = query.trim();

    if (q.isEmpty) return _truncate(full, 120);

    final idx = full.toLowerCase().indexOf(q.toLowerCase());
    if (idx == -1) return _truncate(full, 120);

    const window = 100;
    final start = (idx - window ~/ 2).clamp(0, full.length).toInt();
    final end = (start + window).clamp(0, full.length).toInt();
    final prefix = start > 0 ? '…' : '';
    final suffix = end < full.length ? '…' : '';
    return '$prefix${full.substring(start, end)}$suffix';
  }

  static String _truncate(String text, int max) => text.length <= max ? text : '${text.substring(0, max)}…';

  /// Highlights occurrences of [query] within [text].
  static List<TextSpan> buildHighlightSpans(
    String text,
    String query,
    TextStyle defaultStyle,
    TextStyle highlightStyle,
  ) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return [TextSpan(text: text, style: defaultStyle)];

    final q = trimmed.toLowerCase();
    final spans = <TextSpan>[];
    var cursor = 0;

    while (cursor < text.length) {
      final matchStart = text.toLowerCase().indexOf(q, cursor);
      if (matchStart == -1) {
        spans.add(TextSpan(text: text.substring(cursor), style: defaultStyle));
        break;
      }
      if (matchStart > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, matchStart), style: defaultStyle));
      }
      spans.add(TextSpan(text: text.substring(matchStart, matchStart + q.length), style: highlightStyle));
      cursor = matchStart + q.length;
    }

    return spans;
  }
}
