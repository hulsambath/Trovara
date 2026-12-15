import 'dart:math';

import 'package:trovara/models/note_embedding.dart';

/// Okapi BM25 sparse lexical scorer over [NoteEmbedding] chunks.
///
/// Complements dense vector similarity by scoring exact lexical matches
/// (project codes, proper nouns, dates, IDs) using term frequency and
/// smoothed inverse document frequency.
class Bm25Scorer {
  const Bm25Scorer._();

  static final RegExp _tokenPattern = RegExp(r'[\p{L}\p{N}]+', unicode: true);

  /// Tokenize [text] into lowercase alphanumeric/Unicode terms.
  static List<String> tokenize(String text) {
    if (text.isEmpty) return const [];
    return _tokenPattern.allMatches(text.toLowerCase()).map((m) => m.group(0)!).toList(growable: false);
  }

  /// Score [corpus] against [queryText] using Okapi BM25.
  ///
  /// Returns up to [topK] entries with positive BM25 scores sorted descending.
  static List<({NoteEmbedding embedding, double score})> score(
    String queryText,
    List<NoteEmbedding> corpus, {
    int topK = 20,
    double k1 = 1.5,
    double b = 0.75,
  }) {
    final queryTerms = tokenize(queryText).toSet();
    if (queryTerms.isEmpty || corpus.isEmpty || topK <= 0) return const [];

    final docTokens = <List<String>>[];
    final docFreq = <String, int>{};
    var totalLength = 0;

    for (final emb in corpus) {
      final tokens = tokenize(emb.chunkText);
      docTokens.add(tokens);
      totalLength += tokens.length;

      final uniqueInDoc = tokens.toSet();
      for (final term in queryTerms) {
        if (uniqueInDoc.contains(term)) {
          docFreq[term] = (docFreq[term] ?? 0) + 1;
        }
      }
    }

    if (docFreq.isEmpty) return const [];

    final numDocs = corpus.length;
    final avgDocLength = totalLength / numDocs;
    if (avgDocLength <= 0) return const [];

    final idf = <String, double>{};
    for (final entry in docFreq.entries) {
      final df = entry.value;
      // +1 smoothing keeps IDF strictly positive even on tiny corpora (e.g. 2-3 chunks).
      idf[entry.key] = log(1.0 + (numDocs - df + 0.5) / (df + 0.5));
    }

    final scored = <({NoteEmbedding embedding, double score})>[];
    for (var i = 0; i < corpus.length; i++) {
      final tokens = docTokens[i];
      if (tokens.isEmpty) continue;

      final tfByTerm = <String, int>{};
      for (final t in tokens) {
        if (queryTerms.contains(t)) {
          tfByTerm[t] = (tfByTerm[t] ?? 0) + 1;
        }
      }
      if (tfByTerm.isEmpty) continue;

      var docScore = 0.0;
      final lengthNorm = 1.0 - b + b * (tokens.length / avgDocLength);
      for (final entry in tfByTerm.entries) {
        final termIdf = idf[entry.key];
        if (termIdf == null) continue;
        final tf = entry.value;
        docScore += termIdf * (tf * (k1 + 1.0)) / (tf + k1 * lengthNorm);
      }

      if (docScore > 0) {
        scored.add((embedding: corpus[i], score: docScore));
      }
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.length <= topK ? scored : scored.sublist(0, topK);
  }
}
