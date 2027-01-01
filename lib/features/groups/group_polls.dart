import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/providers.dart';
import '../../core/utils/clean_words.dart';
import '../social/social_providers.dart';
import 'group_providers.dart';
import 'group_try.dart';

/// Jenis undian grup + label.
const kPollTypes = <String>[
  'restaurant',
  'cuisine',
  'time',
  'budget',
  'menu',
  'location',
  'health_friendly',
];

String pollTypeLabel(AppLocalizations l, String type) => switch (type) {
      'restaurant' => l.t('pollRestaurant'),
      'cuisine' => l.t('pollCuisine'),
      'time' => l.t('pollTime'),
      'budget' => l.t('pollBudget'),
      'menu' => l.t('pollMenu'),
      'location' => l.t('pollLocation'),
      'health_friendly' => l.t('pollHealth'),
      _ => type,
    };

/// Skrin cipta undian (halaman penuh - lebih boleh dipercayai untuk borang
/// dengan papan kekunci berbanding modal bottom sheet).
Future<void> showCreatePollSheet(BuildContext context, String groupId) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (ctx) => _CreatePollSheet(groupId: groupId),
  ));
}

class _CreatePollSheet extends ConsumerStatefulWidget {
  const _CreatePollSheet({required this.groupId});
  final String groupId;

  @override
  ConsumerState<_CreatePollSheet> createState() => _CreatePollSheetState();
}

class _CreatePollSheetState extends ConsumerState<_CreatePollSheet> {
  final _question = TextEditingController();
  final _options = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];
  String _type = 'restaurant';
  bool _sending = false;

  @override
  void dispose() {
    _question.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _create() async {
    final l = AppLocalizations.of(context);
    final opts = _options
        .map((c) => c.text.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (_question.text.trim().length < 2 || opts.length < 2) return;
    if (stopFoulWords(context, [_question.text, ...opts])) return;
    setState(() => _sending = true);
    try {
      await ref.read(socialServiceProvider).createGroupPoll(
            groupId: widget.groupId,
            question: _question.text.trim(),
            type: _type,
            options: opts,
          );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l.t('postFailed'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: context.mm.appBackground,
      appBar: AppBar(
        backgroundColor: context.mm.appBackground,
        title: Text(l.t('createPoll')),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                    const SizedBox(height: 2),
                    TextField(
                      controller: _question,
                      maxLength: 120,
                      decoration: InputDecoration(
                        hintText: l.t('pollQuestionHint'),
                        filled: true,
                        fillColor: context.mm.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(l.t('pollType'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in kPollTypes)
                          ChoiceChip(
                            selected: _type == t,
                            label: Text(pollTypeLabel(l, t)),
                            selectedColor: AppColors.primaryRed,
                            labelStyle: TextStyle(
                                color: _type == t
                                    ? Colors.white
                                    : context.mm.chipText,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700),
                            onSelected: (_) => setState(() => _type = t),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(l.t('pollOptions'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13)),
                    const SizedBox(height: 8),
                    for (var i = 0; i < _options.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
                          controller: _options[i],
                          maxLength: 60,
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: '${l.t('pollOption')} ${i + 1}',
                            filled: true,
                            fillColor: context.mm.card,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                    if (_options.length < 8)
                      TextButton.icon(
                        onPressed: () => setState(
                            () => _options.add(TextEditingController())),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(l.t('addOption')),
                      ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _sending ? null : _create,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryRed,
                      minimumSize: const Size(0, 50),
                    ),
                    child: _sending
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : Text(l.t('createPoll'),
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
  }
}

/// Kad undian dengan bar keputusan + undi.
class PollCard extends ConsumerWidget {
  const PollCard({super.key, required this.groupId, required this.poll});

  final String groupId;
  final Map<String, dynamic> poll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final pollId = poll['id'] as String;
    final options = ((poll['options'] as List?) ?? const [])
        .map((e) => (e as Map).cast<String, dynamic>())
        .toList();
    final total = (poll['totalVotes'] as num?)?.toInt() ?? 0;
    final isOpen = (poll['status'] as String?) == 'open';
    final myVote =
        ref.watch(myPollVoteProvider((groupId: groupId, pollId: pollId)))
            .valueOrNull; // hiasan: tanpa undi saya, tiada sorotan
    // Pembuatnya, atau yang menjaga grup.
    final mayClose = poll['createdBy'] ==
            ref.watch(authRepositoryProvider).currentUser?.uid ||
        const {'owner', 'admin'}
            .contains(ref.watch(myGroupRoleProvider(groupId)).valueOrNull);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.threadsSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.threadsBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.softYellow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(pollTypeLabel(l, poll['type'] as String? ?? ''),
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.darkText)),
              ),
              const Spacer(),
              if (!isOpen)
                Text(l.t('pollClosed'),
                    style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.threadsMuted,
                        fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 10),
          Text(poll['question'] as String? ?? '',
              style: TextStyle(
                  color: AppColors.threadsText,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          for (final opt in options)
            _optionBar(context, ref, opt, total, myVote, isOpen, pollId),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text('$total ${l.t('votesLabel')}',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.threadsMuted)),
              ),
              if (isOpen && mayClose)
                TextButton(
                  onPressed: () => _close(context, ref, pollId),
                  style: TextButton.styleFrom(
                      foregroundColor: AppColors.threadsText,
                      minimumSize: const Size(48, 44)),
                  child: Text(l.t('pollCloseAction')),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Undian yang ditutup tidak boleh dibuka semula, jadi ditanya dahulu.
  Future<void> _close(
      BuildContext context, WidgetRef ref, String pollId) async {
    final l = AppLocalizations.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l.t('pollCloseAction')),
        content: Text(l.t('pollCloseConfirm')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(l.t('cancelAction'))),
          FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(l.t('pollCloseAction'))),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    await tryForUser(context,
        () => ref.read(socialServiceProvider).closeGroupPoll(groupId, pollId));
  }

  Widget _optionBar(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> opt,
    int total,
    String? myVote,
    bool isOpen,
    String pollId,
  ) {
    final key = opt['key'] as String;
    final votes = (opt['votes'] as num?)?.toInt() ?? 0;
    final pct = total == 0 ? 0.0 : votes / total;
    final selected = myVote == key;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: isOpen
            ? () => tryForUser(
                context,
                () => ref
                    .read(socialServiceProvider)
                    .voteGroupPoll(groupId, pollId, key))
            : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.threadsBg,
            borderRadius: BorderRadius.circular(12),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected
                    ? AppColors.primaryRed
                    : AppColors.threadsBorder),
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              // Bar peratus.
              Positioned.fill(
                child: FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: pct.clamp(0.0, 1.0),
                  child: ColoredBox(
                    color: (selected
                            ? AppColors.primaryRed
                            : AppColors.threadsMuted)
                        .withValues(alpha: 0.25),
                  ),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    if (selected)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.check_circle,
                            size: 16, color: AppColors.primaryRed),
                      ),
                    Expanded(
                      child: Text(opt['label'] as String? ?? '',
                          style: TextStyle(
                              color: AppColors.threadsText,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w600,
                              fontSize: 13.5)),
                    ),
                    const SizedBox(width: 8),
                    Text('${(pct * 100).round()}%',
                        style: TextStyle(
                            color: AppColors.threadsText,
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
