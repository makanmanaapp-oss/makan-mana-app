import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/own_data_place.dart';
import '../../core/providers.dart';
import '../../core/saved_places/saved_places.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../explore/own_data/own_data_map_view.dart';
import 'save_outlet_button.dart';
import 'saved_places_providers.dart';

/// "Kedai Disimpan": the account's private saved outlets and pasted links.
/// Reachable only from own-data Explore, so it follows the same rollout flag.
class SavedPlacesScreen extends ConsumerWidget {
  const SavedPlacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final settings = ref.watch(ownDataSettingsProvider);
    final signedIn = ref.watch(currentUidProvider).isNotEmpty &&
        ref.watch(savedPlacesStoreProvider) != null;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.t('savedTitle')),
          bottom: TabBar(
            tabs: [
              Tab(
                  key: const Key('saved-tab-outlets'),
                  text: l.t('savedTabOutlets')),
              Tab(
                  key: const Key('saved-tab-links'),
                  text: l.t('savedTabLinks')),
            ],
          ),
        ),
        body: !settings.enabled || !settings.configured
            ? Center(child: Text(l.t('ownMapNotReady')))
            : !signedIn
                ? Center(child: Text(l.t('savedSignIn')))
                : const TabBarView(children: [_OutletsTab(), _LinksTab()]),
      ),
    );
  }
}

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));

String _failureKey(SavedPlacesError e) => switch (e.failure) {
      SavedPlacesFailure.notSignedIn => 'savedSignIn',
      SavedPlacesFailure.withdrawn => 'savedMatchWithdrawn',
      SavedPlacesFailure.invalidLink => 'savedLinkInvalid',
      SavedPlacesFailure.failed => 'savedError',
    };

/// Captures the messenger BEFORE the write: removing a record removes its
/// tile from the live list, often before the write future even completes.
Future<void> _act(
  BuildContext context,
  Future<void> Function() write,
  String doneKey,
) async {
  final show = _messenger(context);
  try {
    await write();
    show(doneKey);
  } on SavedPlacesError catch (e) {
    show(_failureKey(e));
  }
}

void Function(String key) _messenger(BuildContext context) {
  final l = AppLocalizations.of(context),
      messenger = ScaffoldMessenger.maybeOf(context);
  return (key) => messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(l.t(key))));
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(text, textAlign: TextAlign.center),
        ),
      );
}

class _OutletsTab extends ConsumerWidget {
  const _OutletsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    return ref.watch(savedOutletsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => _Message(l.t('savedLoadError')),
          data: (outlets) => outlets.isEmpty
              ? _Message(l.t('savedEmptyOutlets'))
              : ListView(
                  key: const Key('saved-outlets-list'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text(
                        l.t('savedPrivate'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    for (final o in outlets) _SavedOutletTile(outlet: o),
                  ],
                ),
        );
  }
}

class _SavedOutletTile extends ConsumerWidget {
  const _SavedOutletTile({required this.outlet});
  final SavedOutlet outlet;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final detail = ref.watch(savedOutletDetailProvider(outlet.canonicalId));
    final place = detail.valueOrNull;
    final withdrawn = detail.hasValue && place == null;
    return ListTile(
      key: ValueKey('saved-outlet-${outlet.canonicalId}'),
      leading: Icon(withdrawn ? Icons.block : Icons.bookmark),
      title: Text(place?.name ?? outlet.name),
      subtitle: detail.when(
        loading: () => Text(l.t('ownMapLoading')),
        error: (_, __) => Text(l.t('ownMapUnavailable')),
        data: (p) => p == null
            ? Text(
                l.t('ownMapWithdrawn'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              )
            : Text(
                [
                  if (p.branch != null) p.branch!,
                  if (p.address != null) p.address!,
                  if (p.businessStatus == 'temporarily_closed')
                    l.t('ownMapClosed'),
                ].join('\n'),
              ),
      ),
      trailing: IconButton(
        key: ValueKey('saved-remove-${outlet.canonicalId}'),
        tooltip: l.t('savedRemove'),
        icon: const Icon(Icons.bookmark_remove_outlined),
        onPressed: () => _act(
          context,
          () => ref
              .read(savedPlacesActionsProvider)
              .removeOutlet(outlet.canonicalId),
          'savedDoneRemoved',
        ),
      ),
      onTap: place == null
          ? null
          : () => showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                isScrollControlled: true,
                builder: (_) => _SavedOutletSheet(place: place),
              ),
    );
  }
}

class _SavedOutletSheet extends StatelessWidget {
  const _SavedOutletSheet({required this.place});
  final OwnDataPlace place;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l.t('ownMapDetail'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(place.name, style: Theme.of(context).textTheme.headlineSmall),
            if (place.branch != null) Text(place.branch!),
            if (place.address != null) Text(place.address!),
            if (place.category != null) Text(place.category!),
            if (place.businessStatus == 'temporarily_closed')
              Text(l.t('ownMapClosed')),
            const SizedBox(height: 12),
            Text(l.t('ownMapHours')),
            const SizedBox(height: 12),
            SaveOutletButton(place: place),
          ],
        ),
      ),
    );
  }
}

class _LinksTab extends ConsumerWidget {
  const _LinksTab();

  Future<void> _paste(BuildContext context, WidgetRef ref) async {
    final normalized = await showDialog<String>(
      context: context,
      builder: (_) => const _PasteLinkDialog(),
    );
    if (normalized == null || !context.mounted) return;
    final show = _messenger(context);
    try {
      final outcome =
          await ref.read(savedPlacesActionsProvider).saveLink(normalized);
      show(outcome == SaveOutcome.saved ? 'savedLinkDone' : 'savedLinkAlready');
    } on SavedPlacesError catch (e) {
      show(_failureKey(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final links = ref.watch(savedLinksProvider);
    return ListView(
      key: const Key('saved-links-list'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: FilledButton.icon(
            key: const Key('saved-paste-link'),
            onPressed: () => unawaited(_paste(context, ref)),
            icon: const Icon(Icons.add_link),
            label: Text(l.t('savedPasteLink')),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Text(
            l.t('savedLinkNote'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        ...links.when(
          loading: () => [
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (_, __) => [_Message(l.t('savedLoadError'))],
          data: (list) => list.isEmpty
              ? [_Message(l.t('savedEmptyLinks'))]
              : [for (final link in list) _SavedLinkCard(link: link)],
        ),
      ],
    );
  }
}

class _PasteLinkDialog extends StatefulWidget {
  const _PasteLinkDialog();
  @override
  State<_PasteLinkDialog> createState() => _PasteLinkDialogState();
}

class _PasteLinkDialogState extends State<_PasteLinkDialog> {
  final _text = TextEditingController();
  bool _invalid = false;

  void _submit() {
    final normalized = PastedLink.normalize(_text.text);
    if (normalized == null) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(normalized);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.t('savedPasteLink')),
      content: TextField(
        key: const Key('saved-link-field'),
        controller: _text,
        autofocus: true,
        minLines: 1,
        maxLines: 4,
        keyboardType: TextInputType.url,
        onChanged: (_) {
          if (_invalid) setState(() => _invalid = false);
        },
        decoration: InputDecoration(
          labelText: l.t('savedLinkField'),
          errorText: _invalid ? l.t('savedLinkInvalid') : null,
          errorMaxLines: 3,
          suffixIcon: IconButton(
            tooltip: l.t('savedLinkPaste'),
            icon: const Icon(Icons.content_paste),
            onPressed: () async {
              // Read only on this explicit tap; never in the background.
              final data = await Clipboard.getData(Clipboard.kTextPlain);
              final text = data?.text;
              if (text != null && mounted) {
                setState(() {
                  _text.text = text;
                  _invalid = false;
                });
              }
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.t('savedMatchCancel')),
        ),
        FilledButton(
          key: const Key('saved-link-save'),
          onPressed: _submit,
          child: Text(l.t('savedLinkSave')),
        ),
      ],
    );
  }
}

class _SavedLinkCard extends ConsumerWidget {
  const _SavedLinkCard({required this.link});
  final SavedLink link;

  Future<void> _match(BuildContext context) async {
    final show = _messenger(context);
    final matched = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => SavedLinkMatchScreen(link: link)),
    );
    if (matched == true) show('savedMatchDone');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final actions = ref.read(savedPlacesActionsProvider);
    final matchedId = link.matchedCanonicalId;
    final matchedDetail = matchedId == null
        ? null
        : ref.watch(savedOutletDetailProvider(matchedId));
    final scheme = Theme.of(context).colorScheme;
    return Card(
      key: ValueKey('saved-link-${link.id}'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(link.matched ? Icons.storefront : Icons.link),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    link.host,
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(link.url, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 8),
            Chip(
              key: ValueKey(
                link.matched
                    ? 'saved-link-status-matched-${link.id}'
                    : 'saved-link-status-saved-${link.id}',
              ),
              backgroundColor: link.matched
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHighest,
              label: Text(
                link.matched
                    ? l.t('savedLinkStatusMatched')
                    : l.t('savedLinkStatusSaved'),
              ),
            ),
            if (link.matched) ...[
              Text(
                [
                  link.matchedName!,
                  if (link.matchedBranch != null) link.matchedBranch!
                ].join(' · '),
              ),
              if (matchedDetail != null &&
                  matchedDetail.hasValue &&
                  matchedDetail.valueOrNull == null)
                Text(
                  l.t('ownMapWithdrawn'),
                  style: TextStyle(color: scheme.error),
                ),
            ],
            OverflowBar(
              alignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: ValueKey('saved-link-match-${link.id}'),
                  onPressed: () => unawaited(_match(context)),
                  child: Text(
                    l.t(link.matched ? 'savedLinkRematch' : 'savedLinkMatch'),
                  ),
                ),
                if (link.matched)
                  TextButton(
                    key: ValueKey('saved-link-unmatch-${link.id}'),
                    onPressed: () => _act(
                      context,
                      () => actions.unmatchLink(link.id),
                      'savedUnmatchDone',
                    ),
                    child: Text(l.t('savedLinkUnmatch')),
                  ),
                TextButton(
                  key: ValueKey('saved-link-remove-${link.id}'),
                  onPressed: () => _act(
                    context,
                    () => actions.removeLink(link.id),
                    'savedLinkRemoved',
                  ),
                  child: Text(l.t('savedLinkRemove')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Manual match: search published outlets (same public area search as Explore)
/// and confirm one. Pops `true` once the match is stored.
class SavedLinkMatchScreen extends ConsumerStatefulWidget {
  const SavedLinkMatchScreen({super.key, required this.link});
  final SavedLink link;
  @override
  ConsumerState<SavedLinkMatchScreen> createState() =>
      _SavedLinkMatchScreenState();
}

class _SavedLinkMatchScreenState extends ConsumerState<SavedLinkMatchScreen> {
  final _term = TextEditingController();
  late final OwnDataBounds _area;
  late final bool _defaultArea;
  List<OwnDataPlace> _results = const [];
  bool _loading = false, _searched = false, _more = false, _failed = false;
  bool _busy = false;
  int _query = 0;

  @override
  void initState() {
    super.initState();
    // The last Explore viewport, if Explore is alive and had a searchable
    // area; otherwise the same Kuala Lumpur default Explore uses in list mode.
    final viewport = ref.read(ownDataMapControllerProvider).viewport;
    final known = viewport != null && viewport.searchable;
    _area = known ? viewport : ownDataDefaultArea;
    _defaultArea = !known;
  }

  @override
  void dispose() {
    _query++;
    _term.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final term = _term.text.trim();
    final filters = OwnDataAreaFilters(term: term);
    if (term.isEmpty || !filters.validTerm || _loading) return;
    FocusScope.of(context).unfocus();
    final token = ++_query;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await ref
          .read(ownDataRepositoryProvider)
          .area(_area, filters: filters, limit: 50);
      if (!mounted || token != _query) return;
      setState(() {
        _results = page.places;
        _more = page.nextCursor != null;
        _searched = true;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || token != _query) return;
      setState(() {
        _results = const [];
        _more = false;
        _searched = true;
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _confirm(OwnDataPlace place) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.t('savedMatchConfirmTitle')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.t('savedMatchConfirmBody')),
            const SizedBox(height: 8),
            Text(place.name, style: Theme.of(ctx).textTheme.titleMedium),
            if (place.branch != null) Text(place.branch!),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.t('savedMatchCancel')),
          ),
          FilledButton(
            key: const Key('saved-match-confirm'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l.t('savedMatchConfirm')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(savedPlacesActionsProvider)
          .matchLink(widget.link.id, place.canonicalId);
      if (mounted) Navigator.of(context).pop(true);
    } on SavedPlacesError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e.failure == SavedPlacesFailure.withdrawn) {
          _results = [
            for (final p in _results)
              if (p.canonicalId != place.canonicalId) p,
          ];
        }
      });
      _snack(context, l.t(_failureKey(e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    ref.watch(ownDataRepositoryProvider); // Keep the HTTP client open here.
    final term = _term.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(l.t('savedMatchTitle'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.link.url,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Text(l.t(_defaultArea ? 'savedMatchAreaDefault' : 'savedMatchArea')),
          const SizedBox(height: 8),
          TextField(
            key: const Key('saved-match-term'),
            controller: _term,
            maxLength: OwnDataAreaFilters.maxTermLength,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => unawaited(_search()),
            decoration: InputDecoration(
              labelText: l.t('ownMapSearchTerm'),
              counterText: '',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const Key('saved-match-search'),
            onPressed: term.isEmpty || _loading || _busy
                ? null
                : () => unawaited(_search()),
            icon: const Icon(Icons.search),
            label: Text(l.t('savedMatchSearch')),
          ),
          const SizedBox(height: 8),
          if (_loading || _busy) const LinearProgressIndicator(),
          if (_failed)
            Text(l.t('ownMapUnavailable'))
          else if (_searched && !_loading && _results.isEmpty)
            Text(l.t('ownMapNoMatches')),
          for (final p in _results)
            ListTile(
              key: ValueKey('saved-match-${p.canonicalId}'),
              leading: const Icon(Icons.place_outlined),
              title: Text(p.name),
              subtitle: Text(
                [
                  if (p.branch != null) p.branch!,
                  if (p.address != null) p.address!,
                ].join('\n'),
              ),
              enabled: !_busy,
              onTap: () => unawaited(_confirm(p)),
            ),
          if (_more) Text(l.t('savedMatchMore')),
        ],
      ),
    );
  }
}
