import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/own_data/shop_halal.dart';
import '../../core/providers.dart';
import '../../core/utils/shop_labels.dart';
import 'shop_facts.dart';

final _portal = Uri.parse('https://www.halal.gov.my');

final _flush = TextButton.styleFrom(
  padding: const EdgeInsetsDirectional.only(end: 12),
  alignment: AlignmentDirectional.centerStart,
);

/// Status halal sebuah kedai, siapa yang mengatakannya, dan butang untuk
/// memberitahu yang sebenar.
class ShopHalalPanel extends ConsumerStatefulWidget {
  const ShopHalalPanel({
    super.key,
    required this.placeId,
    required this.placeName,
    this.known,
    this.reviewed,
  });
  final String placeId, placeName;

  /// Yang sudah diketahui daripada senarai, dipaparkan sementara menunggu.
  final ShopHalal? known;

  /// Status kedai yang diterbitkan oleh MakanMana sendiri; ia yang menang.
  final String? reviewed;

  @override
  ConsumerState<ShopHalalPanel> createState() => _ShopHalalPanelState();
}

class _ShopHalalPanelState extends ConsumerState<ShopHalalPanel> {
  String? _thanks;

  Future<void> _tell() async {
    final l = AppLocalizations.of(context);
    final told =
        await tellHalal(context, ref, widget.placeId, widget.placeName);
    if (told == null || !mounted) return;
    setState(() => _thanks = told.mine == null
        ? null
        : l.t(told.admin ? 'halalThanksAdmin' : 'halalThanks'));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    final read = ref.watch(shopHalalProvider(widget.placeId));
    final reviewed = widget.reviewed;
    final halal = reviewed != null
        ? ShopHalal(
            HalalStatus.of(reviewed) ?? HalalStatus.certified,
            HalalOrigin.makanmana,
          )
        : read.hasValue
            ? read.value
            : widget.known;
    final muted = theme.textTheme.bodySmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    // Tanda sah hanya untuk sijil yang benar-benar dilihat oleh MakanMana.
    final icon = switch (halal) {
      null => Icons.help_outline,
      ShopHalal(checked: true) => Icons.verified_outlined,
      ShopHalal(status: HalalStatus.certified) => Icons.workspace_premium,
      ShopHalal(status: HalalStatus.notHalal) => Icons.do_not_disturb_alt,
      _ => Icons.info_outline,
    };
    return Column(
      key: const Key('shop-halal-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    halal == null
                        ? l.t('ownMapHalalUnknown')
                        : halalLabel(l, halal),
                    key: const Key('shop-halal-status'),
                    style: halal == null
                        ? null
                        : theme.textTheme.bodyLarge
                            ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    halal == null
                        ? l.t('halalUnknownNote')
                        : halalSourceText(l, halal),
                    key: const Key('shop-halal-source'),
                    style: muted,
                  ),
                  if (_thanks case final thanks?)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          thanks,
                          key: const Key('shop-halal-thanks'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        Wrap(
          children: [
            TextButton.icon(
              key: const Key('shop-halal-tell'),
              style: _flush,
              onPressed: () => unawaited(_tell()),
              icon: const Icon(Icons.edit_outlined),
              label: Text(l.t('halalTell')),
            ),
            TextButton.icon(
              key: const Key('shop-halal-portal'),
              style: _flush,
              onPressed: () => unawaited(
                launchUrl(_portal, mode: LaunchMode.externalApplication),
              ),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(l.t('halalPortal')),
            ),
          ],
        ),
      ],
    );
  }
}

/// Buka borang halal. Null jika pengguna membatalkannya atau belum log masuk.
Future<MyHalal?> tellHalal(
  BuildContext context,
  WidgetRef ref,
  String placeId,
  String placeName,
) async {
  if (ref.read(currentUidProvider).isEmpty) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context).t('halalSignIn'))),
    );
    return null;
  }
  return showModalBottomSheet<MyHalal>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ShopHalalForm(placeId: placeId, placeName: placeName),
  );
}

class ShopHalalForm extends ConsumerStatefulWidget {
  const ShopHalalForm({
    super.key,
    required this.placeId,
    required this.placeName,
  });
  final String placeId, placeName;

  @override
  ConsumerState<ShopHalalForm> createState() => _ShopHalalFormState();
}

class _ShopHalalFormState extends ConsumerState<ShopHalalForm> {
  HalalStatus? _chosen, _before;
  bool _busy = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// Jawapan yang lama dipilih semula, melainkan orang itu sudah memilih.
  Future<void> _load() async {
    try {
      final now = await ref.read(shopFactsProvider).mine(widget.placeId);
      if (mounted) {
        setState(() {
          _before = now.mine;
          _chosen ??= now.mine;
        });
      }
    } catch (_) {
      // Borang masih boleh diisi tanpa jawapan yang lama.
    }
  }

  Future<void> _send(HalalStatus? answer) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final told =
          await ref.read(shopFactsProvider).tell(widget.placeId, answer);
      if (mounted) Navigator.of(context).pop(told);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _names = {
    HalalStatus.certified: 'halalAnsCertified',
    HalalStatus.muslimOwned: 'halalAnsMuslim',
    HalalStatus.porkFree: 'halalAnsPorkFree',
    HalalStatus.notHalal: 'halalAnsNot',
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context), theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 24 + MediaQuery.viewPaddingOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l.t('halalTell'), style: theme.textTheme.titleLarge),
          ),
          Text(widget.placeName, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text(
            l.t('halalFormHint'),
            style: theme.textTheme.bodySmall
                ?.copyWith(color: context.mm.onCardMuted),
          ),
          const SizedBox(height: 12),
          for (final MapEntry(key: answer, value: name) in _names.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Choice(
                key: ValueKey('halal-answer-${answer.wire}'),
                title: l.t(name),
                note: l.t('${name}Note'),
                chosen: _chosen == answer,
                onTap: _busy ? null : () => setState(() => _chosen = answer),
              ),
            ),
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  l.t(halalProblemKey(error)),
                  key: const Key('halal-problem'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
          FilledButton(
            key: const Key('halal-send'),
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _busy || _chosen == null || _chosen == _before
                ? null
                : () => unawaited(_send(_chosen)),
            child: _busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l.t('halalSend')),
          ),
          if (_before != null)
            TextButton(
              key: const Key('halal-take-back'),
              onPressed: _busy ? null : () => unawaited(_send(null)),
              child: Text(l.t('halalTakeBack')),
            ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.title,
    required this.note,
    required this.chosen,
    required this.onTap,
  });
  final String title, note;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: chosen,
      button: true,
      child: Material(
        color: chosen ? context.mm.softFill : context.mm.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: chosen ? scheme.primary : context.mm.border,
            width: chosen ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  chosen
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: chosen ? scheme.primary : context.mm.onCardMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        note,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: context.mm.onCardMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
