import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme.dart';

/// Kredit wajib bagi kedai data terbuka yang dipaparkan tanpa peta. Sebahagian
/// kedai dan waktunya daripada OpenStreetMap (ODbL), jadi pautannya ke syaratnya.
class ShopDataCredit extends StatelessWidget {
  const ShopDataCredit({super.key});

  static const text = '© OpenStreetMap contributors · Overture Maps';

  static final link = Uri.parse('https://www.openstreetmap.org/copyright');

  @override
  Widget build(BuildContext context) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const Key('shop-data-credit'),
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: context.mm.onCardMuted,
            textStyle: Theme.of(context).textTheme.bodySmall,
          ),
          onPressed: () => unawaited(launchUrl(link)),
          child: const Text(text),
        ),
      );
}
