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
    return OwnDataExploreScreen(key: ValueKey(ref.watch(currentUidProvider)));
  }
}
