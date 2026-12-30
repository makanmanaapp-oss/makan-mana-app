import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/widgets/makan_avatar.dart';
import '../social/live_identity.dart';

/// Nama dan wajah terkini seorang ahli grup. Rekod ahli hanya menyimpan salinan
/// semasa menyertai; profil yang hidup didahulukan.
class MemberIdentity extends ConsumerWidget {
  const MemberIdentity({
    super.key,
    required this.member,
    required this.builder,
    this.radius = 22,
  });

  final Map<String, dynamic> member;
  final double radius;
  final Widget Function(BuildContext context, Widget face, String name) builder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final person = resolveAuthorIdentity(
      ref,
      AppLocalizations.of(context),
      uid: member['uid'] as String? ?? '',
      snapshotName: member['displayName'] as String?,
      snapshotPhotoUrl: member['photoUrl'] as String?,
    );
    return builder(
      context,
      MakanAvatar(
        radius: radius,
        photoUrl: person.photoUrl,
        presetId: person.avatarPreset,
        displayName: person.displayName,
      ),
      person.displayName,
    );
  }
}
