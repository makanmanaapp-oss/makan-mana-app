import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/saved_places/link_platform.dart';
import 'link_platform_icon.dart';

/// Panduan ringkas menyimpan video makan. Android boleh menerima terus dari
/// menu Kongsi; platform lain menyalin dan menampal pautan.
class SaveGuideScreen extends StatelessWidget {
  const SaveGuideScreen({super.key});

  static const _apps = [
    LinkPlatform.tiktok,
    LinkPlatform.instagram,
    LinkPlatform.facebook,
    LinkPlatform.other,
  ];

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    return DefaultTabController(
      length: _apps.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l.t('saveGuideOpen')),
          bottom: TabBar(
            // Boleh skrol: nama penuh sentiasa muat, tidak pernah dipotong.
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              for (final app in _apps)
                Tab(
                  key: Key('save-guide-${app.name}'),
                  icon: Icon(linkPlatformIcon(app)),
                  text: app == LinkPlatform.other
                      ? l.t('saveGuideOther')
                      : app.label,
                ),
            ],
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: TabBarView(
                children: [for (final app in _apps) _Steps(app: app)],
              ),
            ),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.all(20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('save-guide-done'),
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: Text(
                    l.t('saveGuideDone'),
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: theme.colorScheme.onPrimary),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.app});
  final LinkPlatform app;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final direct = defaultTargetPlatform == TargetPlatform.android;
    final steps = [
      app == LinkPlatform.other
          ? l.t('saveGuideStepOpenOther')
          : l.t('saveGuideStepOpen').replaceAll('{app}', app.label),
      l.t(direct ? 'saveGuideStepShare' : 'saveGuideStepCopy'),
      l.t(direct ? 'saveGuideStepPick' : 'saveGuideStepPaste'),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
      children: [
        Text(
          l.t('saveGuideTitle'),
          style: theme.textTheme.headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(l.t('saveGuideIntro'), style: theme.textTheme.bodyLarge),
        const SizedBox(height: 28),
        for (final (i, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: theme.colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  child: Text('${i + 1}'),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(step, style: theme.textTheme.titleMedium),
                  ),
                ),
              ],
            ),
          ),
        if (direct) Text(l.t('saveGuidePasteAlt')),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.lock_outline, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(l.t('saveGuidePrivate'))),
          ],
        ),
      ],
    );
  }
}
