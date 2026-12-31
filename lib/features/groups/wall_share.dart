import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers.dart';
import '../../core/utils/clean_words.dart';
import '../../models/place_summary.dart';
import '../../core/widgets/food_badge.dart';
import '../badges/badge_catalog.dart';
import '../social/checkin_place.dart';
import '../social/food_profile.dart';
import '../social/social_providers.dart';
import '../social/social_ui.dart';
import 'group_providers.dart';
import 'wall_cards.dart';

/// Apa yang boleh dikongsi ke dinding grup.
enum WallKind { place, profile, post, badge }

/// Satu kad untuk dinding grup: kedai, profil makan, siaran atau badge.
///
/// Kad hanya menyimpan pautan dan sedikit teks. Profil dan siaran dibaca semula
/// daripada sumbernya setiap kali dipaparkan, jadi yang sudah dipadam atau
/// ditukar tidak kekal di sini.
@immutable
class WallShare {
  const WallShare._(this.kind, this.id,
      {this.headline = '', this.subtitle = '', this.category = ''});

  factory WallShare.place(PlaceSummary place) => WallShare._(
        WallKind.place,
        place.placeId,
        headline: _cut(place.name, _maxHeadline),
        subtitle: _cut(
            [
              place.cuisine,
              if (place.address.isNotEmpty) place.address,
            ].where((s) => s.trim().isNotEmpty).join(' · '),
            _maxSubtitle),
        category: _cut(place.cuisine, _maxCategory),
      );

  factory WallShare.found(CheckinPlace place) => WallShare._(
        WallKind.place,
        place.placeId ?? '',
        headline: _cut(place.name, _maxHeadline),
        subtitle: _cut(
            place.address.isNotEmpty ? place.address : place.areaLabel,
            _maxSubtitle),
      );

  factory WallShare.profile(FoodProfile profile) => WallShare._(
        WallKind.profile,
        profile.uid,
        headline: _cut(profile.displayName, _maxHeadline),
        subtitle: (profile.username?.isNotEmpty ?? false)
            ? _cut('@${profile.username}', _maxSubtitle)
            : '',
      );

  factory WallShare.post(String postId) => WallShare._(WallKind.post, postId);

  /// [name] dan [levelName] hanya untuk versi app yang lama; kad ini sendiri
  /// menulis nama badge dalam bahasa pembaca.
  factory WallShare.badge(BadgeArt art, int level,
          {required String name, required String levelName}) =>
      WallShare._(WallKind.badge, '${art.name}-$level',
          headline: _cut(name, _maxHeadline),
          subtitle: _cut(levelName, _maxSubtitle));

  static const _maxHeadline = 90, _maxSubtitle = 160, _maxCategory = 40;
  static final _safeId = RegExp(r'^[A-Za-z0-9:_\-]{1,128}$');

  final WallKind kind;
  final String id;
  final String headline;
  final String subtitle;

  /// Jenis kedai, untuk memilih gambar hiasan.
  final String category;

  bool get valid =>
      _safeId.hasMatch(id) &&
      (kind != WallKind.place || headline.trim().isNotEmpty) &&
      (kind != WallKind.badge || badge != null);

  /// Badge dan peringkatnya, jika kad ini memang badge yang dikenali.
  ({BadgeArt art, int level})? get badge {
    if (kind != WallKind.badge) return null;
    final parts = id.split('-');
    final art = BadgeWords.read(parts.first);
    final level = parts.length == 2 ? int.tryParse(parts.last) : null;
    return art == null || level == null || level < 1 || level > art.levels
        ? null
        : (art: art, level: level);
  }

  static String _cut(String text, int most) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.characters.length <= most) return clean;
    return '${clean.characters.take(most - 1)}…';
  }

  Map<String, dynamic> toPayload() => {
        'card': kind.name,
        'cardId': id,
        // Versi app yang lama hanya membaca dua baris ini.
        'headline': kind == WallKind.post ? 'Feed Makan' : headline,
        if (subtitle.isNotEmpty) 'subtitle': subtitle,
        if (category.isNotEmpty) 'category': category,
      };

  /// Kad daripada satu siaran, atau null jika siaran itu bukan kad seperti ini.
  /// Kandungannya ditulis oleh pengguna lain, jadi setiap medan disemak.
  static WallShare? read(Object? payload) {
    if (payload is! Map) return null;
    String text(String key, int most) {
      final value = payload[key];
      return value is String ? _cut(value, most) : '';
    }

    final id = payload['cardId'];
    for (final kind in WallKind.values) {
      if (payload['card'] != kind.name || id is! String) continue;
      final share = WallShare._(kind, id,
          headline: text('headline', _maxHeadline),
          subtitle: text('subtitle', _maxSubtitle),
          category: text('category', _maxCategory));
      return share.valid ? share : null;
    }
    return null;
  }
}

/// Siaran yang boleh dikongsi semula: awam dan masih aktif sahaja.
bool canShareToWall(Map<String, dynamic> post) =>
    const {'public', 'unlisted'}.contains(post['visibility'] ?? 'public') &&
    (post['status'] ?? kPostStatusActive) == kPostStatusActive &&
    ((post['groupId'] as String?) ?? '').isEmpty &&
    post['type'] != 'auto';

/// Grup saya yang boleh menerima siaran saya, termasuk grup peribadi.
final wallGroupsProvider =
    Provider.autoDispose<AsyncValue<List<GroupData>>>((ref) {
  final ids = ref.watch(myGroupIdsProvider);
  if (ids.hasError && !ids.hasValue) {
    return AsyncError(ids.error!, ids.stackTrace ?? StackTrace.empty);
  }
  if (!ids.hasValue) return const AsyncLoading();
  final groups = <GroupData>[];
  var waiting = false;
  Object? failed;
  for (final id in ids.requireValue) {
    final group = ref.watch(groupProvider(id));
    final role = ref.watch(myGroupRoleProvider(id));
    if (group.hasError && !group.hasValue) {
      failed = group.error;
      continue;
    }
    if (!group.hasValue || (!role.hasValue && !role.hasError)) {
      waiting = true;
      continue;
    }
    final data = group.valueOrNull, mine = role.valueOrNull;
    if (data == null || data.isDeleted || mine == null || mine == 'viewer') {
      continue;
    }
    groups.add(data);
  }
  if (groups.isEmpty && waiting) return const AsyncLoading();
  if (groups.isEmpty && failed != null) {
    return AsyncError(failed, StackTrace.empty);
  }
  groups.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return AsyncData(groups);
});

/// Kongsi [share] ke satu atau beberapa grup, ke Feed Makan atau ke aplikasi
/// lain. Dengan [toGroup], terus ke dinding grup itu sahaja.
Future<void> showWallShareSheet(
  BuildContext context,
  WallShare share, {
  GroupData? toGroup,
  Future<void> Function()? otherApps,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final router = GoRouter.maybeOf(context);
  final openGroup = AppLocalizations.of(context).t('wallOpenGroup');
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.mm.card,
    builder: (_) => WallShareSheet(
      share: share,
      toGroup: toGroup,
      otherApps: otherApps,
      onDone: (message, groupId) {
        messenger?.showSnackBar(SnackBar(
          content: Text(message),
          action: groupId == null || router == null
              ? null
              : SnackBarAction(
                  label: openGroup,
                  onPressed: () => router.push('/groups/$groupId'),
                ),
        ));
      },
    ),
  );
}

class WallShareSheet extends ConsumerStatefulWidget {
  const WallShareSheet({
    super.key,
    required this.share,
    required this.onDone,
    this.toGroup,
    this.otherApps,
  });

  final WallShare share;
  final GroupData? toGroup;
  final Future<void> Function()? otherApps;

  /// Mesej untuk dipaparkan, dan grup untuk dibuka jika hanya satu.
  final void Function(String message, String? groupId) onDone;

  @override
  ConsumerState<WallShareSheet> createState() => _WallShareSheetState();
}

class _WallShareSheetState extends ConsumerState<WallShareSheet> {
  static const _feed = '';
  final _note = TextEditingController();
  late final Set<String> _to = {if (widget.toGroup != null) widget.toGroup!.id};
  bool _sending = false;
  String? _problem;

  /// Yang sudah berjaya kekal ditanda selepas yang lain gagal, supaya cubaan
  /// kedua tidak menghantar dua kali ke tempat yang sama.
  final _done = <String>{};

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send(Map<String, String> names) async {
    final l = AppLocalizations.of(context);
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    if (uid.isEmpty) {
      setState(() => _problem = l.t('threadsSignIn'));
      return;
    }
    if (stopFoulWords(context, [_note.text])) return;
    final targets = _to.difference(_done).toList();
    final service = ref.read(socialServiceProvider);
    final share = widget.share;
    setState(() {
      _sending = true;
      _problem = null;
    });
    final failed = <String>[];
    await Future.wait([
      for (final target in targets)
        service
            .createPost(
          uid: uid,
          text: _note.text.trim(),
          postType: 'suggestion_result',
          payload: share.toPayload(),
          groupId: target == _feed ? null : target,
          visibility: target == _feed ? 'public' : 'group_only',
          placeId: share.kind == WallKind.place ? share.id : null,
          placeName: share.kind == WallKind.place ? share.headline : null,
        )
            .then((_) {
          _done.add(target);
        }, onError: (Object e) {
          debugPrint('MakanMana: kongsi ke dinding gagal: $e');
          failed.add(target);
        }),
    ]);
    if (!mounted) return;
    if (failed.isEmpty) {
      HapticFeedback.lightImpact();
      final one = _done.length == 1 ? _done.first : null;
      final message = one == null
          ? l.t('wallShareDoneMany').replaceFirst('{n}', '${_done.length}')
          : l.t('wallShareDone').replaceFirst('{to}', names[one] ?? '');
      Navigator.pop(context);
      // Dari dalam grup itu sendiri, pautan ke grup tidak diperlukan.
      widget.onDone(message,
          one == null || one == _feed || widget.toGroup != null ? null : one);
      return;
    }
    setState(() {
      _sending = false;
      _problem = _done.isEmpty
          ? l.t('wallShareFailed')
          : l
              .t('wallSharePartly')
              .replaceFirst('{n}', '${_done.length}')
              .replaceFirst(
                  '{to}', failed.map((id) => names[id] ?? id).join(', '));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mm = context.mm;
    final fixed = widget.toGroup;
    final groups = fixed == null ? ref.watch(wallGroupsProvider) : null;
    final list = groups?.valueOrNull ?? const <GroupData>[];
    final names = {
      _feed: l.t('wallShareFeed'),
      if (fixed != null) fixed.id: fixed.name,
      for (final g in list) g.id: g.name,
    };
    final ready = _to.difference(_done).isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              children: [
                Text(
                  fixed == null
                      ? l.t('wallShareTitle')
                      : '${l.t('wallShareTitle')} ${fixed.name}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: mm.onCard),
                ),
                const SizedBox(height: 10),
                WallCard(share: widget.share, interactive: false),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('kongsi-nota'),
                  controller: _note,
                  enabled: !_sending,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: l.t('wallShareNote'),
                    counterText: '',
                    filled: true,
                    fillColor: mm.softFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                if (fixed == null) ...[
                  const SizedBox(height: 16),
                  Text(l.t('wallShareGroups'),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: mm.onCardMuted)),
                  const SizedBox(height: 4),
                  ..._groups(l, groups!),
                  // Siaran awam sudah berada dalam Feed Makan.
                  if (widget.share.kind != WallKind.post)
                    _target(
                      id: _feed,
                      leading: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: mm.softFill, shape: BoxShape.circle),
                        child: const Icon(Icons.public,
                            color: AppColors.primaryRed, size: 22),
                      ),
                      title: l.t('wallShareFeed'),
                      note: l.t('wallShareFeedNote'),
                    ),
                  if (widget.otherApps case final others?)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      enabled: !_sending,
                      leading: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: mm.softFill, shape: BoxShape.circle),
                        child: Icon(Icons.ios_share_outlined,
                            color: mm.onCard, size: 21),
                      ),
                      title: Text(l.t('wallShareOther'),
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: mm.onCard)),
                      trailing:
                          Icon(Icons.chevron_right, color: mm.onCardFaint),
                      onTap: () {
                        Navigator.pop(context);
                        others();
                      },
                    ),
                ],
              ],
            ),
          ),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(problem,
                    style: const TextStyle(
                        color: AppColors.primaryRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: FilledButton(
                key: const Key('kongsi-hantar'),
                onPressed: _sending || !ready ? null : () => _send(names),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(50),
                  textStyle: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800),
                ),
                child: _sending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.4, color: Colors.white))
                    : Text(l.t('wallShareSend')),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _groups(AppLocalizations l, AsyncValue<List<GroupData>> groups) {
    final list = groups.valueOrNull;
    if (list == null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: groups.hasError
              ? Row(children: [
                  Expanded(
                    child: Text(l.t('wallShareGroupsFailed'),
                        style: TextStyle(color: context.mm.onCardMuted)),
                  ),
                  TextButton(
                    onPressed: () => ref.invalidate(myGroupIdsProvider),
                    child: Text(l.t('retryAction')),
                  ),
                ])
              : const Center(
                  child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4))),
        ),
      ];
    }
    if (list.isEmpty) {
      return [
        Row(children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(l.t('wallShareNoGroups'),
                  style: TextStyle(color: context.mm.onCardMuted)),
            ),
          ),
          TextButton(
            onPressed: () {
              final router = GoRouter.maybeOf(context);
              Navigator.pop(context);
              router?.push('/social?tab=groups');
            },
            child: Text(l.t('wallShareCreate')),
          ),
        ]),
      ];
    }
    return [
      for (final g in list)
        _target(
          id: g.id,
          leading: GroupAvatarResolved(groupId: g.id, emoji: g.emoji, size: 42),
          title: g.name,
          note: '${l.t(g.isPrivate ? 'wallSharePrivate' : 'wallSharePublic')}'
              ' · ${g.memberCount} ${l.t('membersLabel')}',
        ),
    ];
  }

  Widget _target({
    required String id,
    required Widget leading,
    required String title,
    required String note,
  }) {
    final mm = context.mm;
    final on = _to.contains(id), sent = _done.contains(id);
    return Semantics(
      checked: on,
      child: ListTile(
        key: Key('kongsi-ke-${id.isEmpty ? 'feed' : id}'),
        contentPadding: EdgeInsets.zero,
        enabled: !_sending && !sent,
        leading: leading,
        title: Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w700, color: mm.onCard)),
        subtitle: Text(note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: mm.onCardMuted)),
        trailing: AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          child: Icon(
            on ? Icons.check_circle : Icons.radio_button_unchecked,
            key: ValueKey(on),
            color: sent
                ? const Color(0xFF2E9E5B)
                : on
                    ? AppColors.primaryRed
                    : mm.onCardFaint,
          ),
        ),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => on ? _to.remove(id) : _to.add(id));
        },
      ),
    );
  }
}
