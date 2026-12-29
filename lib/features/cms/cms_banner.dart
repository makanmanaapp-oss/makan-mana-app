import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/theme.dart';
import '../../core/events/b5_analytics.dart';
import '../../core/events/event_types.dart';
import '../../core/providers.dart';
import 'cms_content.dart';
import 'cms_impression_tracker.dart';
import 'featured_shop_card.dart';

/// WAVE 5 — the CMS banner surface.
///
/// Additive by construction: with no content it renders NOTHING, so every
/// screen it sits on looks exactly as it did before Wave 5. That is the whole
/// contract with the approved Home UI — the banner is a guest, not a tenant.
///
/// Uses the app's own palette tokens rather than any colour of its own, so an
/// operator cannot make a banner clash with (or impersonate) product chrome.
class CmsBannerList extends StatelessWidget {
  const CmsBannerList({
    super.key,
    required this.items,
    this.sourceScreen,
  });

  final List<CmsContent> items;

  /// Which surface this block is sitting on, carried into analytics so an
  /// operator can tell a Home impression from an Explore one.
  final String? sourceScreen;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return Padding(
      key: const Key('cms-banner-list'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in items)
            // B5 — wraps, never replaces. The tracker adds no layout, so the
            // approved card is byte-for-byte what it was; being built here is
            // still NOT an impression, only being seen is.
            CmsImpressionTracker(
              key: Key('cms-impression-${item.contentId}'),
              contentId: item.contentId,
              placement: item.placement.wire,
              sourceScreen: sourceScreen,
              child: CmsBannerCard(
                content: item,
                sourceScreen: sourceScreen,
              ),
            ),
        ],
      ),
    );
  }
}

class CmsBannerCard extends ConsumerWidget {
  const CmsBannerCard({
    super.key,
    required this.content,
    this.sourceScreen,
  });

  final CmsContent content;
  final String? sourceScreen;

  /// B5 — a CTA activation, recorded only once it is genuinely one.
  ///
  /// Called AFTER the destination has passed validation and immediately before
  /// the app acts on it, so a blocked or malformed CTA never appears in the
  /// numbers as engagement. The raw destination is deliberately not sent: the
  /// banner's own id already identifies where it points, and a URL can carry
  /// query parameters nobody meant to put in an analytics record.
  void _logCtaTapped(WidgetRef ref, {required bool internal}) {
    if (!ref.read(b5AnalyticsEnabledProvider)) return;
    ref.read(eventLoggerProvider).logEvent(
          EventType.cmsCtaTapped,
          sourceScreen: sourceScreen,
          metadata: {
            'contentId': content.contentId,
            'placement': content.placement.wire,
            'ctaKind': internal ? 'internal_route' : 'external_https',
          },
        );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    // Re-checked at the point of action: a cached payload must never be able to
    // launch something the current rules forbid.
    if (!isSafeCtaDestination(content.ctaDestination)) return;
    final destination = content.ctaDestination.trim();
    if (destination.startsWith('/')) {
      // Logged before navigating rather than after: `go` replaces this branch's
      // stack, so anything queued after it may never run. EventLogger is
      // fire-and-forget and swallows its own errors, so this cannot delay or
      // block the navigation that follows.
      _logCtaTapped(ref, internal: true);
      // A shell branch root is SWITCHED to. Pushing one stacks a second copy of
      // that branch's navigator over the shell's own and the duplicated
      // GlobalKey crashes the app — /explore, the most natural CTA this app
      // has, did exactly that. Everything else is pushed, so back returns to
      // the banner the customer tapped.
      if (cmsDestinationIsShellBranchRoot(destination)) {
        context.go(destination);
      } else {
        context.push(destination);
      }
      return;
    }
    final uri = Uri.tryParse(destination);
    // Still not an activation: an unparseable or non-https destination is
    // refused here, and a refused CTA is not engagement.
    if (uri == null || uri.scheme.toLowerCase() != 'https') return;
    _logCtaTapped(ref, internal: false);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A banner that carries a PROVEN shop is presented as that shop, not as
    // operator text with a picture. The editorial card below is untouched and
    // still renders every banner that has no shop — which is all of them until
    // an operator names one.
    if (content.isFeaturedShop) {
      return FeaturedShopBanner(
        content: content,
        sourceScreen: sourceScreen,
      );
    }

    final mm = context.mm;
    final media = content.media;
    final compactHome =
        kReleaseMode && content.placement == CmsPlacement.homeTop;

    return Container(
      key: Key('cms-banner-${content.contentId}'),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: mm.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: mm.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: content.hasCta ? () => _open(context, ref) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // B1 — the real image.
              //
              // The area is reserved ONLY when there is a url to load. Media
              // with no usable url (signing failed, or none was uploaded) is
              // known before layout, so the card collapses to a clean text card
              // instead of reserving a large empty rectangle — which is exactly
              // what this slot used to render for every banner.
              if (media != null && media.hasImage)
                // A fixed aspect box so the layout never jumps while loading,
                // and the image can never dictate the card's height.
                AspectRatio(
                  aspectRatio: media.aspectRatio,
                  child: Semantics(
                    label: media.altText.isNotEmpty ? media.altText : content.title,
                    image: true,
                    child: CachedNetworkImage(
                      key: Key('cms-banner-image-${content.contentId}'),
                      imageUrl: media.readUrl!,
                      // Keyed on the STORAGE PATH, not the url: the signed url
                      // carries a fresh expiry every fetch, so keying on it
                      // would re-download the same picture on every visit.
                      cacheKey: media.cacheKey,
                      fit: BoxFit.cover,
                      fadeInDuration: const Duration(milliseconds: 200),
                      // Both states are the same calm fill the card already
                      // used. Never a broken-image glyph or an error box: a
                      // banner that cannot load its picture should look like a
                      // plain card, not like a fault.
                      placeholder: (_, __) => Container(color: mm.softFill),
                      errorWidget: (_, __, ___) => Container(color: mm.softFill),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                    14, compactHome ? 10 : 12, 14, compactHome ? 10 : 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // DISCLOSURE, on the plain editorial card.
                    //
                    // Shown only for a PAID placement, and shown wherever that
                    // banner appears. It used to be a hardcoded Malay 'Tajaan'
                    // displayed whenever the HOST screen passed
                    // `sponsored: true` — so every Explore banner claimed a
                    // paid placement nobody had declared, a paid Home banner
                    // disclosed nothing, and only Malay speakers could read
                    // the claim either way.
                    //
                    // An EDITORIAL banner gets no badge here on purpose:
                    // attribution belongs on the featured-shop surfaces the
                    // owner asked for it on, and adding one to every existing
                    // banner would grow each of them by a row nobody asked
                    // for. Disclosure of PAID content is the obligation; an
                    // editorial badge is not.
                    if (content.sponsorship.isPaid)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: FeaturedShopSponsorPill(
                          key: const Key('cms-sponsored-label'),
                          sponsorship: content.sponsorship,
                        ),
                      ),
                    Text(
                      content.title,
                      maxLines: compactHome ? 2 : null,
                      overflow:
                          compactHome ? TextOverflow.ellipsis : TextOverflow.clip,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: compactHome ? 15 : 15.5,
                        color: mm.onCard,
                      ),
                    ),
                    if (content.subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          content.subtitle,
                          maxLines: compactHome ? 2 : null,
                          overflow:
                              compactHome ? TextOverflow.ellipsis : TextOverflow.clip,
                          style: TextStyle(
                              color: mm.onCardMuted,
                              fontSize: compactHome ? 12.5 : 13,
                              height: 1.28),
                        ),
                      ),
                    if (content.body.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          content.body,
                          maxLines: compactHome ? 2 : null,
                          overflow:
                              compactHome ? TextOverflow.ellipsis : TextOverflow.clip,
                          style: TextStyle(
                              color: mm.onCardMuted,
                              fontSize: compactHome ? 12 : 12.5,
                              height: 1.3),
                        ),
                      ),
                    if (content.hasCta)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Operator-written, so its length is unknown. It
                            // takes only the width left after the chevron and
                            // ends in an ellipsis when that is not enough, so
                            // the chevron can never be pushed out. A label that
                            // fits keeps its natural width, exactly as before.
                            // Screen readers still read the full label: the
                            // ellipsis is visual only.
                            Flexible(
                              child: Text(
                                content.ctaLabel,
                                maxLines: 1,
                                softWrap: false,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: mm.chipText,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Icon(Icons.chevron_right, size: 18, color: mm.chipText),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
