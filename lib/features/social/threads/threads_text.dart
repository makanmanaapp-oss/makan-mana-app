/// Teks siaran: bentuk untuk dicari, serta #tag, @nama dan pautan di dalamnya.
library;

const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', //
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ì': 'i', //
  'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ñ': 'n', 'ò': 'o', 'ó': 'o', //
  'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o', 'ø': 'o', 'ù': 'u', 'ú': 'u', //
  'û': 'u', 'ü': 'u', 'ū': 'u', 'ý': 'y', 'ÿ': 'y', '’': "'",
};

/// Huruf kecil tanpa aksen. Panjangnya sentiasa sama dengan [text], jadi
/// kedudukan padanan boleh terus ditonjolkan pada teks asal.
String foldText(String text) {
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    final lower = char.toLowerCase();
    final one = lower.length == 1 ? lower : char;
    out.write(_accents[one] ?? one);
  }
  return out.toString();
}

final _notWord = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

/// Perkataan dalam [text], tanpa tanda baca.
List<String> foldedWords(String text) => [
      for (final w in foldText(text).split(_notWord))
        if (w.isNotEmpty) w
    ];

enum PostTextKind { plain, tag, mention, link }

class PostTextPart {
  const PostTextPart(this.kind, this.text, this.value);

  final PostTextKind kind;

  /// Seperti yang ditulis.
  final String text;

  /// Nama tag atau pengguna tanpa simbol, atau alamat pautan.
  final String value;

  @override
  String toString() => '${kind.name}:$value';
}

final _special = RegExp(
  r'(https?://[^\s<>"]+)'
  r'|(?<![\p{L}\p{N}_/&#])#([\p{L}\p{M}\p{N}_]{1,40})'
  r'|(?<![\p{L}\p{N}_./@])@([A-Za-z0-9_.]{2,30})',
  unicode: true,
  caseSensitive: false,
);
final _letter = RegExp(r'\p{L}', unicode: true);
final _linkTail = RegExp(r'''[.,;:!?)\]}'"]+$''');

/// Pecahkan [text] kepada bahagian biasa dan bahagian yang boleh diketik.
/// Sambungan semua bahagian sentiasa sama dengan [text].
List<PostTextPart> postTextParts(String text) {
  final parts = <PostTextPart>[];
  var from = 0;
  void plain(int to) {
    if (to > from) {
      final s = text.substring(from, to);
      parts.add(PostTextPart(PostTextKind.plain, s, s));
    }
  }

  for (final m in _special.allMatches(text)) {
    PostTextKind kind;
    String shown, value;
    if (m.group(1) case final link?) {
      // Tanda baca hujung ayat bukan sebahagian daripada pautan.
      shown = link.replaceFirst(_linkTail, '');
      final uri = Uri.tryParse(shown);
      if (uri == null || uri.host.isEmpty) continue;
      (kind, value) = (PostTextKind.link, shown);
    } else if (m.group(2) case final tag?) {
      if (!_letter.hasMatch(tag)) continue; // "#1" bukan tag.
      (kind, shown, value) = (PostTextKind.tag, '#$tag', tag);
    } else {
      final name = m.group(3)!.replaceFirst(RegExp(r'\.+$'), '');
      if (name.length < 2) continue;
      (kind, shown, value) = (PostTextKind.mention, '@$name', name);
    }
    plain(m.start);
    parts.add(PostTextPart(kind, shown, value));
    from = m.start + shown.length;
  }
  plain(text.length);
  return parts;
}

/// Tag dalam [text], huruf kecil, setiap satu sekali.
Set<String> tagsIn(String text) => {
      for (final part in postTextParts(text))
        if (part.kind == PostTextKind.tag) foldText(part.value),
    };

/// Julat dalam [text] yang sepadan dengan mana-mana [words], tanpa bertindih.
List<({int start, int end})> matchRanges(String text, Iterable<String> words) {
  final folded = foldText(text);
  final found = <({int start, int end})>[];
  for (final word in words) {
    if (word.isEmpty) continue;
    for (var at = folded.indexOf(word);
        at >= 0;
        at = folded.indexOf(word, at + word.length)) {
      if (matchesAt(folded, word, at)) {
        found.add((start: at, end: at + word.length));
      }
    }
  }
  found.sort((a, b) => a.start != b.start ? a.start - b.start : b.end - a.end);
  final merged = <({int start, int end})>[];
  for (final r in found) {
    if (merged.isNotEmpty && r.start <= merged.last.end) {
      final last = merged.removeLast();
      merged.add((start: last.start, end: r.end > last.end ? r.end : last.end));
    } else {
      merged.add(r);
    }
  }
  return merged;
}

final _latin = RegExp(r'^[a-z0-9]+$');
final _wordChar = RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true);

/// Adakah [word] di kedudukan [at] satu padanan yang munasabah?
/// "ali" sepadan pada permulaan perkataan sahaja, bukan di dalam "kuali".
/// Tulisan Cina dan Tamil tidak dipisahkan begitu, jadi di mana-mana pun boleh.
bool matchesAt(String folded, String word, int at) =>
    at == 0 ||
    word.length >= 4 ||
    !_latin.hasMatch(word) ||
    !_wordChar.hasMatch(folded[at - 1]);
