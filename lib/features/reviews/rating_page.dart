import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/utils/clean_words.dart';
import '../badges/badge_nudges.dart';
import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../../core/widgets/place_image.dart';
import '../saved_places/saved_places_providers.dart';
import '../social/checkin_place.dart';
import '../social/social_providers.dart';
import 'shop_reviews.dart';

/// Argumen halaman rating (dihantar via GoRouter extra).
class RatingArgs {
  const RatingArgs({
    required this.placeId,
    required this.placeName,
    required this.emoji,
    required this.cuisine,
    required this.source, // meal | checkin | delivery
    this.mealId,
    this.mine,
    this.tellCaller = false,
  });

  final String placeId;
  final String placeName;
  final String emoji;
  final String cuisine;
  final String source;
  final String? mealId;

  /// Ulasan sendiri yang sedang diubah.
  final MyReview? mine;

  /// Benar jika pemanggil memaparkan hasilnya sendiri: halaman ditutup dengan
  /// kunci ayatnya, tanpa snackbar di belakang helaian.
  final bool tellCaller;
}

/// Borang rating: bintang 1-5, ulasan, gambar, toggle kongsi ke feed.
class RatingPage extends ConsumerStatefulWidget {
  const RatingPage({super.key, required this.args});

  final RatingArgs args;

  @override
  ConsumerState<RatingPage> createState() => _RatingPageState();
}

class _RatingPageState extends ConsumerState<RatingPage> {
  late final _controller = TextEditingController(text: widget.args.mine?.words);
  late int _rating = widget.args.mine?.rating ?? 0;
  File? _image;
  bool _shareToFeed = true;
  bool _submitting = false;
  String? _problem;

  /// Ulasan yang sedang diubah, atau yang menunggu semakan, tidak disiarkan.
  bool get _canShare =>
      widget.args.mine == null && widget.args.source != 'delivery';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 80,
      );
      if (picked != null && mounted) {
        setState(() => _image = File(picked.path));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _submit() async {
    if (_rating == 0) return;
    if (stopFoulWords(context, [_controller.text])) return;
    setState(() {
      _submitting = true;
      _problem = null;
    });
    String? done, problem;
    try {
      done = await _send();
      if (done == null) problem = 'shopReviewNoLocation';
    } on ShopException catch (e) {
      problem = reviewProblemKey(e);
    } catch (e) {
      final msg = '$e';
      problem = msg.contains('5 minit') || msg.contains('failed-precondition')
          ? 'reviewNotEligible'
          : 'postFailed';
    }
    if (!mounted) return;
    if (done == null) {
      setState(() {
        _submitting = false;
        _problem = problem;
      });
      return;
    }
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, done);
    if (!widget.args.tellCaller) {
      messenger.showSnackBar(SnackBar(content: Text(l.t(done))));
    }
  }

  /// Kunci ayat hasilnya, atau null jika lokasi sekarang tidak dapat dibaca.
  Future<String?> _send() async {
    if (ref.read(ownMyShopsProvider) == null) return _sendOld();
    try {
      return await _sendOwn();
    } on ShopException catch (e) {
      // Rekod makan lama boleh menunjuk ke tempat yang tiada pada peta kita.
      if (e.problem != ShopProblem.unavailable ||
          widget.args.source != 'meal') {
        rethrow;
      }
      return _sendOld();
    }
  }

  /// Ulasan kedai pada peta kita: disimpan dalam Supabase sendiri.
  Future<String?> _sendOwn() async {
    final args = widget.args;
    final words = _controller.text.trim();
    final uid = ref.read(currentUidProvider);
    final author = await ref
        .read(myPublicNameProvider.future)
        .timeout(const Duration(seconds: 5), onTimeout: () => '');
    final mine = await ref.read(shopReviewActionsProvider).write(
          args.placeId,
          rating: _rating,
          words: words,
          author: author,
          proof: ReviewProof.values.byName(args.source),
          change: args.mine != null,
        );
    if (mine == null) return null;
    if (args.mealId case final meal?) {
      // Rekod makan pengguna sendiri, supaya tidak ditanya sekali lagi.
      unawaited(FirebaseFirestore.instance
          .doc('users/$uid/meals/$meal')
          .update({'satisfactionRating': _rating}).catchError((_) {}));
    }
    if (mine.status != ReviewStatus.shown) return 'reviewPending';
    if (!_canShare || !_shareToFeed) return 'reviewSent';
    try {
      await ref.read(socialServiceProvider).createPost(
            uid: uid,
            text: words,
            image: _image,
            postType: 'checkin',
            placeId: args.placeId,
            placeName: args.placeName,
            checkinPlace: CheckinPlace(
              placeId: args.placeId,
              provider: 'makanmana',
              name: args.placeName,
              source: 'makanmana_shared',
            ).toWire(),
            userRating: _rating,
          );
    } catch (_) {
      return 'shopReviewNotShared';
    }
    return 'reviewSent';
  }

  /// Laluan asal, untuk tempat di luar data kita.
  Future<String?> _sendOld() async {
    // Laluan check-in perlukan lokasi semasa (sahkan masih di kedai).
    double? lat;
    double? lng;
    if (widget.args.source == 'checkin') {
      final pos = await ref.read(locationServiceProvider).getPosition();
      lat = pos?.latitude;
      lng = pos?.longitude;
    }
    final result = await ref.read(reviewServiceProvider).submitReview(
          uid: ref.read(authRepositoryProvider).currentUser?.uid ?? '',
          placeId: widget.args.placeId,
          placeName: widget.args.placeName,
          emoji: widget.args.emoji,
          cuisine: widget.args.cuisine,
          rating: _rating,
          text: _controller.text.trim(),
          image: _image,
          source: widget.args.source,
          mealId: widget.args.mealId,
          lat: lat,
          lng: lng,
          shareToFeed: _shareToFeed,
        );
    ref.read(badgeNudgesProvider).add(const {BadgeSource.reviews});
    return result.approved ? 'reviewSent' : 'reviewPending';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final canSubmit = !_submitting && _rating > 0;
    final own = ref.watch(ownMyShopsProvider) != null;
    // Gambar tidak disimpan bersama ulasan, hanya bersama siaran di feed.
    final photo = !own || (_canShare && _shareToFeed);

    return Scaffold(
      backgroundColor: context.mm.appBackground,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: _submitting ? null : () => Navigator.pop(context),
        ),
        title: Text(l.t('rateTitle')),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Kedai yang dinilai.
            Row(
              children: [
                PlaceImage(
                  name: widget.args.placeName,
                  category: widget.args.cuisine,
                  width: 56,
                  height: 56,
                  borderRadius: 14,
                  monogramFontSize: 18,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.args.placeName,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: context.mm.onCard,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Bintang besar.
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(5, (i) {
                    final filled = i < _rating;
                    return Semantics(
                      selected: _rating == i + 1,
                      child: IconButton(
                        key: ValueKey('rate-star-${i + 1}'),
                        tooltip: l
                            .t('shopReviewStars')
                            .replaceAll('{n}', '${i + 1}'),
                        iconSize: 44,
                        onPressed: _submitting
                            ? null
                            : () => setState(() => _rating = i + 1),
                        icon: Icon(
                          filled
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: filled
                              ? AppColors.warmYellow
                              : context.mm.iconMuted,
                        ),
                      ),
                    );
                  }),
                ),
              ),
            ),
            Center(
              child: Text(
                _rating == 0
                    ? l.t('shopReviewChoose')
                    : l.t('shopReviewStars').replaceAll('{n}', '$_rating'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: context.mm.onCardMuted,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLines: 5,
              minLines: 3,
              maxLength: 500,
              decoration: InputDecoration(
                hintText: l.t('reviewHint'),
                filled: true,
                fillColor: context.mm.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: context.mm.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: context.mm.border),
                ),
              ),
            ),
            const SizedBox(height: 4),
            if (!own || _canShare)
              SwitchListTile(
                value: _shareToFeed,
                onChanged: _submitting
                    ? null
                    : (v) => setState(() => _shareToFeed = v),
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.primaryRed,
                title: Text(
                  l.t('shareToFeed'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
              ),
            if (photo && _image != null) ...[
              const SizedBox(height: 12),
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.file(
                      _image!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: InkWell(
                      onTap: () => setState(() => _image = null),
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            size: 18, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (photo) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _submitting
                          ? null
                          : () => _pickImage(ImageSource.camera),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46)),
                      icon: const Icon(Icons.photo_camera_outlined, size: 20),
                      label: Text(l.t('camera')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _submitting
                          ? null
                          : () => _pickImage(ImageSource.gallery),
                      style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 46)),
                      icon: const Icon(Icons.photo_library_outlined, size: 20),
                      label: Text(l.t('gallery')),
                    ),
                  ),
                ],
              ),
              if (own) ...[
                const SizedBox(height: 6),
                Text(
                  l.t('shopReviewPhotoNote'),
                  style: TextStyle(fontSize: 13, color: context.mm.onCardMuted),
                ),
              ],
            ],
            if (widget.args.source == 'delivery')
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  l.t('deliveryPendingNote'),
                  style: TextStyle(
                    color: context.mm.onCardMuted,
                    fontSize: 13,
                  ),
                ),
              ),
            if (_problem case final problem?)
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    l.t(problem),
                    key: const Key('rate-problem'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            ElevatedButton(
              key: const Key('rate-send'),
              onPressed: canSubmit ? _submit : null,
              child: _submitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l.t('submitReview')),
            ),
          ],
        ),
      ),
    );
  }
}
