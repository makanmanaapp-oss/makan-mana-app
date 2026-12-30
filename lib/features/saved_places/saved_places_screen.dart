import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/own_data_place.dart';
import '../../core/providers.dart';
import '../../core/saved_places/link_platform.dart';
import '../../core/saved_places/saved_places.dart';
import '../explore/own_data/own_data_map_providers.dart';
import '../explore/own_data/own_data_map_view.dart';
import '../explore/own_data/own_place_card.dart';
import 'link_platform_icon.dart';
import 'save_guide_screen.dart';
import 'saved_places_providers.dart';

/// "Kedai Disimpan": the account's private saved outlets and pasted links.
/// Links work on their own; outlets also need the own-data map to be set up.
class SavedPlacesScreen extends ConsumerWidget {
  const SavedPlacesScreen({super.key, this.sharedText});

  /// Text shared from another app; opens the link form already filled in.
  final String? sharedText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final settings = ref.watch(ownDataSettingsProvider);
    final signedIn = ref.watch(currentUidProvider).isNotEmpty &&
        ref.watch(savedPlacesStoreProvider) != null;
    return DefaultTabController(
      length: 2,
      initialIndex: sharedText == null ? 0 : 1,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.t('savedTitle')),
          actions: [
            IconButton(
              key: const Key('saved-guide'),
              tooltip: l.t('saveGuideOpen'),
              icon: const Icon(Icons.help_outline),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SaveGuideScreen(),
                ),
              ),
            ),
          ],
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
        body: !signedIn
            ? _Message(l.t('savedSignIn'))
            : TabBarView(
                children: [
                  settings.enabled && settings.configured
                      ? const _OutletsTab()
                      : _Message(l.t('ownMapNotReady')),
                  _LinksTab(sharedText: sharedText),
                ],
              ),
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
  const _Message(this.text, {this.retry});
  final String text;
  final VoidCallback? retry;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, textAlign: TextAlign.center),
              if (retry != null)
                TextButton(
                  onPressed: retry,
                  child: Text(AppLocalizations.of(context).t('retryAction')),
                ),
            ],
          ),
        ),
      );
}

class _OutletsTab extends ConsumerStatefulWidget {
  const _OutletsTab();
  @override
  ConsumerState<_OutletsTab> createState() => _OutletsTabState();
}

class _OutletsTabState extends ConsumerState<_OutletsTab> {
  bool _showVisited = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // Null when visits cannot be read: every saved place is then listed
    // without a status instead of guessing one.
    final visited = ref.watch(visitedPlacesStoreProvider) == null
        ? null
        : ref.watch(visitedOutletsProvider).valueOrNull;
    return ref.watch(savedOutletsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => _Message(l.t('savedLoadError'),
              retry: () => ref.invalidate(savedOutletsProvider)),
          data: (outlets) {
            if (outlets.isEmpty) return _Message(l.t('savedEmptyOutlets'));
            bool been(SavedOutlet o) => visited!.contains(o.canonicalId);
            final beenCount = visited == null ? 0 : outlets.where(been).length;
            final shown = visited == null
                ? outlets
                : [
                    for (final o in outlets)
                      if (been(o) == _showVisited) o,
                  ];
            return ListView(
              key: const Key('saved-outlets-list'),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    l.t('savedPrivate'),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (visited != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (value, key, count) in [
                          (false, 'savedWantToTry', outlets.length - beenCount),
                          (true, 'savedBeenThere', beenCount),
                        ])
                          ChoiceChip(
                            key: Key(
                                'saved-filter-${value ? 'visited' : 'want'}'),
                            label: _chipLabel('${l.t(key)} ($count)'),
                            selected: _showVisited == value,
                            onSelected: (_) =>
                                setState(() => _showVisited = value),
                          ),
                      ],
                    ),
                  ),
                if (shown.isEmpty)
                  _Message(
                    l.t(_showVisited ? 'savedEmptyVisited' : 'savedEmptyWant'),
                  ),
                for (final o in shown)
                  _SavedOutletTile(
                    key: ValueKey('tile-${o.canonicalId}'),
                    outlet: o,
                    visited: visited == null ? null : been(o),
                  ),
              ],
            );
          },
        );
  }
}

class _SavedOutletTile extends ConsumerWidget {
  const _SavedOutletTile({super.key, required this.outlet, this.visited});
  final SavedOutlet outlet;
  final bool? visited;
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
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (visited case final been?)
            IconButton(
              key: ValueKey('saved-visited-${outlet.canonicalId}'),
              tooltip: l.t(been ? 'savedMarkWant' : 'savedMarkVisited'),
              isSelected: been,
              icon: const Icon(Icons.check_circle_outline),
              selectedIcon: const Icon(Icons.check_circle),
              onPressed: () => _act(
                context,
                () => ref
                    .read(savedPlacesActionsProvider)
                    .setVisited(outlet, visited: !been),
                been ? 'savedMovedWant' : 'savedMovedVisited',
              ),
            ),
          IconButton(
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
        ],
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
            OwnPlaceDetailContent(place: place),
          ],
        ),
      ),
    );
  }
}

class _LinksTab extends ConsumerStatefulWidget {
  const _LinksTab({this.sharedText});
  final String? sharedText;
  @override
  ConsumerState<_LinksTab> createState() => _LinksTabState();
}

class _LinksTabState extends ConsumerState<_LinksTab>
    with AutomaticKeepAliveClientMixin {
  LinkPlatform? _platform;

  /// Kept alive so a shared link opens its form once, not on every tab visit.
  @override
  bool get wantKeepAlive => widget.sharedText != null;

  @override
  void initState() {
    super.initState();
    if (widget.sharedText case final text?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_paste(initial: text));
      });
    }
  }

  Future<void> _paste({String? initial}) async {
    final normalized = await showDialog<String>(
      context: context,
      builder: (_) => _PasteLinkDialog(initial: initial),
    );
    if (normalized == null || !mounted) return;
    final show = _messenger(context);
    try {
      final outcome =
          await ref.read(savedPlacesActionsProvider).saveLink(normalized);
      show(outcome == SaveOutcome.saved ? 'savedLinkDone' : 'savedLinkAlready');
    } on SavedPlacesError catch (e) {
      show(_failureKey(e));
    }
  }

  List<Widget> _list(AppLocalizations l, List<SavedLink> links) {
    if (links.isEmpty) return [_Message(l.t('savedEmptyLinks'))];
    final counts = <LinkPlatform, int>{};
    for (final link in links) {
      counts.update(LinkPlatform.fromHost(link.host), (n) => n + 1,
          ifAbsent: () => 1);
    }
    // A platform whose last link was removed falls back to "all".
    final selected = counts.containsKey(_platform) ? _platform : null;
    return [
      if (counts.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const Key('saved-platform-all'),
                label:
                    _chipLabel('${l.t('savedPlatformAll')} (${links.length})'),
                selected: selected == null,
                onSelected: (_) => setState(() => _platform = null),
              ),
              for (final p in LinkPlatform.values)
                if (counts[p] case final count?)
                  ChoiceChip(
                    key: Key('saved-platform-${p.name}'),
                    avatar: Icon(linkPlatformIcon(p), size: 18),
                    showCheckmark: false,
                    label: _chipLabel('${_platformName(l, p)} ($count)'),
                    selected: selected == p,
                    onSelected: (_) => setState(() => _platform = p),
                  ),
            ],
          ),
        ),
      for (final link in links)
        if (selected == null || LinkPlatform.fromHost(link.host) == selected)
          _SavedLinkCard(link: link),
    ];
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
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
            onPressed: () => unawaited(_paste()),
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
          error: (_, __) => [
            _Message(l.t('savedLoadError'),
                retry: () => ref.invalidate(savedLinksProvider)),
          ],
          data: (list) => _list(l, list),
        ),
      ],
    );
  }
}

/// Cip memudarkan teks secara lalai, dan itu memotong huruf Tamil yang tinggi.
Text _chipLabel(String text) => Text(text, overflow: TextOverflow.visible);

String _platformName(AppLocalizations l, LinkPlatform p) =>
    p == LinkPlatform.other ? l.t('savedPlatformOther') : p.label;

class _PasteLinkDialog extends StatefulWidget {
  const _PasteLinkDialog({this.initial});
  final String? initial;
  @override
  State<_PasteLinkDialog> createState() => _PasteLinkDialogState();
}

class _PasteLinkDialogState extends State<_PasteLinkDialog> {
  late final _text = TextEditingController(
    // Shared text often carries a caption; show just the link when there is one.
    text: widget.initial == null
        ? ''
        : PastedLink.normalize(widget.initial!) ?? widget.initial,
  );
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

  Future<void> _open(BuildContext context) async {
    final show = _messenger(context);
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(link.url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!opened) show('savedLinkOpenFailed');
  }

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
    final settings = ref.watch(ownDataSettingsProvider);
    final canMatch = settings.enabled && settings.configured;
    final matchedId = link.matchedCanonicalId;
    final matchedDetail = matchedId == null || !canMatch
        ? null
        : ref.watch(savedOutletDetailProvider(matchedId));
    final scheme = Theme.of(context).colorScheme;
    final platform = LinkPlatform.fromHost(link.host);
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
                Icon(linkPlatformIcon(platform)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    platform == LinkPlatform.other ? link.host : platform.label,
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
                  key: ValueKey('saved-link-open-${link.id}'),
                  onPressed: () => unawaited(_open(context)),
                  child: Text(l.t('savedLinkOpen')),
                ),
                if (canMatch)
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
