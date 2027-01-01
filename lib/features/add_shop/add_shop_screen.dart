import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/shop_hours.dart';
import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../paywall/coupon_admin_screen.dart';
import '../reviews/shop_reviews.dart';
import '../reviews/waiting_reviews_screen.dart';
import '../shop_facts/nearby_gaps_screen.dart';
import '../shop_hours/shop_hours_form.dart';
import '../shop_hours/shop_hours_panel.dart';
import '../social/own/reported_threads_screen.dart';
import 'add_shop_providers.dart';
import 'review_shops_screen.dart';
import 'shop_pin_map.dart';

/// Tambah kedai yang belum ada dalam app. Ia dipaparkan hanya selepas
/// pentadbir meluluskannya.
class AddShopScreen extends ConsumerStatefulWidget {
  const AddShopScreen({super.key, this.start});

  /// Tempat yang sedang dilihat di peta; null untuk bermula di lokasi telefon.
  final ShopPin? start;

  @override
  ConsumerState<AddShopScreen> createState() => _AddShopScreenState();
}

class _AddShopScreenState extends ConsumerState<AddShopScreen> {
  final _name = TextEditingController(), _address = TextEditingController();
  ShopPin? _pin;
  String? _kind;
  List<List<OpenSpan>?>? _days;
  bool _busy = false;
  ShopProblem? _problem;
  ShopSent? _sent;

  /// Bertambah selepas setiap hantaran, supaya peta bermula semula.
  int _round = 0;

  bool get _complete =>
      _pin != null && _kind != null && _name.text.trim().length >= 2;

  Future<void> _pickHours() async {
    final days = await showModalBottomSheet<List<List<OpenSpan>?>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => ShopHoursForm(
        placeId: null,
        placeName: _name.text.trim(),
        current: _days == null
            ? null
            : ShopHours(
                days: _days!,
                origin: HoursOrigin.community,
                answers: 0,
              ),
      ),
    );
    if (days != null && mounted) setState(() => _days = days);
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _problem = null;
      _sent = null;
    });
    try {
      final sent = await ref.read(shopSubmissionRepositoryProvider).submit(
            name: _name.text.trim(),
            category: _kind!,
            at: _pin!,
            address: _address.text.trim(),
            days: _days,
          );
      if (!mounted) return;
      setState(() => _sent = sent);
      if (sent.existing == null) ref.invalidate(myShopsProvider);
    } on ShopException catch (e) {
      if (mounted) setState(() => _problem = e.problem);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _another() => setState(() {
        _name.clear();
        _address.clear();
        _pin = _kind = _days = _sent = _problem = null;
        _round++;
      });

  Future<void> _review() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const ReviewShopsScreen()),
    );
    if (mounted) ref.invalidate(myShopsProvider);
  }

  Widget _adminCard(String key, IconData icon, String title, Widget screen) =>
      Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: ListTile(
          key: Key(key),
          leading: Icon(icon),
          title: Text(title),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => unawaited(
            Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => screen)),
          ),
        ),
      );

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Kekalkan klien sepanjang skrin terbuka.
    ref.watch(shopSubmissionRepositoryProvider);
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final guest = ref.watch(currentUidProvider).isEmpty;
    final mine = ref.watch(myShopsProvider).valueOrNull;
    final done = _sent != null && _sent!.existing == null;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.t('addShopTitle')),
        actions: [
          if (!guest)
            IconButton(
              key: const Key('add-shop-mine'),
              tooltip: l.t('addShopMine'),
              icon: const Icon(Icons.history),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                showDragHandle: true,
                builder: (_) => const _MyShopsSheet(),
              ),
            ),
        ],
      ),
      body: !ref.watch(ownDataSettingsProvider).configured
          ? Center(child: Text(l.t('ownMapUnavailable')))
          // Bukan ListView: peta yang ditatal keluar tidak boleh dibuang bersama
          // pin yang sudah dipilih.
          : SingleChildScrollView(
              key: const Key('add-shop-list'),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (mine != null && mine.admin)
                    Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      child: ListTile(
                        key: const Key('add-shop-review'),
                        leading: const Icon(Icons.fact_check_outlined),
                        title: Text(
                          mine.pending == 0
                              ? l.t('reviewShopsEmpty')
                              : l
                                  .t('reviewShopsWaiting')
                                  .replaceAll('{n}', '${mine.pending}'),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => unawaited(_review()),
                      ),
                    ),
                  if (mine != null && mine.admin)
                    if (ref.watch(waitingReviewsProvider).valueOrNull
                        case final waiting? when waiting.isNotEmpty)
                      Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        child: ListTile(
                          key: const Key('add-shop-waiting-reviews'),
                          leading: const Icon(Icons.rate_review_outlined),
                          title: Text(
                            l
                                .t('shopReviewQueue')
                                .replaceAll('{n}', '${waiting.length}'),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => unawaited(
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const WaitingReviewsScreen(),
                              ),
                            ),
                          ),
                        ),
                      ),
                  if (mine != null && mine.admin) ...[
                    if (ref.watch(reportedThreadsProvider).valueOrNull
                        case final reported? when reported.isNotEmpty)
                      _adminCard(
                        'add-shop-reported',
                        Icons.flag_outlined,
                        l
                            .t('threadsReportedCount')
                            .replaceAll('{n}', '${reported.length}'),
                        const ReportedThreadsScreen(),
                      ),
                    _adminCard(
                      'add-shop-coupons',
                      Icons.confirmation_number_outlined,
                      l.t('couponAdminTitle'),
                      const CouponAdminScreen(),
                    ),
                  ],
                  if (!guest)
                    Card(
                      margin: const EdgeInsets.only(bottom: 16),
                      child: ListTile(
                        key: const Key('add-shop-gaps'),
                        leading: const Icon(Icons.playlist_add_check),
                        title: Text(l.t('gapsTitle')),
                        subtitle: Text(l.t('gapsCard')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => unawaited(
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const NearbyGapsScreen(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (done) ..._thanks(l, theme) else ..._form(l, theme, guest),
                ],
              ),
            ),
    );
  }

  List<Widget> _thanks(AppLocalizations l, ThemeData theme) => [
        const SizedBox(height: 48),
        Icon(Icons.check_circle, size: 72, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            l.t(_sent!.live ? 'addShopLive' : 'addShopSent'),
            key: const Key('add-shop-sent'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('add-shop-another'),
          onPressed: _another,
          icon: const Icon(Icons.add),
          label: Text(l.t('addShopAnother')),
        ),
        TextButton(
          key: const Key('add-shop-done'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l.t('addShopDone')),
        ),
      ];

  List<Widget> _form(AppLocalizations l, ThemeData theme, bool guest) {
    final heading = theme.textTheme.titleMedium;
    final message = switch ((_problem, _sent?.existing)) {
      (ShopProblem.signIn, _) => l.t('addShopErrSignIn'),
      (ShopProblem.blocked, _) => l.t('addShopErrBlocked'),
      (ShopProblem.invalid, _) => l.t('addShopErrInvalid'),
      (ShopProblem.limit, _) => l.t('addShopErrLimit'),
      (_?, _) => l.t('addShopErrTryAgain'),
      (null, final name?) => l
          .t('addShopExists')
          .replaceAll('{m}', '${_sent!.metres}')
          .replaceAll('{name}', name),
      _ => guest ? l.t('addShopErrSignIn') : null,
    };
    return [
      Text(l.t('addShopIntro')),
      const SizedBox(height: 20),
      Text(l.t('addShopWhere'), style: heading),
      const SizedBox(height: 8),
      ShopPinMap(
        key: ValueKey('add-shop-map-$_round'),
        // Kedai seterusnya bermula di lokasi telefon semula.
        start: _round == 0 ? widget.start : null,
        onChanged: (pin) => setState(() => _pin = pin),
      ),
      const SizedBox(height: 24),
      Text(l.t('addShopWhat'), style: heading),
      const SizedBox(height: 8),
      TextField(
        key: const Key('add-shop-name'),
        controller: _name,
        maxLength: 120,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        decoration: InputDecoration(
          labelText: l.t('addShopName'),
          counterText: '',
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: 12),
      Text(l.t('addShopKind'), style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          for (final kind in shopKinds)
            ChoiceChip(
              key: ValueKey('add-shop-kind-$kind'),
              label: Text(kind),
              selected: _kind == kind,
              onSelected: (_) => setState(() => _kind = kind),
            ),
        ],
      ),
      const SizedBox(height: 24),
      Text(l.t('addShopMore'), style: heading),
      const SizedBox(height: 8),
      TextField(
        key: const Key('add-shop-address'),
        controller: _address,
        maxLength: 300,
        minLines: 1,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: l.t('addShopAddress'),
          hintText: l.t('addShopAddressHint'),
          counterText: '',
        ),
      ),
      if (_days case final days?) ...[
        const SizedBox(height: 8),
        for (final (i, day) in days.indexed)
          if (day != null) ShopHoursDayRow(day: i, value: day),
      ],
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const Key('add-shop-hours'),
          style: TextButton.styleFrom(
              padding: const EdgeInsetsDirectional.only(end: 12)),
          onPressed: _busy ? null : () => unawaited(_pickHours()),
          icon: Icon(_days == null ? Icons.schedule : Icons.edit_outlined),
          label: Text(l.t(_days == null ? 'hoursAdd' : 'hoursFix')),
        ),
      ),
      const SizedBox(height: 8),
      Text(l.t('addShopConsent'), style: theme.textTheme.bodySmall),
      if (message != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(
              message,
              key: const Key('add-shop-problem'),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        )
      else if (!_complete)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(l.t('addShopNeed'), key: const Key('add-shop-need')),
        ),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const Key('add-shop-send'),
        onPressed:
            _busy || guest || !_complete ? null : () => unawaited(_send()),
        icon: _busy
            ? const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.send),
        label: Text(l.t('addShopSend')),
      ),
    ];
  }
}

class _MyShopsSheet extends ConsumerWidget {
  const _MyShopsSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final read = ref.watch(myShopsProvider);
    final shops = read.valueOrNull?.shops ?? const <MyShop>[];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Text(l.t('addShopMine'), style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        if (read.isLoading)
          const LinearProgressIndicator()
        else if (read.hasError) ...[
          Text(l.t('addShopErrLoad')),
          TextButton(
            onPressed: () => ref.invalidate(myShopsProvider),
            child: Text(l.t('retry')),
          ),
        ] else if (shops.isEmpty)
          Text(l.t('addShopMineEmpty')),
        for (final s in shops)
          ListTile(
            key: ValueKey('my-shop-${s.id}'),
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              switch (s.status) {
                SubmissionStatus.pending => Icons.hourglass_top,
                SubmissionStatus.approved => Icons.check_circle_outline,
                SubmissionStatus.rejected => Icons.info_outline,
              },
              color: s.status == SubmissionStatus.approved
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            title: Text(s.name),
            subtitle: Text(
              [
                '${s.category} · ${s.area}',
                l.t(switch (s.status) {
                  SubmissionStatus.pending => 'addShopPending',
                  SubmissionStatus.approved => 'addShopApproved',
                  SubmissionStatus.rejected => 'addShopRejected',
                }),
                if (s.reason case final reason?) l.t(rejectReasonKey(reason)),
              ].join('\n'),
            ),
          ),
      ],
    );
  }
}
