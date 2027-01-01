import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/events/event_types.dart';
import '../../../core/providers.dart';
import '../../groups/group_providers.dart';
import '../follow_list_screen.dart';
import '../food_profile.dart';
import '../social_providers.dart';
import '../social_time.dart';
import '../social_ui.dart';
import 'feed_parts.dart';
import 'thread_item.dart';
import 'thread_pages.dart';
import 'thread_search.dart';
import 'threads_text.dart';

/// Orang yang nama atau @nama mereka bermula dengan teks ini.
final peopleSearchProvider =
    FutureProvider.autoDispose.family<List<String>, String>((ref, query) async {
  if (!ref.watch(firebaseReadyProvider)) throw const FeedBackendUnavailable();
  if (ref.watch(ownThreadsProvider) case final own?) {
    return query.length < 2 ? const [] : own.find(query);
  }
  final profiles = FirebaseFirestore.instance.collection('public_profiles');
  final found = await Future.wait([
    for (final field in const ['usernameLower', 'displayNameLower'])
      profiles
          .orderBy(field)
          .startAt([query])
          .endAt(['$query\uf8ff'])
          .limit(20)
          .get()
          .timeout(const Duration(seconds: 10)),
  ]);
  return {
    for (final snap in found)
      for (final d in snap.docs) d.id,
  }.toList();
});

/// Sepuluh carian terakhir akaun ini, disimpan pada telefon sahaja.
class RecentSearches extends StateNotifier<List<String>> {
  RecentSearches(this._read, this._write) : super(const []) {
    state = _read();
  }

  final List<String> Function() _read;
  final void Function(List<String>) _write;

  void add(String query) {
    final q = query.trim();
    if (q.length < 2 || (state.isNotEmpty && state.first == q)) return;
    final folded = foldText(q);
    _set([q, ...state.where((e) => foldText(e) != folded)].take(10).toList());
  }

  void remove(String query) => _set([...state]..remove(query));
  void clear() => _set(const []);

  void _set(List<String> value) {
    state = value;
    _write(value);
  }
}

final recentSearchesProvider =
    StateNotifierProvider<RecentSearches, List<String>>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final key = 'feedSearches_${ref.watch(currentUidProvider)}';
  return RecentSearches(
    () => prefs.getStringList(key) ?? const [],
    (value) => unawaited(
        value.isEmpty ? prefs.remove(key) : prefs.setStringList(key, value)),
  );
});

enum _Show { all, posts, people, groups }

/// Carian dalam Feed Makan: siaran, orang dan grup.
class ThreadSearchScreen extends ConsumerStatefulWidget {
  const ThreadSearchScreen({super.key, this.query = ''});

  final String query;

  @override
  ConsumerState<ThreadSearchScreen> createState() => _ThreadSearchScreenState();
}

class _ThreadSearchScreenState extends ConsumerState<ThreadSearchScreen> {
  /// Siaran lama dibaca sendiri sehingga jumlah hasil ini, atau sebanyak
  /// halaman ini; selepas itu hanya apabila diminta.
  static const _enough = 10, _pagesAlone = 3, _perPage = 100;

  late final _text = TextEditingController(text: widget.query);
  final _focus = FocusNode();
  Timer? _typing;
  late String _query = widget.query.trim();
  _Show _show = _Show.all;
  ThreadSort _sort = ThreadSort.best;

  @override
  void initState() {
    super.initState();
    if (_query.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _remember());
    }
  }

  @override
  void dispose() {
    _typing?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _typed(String value) {
    _typing?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _query = '');
      return;
    }
    setState(() {}); // Butang kosongkan.
    _typing = Timer(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _query = value.trim());
    });
  }

  void _search(String query) {
    _typing?.cancel();
    _text.value = TextEditingValue(
        text: query, selection: TextSelection.collapsed(offset: query.length));
    _focus.unfocus();
    setState(() => _query = query.trim());
    _remember();
  }

  /// Simpan carian yang benar-benar digunakan, bukan setiap huruf yang ditaip.
  void _remember() {
    if (!mounted || _query.isEmpty) return;
    final recent = ref.read(recentSearchesProvider);
    if (recent.isNotEmpty && recent.first == _query) return;
    ref.read(recentSearchesProvider.notifier).add(_query);
    // Teks carian sendiri tidak direkodkan.
    ref.read(eventLoggerProvider).logEvent(
      EventType.feedSearched,
      sourceScreen: 'feed_search',
      metadata: {
        'words': ThreadQuery.parse(_query).words.length,
        'tag': _query.startsWith('#'),
      },
    );
  }

  void _more() {
    final head = ref.read(publicFeedProvider).valueOrNull;
    if (head != null && head.isNotEmpty) {
      unawaited(ref
          .read(olderPublicPostsProvider.notifier)
          .more(after: head.last, limit: _perPage));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: AppColors.threadsBg,
      appBar: AppBar(
        backgroundColor: AppColors.threadsBg,
        foregroundColor: AppColors.threadsText,
        surfaceTintColor: Colors.transparent,
        titleSpacing: Navigator.canPop(context) ? 0 : 16,
        title: Padding(
          padding: const EdgeInsets.only(right: 16),
          child: TextField(
            controller: _text,
            focusNode: _focus,
            autofocus: widget.query.isEmpty,
            onChanged: _typed,
            onSubmitted: _search,
            textInputAction: TextInputAction.search,
            maxLength: 80,
            style: TextStyle(color: AppColors.threadsText, fontSize: 15),
            decoration: InputDecoration(
              hintText: l.t('threadsSearchHint'),
              hintStyle: TextStyle(color: AppColors.threadsMuted, fontSize: 14),
              counterText: '',
              isDense: true,
              filled: true,
              fillColor: AppColors.threadsSurface,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              prefixIcon: Icon(Icons.search, color: AppColors.threadsMuted),
              suffixIcon: _text.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l.t('clearAction'),
                      onPressed: () {
                        _text.clear();
                        _typed('');
                        _focus.requestFocus();
                      },
                      icon: Icon(Icons.close, color: AppColors.threadsMuted),
                    ),
              border: _border(AppColors.threadsBorder),
              enabledBorder: _border(AppColors.threadsBorder),
              focusedBorder: _border(AppColors.primaryRed),
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _query.isEmpty ? _start(l) : _results(l),
      ),
    );
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(24),
      borderSide: BorderSide(color: color));

  Widget _heading(String text, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 8, 4),
        // Tajuk panjang dengan teks besar menolak butang ke baris bawah.
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(text,
                  style: TextStyle(
                      color: AppColors.threadsMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w800)),
            ),
            if (trailing != null) trailing,
          ],
        ),
      );

  Widget _chips(Iterable<(String, String)> items) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Wrap(
          spacing: 8,
          children: [
            for (final (label, query) in items)
              ActionChip(
                label:
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                labelStyle: TextStyle(
                    color: AppColors.threadsText, fontWeight: FontWeight.w700),
                backgroundColor: AppColors.threadsSurface,
                side: BorderSide(color: AppColors.threadsBorder),
                onPressed: () => _search(query),
              ),
          ],
        ),
      );

  /// Sebelum menaip: carian terdahulu dan apa yang sedang disebut orang.
  Widget _start(AppLocalizations l) {
    final recent = ref.watch(recentSearchesProvider);
    final popular = popularIn(_visible(joinPosts(
      ref.watch(publicFeedProvider).valueOrNull ?? const [],
      ref.watch(olderPublicPostsProvider).posts,
    )));
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        if (recent.isNotEmpty) ...[
          _heading(
            l.t('threadsRecent'),
            trailing: TextButton(
              onPressed: ref.read(recentSearchesProvider.notifier).clear,
              child: Text(l.t('threadsClearRecent')),
            ),
          ),
          for (final q in recent)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.only(left: 20, right: 8),
              leading: Icon(Icons.history, color: AppColors.threadsMuted),
              title: Text(q,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.threadsText, fontSize: 15)),
              trailing: IconButton(
                tooltip: l.t('threadsRemoveRecent').replaceFirst('{q}', q),
                onPressed: () =>
                    ref.read(recentSearchesProvider.notifier).remove(q),
                icon:
                    Icon(Icons.close, size: 18, color: AppColors.threadsMuted),
              ),
              onTap: () => _search(q),
            ),
        ],
        if (popular.tags.isNotEmpty) ...[
          _heading(l.t('threadsPopularTags')),
          _chips([for (final t in popular.tags) ('#$t', '#$t')]),
        ],
        if (popular.places.isNotEmpty) ...[
          _heading(l.t('threadsPopularPlaces')),
          _chips([for (final p in popular.places) (p, p)]),
        ],
      ],
    );
  }

  List<FeedPostData> _visible(List<FeedPostData> posts) {
    final hidden = {
      ...?ref.watch(myBlockedIdsProvider).valueOrNull,
      ...?ref.watch(myMutedIdsProvider).valueOrNull,
    };
    final notWanted = ref.watch(hiddenPostIdsProvider);
    return [
      for (final p in posts)
        if (!hidden.contains(p.data['authorUid']) && !notWanted.contains(p.id))
          p,
    ];
  }

  Widget _results(AppLocalizations l) {
    final all = _show == _Show.all;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Row(
            children: [
              for (final (show, key) in const [
                (_Show.all, 'threadsAll'),
                (_Show.posts, 'threadsPosts'),
                (_Show.people, 'threadsPeople'),
                (_Show.groups, 'groupsTab'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(l.t(key)),
                    selected: _show == show,
                    showCheckmark: false,
                    labelStyle: TextStyle(
                        color: _show == show
                            ? Colors.white
                            : AppColors.threadsText,
                        fontWeight: FontWeight.w700),
                    selectedColor: AppColors.primaryRed,
                    backgroundColor: AppColors.threadsSurface,
                    side: BorderSide(
                        color: _show == show
                            ? AppColors.primaryRed
                            : AppColors.threadsBorder),
                    onSelected: (_) => setState(() => _show = show),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          // Sentuhan pertama pada hasil bermaksud carian itu digunakan.
          child: Listener(
            onPointerDown: (_) => _remember(),
            child: _list(_rows(l, all)),
          ),
        ),
      ],
    );
  }

  List<Widget Function()> _rows(AppLocalizations l, bool all) {
    final others = [
      if (all || _show == _Show.people) ..._people(l, all ? 3 : null),
      if (all || _show == _Show.groups) ..._groups(l, all ? 3 : null),
    ];
    return [
      ...others,
      if (all || _show == _Show.posts) ..._posts(l, alone: others.isEmpty),
    ];
  }

  Widget _list(List<Widget Function()> rows) => ListView.builder(
        // Carian baharu bermula dari atas.
        key: ValueKey('${_show.name}|$_query|${_sort.name}'),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 40),
        itemCount: rows.length,
        itemBuilder: (context, i) => rows[i](),
      );

  Widget _seeAll(AppLocalizations l, _Show show) => TextButton(
        onPressed: () => setState(() => _show = show),
        child: Text(l.t('threadsSeeAll')),
      );

  Widget _quiet(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Text(text,
            style: TextStyle(
                color: AppColors.threadsMuted, fontSize: 14, height: 1.4)),
      );

  String _nothing(AppLocalizations l) =>
      l.t('threadsNoResults').replaceFirst('{q}', _query);

  static const _spinner = Padding(
    padding: EdgeInsets.symmetric(vertical: 24),
    child: Center(
      child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2.5)),
    ),
  );

  List<Widget Function()> _people(AppLocalizations l, int? limit) {
    if (_query.startsWith('#')) {
      return limit == null ? [() => _quiet(_nothing(l))] : const [];
    }
    final name = _query
        .replaceFirst(RegExp('^@+'), '')
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) return const [];
    final found = ref.watch(peopleSearchProvider(name));
    final query = ThreadQuery.parse(name);
    final blocked = ref.watch(myBlockedIdsProvider).valueOrNull ?? const {};
    // Nama tengah atau belakang tidak dijumpai oleh carian awalan pelayan;
    // pengarang siaran yang sudah dimuat melengkapkannya.
    final authors = <String>{
      for (final p in joinPosts(
        ref.watch(publicFeedProvider).valueOrNull ?? const [],
        ref.watch(olderPublicPostsProvider).posts,
      ))
        if (p.data['authorUid'] case final String uid
            when uid.isNotEmpty &&
                query.words.isNotEmpty &&
                query.words.every((w) => matchRanges(
                    '${p.data['displayName'] ?? ''} '
                    '${p.data['username'] ?? ''}',
                    [w]).isNotEmpty))
          uid,
    };
    final ids = {...?found.valueOrNull, ...authors}
        .where((id) => !blocked.contains(id))
        .toList();
    if (ids.isEmpty) {
      if (found.isLoading) return limit == null ? [() => _spinner] : const [];
      if (found.hasError) {
        return [
          () => Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: FeedProblem(
                  text: l.t('threadsPeopleFailed'),
                  onRetry: () => ref.invalidate(peopleSearchProvider(name)),
                ),
              ),
        ];
      }
      return limit == null ? [() => _quiet(_nothing(l))] : const [];
    }
    return [
      () => _heading(
            l.t('threadsPeople'),
            trailing: limit != null && ids.length > limit
                ? _seeAll(l, _Show.people)
                : null,
          ),
      for (final id in ids.take(limit ?? ids.length))
        () => FollowRow(key: ValueKey('person-$id'), uid: id),
    ];
  }

  List<Widget Function()> _groups(AppLocalizations l, int? limit) {
    final words = ThreadQuery.parse(_query).highlights;
    if (words.isEmpty) return const [];
    final mine = ref.watch(myGroupIdsProvider).valueOrNull ?? const <String>{};
    final byId = {
      for (final id in mine)
        if (ref.watch(groupProvider(id)).valueOrNull case final g?) g.id: g,
      for (final g in ref.watch(discoverGroupsProvider).valueOrNull ??
          const <GroupData>[])
        g.id: g,
    };
    final found = [
      for (final g in byId.values)
        if (!g.isDeleted &&
            words.every((w) =>
                matchRanges('${g.name} ${g.description}', [w]).isNotEmpty))
          g,
    ];
    if (found.isEmpty) {
      return limit == null ? [() => _quiet(_nothing(l))] : const [];
    }
    return [
      () => _heading(
            l.t('groupsTab'),
            trailing: limit != null && found.length > limit
                ? _seeAll(l, _Show.groups)
                : null,
          ),
      for (final g in found.take(limit ?? found.length))
        () => ListTile(
              key: ValueKey('group-${g.id}'),
              onTap: () => context.push('/groups/${g.id}'),
              leading:
                  GroupAvatarResolved(groupId: g.id, emoji: g.emoji, size: 44),
              title: Text(g.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: AppColors.threadsText,
                      fontWeight: FontWeight.w700)),
              subtitle: Text('${g.memberCount} ${l.t('membersLabel')}',
                  style: TextStyle(color: AppColors.threadsMuted)),
              trailing:
                  Icon(Icons.chevron_right, color: AppColors.threadsMuted),
            ),
    ];
  }

  /// [alone]: tiada orang atau grup dijumpai, jadi "tiada hasil" itu benar.
  List<Widget Function()> _posts(AppLocalizations l, {required bool alone}) {
    final feed = ref.watch(publicFeedProvider);
    final head = feed.valueOrNull;
    if (head == null) {
      return [
        if (feed.isLoading)
          () => _spinner
        else
          () => Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: FeedProblem(
                  text: l.t('feedUnavailable'),
                  onRetry: () => ref.invalidate(publicFeedProvider),
                ),
              ),
      ];
    }
    final older = ref.watch(olderPublicPostsProvider);
    final fresh = {for (final p in head) p.id};
    final read = joinPosts(head, older.posts);
    final query = ThreadQuery.parse(_query);
    final hits =
        searchThreads(_visible(read), query, now: DateTime.now(), sort: _sort);
    final few = hits.posts.length < _enough || hits.near;
    if (few &&
        head.isNotEmpty &&
        !older.done &&
        !older.failed &&
        !older.busy &&
        older.read < _pagesAlone) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _more();
      });
    }
    final looking = older.busy ||
        (few &&
            head.isNotEmpty &&
            !older.done &&
            !older.failed &&
            older.read < _pagesAlone);
    final highlight = query.highlights;
    return [
      if (hits.posts.isEmpty) ...[
        if (!looking && alone) () => _quiet(_nothing(l)),
      ] else ...[
        () => _heading(
              l.t('threadsPosts'),
              trailing: TextButton.icon(
                onPressed: () => setState(() => _sort = _sort == ThreadSort.best
                    ? ThreadSort.latest
                    : ThreadSort.best),
                icon: const Icon(Icons.swap_vert, size: 18),
                label: Text(l.t(_sort == ThreadSort.best
                    ? 'threadsSortBest'
                    : 'threadsSortLatest')),
              ),
            ),
        if (hits.near) () => _quiet(l.t('threadsNearMatch')),
        for (final p in hits.posts)
          () => Padding(
                key: ValueKey(p.id),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ThreadItem(
                  post: p,
                  follow: !fresh.contains(p.id),
                  highlight: highlight,
                ),
              ),
      ],
      () => _searched(l, read, older, looking),
    ];
  }

  /// Sejauh mana carian ini sudah melihat, dan cara melihat lebih jauh.
  Widget _searched(AppLocalizations l, List<FeedPostData> read,
      OlderPostsState older, bool looking) {
    final quiet = TextStyle(color: AppColors.threadsMuted, fontSize: 13);
    final Widget child;
    if (looking) {
      child = Column(children: [
        _spinner,
        Text(l.t('threadsSearching'), style: quiet),
      ]);
    } else if (older.failed) {
      child = FeedProblem(text: l.t('threadsOlderFailed'), onRetry: _more);
    } else {
      final since = [
        for (final p in read)
          if (resolvePostCreatedAt(p.data).value case final at?) at,
      ];
      final oldest = since.isEmpty
          ? null
          : since.reduce((a, b) => a.isBefore(b) ? a : b).toLocal();
      final done = older.done || oldest == null;
      child = Column(children: [
        Text(
          l
              .t(done ? 'threadsSearchedAll' : 'threadsSearched')
              .replaceFirst('{n}', '${read.length}')
              .replaceFirst(
                  '{date}',
                  oldest == null
                      ? ''
                      : DateFormat.yMMMd(l.locale.toLanguageTag())
                          .format(oldest)),
          textAlign: TextAlign.center,
          style: quiet,
        ),
        if (!done)
          TextButton(onPressed: _more, child: Text(l.t('threadsSearchOlder'))),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Center(child: child),
    );
  }
}
