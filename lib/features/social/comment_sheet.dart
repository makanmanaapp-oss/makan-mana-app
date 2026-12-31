import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers.dart';
import '../../core/utils/clean_words.dart';
import '../../core/widgets/makan_avatar.dart';
import 'food_profile.dart';
import 'live_identity.dart';
import 'saved_posts.dart';
import 'social_providers.dart';
import 'social_time.dart';
import 'threads/comment_tree.dart';
import 'threads/post_text.dart';

/// Sheet komen gaya Threads: senarai + input di bawah.
/// Dengan [write], kotak menulis terus dibuka.
Future<void> showCommentsSheet(BuildContext context, String postId,
    {bool write = false}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.threadsBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(sheetContext).size.height * 0.7,
        child: Column(
          children: [
            Container(
              height: 4,
              width: 44,
              margin: const EdgeInsets.only(top: 12, bottom: 10),
              decoration: BoxDecoration(
                color: AppColors.threadsBorder,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              AppLocalizations.of(sheetContext).t('commentsTitle'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.threadsText,
              ),
            ),
            const SizedBox(height: 6),
            Divider(height: 1, color: AppColors.threadsBorder),
            Expanded(child: CommentThread(postId: postId, autofocus: write)),
          ],
        ),
      ),
    ),
  );
}

/// Komen sesebuah siaran dan kotak untuk membalas. Dipakai oleh sheet komen
/// dan halaman siaran, yang meletakkan siaran itu sendiri sebagai [header].
class CommentThread extends ConsumerStatefulWidget {
  const CommentThread({
    super.key,
    required this.postId,
    this.header,
    this.focus,
    this.autofocus = false,
  });

  final String postId;
  final Widget? header;

  /// Fokus kotak komen, jika pemanggil mahu membukanya sendiri.
  final FocusNode? focus;
  final bool autofocus;

  @override
  ConsumerState<CommentThread> createState() => _CommentThreadState();
}

class _CommentThreadState extends ConsumerState<CommentThread> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _ownFocus = FocusNode();
  bool _sending = false;

  /// Komen yang sedang dibalas; null bermaksud membalas siaran.
  FeedPostData? _answering;

  /// Komen selepas seratus yang pertama.
  List<FeedPostData> _later = const [];
  bool _laterBusy = false, _laterDone = false;
  final _opened = <String>{};

  static const _repliesShown = 2;

  FocusNode get _focus => widget.focus ?? _ownFocus;

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    _ownFocus.dispose();
    super.dispose();
  }

  void _say(String key) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).t(key))));

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    if (uid.isEmpty) return _say('threadsSignIn');
    if (stopFoulWords(context, [text])) return;
    final name = ref.read(myDisplayNameProvider).valueOrNull ?? 'Foodie';
    final parentId = _answering?.id;
    setState(() => _sending = true);
    // Selepas ini SDK sudah menyimpan komen itu pada telefon.
    var kept = false;
    try {
      final myDoc = ref.read(myUserDocProvider).valueOrNull;
      // ISSUE 005: medan denormalisasi untuk tab Balasan profil awam.
      // Rules mengesahkan nilai ini BENAR terhadap post induk sebenar.
      final parentSnap = await FirebaseFirestore.instance
          .collection('feed_posts')
          .doc(widget.postId)
          .get()
          .timeout(const Duration(seconds: 10));
      final parentVis = parentSnap.data()?['visibility'] as String? ?? 'public';
      kept = true;
      await FirebaseFirestore.instance
          .collection('feed_posts')
          .doc(widget.postId)
          .collection('comments')
          .add({
        'authorUid': uid,
        'displayName': name,
        'photoUrl': myDoc?['photoUrl'],
        'text': text,
        // WAVE 3D: setiap komen BARU dilahirkan aktif. Rules turut
        // menguatkuasakan status == 'active' pada create, jadi klien lama
        // atau berniat jahat tidak boleh mencipta komen terus-'deleted',
        // berstatus tidak dikenali, atau tanpa status.
        'status': kCommentStatusActive,
        'postId': widget.postId,
        'parentVisibility': parentVis,
        // Pelayan memberitahu pengarang komen ini, bukan pengarang siaran.
        if (parentId != null) 'parentCommentId': parentId,
        'createdAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 15));
      _sent(reply: parentId != null);
    } catch (e) {
      if (kept && e is TimeoutException) {
        // Talian lemah: komen sudah beratur dan sudah kelihatan dalam senarai.
        // Berkata "gagal" akan membuat orang menghantarnya dua kali.
        _sent(reply: parentId != null);
        if (mounted) _say('threadsCommentQueued');
      } else if (mounted) {
        final l = AppLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('📡 ${l.t('postFailed')}')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _sent({required bool reply}) {
    if (!mounted) return;
    _controller.clear();
    setState(() => _answering = null);
    _focus.unfocus();
    if (!reply) _toEnd();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      });

  Future<void> _loadLater(FeedPostData last) async {
    final after = last.data['createdAt'];
    if (_laterBusy || after == null) return;
    setState(() => _laterBusy = true);
    try {
      final more = await ref.read(laterCommentsProvider)(widget.postId, after);
      if (!mounted) return;
      setState(() {
        _later = [..._later, ...more];
        _laterDone = more.length < kCommentsPerRead;
      });
    } catch (_) {
      if (mounted) _say('threadsCommentsFailed');
    } finally {
      if (mounted) setState(() => _laterBusy = false);
    }
  }

  Future<void> _maybeDelete(FeedPostData comment) async {
    final l = AppLocalizations.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l.t('threadsDeleteComment')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l.t('cancelAction')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              l.t('deleteAction'),
              style: const TextStyle(color: AppColors.primaryRed),
            ),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await FirebaseFirestore.instance
          .collection('feed_posts')
          .doc(widget.postId)
          .collection('comments')
          .doc(comment.id)
          .delete()
          .timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() {
        _later = [
          for (final c in _later)
            if (c.id != comment.id) c
        ];
        if (_answering?.id == comment.id) _answering = null;
      });
    } catch (_) {
      if (mounted) _say('actionFailed');
    }
  }

  /// Padam komen sendiri, atau laporkan dan sekat bagi komen orang lain.
  Future<void> _options(FeedPostData comment) async {
    final l = AppLocalizations.of(context);
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    final author = comment.data['authorUid'] as String? ?? '';
    if (uid.isNotEmpty && author == uid) return _maybeDelete(comment);
    final service = ref.read(socialServiceProvider);
    Future<void> run(
        BuildContext sheet, Future<void> Function() action, String done) async {
      Navigator.pop(sheet);
      try {
        await action();
        if (mounted) _say(done);
      } catch (_) {
        if (mounted) _say('actionFailed');
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: Text(l.t('report')),
              onTap: () => run(
                sheet,
                () => service.reportContent(
                  targetType: 'comment',
                  targetId: comment.id,
                  targetUid: author,
                  // Tanpa ini penyemak tidak tahu komen itu pada siaran mana.
                  reason: 'feed_posts/${widget.postId}/comments/${comment.id}',
                ),
                'reportSent',
              ),
            ),
            if (author.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.block_outlined,
                    color: AppColors.primaryRed),
                title: Text(l.t('block'),
                    style: const TextStyle(color: AppColors.primaryRed)),
                onTap: () => run(sheet, () => service.blockUser(author),
                    'blockedProfileNote'),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _answer(FeedPostData comment) {
    setState(() => _answering = comment);
    _focus.requestFocus();
  }

  AuthorIdentity _author(WidgetRef ref, FeedPostData c) =>
      resolveAuthorIdentity(
        ref,
        AppLocalizations.of(context),
        // ISSUE 004: profil semasa dulu, snapshot komen lama sebagai fallback.
        uid: c.data['authorUid'] as String? ?? '',
        snapshotName: c.data['displayName'] as String?,
        snapshotPhotoUrl: c.data['photoUrl'] as String?,
        snapshotPreset: c.data['avatarPreset'] as String?,
      );

  Widget _comment(FeedPostData c, {bool reply = false, FeedPostData? to}) {
    final l = AppLocalizations.of(context);
    return Padding(
      key: ValueKey('comment-${c.id}'),
      padding: EdgeInsets.fromLTRB(reply ? 62 : 20, 0, 20, 6),
      child: Consumer(builder: (context, ref, _) {
        final author = _author(ref, c);
        final uid = author.uid;
        void open() {
          if (uid.isNotEmpty) context.push('/u/$uid');
        }

        return GestureDetector(
          onLongPress: () => _options(c),
          behavior: HitTestBehavior.opaque,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: MakanAvatar(
                  radius: reply ? 13 : 16,
                  photoUrl: author.photoUrl,
                  presetId: author.avatarPreset,
                  displayName: author.displayName,
                  onTap: open,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: GestureDetector(
                                  onTap: open,
                                  child: Text(
                                    author.displayName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      color: AppColors.threadsText,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Threads Fix 1: penghurai masa jujur bersama.
                              Text(
                                relativePostTime(l, c.data['createdAt'],
                                    pending: c.pending),
                                style: TextStyle(
                                    color: AppColors.threadsMuted,
                                    fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => _options(c),
                          tooltip: l.t('threadsCommentOptions'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          alignment: Alignment.centerRight,
                          icon: Icon(Icons.more_horiz,
                              size: 18, color: AppColors.threadsMuted),
                        ),
                      ],
                    ),
                    if (to != null)
                      Text(
                        l.t('threadsReplyTo').replaceFirst(
                            '{name}', _author(ref, to).displayName),
                        style: TextStyle(
                            color: AppColors.threadsMuted, fontSize: 12),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    PostText(
                      c.data['text'] as String? ?? '',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: AppColors.threadsText,
                      ),
                    ),
                    InkWell(
                      onTap: () => _answer(c),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 8, 16, 10),
                        child: Text(
                          l.t('replyAction'),
                          style: TextStyle(
                            color: AppColors.threadsMuted,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _linkButton(String text, VoidCallback? onTap, {double left = 20}) =>
      Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.fromLTRB(left, 0, 20, 8),
          child: TextButton(
            onPressed: onTap,
            style: TextButton.styleFrom(
                foregroundColor: AppColors.threadsLink,
                padding: const EdgeInsets.symmetric(horizontal: 4)),
            child: Text(text),
          ),
        ),
      );

  List<Widget Function()> _rows(List<FeedPostData> live) {
    final l = AppLocalizations.of(context);
    final hidden = {
      ...?ref.watch(myBlockedIdsProvider).valueOrNull,
      ...?ref.watch(myMutedIdsProvider).valueOrNull,
    };
    final seen = <String>{};
    final all = [
      for (final c in live.followedBy(_later))
        if (seen.add(c.id) && !hidden.contains(c.data['authorUid'])) c,
    ];
    if (all.isEmpty) {
      return [
        () => Padding(
              padding: const EdgeInsets.fromLTRB(32, 48, 32, 48),
              child: Text(
                l.t('noComments'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.threadsMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
      ];
    }
    return [
      for (final branch in commentTree(all)) ...[
        () => _comment(branch.root),
        for (final r in _opened.contains(branch.root.id)
            ? branch.replies
            : branch.replies.take(_repliesShown))
          () => _comment(r.comment, reply: true, to: r.to),
        if (branch.replies.length > _repliesShown &&
            !_opened.contains(branch.root.id))
          () => _linkButton(
                l.t('threadsMoreReplies').replaceFirst(
                    '{n}', '${branch.replies.length - _repliesShown}'),
                () => setState(() => _opened.add(branch.root.id)),
                left: 58,
              ),
      ],
      if (live.length >= kCommentsPerRead && !_laterDone)
        () => _linkButton(
              l.t('threadsMoreComments'),
              _laterBusy
                  ? null
                  : () => _loadLater(_later.isEmpty ? live.last : _later.last),
            ),
    ];
  }

  Widget _failed(AppLocalizations l) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 32),
        child: Column(
          children: [
            Text(
              l.t('threadsCommentsFailed'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: AppColors.threadsMuted, fontWeight: FontWeight.w600),
            ),
            TextButton(
              onPressed: () => ref.invalidate(commentsProvider(widget.postId)),
              child: Text(l.t('retryAction')),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Disediakan sekarang: komen pertama yang dihantar mesti membawa nama
    // sebenar, bukan "Foodie" kerana profil belum sempat dibaca.
    ref.watch(myDisplayNameProvider);
    ref.watch(myUserDocProvider);
    final comments = ref.watch(commentsProvider(widget.postId));
    final post = ref.watch(postByIdProvider(widget.postId)).valueOrNull;
    final live = comments.valueOrNull;
    final rows = live != null
        ? _rows(live)
        : [
            if (comments.isLoading)
              () => const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
            else
              () => _failed(l),
          ];
    final header = widget.header;
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(0, header == null ? 12 : 0, 0, 12),
            itemCount: rows.length + (header == null ? 0 : 1),
            itemBuilder: (context, i) => header == null
                ? rows[i]()
                : i == 0
                    ? header
                    : rows[i - 1](),
          ),
        ),
        if (post?.data['commentEnabled'] == false)
          _bar(Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
            child: Text(l.t('threadsCommentsClosed'),
                style: TextStyle(color: AppColors.threadsMuted)),
          ))
        else
          _bar(_input(l)),
      ],
    );
  }

  Widget _bar(Widget child) => Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.threadsSurface,
          border: Border(top: BorderSide(color: AppColors.threadsBorder)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
            child: child,
          ),
        ),
      );

  Widget _input(AppLocalizations l) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_answering case final to?)
            Row(
              key: const ValueKey('answering'),
              children: [
                Expanded(
                  child: Text(
                    l
                        .t('threadsReplyTo')
                        .replaceFirst('{name}', _author(ref, to).displayName),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: AppColors.threadsMuted,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() => _answering = null),
                  tooltip: l.t('threadsCancelReply'),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close,
                      size: 18, color: AppColors.threadsMuted),
                ),
              ],
            ),
          // Kunci: tanpa ini kotak teks dibina semula apabila baris "Membalas"
          // muncul, dan papan kekunci terputus daripadanya.
          Row(
            key: const ValueKey('input'),
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  autofocus: widget.autofocus,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(color: AppColors.threadsText),
                  // Kiraan hanya muncul apabila had sudah dekat.
                  buildCounter: (context,
                          {required currentLength,
                          required isFocused,
                          maxLength}) =>
                      currentLength < 250
                          ? null
                          : Text('$currentLength/$maxLength',
                              style: TextStyle(color: AppColors.threadsMuted)),
                  decoration: InputDecoration(
                    hintText: l.t('commentHint'),
                    hintStyle: TextStyle(color: AppColors.threadsMuted),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.threadsBg,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: _sending ? null : _send,
                tooltip: l.t('threadsSend'),
                icon: _sending
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded,
                        color: AppColors.primaryRed),
              ),
            ],
          ),
        ],
      );
}
