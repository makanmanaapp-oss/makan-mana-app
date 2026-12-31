import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../badges/badge_nudges.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/vouches/place_vouch.dart';
import '../saved_places/saved_places_providers.dart';

/// Null sehingga Firebase sedia; panel kemudian tidak dilukis langsung.
final placeVouchRepositoryProvider = Provider<PlaceVouchRepository?>((ref) =>
    ref.watch(ownMyShopsProvider) ??
    (ref.watch(firebaseReadyProvider)
        ? CloudPlaceVouchRepository(FirebaseFirestore.instance)
        : null));

/// Syor memerlukan rekod MakanMana, kecuali dalam Supabase sendiri: di sana
/// setiap kedai pada peta boleh disyorkan.
bool canVouch(WidgetRef ref, {required bool hasMakanManaRecord}) =>
    hasMakanManaRecord || ref.watch(ownMyShopsProvider) != null;

/// Bergantung pada UID, jadi undi satu akaun tidak pernah dilihat akaun lain.
final placeVouchProvider = FutureProvider.autoDispose
    .family<VouchSnapshot, String>((ref, canonicalId) {
  final uid = ref.watch(currentUidProvider),
      repo = ref.watch(placeVouchRepositoryProvider);
  if (uid.isEmpty || repo == null) {
    return (mine: null, stats: const VouchStats());
  }
  return repo.read(uid, canonicalId);
});

const _tagKeys = {
  VouchTag.tasty: 'vouchTagTasty',
  VouchTag.worthPrice: 'vouchTagWorthPrice',
  VouchTag.fast: 'vouchTagFast',
  VouchTag.friendly: 'vouchTagFriendly',
  VouchTag.clean: 'vouchTagClean',
};

/// "Pernah makan di sini?" — syor atau tidak syor, dengan label pilihan.
class PlaceVouchPanel extends ConsumerStatefulWidget {
  const PlaceVouchPanel({super.key, required this.canonicalId});
  final String canonicalId;
  @override
  ConsumerState<PlaceVouchPanel> createState() => _PlaceVouchPanelState();
}

/// Butang teks yang bermula sebaris dengan tajuk di atasnya.
final _flush = TextButton.styleFrom(
    padding: EdgeInsets.zero, alignment: AlignmentDirectional.centerStart);

/// Ruang dalam butang yang bukan teks: jarak tepi 24 × 2, ikon 20 dan jurang 8.
const _choiceChrome = 76.0;

double _widestWord(BuildContext context, String text) {
  final painter = TextPainter(
    text: TextSpan(
        text: text,
        style: Theme.of(context)
            .outlinedButtonTheme
            .style
            ?.textStyle
            ?.resolve(const {})),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.minIntrinsicWidth;
  painter.dispose();
  return width;
}

class _PlaceVouchPanelState extends ConsumerState<PlaceVouchPanel> {
  bool _busy = false;
  String? _message;

  /// Jawapan terakhir pelayan, dipaparkan tanpa bacaan semula. Terikat pada
  /// akaun yang menghantarnya.
  ({String uid, VouchSnapshot data})? _latest;

  Future<void> _send(PlaceVouch? vouch) async {
    final repo = ref.read(placeVouchRepositoryProvider);
    final uid = ref.read(currentUidProvider);
    if (_busy || repo == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final data = await repo.set(uid, widget.canonicalId, vouch);
      if (!mounted) return;
      ref
          .read(badgeNudgesProvider)
          .add(const {BadgeSource.own, BadgeSource.reviews});
      setState(() {
        _latest = (uid: uid, data: data);
        _message = switch (data.mine?.recommend) {
          true => 'vouchThanksUp',
          false => 'vouchThanksDown',
          null => 'vouchRemoved',
        };
      });
    } catch (_) {
      if (mounted) setState(() => _message = 'vouchFailed');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _summary(AppLocalizations l, VouchStats s) {
    if (s.total == 0) return l.t('vouchNone');
    final counts = l
        .t('vouchCounts')
        .replaceAll('{up}', '${s.up}')
        .replaceAll('{down}', '${s.down}');
    final percent = s.percent;
    return percent == null ? counts : '$percent% · $counts';
  }

  @override
  Widget build(BuildContext context) {
    final uid = ref.watch(currentUidProvider);
    if (uid.isEmpty || ref.watch(placeVouchRepositoryProvider) == null) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final read = ref.watch(placeVouchProvider(widget.canonicalId));
    final data = _latest?.uid == uid ? _latest!.data : read.valueOrNull;
    final mine = data?.mine;
    final enabled = !_busy && data != null;

    Widget choice(bool recommend, IconData icon, String key) {
      final selected = mine?.recommend == recommend;
      final child = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(l.t(key), textAlign: TextAlign.center)),
        ],
      );
      final onPressed = !enabled || selected
          ? null
          : () => unawaited(_send(PlaceVouch(recommend: recommend)));
      return Semantics(
        selected: selected,
        child: selected
            ? FilledButton(
                key: Key('vouch-${recommend ? 'up' : 'down'}'),
                style: FilledButton.styleFrom(
                  disabledBackgroundColor: theme.colorScheme.primary,
                  disabledForegroundColor: theme.colorScheme.onPrimary,
                ),
                onPressed: null,
                child: child,
              )
            : OutlinedButton(
                key: Key('vouch-${recommend ? 'up' : 'down'}'),
                onPressed: onPressed,
                child: child,
              ),
      );
    }

    return Column(
      key: const Key('place-vouch-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l.t('vouchTitle'), style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          data != null
              ? _summary(l, data.stats)
              : l.t(read.hasError ? 'vouchLoadFailed' : 'vouchLoading'),
          key: const Key('vouch-summary'),
          style: theme.textTheme.bodyMedium
              ?.copyWith(color: context.mm.onCardMuted),
        ),
        if (data == null && read.hasError)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              style: _flush,
              onPressed: () =>
                  ref.invalidate(placeVouchProvider(widget.canonicalId)),
              child: Text(l.t('retry')),
            ),
          ),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, box) {
          final up = choice(true, Icons.thumb_up_alt_outlined, 'vouchUp'),
              down = choice(false, Icons.thumb_down_alt_outlined, 'vouchDown');
          // Bersebelahan jika setiap perkataan muat; jika tidak, bersusun.
          final half = (box.maxWidth - 8) / 2 - _choiceChrome;
          final fits = [l.t('vouchUp'), l.t('vouchDown')]
              .every((text) => _widestWord(context, text) <= half);
          return fits
              ? Row(children: [
                  Expanded(child: up),
                  const SizedBox(width: 8),
                  Expanded(child: down),
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [up, const SizedBox(height: 8), down],
                );
        }),
        if (mine?.recommend == true) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(key: tag, value: key) in _tagKeys.entries)
                FilterChip(
                  key: Key('vouch-tag-${tag.wire}'),
                  label: Text(l.t(key)),
                  selected: mine!.tags.contains(tag),
                  onSelected: enabled
                      ? (on) => unawaited(_send(PlaceVouch(
                            recommend: true,
                            tags: on
                                ? {...mine.tags, tag}
                                : mine.tags.difference({tag}),
                          )))
                      : null,
                ),
            ],
          ),
        ],
        if (mine != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const Key('vouch-remove'),
              style: _flush,
              onPressed: enabled ? () => unawaited(_send(null)) : null,
              child: Text(l.t('vouchRemove')),
            ),
          ),
        if (_message case final key?)
          Semantics(liveRegion: true, child: Text(l.t(key))),
      ],
    );
  }
}
