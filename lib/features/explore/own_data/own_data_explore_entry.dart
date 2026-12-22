import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../explore_screen.dart';
import 'own_data_map_providers.dart';
import 'own_data_explore_screen.dart';

class OwnDataExploreEntry extends ConsumerWidget {
  const OwnDataExploreEntry({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(ownDataSettingsProvider).enabled) {
      return const ExploreScreen();
    }
    final uid = ref.watch(currentUidProvider);
    // D1: between Firebase sign-out and the login navigation the UID is empty.
    // Re-keying here used to build a brand-new MapLibreMap in the kept-alive,
    // off-screen Explore page, which the logout navigation then disposed before
    // its platform view existed. maplibre_gl throws from dispose in that case,
    // aborting the frame's unmounting and leaving the shell's GlobalKey behind,
    // so the next sign-in showed an error screen in every branch. A signed-out
    // session never needs the map; it is rebuilt for the next account.
    if (ref.watch(firebaseReadyProvider) && uid.isEmpty) {
      return const SizedBox.shrink();
    }
    return OwnDataExploreScreen(key: ValueKey(uid));
  }
}
