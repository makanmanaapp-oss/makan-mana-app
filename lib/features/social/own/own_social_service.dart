import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../../core/own_data/shop_submission.dart';
import '../../../core/services/clean_photo.dart';
import '../../../core/services/social_service.dart';
import 'own_threads.dart';

/// Sebab sebenar sesuatu dalam Threads ditolak; [other] jika tidak diketahui.
String threadsProblemKey(Object error, [String other = 'postFailed']) =>
    switch (error is ShopException ? error.problem : null) {
      ShopProblem.limit => 'threadsLimit',
      ShopProblem.blocked => 'threadsBlocked',
      ShopProblem.signIn => 'threadsSignIn',
      ShopProblem.taken => 'usernameTaken',
      ShopProblem.unavailable => 'threadsPostGone',
      _ => other,
    };

/// Threads pada Supabase sendiri; grup dan siarannya masih pada Firebase.
class OwnSocialService extends SocialService {
  OwnSocialService(this._threads, this._keepPhoto,
      {required super.firebaseReady});

  final OwnThreads _threads;
  final Future<String> Function(Uint8List bytes, String type) _keepPhoto;

  static bool _inGroup(String postId) => groupPostIds.contains(postId);

  /// Gambar dibersihkan daripada lokasi GPS sebelum meninggalkan telefon.
  Future<String> keepPhoto(Uint8List raw) async {
    final bytes = cleanPhoto(raw);
    if (bytes == null) throw const ShopException(ShopProblem.invalid);
    return _keepPhoto(bytes, photoType(bytes)!);
  }

  @override
  Future<String?> createPost({
    required String uid,
    String text = '',
    File? image,
    List<File>? images,
    void Function(int done, int total)? onUploadProgress,
    String? groupId,
    String visibility = 'public',
    String postType = 'food_post',
    Map<String, dynamic>? payload,
    String? placeId,
    String? placeName,
    Map<String, dynamic>? checkinPlace,
    String? areaLabel,
    String? menuName,
    double? totalSpend,
    int? userRating,
    List<String>? moodTags,
  }) async {
    if (groupId != null && groupId.isNotEmpty) {
      return super.createPost(
        uid: uid,
        text: text,
        image: image,
        images: images,
        onUploadProgress: onUploadProgress,
        groupId: groupId,
        visibility: visibility,
        postType: postType,
        payload: payload,
        placeId: placeId,
        placeName: placeName,
        checkinPlace: checkinPlace,
        areaLabel: areaLabel,
        menuName: menuName,
        totalSpend: totalSpend,
        userRating: userRating,
        moodTags: moodTags,
      );
    }
    final files = [
      ...?images?.take(6),
      if ((images == null || images.isEmpty) && image != null) image,
    ];
    final paths = <String>[];
    for (final file in files) {
      // Gambar yang sudah dihantar tetapi tidak dipakai dibuang pelayan esok.
      paths.add(await keepPhoto(await file.readAsBytes()));
      onUploadProgress?.call(paths.length, files.length);
    }
    final place = {
      if (checkinPlace?['placeId'] ?? placeId case final Object id) 'id': id,
      if (placeName != null) 'name': placeName,
    };
    return _threads.write({
      'text': text,
      'postType': postType,
      'visibility': visibility,
      if (paths.isNotEmpty) 'photos': paths,
      if (payload != null) 'payload': payload,
      if (place.isNotEmpty) 'place': place,
      if (areaLabel != null) 'areaLabel': areaLabel,
      if (menuName != null) 'menuName': menuName,
      if (totalSpend != null) 'totalSpend': totalSpend,
      if (userRating != null) 'userRating': userRating,
      if (moodTags != null && moodTags.isNotEmpty) 'moodTags': moodTags,
    });
  }

  @override
  Future<String?> repostPost({
    required String originalPostId,
    String mode = 'repost',
    String text = '',
    String visibility = 'public',
    String? groupId,
  }) =>
      groupId != null || _inGroup(originalPostId)
          ? super.repostPost(
              originalPostId: originalPostId,
              mode: mode,
              text: text,
              visibility: visibility,
              groupId: groupId)
          : _threads.repost(originalPostId,
              quote: mode == 'quote', text: text, visibility: visibility);

  @override
  Future<bool> followUser(String targetUid) async {
    await _threads.follow(targetUid, true);
    return true;
  }

  @override
  Future<bool> unfollowUser(String targetUid) async {
    await _threads.follow(targetUid, false);
    return false;
  }

  @override
  Future<void> muteUser(String targetUid, {bool mute = true}) =>
      _threads.mute(targetUid, mute);

  /// Mesej peribadi masih pada Firebase dan mempunyai senarai sekatannya
  /// sendiri, jadi ia diberitahu juga.
  @override
  Future<void> blockUser(String targetUid, {bool block = true}) async {
    await _threads.block(targetUid, block);
    if (firebaseReady) {
      unawaited(super
          .blockUser(targetUid, block: block)
          .then<void>((_) {}, onError: (_) {}));
    }
  }

  @override
  Future<void> reportContent({
    required String targetType,
    String? targetId,
    String? targetUid,
    String reason = '',
  }) {
    final (String, String?)? own = switch (targetType) {
      'post' when !_inGroup(targetId ?? '') => ('post', targetId),
      'comment' when !_inGroup(_postOf(reason)) => ('comment', targetId),
      'user' => ('person', targetUid),
      _ => null,
    };
    if (own case (final kind, final id?)) {
      return _threads.report(kind, id, reason);
    }
    return super.reportContent(
        targetType: targetType,
        targetId: targetId,
        targetUid: targetUid,
        reason: reason);
  }

  /// Laporan komen menyebut siarannya: `feed_posts/{siaran}/comments/{komen}`.
  static String _postOf(String reason) =>
      RegExp('^feed_posts/([^/]+)/comments/').firstMatch(reason)?[1] ?? '';

  @override
  Future<void> updateFoodProfile(Map<String, dynamic> data) =>
      _threads.saveProfile(data);

  @override
  Future<String?> createFeedPoll({
    required String question,
    required List<String> options,
    String text = '',
    String visibility = 'public',
    String? type,
    String? groupId,
  }) =>
      groupId != null && groupId.isNotEmpty
          ? super.createFeedPoll(
              question: question,
              options: options,
              text: text,
              visibility: visibility,
              type: type,
              groupId: groupId)
          : _threads.write({
              'text': text,
              'postType': 'poll',
              'visibility': visibility,
              'poll': {'question': question, 'options': options},
            });

  @override
  Future<void> voteFeedPoll(String postId, String optionKey) => _inGroup(postId)
      ? super.voteFeedPoll(postId, optionKey)
      : _threads.vote(postId, optionKey);

  @override
  Future<void> closeFeedPoll(String postId) => _inGroup(postId)
      ? super.closeFeedPoll(postId)
      : _threads.closePoll(postId);

  @override
  Future<bool> toggleLike(String postId) =>
      _inGroup(postId) ? super.toggleLike(postId) : _threads.like(postId);

  @override
  Future<void> deletePost(String postId) =>
      _inGroup(postId) ? super.deletePost(postId) : _threads.remove(postId);

  @override
  Future<void> editPost({
    required String postId,
    String? text,
    String? visibility,
    bool? commentEnabled,
  }) =>
      _inGroup(postId)
          ? super.editPost(
              postId: postId,
              text: text,
              visibility: visibility,
              commentEnabled: commentEnabled)
          : _threads.edit(postId, {
              if (text != null) 'text': text,
              if (visibility != null) 'visibility': visibility,
              if (commentEnabled != null) 'comments': commentEnabled,
            });

  @override
  Future<void> addComment({
    required String postId,
    required String text,
    String? parentId,
    required Map<String, dynamic> author,
  }) =>
      _inGroup(postId)
          ? super.addComment(
              postId: postId, text: text, parentId: parentId, author: author)
          : _threads.comment(postId, text, parent: parentId);

  @override
  Future<void> editComment({
    required String postId,
    required String commentId,
    required String body,
  }) =>
      _inGroup(postId)
          ? super.editComment(postId: postId, commentId: commentId, body: body)
          : _threads.editComment(commentId, body);

  @override
  Future<void> deleteComment({
    required String postId,
    required String commentId,
  }) =>
      _inGroup(postId)
          ? super.deleteComment(postId: postId, commentId: commentId)
          : _threads.removeComment(commentId);
}
