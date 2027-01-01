import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/makan_avatar.dart';
import '../food_profile.dart';
import '../social_providers.dart' show ownThreadsProvider;

/// Sebutan yang sedang ditaip: `@` di awal perkataan hingga kursor.
({int start, String term})? mentionAt(TextEditingValue value) {
  final cursor = value.selection.baseOffset;
  if (!value.selection.isCollapsed || cursor < 0) return null;
  final match = RegExp(r'(?:^|[^A-Za-z0-9_.@])@([A-Za-z0-9_.]{2,20})$')
      .firstMatch(value.text.substring(0, cursor));
  if (match == null) return null;
  final term = match[1]!;
  return (start: cursor - term.length - 1, term: term);
}

/// Cadangan orang semasa menaip @nama; kosong pada masa lain.
class MentionBar extends ConsumerStatefulWidget {
  const MentionBar({super.key, required this.controller});

  final TextEditingController controller;

  @override
  ConsumerState<MentionBar> createState() => _MentionBarState();
}

class _MentionBarState extends ConsumerState<MentionBar> {
  Timer? _wait;
  String _term = '';
  List<FoodProfile> _people = const [];

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    _wait?.cancel();
    widget.controller.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final term = mentionAt(widget.controller.value)?.term.toLowerCase() ?? '';
    if (term == _term) return;
    _term = term;
    _wait?.cancel();
    if (term.isEmpty) {
      if (_people.isNotEmpty) setState(() => _people = const []);
      return;
    }
    _wait = Timer(const Duration(milliseconds: 350), () => _find(term));
  }

  Future<void> _find(String term) async {
    final own = ref.read(ownThreadsProvider);
    if (own == null) return;
    List<FoodProfile> found;
    try {
      found = await own.matches(term);
    } catch (_) {
      return; // Cadangan sahaja: menaip nama penuh tetap menjadi.
    }
    if (!mounted || term != _term) return;
    setState(() => _people = [
          for (final person in found)
            if (person.uid != own.uid && (person.username ?? '').isNotEmpty)
              person,
        ].take(6).toList());
  }

  void _pick(FoodProfile person) {
    final value = widget.controller.value, at = mentionAt(value);
    if (at == null) return;
    final name = '@${person.username} ';
    final text =
        value.text.replaceRange(at.start, value.selection.baseOffset, name);
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: at.start + name.length),
    );
  }

  @override
  Widget build(BuildContext context) => _people.isEmpty
      ? const SizedBox.shrink()
      : Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                for (final person in _people)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: InkWell(
                      onTap: () => _pick(person),
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.fromLTRB(6, 4, 14, 4),
                        decoration: BoxDecoration(
                          color: AppColors.threadsBg,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppColors.threadsBorder),
                        ),
                        child: Row(
                          children: [
                            MakanAvatar(
                              radius: 16,
                              photoUrl: person.photoUrl,
                              presetId: person.avatarPreset,
                              displayName: person.displayName,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '@${person.username}',
                              style: TextStyle(
                                color: AppColors.threadsText,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ));
}
