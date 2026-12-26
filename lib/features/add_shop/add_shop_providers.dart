import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/own_data/shop_submission.dart';
import '../../core/providers.dart';
import '../explore/own_data/own_data_map_providers.dart';

final shopSubmissionRepositoryProvider =
    Provider.autoDispose<ShopSubmissionRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return ShopSubmissionRepository(
    ref.watch(ownDataSettingsProvider),
    client,
    ref.watch(ownDataIdTokenProvider),
  );
});

/// Null untuk tetamu: tiada apa untuk ditanya.
final myShopsProvider = FutureProvider.autoDispose<MyShops?>((ref) async =>
    ref.watch(currentUidProvider).isEmpty
        ? null
        : ref.watch(shopSubmissionRepositoryProvider).mine());
