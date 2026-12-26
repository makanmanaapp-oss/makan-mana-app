import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/own_data_place.dart';
import '../../core/own_data/shop_submission.dart';
import '../shop_hours/shop_hours_panel.dart';
import 'add_shop_providers.dart';
import 'shop_pin_map.dart';

String rejectReasonKey(RejectReason reason) => switch (reason) {
      RejectReason.exists => 'addShopReasonExists',
      RejectReason.notFound => 'addShopReasonNotFound',
      RejectReason.wrong => 'addShopReasonWrong',
    };

/// Luluskan atau tolak kedai yang dihantar pengguna. Pelayan yang menentukan
/// siapa pentadbir; skrin ini tidak memberi apa-apa kuasa.
class ReviewShopsScreen extends ConsumerStatefulWidget {
  const ReviewShopsScreen({super.key});
  @override
  ConsumerState<ReviewShopsScreen> createState() => _ReviewShopsScreenState();
}

class _ReviewShopsScreenState extends ConsumerState<ReviewShopsScreen> {
  List<PendingShop> _shops = const [];
  int _pending = 0;
  bool _loading = true, _failed = false;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(Future.microtask(_load));
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await ref.read(shopSubmissionRepositoryProvider).queue();
      if (!mounted) return;
      setState(() {
        _shops = page.shops;
        _pending = page.pending;
      });
    } on ShopException {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _decide(PendingShop shop, RejectReason? reject) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(shopSubmissionRepositoryProvider);
    setState(() => _busy.add(shop.id));
    try {
      await (reject == null
          ? repo.approve(shop.id)
          : repo.reject(shop.id, reject));
    } on ShopException catch (e) {
      if (!mounted) return;
      setState(() => _busy.remove(shop.id));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(l.t(e.problem == ShopProblem.exists
              ? 'reviewShopsErrExists'
              : 'reviewShopsErr')),
        ));
      // Orang lain sudah memutuskannya.
      if (e.problem == ShopProblem.unavailable) await _load();
      return;
    }
    if (!mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(l
            .t(reject == null ? 'reviewShopsApproved' : 'reviewShopsRejected')
            .replaceAll('{name}', shop.name)),
        action: SnackBarAction(
          label: l.t('reviewShopsUndo'),
          onPressed: () => unawaited(_undo(shop, messenger, l)),
        ),
      ));
    setState(() {
      _busy.remove(shop.id);
      _shops = [
        for (final s in _shops)
          if (s.id != shop.id) s,
      ];
      _pending = _pending > 0 ? _pending - 1 : 0;
    });
    if (_shops.isEmpty && _pending > 0) await _load();
  }

  Future<void> _undo(
    PendingShop shop,
    ScaffoldMessengerState messenger,
    AppLocalizations l,
  ) async {
    if (!mounted) return;
    try {
      await ref.read(shopSubmissionRepositoryProvider).undo(shop.id);
    } on ShopException {
      messenger.showSnackBar(SnackBar(content: Text(l.t('reviewShopsErr'))));
    }
    await _load();
  }

  Future<void> _reject(PendingShop shop) async {
    final l = AppLocalizations.of(context);
    final reason = await showDialog<RejectReason>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(l.t('reviewShopsWhy')),
        children: [
          for (final r in RejectReason.values)
            SimpleDialogOption(
              key: ValueKey('review-reason-${r.code}'),
              onPressed: () => Navigator.of(dialog).pop(r),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l.t(rejectReasonKey(r))),
              ),
            ),
        ],
      ),
    );
    if (reason != null && mounted) await _decide(shop, reason);
  }

  void _map(PendingShop s) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        // Peta mesti menerima seretan, bukan helaian ini.
        enableDrag: false,
        builder: (_) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(s.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              ShopPinMap.show(
                OwnDataPlace(
                  publicationId: s.id,
                  canonicalId: 'baharu-${s.id}',
                  name: s.name,
                  latitude: s.at.latitude,
                  longitude: s.at.longitude,
                  businessStatus: 'active',
                  halalStatus: 'unknown',
                  publishedAt: DateTime.now(),
                  reviewed: false,
                ),
              ),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // Kekalkan klien sepanjang skrin terbuka.
    ref.watch(shopSubmissionRepositoryProvider);
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('reviewShopsTitle'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('review-list'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (_loading) const LinearProgressIndicator(),
            if (_failed) ...[
              Text(l.t('addShopErrLoad')),
              TextButton(
                key: const Key('review-retry'),
                onPressed: () => unawaited(_load()),
                child: Text(l.t('retry')),
              ),
            ] else if (!_loading || _shops.isNotEmpty)
              Text(
                _shops.isEmpty
                    ? l.t('reviewShopsEmpty')
                    : l.t('reviewShopsWaiting').replaceAll('{n}', '$_pending'),
                key: const Key('review-count'),
                style: theme.textTheme.titleMedium,
              ),
            for (final s in _shops) _card(l, theme, s),
          ],
        ),
      ),
    );
  }

  Widget _card(AppLocalizations l, ThemeData theme, PendingShop s) {
    final busy = _busy.contains(s.id);
    return Card(
      key: ValueKey('review-${s.id}'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              s.name,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text('${s.category} · ${s.area}, ${s.state}'),
            if (s.address != null)
              Text(s.address!, style: theme.textTheme.bodySmall),
            for (final (i, day) in (s.days ?? const []).indexed)
              if (day != null) ShopHoursDayRow(day: i, value: day),
            const SizedBox(height: 6),
            Text(
              s.near.isEmpty
                  ? l.t('reviewShopsNearNone')
                  : l.t('reviewShopsNear').replaceAll(
                      '{names}',
                      [for (final n in s.near) '${n.name} (${n.metres} m)']
                          .join(', ')),
              style: theme.textTheme.bodySmall,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: ValueKey('review-map-${s.id}'),
                onPressed: () => _map(s),
                icon: const Icon(Icons.map_outlined),
                label: Text(l.t('reviewShopsMap')),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: ValueKey('review-reject-${s.id}'),
                    onPressed: busy ? null : () => unawaited(_reject(s)),
                    child: Text(
                      l.t('reviewShopsReject'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    key: ValueKey('review-approve-${s.id}'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 52),
                    ),
                    onPressed: busy ? null : () => unawaited(_decide(s, null)),
                    child: Text(
                      l.t('reviewShopsApprove'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
