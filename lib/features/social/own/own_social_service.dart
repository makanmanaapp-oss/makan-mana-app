import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../../../core/own_data/shop_submission.dart';
import '../../../core/services/clean_photo.dart';
import '../../../core/services/social_service.dart';
import '../../groups/own/own_groups.dart';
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

/// Threads dan grup pada Supabase sendiri.
class OwnSocialService extends SocialService {
  OwnSocialService(this._groups, this._keepPhoto,
      {required super.firebaseReady});

  final OwnGroups _groups;
  final Future<String> Function(Uint8List bytes, String type) _keepPhoto;

  OwnThreads get _threads => _groups.threads;

  /// Siaran tanpa grup boleh ditulis sebagai '' oleh pautan skrin menulis.
  static String? _group(String? id) => id == null || id.isEmpty ? null : id;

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
      if (_group(groupId) case final group?) 'group': group,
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
      _threads.repost(originalPostId,
          quote: mode == 'quote',
          text: text,
          visibility: visibility,
          group: _group(groupId));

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
    final id = targetType == 'user' ? targetUid : targetId;
    if (id == null) throw const ShopException(ShopProblem.invalid);
    return _threads.report(
        targetType == 'user' ? 'person' : targetType, id, reason);
  }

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
      _threads.write({
        'text': text,
        'postType': 'poll',
        'visibility': visibility,
        if (_group(groupId) case final group?) 'group': group,
        'poll': {'question': question, 'options': options},
      });

  @override
  Future<void> voteFeedPoll(String postId, String optionKey) =>
      _threads.vote(postId, optionKey);

  @override
  Future<void> closeFeedPoll(String postId) => _threads.closePoll(postId);

  @override
  Future<bool> toggleLike(String postId) => _threads.like(postId);

  @override
  Future<void> deletePost(String postId) => _threads.remove(postId);

  @override
  Future<void> editPost({
    required String postId,
    String? text,
    String? visibility,
    bool? commentEnabled,
  }) =>
      _threads.edit(postId, {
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
      _threads.comment(postId, text, parent: parentId);

  @override
  Future<void> editComment({
    required String postId,
    required String commentId,
    required String body,
  }) =>
      _threads.editComment(commentId, body);

  @override
  Future<void> deleteComment({
    required String postId,
    required String commentId,
  }) =>
      _threads.removeComment(commentId);

  // ------------------------------------------------------------------ grup

  @override
  Future<String?> createGroupV2({
    required String name,
    String emoji = '🍜',
    String description = '',
    String privacy = 'public',
  }) =>
      _groups.create(
          name: name, emoji: emoji, description: description, privacy: privacy);

  @override
  Future<void> joinGroupV2(String groupId) => _groups.join(groupId);

  @override
  Future<void> leaveGroupV2(String groupId, String uid) =>
      _groups.leave(groupId);

  @override
  Future<void> removeGroupMember(String groupId, String targetUid) =>
      _groups.kick(groupId, targetUid);

  @override
  Future<void> changeGroupRole(String groupId, String targetUid, String role) =>
      _groups.setRole(groupId, targetUid, role);

  @override
  Future<void> updateGroupSettings(String groupId,
          {String? name,
          String? emoji,
          String? description,
          String? privacy}) =>
      _groups.edit(groupId, {
        if (name != null) 'name': name,
        if (emoji != null) 'emoji': emoji,
        if (description != null) 'description': description,
        if (privacy != null) 'privacy': privacy,
      });

  @override
  Future<void> uploadGroupImageV2(String groupId, File jpeg) async => _groups
      .edit(groupId, {'photo': await keepPhoto(await jpeg.readAsBytes())});

  @override
  Future<void> removeGroupImageV2(String groupId) =>
      _groups.edit(groupId, {'photo': null});

  @override
  Future<void> pinGroupItem(String groupId,
          {String? placeId, String? placeName, String? announcement}) =>
      _groups.edit(groupId, {
        if (placeId != null) 'placeId': placeId,
        if (placeName != null) 'placeName': placeName,
        if (announcement != null) 'announcement': announcement,
      });

  @override
  Future<void> inviteToGroup(String groupId, String targetUid) =>
      _groups.invite(groupId, targetUid);

  @override
  Future<void> respondGroupInvite(String inviteId, {required bool accept}) =>
      _groups.answer(inviteId, accept: accept);

  @override
  Future<void> cancelGroupInvite(String inviteId) => _groups.uninvite(inviteId);

  @override
  Future<void> deleteGroupV2(String groupId) => _groups.remove(groupId);

  @override
  Future<List<Map<String, dynamic>>> searchPeople(
          String groupId, String query) =>
      _groups.people(groupId, query);

  @override
  Future<Map<String, dynamic>> createGroupInviteLink(String groupId,
          {int expiresInDays = 7, int? maxUses}) =>
      _groups.link(groupId, days: expiresInDays, max: maxUses);

  @override
  Future<Map<String, dynamic>> getGroupInviteLinkInfo(String token) =>
      _groups.peek(token);

  @override
  Future<Map<String, dynamic>> joinGroupByInviteLink(String token) async =>
      {'groupId': await _groups.enter(token)};

  @override
  Future<void> revokeGroupInviteLink(String linkId) => _groups.unlink(linkId);

  @override
  Future<List<Map<String, dynamic>>> listGroupInviteLinks(String groupId) =>
      _groups.links(groupId);

  @override
  Future<String?> createGroupPoll({
    required String groupId,
    required String question,
    required String type,
    required List<String> options,
  }) =>
      _groups.addPoll(groupId,
          question: question, type: type, options: options);

  @override
  Future<void> voteGroupPoll(String groupId, String pollId, String optionKey) =>
      _groups.vote(pollId, optionKey);

  @override
  Future<void> closeGroupPoll(String groupId, String pollId) =>
      _groups.closePoll(pollId);

  @override
  Future<void> setGroupStatus(String groupId, Map<String, dynamic> status) =>
      _groups.setStatus(groupId, status);
}
