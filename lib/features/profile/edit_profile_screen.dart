import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../../core/utils/clean_words.dart';
import '../../core/widgets/food_avatar.dart';
import '../../core/widgets/makan_avatar.dart';
import 'avatar_picker.dart';
import '../social/food_profile.dart' show publicProfileProvider;
import '../social/own/own_social_service.dart';
import '../social/social_providers.dart';

/// Nama, @nama dan gambar yang dipapar sekarang.
final _mineProvider = Provider.autoDispose<AsyncValue<Map<String, dynamic>?>>((ref) {
  final own = ref.watch(ownThreadsProvider);
  if (own == null) return ref.watch(myUserDocProvider);
  return ref.watch(publicProfileProvider(own.uid)).whenData((me) => {
        'displayName': me.displayName,
        'username': me.username,
        'photoUrl': me.photoUrl,
        'avatarPreset': me.avatarPreset,
      });
});

/// ✏️ Edit Profil sosial: gambar, nama paparan, username unik (@handle).
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() =>
      _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _nameController = TextEditingController();
  final _usernameController = TextEditingController();
  File? _newPhoto;

  /// Avatar yang baru dipilih; disimpan sebagai gambar profil.
  FoodAvatarSpec? _newAvatar;
  String? _currentPhotoUrl;
  // SP10: preset avatar bertema. null = tak ubah keadaan asal;
  // '' = kosongkan; id = pilih preset.
  String? _avatarPreset;
  bool _removePhoto = false;
  bool _loaded = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Diisi sekali, apabila profil benar-benar tiba; suntingan tidak ditindih.
    ref.listenManual(_mineProvider, (_, next) {
      if (_loaded || next.isLoading) return;
      final doc = next.valueOrNull;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _loaded) return;
        _nameController.text = doc?['displayName'] as String? ?? '';
        _usernameController.text = doc?['username'] as String? ?? '';
        setState(() {
          _currentPhotoUrl = doc?['photoUrl'] as String?;
          _avatarPreset = doc?['avatarPreset'] as String?;
          _loaded = true;
        });
      });
    }, fireImmediately: true);
  }

  /// SP10: menu avatar — muat naik / pilih avatar MakanMana / guna default.
  Future<void> _avatarMenu() async {
    final l = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ListTile(
              leading: const FoodAvatar(
                spec: FoodAvatarSpec(
                    food: AvatarFood.nasiLemak, eyes: AvatarEyes.ceria),
              ),
              title: Text(l.t('avatarPickTitle')),
              subtitle: Text(l.t('avatarMenuNote'),
                  style: const TextStyle(fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                _chooseAvatar();
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined,
                  color: AppColors.primaryRed),
              title: Text(l.t('uploadPhoto')),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhoto();
              },
            ),
            ListTile(
              leading: const Icon(Icons.refresh),
              title: Text(l.t('useDefaultAvatar')),
              subtitle: Text(l.t('useDefaultAvatarNote'),
                  style: const TextStyle(fontSize: 12)),
              onTap: () {
                Navigator.pop(ctx);
                setState(() {
                  _newPhoto = null;
                  _newAvatar = null;
                  _removePhoto = true;
                  _avatarPreset = '';
                });
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  /// Avatar makanan: rawak atau direka sendiri.
  Future<void> _chooseAvatar() async {
    final spec = await showAvatarPicker(context);
    if (spec == null || !mounted) return;
    setState(() {
      _newAvatar = spec;
      _newPhoto = null;
      _removePhoto = false;
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() {
          _newPhoto = File(picked.path);
          _newAvatar = null;
          _removePhoto = false; // gambar baharu menang
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  /// Simpan dalam Threads sendiri, kemudian beritahu Firebase supaya grup
  /// memaparkan nama yang sama.
  Future<void> _saveOwn(OwnSocialService service) async {
    final name = _nameController.text.trim(),
        username = _usernameController.text.trim().toLowerCase();
    final photo = _newPhoto, avatar = _newAvatar;
    final path = avatar != null
        ? await service.keepPhoto(await avatar.toPng())
        : photo != null
            ? await service.keepPhoto(await photo.readAsBytes())
            : null;
    await service.updateFoodProfile({
      'name': name,
      if (username.isNotEmpty) 'username': username,
      if (path != null || _removePhoto) 'photo': path,
      if (_avatarPreset != null) 'preset': _avatarPreset,
    });
    if (!ref.read(firebaseReadyProvider)) return;
    unawaited(FirebaseFunctions.instanceFor(region: AppConstants.functionsRegion)
        .httpsCallable('updateProfile',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 20)))
        .call<Map>({'displayName': name, 'username': username}).then<void>(
            (_) {},
            onError: (_) {}));
  }

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
    if (stopFoulWords(
        context, [_nameController.text, _usernameController.text])) {
      return;
    }
    setState(() => _saving = true);
    if (ref.read(socialServiceProvider) case final OwnSocialService service) {
      try {
        if (_nameController.text.trim().isEmpty) {
          throw const ShopException(ShopProblem.invalid);
        }
        await _saveOwn(service);
        _done();
      } catch (e) {
        if (!mounted) return;
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l.t(threadsProblemKey(
                e,
                e is ShopException && e.problem == ShopProblem.invalid
                    ? 'profileInvalid'
                    : 'postFailed'))),
          ),
        );
      }
      return;
    }
    try {
      var photoUrl = '';
      final photo = _newPhoto, avatar = _newAvatar;
      if (photo != null || avatar != null) {
        final storageRef = FirebaseStorage.instance.ref(
          'profile_images/$uid/avatar.jpg',
        );
        await (avatar != null
                ? storageRef.putData(await avatar.toPng(),
                    SettableMetadata(contentType: 'image/png'))
                : storageRef.putFile(
                    photo!, SettableMetadata(contentType: 'image/jpeg')))
            .timeout(const Duration(seconds: 45));
        photoUrl = await storageRef.getDownloadURL();
      }
      await FirebaseFunctions.instanceFor(
        region: AppConstants.functionsRegion,
      )
          .httpsCallable(
            'updateProfile',
            options:
                HttpsCallableOptions(timeout: const Duration(seconds: 20)),
          )
          .call<Map>({
        'displayName': _nameController.text.trim(),
        'username': _usernameController.text.trim(),
        'photoUrl': photoUrl,
        // SP10: preset avatar + buang gambar. Fungsi lama (belum deploy
        // 10.1) abaikan medan tambahan ini dengan selamat.
        if (_avatarPreset != null) 'avatarPreset': _avatarPreset,
        if (_removePhoto) 'removePhoto': true,
      });
      // SP10: tulis TERUS ke users/{uid} juga (dibenarkan rules — bukan
      // medan protected) supaya avatar sendiri terus betul WALAUPUN
      // fungsi updateProfile versi baharu belum deploy (10.1). Cermin
      // ke public_profiles tetap tanggungjawab pelayan.
      final uid2 = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
      if (uid2.isNotEmpty && (_avatarPreset != null || _removePhoto)) {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid2)
            .set({
          if (_avatarPreset != null)
            'avatarPreset': _avatarPreset!.isEmpty
                ? FieldValue.delete()
                : _avatarPreset,
          if (_removePhoto && photoUrl.isEmpty)
            'photoUrl': FieldValue.delete(),
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 10));
      }
      _done();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.code == 'already-exists'
                  ? l.t('usernameTaken')
                  : e.message ?? l.t('postFailed'),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('postFailed'))),
        );
      }
    }
  }

  void _done() {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final saved = AppLocalizations.of(context).t('profileSaved');
    context.canPop() ? context.pop() : context.go(RoutePaths.profile);
    messenger.showSnackBar(SnackBar(content: Text(saved)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('editProfileTitle'))),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              children: [
                Center(
                  child: Stack(
                    children: [
                      // SP10: pratonton — gambar baharu > gambar sedia
                      // ada (jika tak dibuang) > preset > default.
                      if (_newAvatar != null)
                        FoodAvatar(spec: _newAvatar!, radius: 52)
                      else if (_newPhoto != null)
                        CircleAvatar(
                          radius: 52,
                          backgroundColor: AppColors.softYellow,
                          backgroundImage: FileImage(_newPhoto!),
                        )
                      else
                        MakanAvatar(
                          radius: 52,
                          photoUrl: _removePhoto ? null : _currentPhotoUrl,
                          presetId: _avatarPreset,
                          displayName: _nameController.text,
                        ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: InkWell(
                          onTap: _saving ? null : _avatarMenu,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(
                              color: AppColors.primaryRed,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.edit,
                                semanticLabel: l.t('avatarPickTitle'),
                                size: 18,
                                color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Center(
                  child: TextButton.icon(
                    onPressed: _saving ? null : _chooseAvatar,
                    icon: const Icon(Icons.face_outlined, size: 19),
                    label: Text(l.t('avatarPickTitle')),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  l.t('displayNameLabel'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameController,
                  maxLength: 30,
                  decoration: InputDecoration(
                    hintText: l.t('displayNameHint'),
                    filled: true,
                    fillColor: context.mm.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: context.mm.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: context.mm.border),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  l.t('usernameLabel'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _usernameController,
                  maxLength: 20,
                  decoration: InputDecoration(
                    prefixText: '@',
                    hintText: l.t('usernameHint'),
                    filled: true,
                    fillColor: context.mm.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: context.mm.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide:
                          BorderSide(color: context.mm.border),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(l.t('saveAction')),
                ),
              ],
            ),
    );
  }
}
