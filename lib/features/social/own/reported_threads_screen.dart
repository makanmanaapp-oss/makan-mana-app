import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/localization/app_localizations.dart';
import '../../../app/theme.dart';
import '../social_providers.dart';
import 'own_threads.dart';

/// Siaran, komen dan orang yang dilaporkan; kosong jika bukan pentadbir.
final reportedThreadsProvider =
    FutureProvider.autoDispose<List<ReportedThread>>((ref) async =>
        await ref.watch(ownThreadsProvider)?.reported() ?? const []);

/// Pelayan yang menentukan siapa pentadbir; skrin ini tidak memberi kuasa.
class ReportedThreadsScreen extends ConsumerStatefulWidget {
  const ReportedThreadsScreen({super.key});
  @override
  ConsumerState<ReportedThreadsScreen> createState() => _ReportedState();
}

class _ReportedState extends ConsumerState<ReportedThreadsScreen> {
  final _busy = <String>{};

  Future<void> _decide(ReportedThread item, {required bool show}) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(item.id));
    try {
      await ref.read(ownThreadsProvider)?.decide(item, show: show);
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l.t('reviewShopsErr'))));
    }
    if (!mounted) return;
    ref.invalidate(reportedThreadsProvider);
    setState(() => _busy.remove(item.id));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final read = ref.watch(reportedThreadsProvider);
    final items = read.valueOrNull ?? const <ReportedThread>[];
    return Scaffold(
      appBar: AppBar(title: Text(l.t('threadsReported'))),
      body: RefreshIndicator(
        onRefresh: () => ref
            .refresh(reportedThreadsProvider.future)
            .then((_) {}, onError: (_) {}),
        child: ListView(
          key: const Key('reported-threads'),
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (read.isLoading) const LinearProgressIndicator(),
            if (read.hasError && !read.isLoading) ...[
              Text(l.t('threadsReportedFailed')),
              TextButton(
                onPressed: () => ref.invalidate(reportedThreadsProvider),
                child: Text(l.t('retry')),
              ),
            ] else if (items.isEmpty && !read.isLoading)
              Text(
                l.t('threadsReportedNone'),
                style: theme.textTheme.titleMedium,
              ),
            for (final item in items) _card(l, theme, item),
          ],
        ),
      ),
    );
  }

  Widget _card(AppLocalizations l, ThemeData theme, ReportedThread item) {
    final busy = _busy.contains(item.id), muted = context.mm.onCardMuted;
    final person = item.kind == 'person';
    final hide = OutlinedButton(
      key: ValueKey('reported-hide-${item.id}'),
      onPressed: busy ? null : () => unawaited(_decide(item, show: false)),
      child: Text(
        l.t(person ? 'threadsReportedHideAll' : 'threadsReportedHide'),
        textAlign: TextAlign.center,
      ),
    );
    final keep = FilledButton(
      key: ValueKey('reported-show-${item.id}'),
      style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
      onPressed: busy ? null : () => unawaited(_decide(item, show: true)),
      child: Text(l.t('threadsReportedKeep'), textAlign: TextAlign.center),
    );
    return Card(
      key: ValueKey('reported-${item.id}'),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l
                  .t(switch (item.kind) {
                    'post' => 'threadsReportedPost',
                    'comment' => 'threadsReportedComment',
                    'group' => 'threadsReportedGroup',
                    _ => 'threadsReportedPerson',
                  })
                  .replaceAll('{name}', item.author),
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            if (item.text.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(item.text),
            ],
            if (item.photos.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 96,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: item.photos.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, i) => ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: CachedNetworkImage(
                      imageUrl: item.photos[i],
                      width: 96,
                      height: 96,
                      memCacheWidth: 288,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) =>
                          const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Text(
              [
                l
                    .t('shopReviewQueueReports')
                    .replaceAll('{n}', '${item.reports}'),
                if (item.hidden) l.t('threadsReportedHidden'),
                ...item.reasons,
              ].join(' · '),
              style: theme.textTheme.bodySmall?.copyWith(color: muted),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () => unawaited(
                  context.push(
                    switch (item.kind) {
                      'person' => '/u/${item.id}',
                      'group' => '/groups/${item.id}',
                      _ => '/social/post/${Uri.encodeComponent(item.postId)}',
                    },
                  ),
                ),
                child: Text(l.t('threadsReportedOpen')),
              ),
            ),
            if (person) ...[
              hide,
              const SizedBox(height: 8),
              keep,
            ] else
              Row(
                children: [
                  Expanded(child: hide),
                  const SizedBox(width: 12),
                  Expanded(child: keep),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
