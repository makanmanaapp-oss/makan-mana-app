import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/localization/app_localizations.dart';
import '../../app/theme.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/own_data/keep_fresh.dart';
import '../../core/providers.dart';
import '../../core/utils/shop_labels.dart';
import '../../core/widgets/app_states.dart';
import '../social/social_providers.dart' show ownGroupsProvider;

/// 👥 Group Decision: buat sesi undian makan, kongsi kod,
/// semua orang undi, keputusan live. Buat sesi = Pro; sertai = semua.
class GroupDecisionScreen extends ConsumerStatefulWidget {
  const GroupDecisionScreen({super.key});

  @override
  ConsumerState<GroupDecisionScreen> createState() =>
      _GroupDecisionScreenState();
}

class _GroupDecisionScreenState
    extends ConsumerState<GroupDecisionScreen> {
  final _codeController = TextEditingController();
  bool _creating = false;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String _generateCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random();
    return List.generate(5, (i) => chars[r.nextInt(chars.length)]).join();
  }

  /// Buat sesi baru dari tempat sebenar berdekatan (Pro sahaja).
  Future<void> _createSession() async {
    final l = AppLocalizations.of(context);
    final plan = ref.read(userPlanProvider).valueOrNull ?? 'free'; // gagal-tertutup
    if (plan != 'pro') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.t('lockedPro'))),
      );
      context.push(RoutePaths.paywall);
      return;
    }
    setState(() => _creating = true);
    try {
      final outcome = await ref.read(nearbyPlacesProvider.future);
      final options = outcome.places
          .where((p) => p.isOpen)
          .take(4)
          .map((p) => {
                'placeId': p.placeId,
                'name': p.name,
                'emoji': p.emoji,
                'cuisine': shopTypeLabel(l, p),
              })
          .toList();
      if (options.length < 2) {
        throw Exception('Tidak cukup tempat berdekatan.');
      }
      final id = await ref.read(ownGroupsProvider)?.openSession(options) ??
          await _firebaseSession(options);
      if (mounted) {
        setState(() => _creating = false);
        context.push('/group-vote', extra: id);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _creating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.t('postFailed'))),
        );
      }
    }
  }

  Future<String> _firebaseSession(List<Map<String, Object?>> options) async =>
      (await FirebaseFirestore.instance.collection('group_sessions').add({
        'code': _generateCode(),
        'createdBy': ref.read(authRepositoryProvider).currentUser?.uid ?? '',
        'status': 'open',
        'options': options,
        'createdAt': FieldValue.serverTimestamp(),
      }))
          .id;

  Future<String?> _firebaseSessionOf(String code) async =>
      (await FirebaseFirestore.instance
              .collection('group_sessions')
              .where('code', isEqualTo: code)
              .limit(1)
              .get())
          .docs
          .firstOrNull
          ?.id;

  /// Sertai sesi dengan kod (percuma untuk semua).
  Future<void> _joinByCode() async {
    final l = AppLocalizations.of(context);
    final code = _codeController.text.trim().toUpperCase();
    if (code.length != 5) return;
    String? id, problem;
    try {
      final own = ref.read(ownGroupsProvider);
      id = await (own == null ? _firebaseSessionOf(code) : own.sessionOf(code));
      if (id == null) problem = 'sessionNotFound';
    } catch (_) {
      problem = 'sectionLoadFailed';
    }
    if (!mounted) return;
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l.t(problem))));
      return;
    }
    context.push('/group-vote', extra: id);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('proGroupTitle'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          const Center(
            child: Icon(Icons.how_to_vote_outlined,
                size: 56, color: AppColors.fadedText)),
          const SizedBox(height: 10),
          Center(
            child: Text(
              l.t('groupIntro'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: context.mm.onCardMuted,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _creating ? null : _createSession,
            icon: _creating
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.add_circle_outline, size: 20),
            label: Text(l.t('createSession')),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                  child: Divider(color: context.mm.border)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  l.t('orLabel'),
                  style: TextStyle(color: context.mm.onCardMuted),
                ),
              ),
              Expanded(
                  child: Divider(color: context.mm.border)),
            ],
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _codeController,
            textCapitalization: TextCapitalization.characters,
            maxLength: 5,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: 8,
            ),
            decoration: InputDecoration(
              hintText: 'KOD',
              counterText: '',
              filled: true,
              fillColor: context.mm.card,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide:
                    BorderSide(color: context.mm.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide:
                    BorderSide(color: context.mm.border),
              ),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _joinByCode,
            style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 50)),
            icon: const Icon(Icons.login, size: 20),
            label: Text(l.t('joinSession')),
          ),
        ],
      ),
    );
  }
}

/// Undian satu sesi pada pelayan sendiri.
final _ownSessionProvider = StreamProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, id) =>
        ref.watch(ownGroupsProvider)?.session(id) ?? const Stream.empty());

/// Skrin undian live satu sesi.
class GroupVoteScreen extends ConsumerWidget {
  const GroupVoteScreen({super.key, required this.sessionId});

  final String sessionId;

  Future<void> _vote(BuildContext context, WidgetRef ref, String placeId) async {
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (ref.read(ownGroupsProvider) case final own?) {
        await own.vote(sessionId, placeId);
        return;
      }
      final uid = ref.read(authRepositoryProvider).currentUser?.uid ?? '';
      await FirebaseFirestore.instance
          .collection('group_sessions')
          .doc(sessionId)
          .collection('votes')
          .doc(uid)
          .set({
        'uid': uid,
        'placeId': placeId,
        'votedAt': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l.t('postFailed'))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final own = ref.watch(ownGroupsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.t('voteTitle'))),
      body: own == null
          ? _firebase(context, ref)
          : KeepFresh(
              every: const Duration(seconds: 5),
              onTick: () => own.refresh(only: (key) => key == 'session:$sessionId'),
              child: ref.watch(_ownSessionProvider(sessionId)).when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (_, __) => AppErrorState(
                      message: l.t('sectionLoadFailed'),
                      retryLabel: l.t('retryAction'),
                      onRetry: () =>
                          ref.invalidate(_ownSessionProvider(sessionId)),
                    ),
                    data: (session) {
                      final options = (session['options'] as List)
                          .cast<Map<String, dynamic>>();
                      return GroupVoteList(
                        code: session['code'] as String,
                        options: options,
                        counts: {
                          for (final o in options)
                            o['placeId'] as String: o['votes'] as int,
                        },
                        myVote: session['myVote'] as String?,
                        onVote: (id) => _vote(context, ref, id),
                      );
                    },
                  ),
            ),
    );
  }

  Widget _firebase(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(authRepositoryProvider).currentUser?.uid ?? '';
    final doc = FirebaseFirestore.instance
        .collection('group_sessions')
        .doc(sessionId);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: doc.snapshots(),
      builder: (context, sessionSnap) {
        final session = sessionSnap.data?.data();
        if (session == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: doc.collection('votes').snapshots(),
          builder: (context, votesSnap) {
            final counts = <String, int>{};
            String? myVote;
            for (final v in votesSnap.data?.docs ?? const []) {
              final pid = v.data()['placeId'] as String? ?? '';
              counts[pid] = (counts[pid] ?? 0) + 1;
              if (v.id == uid) myVote = pid;
            }
            return GroupVoteList(
              code: session['code'] as String? ?? '',
              options: [
                for (final o in session['options'] as List? ?? const [])
                  Map<String, dynamic>.from(o as Map),
              ],
              counts: counts,
              myVote: myVote,
              onVote: (id) => _vote(context, ref, id),
            );
          },
        );
      },
    );
  }
}

/// Kod untuk dikongsi, kemudian setiap kedai dengan bilangan undinya.
class GroupVoteList extends StatelessWidget {
  const GroupVoteList({
    super.key,
    required this.code,
    required this.options,
    required this.counts,
    required this.myVote,
    required this.onVote,
  });

  final String code;
  final List<Map<String, dynamic>> options;
  final Map<String, int> counts;
  final String? myVote;
  final void Function(String placeId) onVote;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final total = counts.values.fold(0, (all, n) => all + n);
    String? leaderId;
    var leaderCount = 0;
    counts.forEach((id, n) {
      if (n > leaderCount) {
        leaderId = id;
        leaderCount = n;
      }
    });

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        // Kod sesi + kongsi ke WhatsApp.
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.softYellow,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment:
                      CrossAxisAlignment.start,
                  children: [
                    // SP10.5: kad KUNING B-style — teks gelap
                    // eksplisit (bukan token kad gelap).
                    Text(
                      l.t('sessionCode'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.mutedText,
                      ),
                    ),
                    Text(
                      code,
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 6,
                        color: AppColors.darkText,
                      ),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  try {
                    await SharePlus.instance.share(
                      ShareParams(
                        text:
                            '🗳️ Jom undi makan mana! Buka app '
                            'MakanMana > Group Decision > masukkan '
                            'kod: $code',
                      ),
                    );
                  } catch (_) {}
                },
                style: ElevatedButton.styleFrom(
                    minimumSize: const Size(88, 42)),
                icon: const Icon(Icons.share, size: 18),
                label: Text(l.t('shareCode')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '$total ${l.t('votesLabel')}',
          style: TextStyle(
            color: context.mm.onCardMuted,
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        const SizedBox(height: 10),
        ...options.map((o) {
          final pid = o['placeId'] as String;
          final count = counts[pid] ?? 0;
          final isMyVote = myVote == pid;
          final isLeader =
              pid == leaderId && leaderCount > 0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: InkWell(
              onTap: () => onVote(pid),
              borderRadius: BorderRadius.circular(18),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isMyVote
                      ? AppColors.softYellow
                      : context.mm.card,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isMyVote
                        ? AppColors.warmYellow
                        : context.mm.border,
                    width: isMyVote ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Text(o['emoji'] as String? ?? '🍽️',
                        style:
                            const TextStyle(fontSize: 28)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            o['name'] as String? ?? '',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            o['cuisine'] as String? ?? '',
                            style: TextStyle(
                              color: context.mm.onCardMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isLeader)
                      const Padding(
                        padding:
                            EdgeInsets.only(right: 6),
                        child: Icon(
                            Icons.emoji_events_outlined,
                            size: 18,
                            color: AppColors.warmYellow),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.primaryRed
                            .withValues(alpha: 0.1),
                        borderRadius:
                            BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryRed,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
        const SizedBox(height: 6),
        Text(
          l.t('voteHint'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.mm.onCardMuted,
            fontSize: 12.5,
          ),
        ),
      ],
    );
  }
}
