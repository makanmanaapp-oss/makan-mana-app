/// Platform sebuah pautan disimpan, dikenal pasti daripada hos sahaja. Pautan
/// tidak pernah dibuka atau dibaca untuk ini.
enum LinkPlatform {
  tiktok('TikTok', ['tiktok.com']),
  instagram('Instagram', ['instagram.com', 'instagr.am']),
  facebook('Facebook', ['facebook.com', 'fb.watch', 'fb.com', 'fb.me']),
  threads('Threads', ['threads.net', 'threads.com']),
  youtube('YouTube', ['youtube.com', 'youtu.be']),
  xiaohongshu('Xiaohongshu', ['xiaohongshu.com', 'xhslink.com']),
  other('', []);

  const LinkPlatform(this.label, this.hosts);

  final String label;
  final List<String> hosts;

  static LinkPlatform fromHost(String host) {
    final h = host.toLowerCase();
    for (final p in values) {
      if (p.hosts.any((d) => h == d || h.endsWith('.$d'))) return p;
    }
    return other;
  }
}
