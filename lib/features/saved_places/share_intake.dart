import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';

/// Teks yang dikongsi dari aplikasi lain (menu Kongsi Android). Sisi natif
/// menyimpannya sekali dan melupakannya sebaik diambil.
class ShareIntake {
  static const _channel = MethodChannel('makanmana/share_intake');

  Future<String?> take() async {
    try {
      final text = await _channel.invokeMethod<String>('takeSharedText');
      return text == null || text.trim().isEmpty ? null : text;
    } on MissingPluginException {
      return null; // iOS, web dan ujian: tiada menu Kongsi masuk.
    } on PlatformException {
      return null;
    }
  }

  void listen(void Function() onReady) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'sharedTextReady') onReady();
      });

  void stop() => _channel.setMethodCallHandler(null);
}

final shareIntakeProvider = Provider<ShareIntake>((ref) => ShareIntake());

/// Dipasang dalam rangka yang sudah log masuk, jadi pautan yang dikongsi
/// sebelum log masuk menunggu sehingga ada akaun untuk menyimpannya.
class ShareIntakeListener extends ConsumerStatefulWidget {
  const ShareIntakeListener({
    super.key,
    required this.onShared,
    required this.child,
  });

  final void Function(String text) onShared;
  final Widget child;

  @override
  ConsumerState<ShareIntakeListener> createState() =>
      _ShareIntakeListenerState();
}

class _ShareIntakeListenerState extends ConsumerState<ShareIntakeListener> {
  late final ShareIntake _intake = ref.read(shareIntakeProvider);

  @override
  void initState() {
    super.initState();
    _intake.listen(() => unawaited(_drain()));
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_drain()));
  }

  Future<void> _drain() async {
    if (!mounted || ref.read(currentUidProvider).isEmpty) return;
    final text = await _intake.take();
    if (text != null && mounted) widget.onShared(text);
  }

  @override
  void dispose() {
    _intake.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
