import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../core/own_data/own_data_place.dart';
import '../../core/providers.dart';
import '../../core/saved_places/saved_places.dart';
import 'saved_places_providers.dart';

/// "Simpan" action for a published outlet's details. The result is shown
/// inline because the details live in a modal sheet, where a snackbar of the
/// page underneath would be hidden.
class SaveOutletButton extends ConsumerStatefulWidget {
  const SaveOutletButton({super.key, required this.place});
  final OwnDataPlace place;
  @override
  ConsumerState<SaveOutletButton> createState() => _SaveOutletButtonState();
}

class _SaveOutletButtonState extends ConsumerState<SaveOutletButton> {
  bool _busy = false;
  String? _message;

  Future<void> _toggle({required bool saved}) async {
    if (_busy) return; // A second tap while writing never sends a second save.
    setState(() {
      _busy = true;
      _message = null;
    });
    final actions = ref.read(savedPlacesActionsProvider);
    String key;
    try {
      if (saved) {
        await actions.removeOutlet(widget.place.canonicalId);
        key = 'savedDoneRemoved';
      } else {
        final outcome = await actions.saveOutlet(widget.place);
        key = outcome == SaveOutcome.saved
            ? 'savedDoneSaved'
            : 'savedDoneAlready';
      }
    } on SavedPlacesError catch (e) {
      key = e.failure == SavedPlacesFailure.notSignedIn
          ? 'savedSignIn'
          : 'savedError';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _message = key;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (ref.watch(currentUidProvider).isEmpty ||
        ref.watch(savedPlacesStoreProvider) == null) {
      return Text(l.t('savedSignIn'));
    }
    final saved = ref.watch(savedOutletsProvider);
    final Widget action = saved.when(
      loading: () => FilledButton.icon(
        key: const Key('own-data-save'),
        onPressed: null,
        icon: const Icon(Icons.bookmark_border),
        label: Text(l.t('savedSave')),
      ),
      error: (_, __) => Text(l.t('savedLoadError')),
      data: (list) {
        final isSaved =
            list.any((o) => o.canonicalId == widget.place.canonicalId);
        if (!isSaved) {
          return FilledButton.icon(
            key: const Key('own-data-save'),
            onPressed: _busy ? null : () => _toggle(saved: false),
            icon: const Icon(Icons.bookmark_border),
            label: Text(l.t('savedSave')),
          );
        }
        return Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
              key: const Key('own-data-saved-state'),
              avatar: const Icon(Icons.bookmark, size: 18),
              label: Text(l.t('savedSaved')),
            ),
            TextButton(
              key: const Key('own-data-unsave'),
              onPressed: _busy ? null : () => _toggle(saved: true),
              child: Text(l.t('savedRemove')),
            ),
          ],
        );
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        action,
        if (_message case final key?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              l.t(key),
              key: const Key('own-data-save-message'),
            ),
          ),
      ],
    );
  }
}
