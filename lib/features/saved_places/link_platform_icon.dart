import 'package:flutter/material.dart';

import '../../core/saved_places/link_platform.dart';

IconData linkPlatformIcon(LinkPlatform platform) => switch (platform) {
      LinkPlatform.tiktok => Icons.tiktok,
      LinkPlatform.instagram => Icons.camera_alt_outlined,
      LinkPlatform.facebook => Icons.facebook,
      LinkPlatform.threads => Icons.alternate_email,
      LinkPlatform.youtube => Icons.play_circle_outline,
      LinkPlatform.xiaohongshu => Icons.menu_book_outlined,
      LinkPlatform.other => Icons.link,
    };
