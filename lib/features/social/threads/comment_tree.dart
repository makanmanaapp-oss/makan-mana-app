/// Susun komen dan balasannya. Komen Firestore menyimpan `parentCommentId`
/// sahaja; paparan menunjukkan satu tahap balasan di bawah komen utama.
library;

import '../social_providers.dart';

class CommentReply {
  const CommentReply(this.comment, this.to);

  final FeedPostData comment;

  /// Balasan yang dijawab, jika ia bukan komen utama itu sendiri.
  final FeedPostData? to;
}

class CommentBranch {
  CommentBranch(this.root);

  final FeedPostData root;
  final List<CommentReply> replies = [];
}

/// [comments] mengikut masa, terlama dahulu. Balasan kepada komen yang sudah
/// dipadam atau belum dimuat dipapar sebagai komen biasa, bukan disorok.
List<CommentBranch> commentTree(List<FeedPostData> comments) {
  final byId = {for (final c in comments) c.id: c};
  FeedPostData? parentOf(FeedPostData c) {
    final id = c.data['parentCommentId'];
    return id is String && id != c.id ? byId[id] : null;
  }

  FeedPostData rootOf(FeedPostData c) {
    final seen = {c.id};
    var at = c;
    for (var up = parentOf(at); up != null; up = parentOf(at)) {
      if (!seen.add(up.id)) return c; // Rekod yang menunjuk sesama sendiri.
      at = up;
    }
    return at;
  }

  final branches = <String, CommentBranch>{};
  for (final c in comments) {
    if (rootOf(c).id == c.id) branches[c.id] = CommentBranch(c);
  }
  for (final c in comments) {
    final root = rootOf(c);
    if (root.id == c.id) continue;
    final parent = parentOf(c);
    branches[root.id]!
        .replies
        .add(CommentReply(c, parent?.id == root.id ? null : parent));
  }
  return branches.values.toList();
}
