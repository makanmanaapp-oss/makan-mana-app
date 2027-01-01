/// Grup dalam Supabase MakanMana sendiri, untuk seorang pengguna.
///
/// Pelayan (`own_data_groups_v1`) menentukan siapa boleh melihat dan mengubah
/// apa. Dinding grup ialah siaran Threads biasa: lihat [OwnThreads.wall].
library;

import '../../../core/own_data/own_cache.dart';
import '../../../core/own_data/shop_submission.dart';
import '../../social/own/own_threads.dart';

typedef GroupMap = Map<String, dynamic>;

/// Yang hanya dilihat ahli. Kosong bagi yang bukan ahli.
typedef _Inside = ({
  List<GroupMap> members,
  List<GroupMap> status,
  List<GroupMap> polls,
});

/// Pautan jemputan yang sudah tamat tempoh, bukan yang tidak dikenali.
class InviteExpired implements Exception {
  const InviteExpired();

  /// Skrin pratonton membaca perkataan "expire".
  @override
  String toString() => 'invite link expired';
}

class OwnGroups extends OwnCache {
  OwnGroups({required this.threads, required this.ask, super.now})
      : super(uid: threads.uid, photos: threads.photos);

  final OwnThreads threads;
  final OwnAsk ask;

  static const invitePage = 'https://makanmana-c59f3.web.app/invite/';

  final _rows = <String, GroupMap>{};
  final _gone = <String>{};
  final _inside = <String, _Inside>{};
  final _found = <String, List<String>>{};
  List<String>? _mine;
  List<GroupMap>? _invites;
  List<GroupMap>? _bills;
  final _bill = <String, GroupMap>{};
  final _sessions = <String, GroupMap>{};

  static const _Inside _nothing = (members: [], status: [], polls: []);

  // ---------------------------------------------------------------- membaca

  /// ID grup saya, yang paling rancak dahulu.
  Stream<List<String>> mine() => watch('mine', () => _mine, _readMine);

  /// Jemputan yang menunggu jawapan saya.
  Stream<List<GroupMap>> invites() => watch('mine', () => _invites, _readMine);

  Future<void> _readMine() =>
      _once('mine', () async => _take(await ask('mine')));

  /// Satu pertanyaan walaupun beberapa bahagian skrin memintanya serentak.
  Future<void> _once(String key, Future<void> Function() read) =>
      _asking[key] ??= read().whenComplete(() {
        _asking.remove(key);
      });

  final _asking = <String, Future<void>>{};

  /// Apa yang sebuah grup kata tentang dirinya. Null jika ia tiada, sudah
  /// dipadam, atau peribadi dan saya bukan ahlinya.
  Stream<GroupMap?> group(String id) => watch<(GroupMap?,)>(
        'group:$id',
        () => _rows[id] != null
            ? (_rows[id],)
            : _gone.contains(id)
                ? (null,)
                : null,
        // Satu jawapan membawa semua grup saya, jadi setiap satu tidak ditanya.
        () => fresh('of:$id', OwnCache.together * 15)
            ? Future.value()
            : _mine?.contains(id) ?? false
                ? _readMine()
                : _open(id),
      ).map((row) => row.$1);

  Stream<List<GroupMap>> members(String id) =>
      _watchInside(id, (inside) => inside.members);
  Stream<List<GroupMap>> status(String id) =>
      _watchInside(id, (inside) => inside.status);
  Stream<List<GroupMap>> polls(String id) =>
      _watchInside(id, (inside) => inside.polls);

  Stream<List<GroupMap>> _watchInside(
          String id, List<GroupMap> Function(_Inside) pick) =>
      watch(
          'inside:$id',
          () => switch (_inside[id]) {
                final inside? => pick(inside),
                null => null,
              },
          () => _open(id));

  Future<void> _open(String id) => _once('open:$id', () async {
        try {
          _take(await ask('open', {'id': id}));
        } on ShopException catch (error) {
          if (error.problem != ShopProblem.unavailable) rethrow;
          _forget(id);
          tell();
        }
      });

  /// Peranan saya: owner, admin, member, viewer, atau null.
  Stream<String?> role(String id) =>
      group(id).map((row) => row?['role'] as String?).distinct();

  /// Alamat gambar grup yang sudah diketahui; tidak bertanya apa-apa.
  Stream<String?> picture(String id) => watch<(String?,)>(
          'of:$id:picture', () => (_picture(id),), () => Future.value())
      .map((url) => url.$1);

  String? _picture(String id) => (_rows[id] ??
      _invites
          ?.where((invite) => invite['groupId'] == id)
          .firstOrNull)?['imageUrl'] as String?;

  /// Grup awam: yang terbaharu, atau yang namanya mengandungi [term].
  Stream<List<GroupMap>> find([String term = '']) => watch('find:$term', () {
        if (_found[term] case final ids?) {
          return [
            for (final id in ids)
              if (_rows[id] case final row?) row,
          ];
        }
        return null;
      }, () async {
        final answer = _take(await ask('find', {'term': term}));
        _found[term] = [
          for (final row in OwnCache.maps(answer['groups'])) row['id'] as String
        ];
        tell();
      });

  /// Bil yang saya sertai, dalam grup atau tidak, yang baharu dahulu.
  Stream<List<GroupMap>> bills() =>
      watch('bills', () => _bills, () async => _take(await ask('bills')));

  Future<List<GroupMap>> allBills() async {
    _take(await ask('bills'));
    return _bills ?? const [];
  }

  Stream<GroupMap?> bill(String id) => watch<(GroupMap?,)>(
        'bill:$id',
        () => _bill[id] != null
            ? (_bill[id],)
            : _gone.contains(id)
                ? (null,)
                : null,
        () async {
          try {
            _take(await ask('bill', {'id': id}));
          } on ShopException catch (error) {
            if (error.problem != ShopProblem.unavailable) rethrow;
            _bill.remove(id);
            _gone.add(id);
            tell();
          }
        },
      ).map((bill) => bill.$1);

  /// Undian yang dibuka dengan kod.
  Stream<GroupMap> session(String id) => watch('session:$id',
      () => _sessions[id], () async => _take(await ask('session', {'id': id})));

  /// Baca semula apa yang sedang dipapar tentang sebuah grup.
  Future<void> refreshGroup(String id) => Future.wait([
        refresh(
            only: (key) =>
                key == 'inside:$id' || key == 'bills' || key == 'mine'),
        threads.refreshWall(id),
      ]);

  // --------------------------------------------------------------- mengubah

  Future<String> create({
    required String name,
    String emoji = '🍜',
    String description = '',
    String privacy = 'public',
  }) async {
    final answer = _take(await ask('create', {
      'name': name,
      'emoji': emoji,
      'description': description,
      'privacy': privacy,
    }));
    return (answer['group'] as GroupMap)['id'] as String;
  }

  Future<void> join(String id) => _do('join', {'id': id});

  Future<void> leave(String id) => _quit('leave', id);
  Future<void> remove(String id) => _quit('remove', id);

  Future<void> _quit(String action, String id) async {
    final answer = await ask(action, {'id': id});
    _forget(id);
    _take(answer);
    threads.wallClosed(id);
  }

  Future<void> edit(String id, Map<String, Object?> changes) =>
      _do('edit', {'id': id, ...changes});

  /// [role]: admin, member, viewer, atau owner untuk menyerahkan grup.
  Future<void> setRole(String id, String who, String role) =>
      _do('role', {'id': id, 'uid': who, 'role': role});

  Future<void> kick(String id, String who) =>
      _do('kick', {'id': id, 'uid': who});

  Future<void> invite(String id, String who) =>
      ask('invite', {'id': id, 'uid': who});

  Future<void> uninvite(String invite) => ask('uninvite', {'id': invite});

  Future<void> answer(String invite, {required bool accept}) =>
      _do('answer', {'id': invite, 'accept': accept});

  Future<List<GroupMap>> people(String id, String term) async => [
        for (final person in OwnCache.maps(
            (await ask('people', {'id': id, 'term': term}))['people']))
          data(person),
      ];

  /// Alamat penuh pautan jemputan baharu. Ia tidak dapat dibaca semula.
  Future<GroupMap> link(String id, {int days = 7, int? max}) async {
    final made = await ask(
        'link', {'id': id, 'days': days, if (max != null) 'max': max});
    return {...made, 'url': '$invitePage${made['token']}'};
  }

  Future<List<GroupMap>> links(String id) async =>
      OwnCache.maps((await ask('links', {'id': id}))['links']).toList();

  Future<void> unlink(String link) => ask('unlink', {'id': link});

  /// Grup di sebalik sebuah pautan.
  Future<GroupMap> peek(String token) async =>
      data(_notExpired(await ask('peek', {'token': token})));

  Future<String> enter(String token) async =>
      _take(_notExpired(await ask('enter', {'token': token})))['groupId']
          as String;

  static GroupMap _notExpired(GroupMap answer) =>
      answer['expired'] == true ? throw const InviteExpired() : answer;

  Future<String> addPoll(String id,
      {required String question,
      required String type,
      required List<String> options}) async {
    final answer = _take(await ask('poll', {
      'id': id,
      'question': question,
      'type': type,
      'options': options,
    }));
    return (answer['poll'] as GroupMap)['id'] as String;
  }

  Future<void> vote(String poll, String option) =>
      _do('vote', {'id': poll, 'option': option});

  Future<void> closePoll(String poll) => _do('close', {'id': poll});

  Future<void> setStatus(String id, Map<String, Object?> status) =>
      _do('status', {'id': id, 'status': status});

  /// Buka undian dengan kod; [options] ialah kedai (placeId, name, emoji,
  /// cuisine).
  Future<String> openSession(List<Map<String, Object?>> options) async =>
      (_take(await ask('session', {'options': options}))['poll']
          as GroupMap)['id'] as String;

  /// Null jika tiada undian dengan kod itu.
  Future<String?> sessionOf(String code) async {
    try {
      return (_take(await ask('session', {'code': code}))['poll']
          as GroupMap)['id'] as String;
    } on ShopException catch (error) {
      if (error.problem == ShopProblem.unavailable) return null;
      rethrow;
    }
  }

  Future<String> addBill(Map<String, Object?> bill) async =>
      (_take(await ask('bill', bill))['bill'] as GroupMap)['id'] as String;

  Future<void> pay(String bill, String name, String status) =>
      _do('pay', {'id': bill, 'name': name, 'status': status});

  Future<void> attach(String bill, String post) =>
      _do('attach', {'id': bill, 'post': post});

  Future<void> _do(String action, Map<String, Object?> item) async =>
      _take(await ask(action, item));

  // ----------------------------------------------------------- jawapan

  void _forget(String id) {
    _rows.remove(id);
    _inside[id] = _nothing;
    _gone.add(id);
    if (_mine case final mine? when mine.contains(id)) {
      _mine = [
        for (final other in mine)
          if (other != id) other
      ];
    }
  }

  /// Hanya senarai grup saya membawa kiraan ini; jawapan lain mengekalkannya.
  static const _counted = ['openPolls', 'openBills', 'latest'];

  /// Undian dan bil yang sudah dibaca penuh mengubah kiraan pada grupnya.
  void _recount() {
    for (final id in _mine ?? const <String>[]) {
      final row = _rows[id], polls = _inside[id]?.polls, bills = _bills;
      if (row == null) continue;
      _rows[id] = OwnCache.kept(row, {
        ...row,
        if (polls != null)
          'openPolls': polls.where((p) => p['status'] == 'open').length,
        if (bills != null)
          'openBills': bills
              .where((b) => b['groupId'] == id && b['status'] != 'settled')
              .length,
      });
    }
  }

  String _keepRow(GroupMap answer) {
    final id = answer['id'] as String, old = _rows[id];
    final row = data(answer);
    if (row['latest'] case final GroupMap latest) row['latest'] = data(latest);
    for (final key in _counted) {
      if (!answer.containsKey(key) && old?[key] != null) row[key] = old![key];
    }
    _gone.remove(id);
    received('of:$id');
    _rows[id] = OwnCache.kept(old, row);
    return id;
  }

  /// Simpan semua dalam satu jawapan, dan beritahu yang sedang memaparnya.
  GroupMap _take(GroupMap answer) {
    try {
      threads.take({'people': answer['people'] ?? const <Object?>[]});
      List<GroupMap> rows(String key) =>
          [for (final row in OwnCache.maps(answer[key])) data(row)];
      if (answer['group'] case final GroupMap group) {
        final id = _keepRow(group);
        // Bukan ahli hanya menerima grup itu sendiri.
        final old = _inside[id];
        _inside[id] = (
          members: OwnCache.kept(old?.members, rows('members')),
          status: OwnCache.kept(old?.status, rows('status')),
          polls: OwnCache.kept(old?.polls, rows('polls')),
        );
        received('inside:$id');
      }
      if (answer['groups'] case final List<Object?> groups) {
        final ids = [for (final row in OwnCache.maps(groups)) _keepRow(row)];
        // Hanya senarai grup saya datang bersama jemputan.
        if (answer.containsKey('invites')) {
          _mine = OwnCache.kept(_mine, ids);
          _invites = OwnCache.kept(_invites, rows('invites'));
          received('mine');
        }
      }
      if (answer['poll'] case final GroupMap poll) _keepPoll(data(poll));
      if (answer['bills'] != null) {
        _bills = OwnCache.kept(_bills, rows('bills'));
        for (final bill in _bills!) {
          _bill[bill['id'] as String] = bill;
        }
      }
      if (answer['bill'] case final GroupMap bill) _keepBill(data(bill));
      _recount();
    } on TypeError {
      throw const ShopException(ShopProblem.tryAgain);
    } on FormatException {
      throw const ShopException(ShopProblem.tryAgain);
    }
    tell();
    return answer;
  }

  void _keepPoll(GroupMap poll) {
    final id = poll['id'] as String, group = poll['groupId'];
    if (group == null) {
      _sessions[id] = OwnCache.kept(_sessions[id], poll);
      received('session:$id');
    } else if (_inside[group] case final inside?) {
      _inside[group as String] = (
        members: inside.members,
        status: inside.status,
        polls: _with(inside.polls, poll),
      );
    }
  }

  void _keepBill(GroupMap bill) {
    final id = bill['id'] as String;
    _bill[id] = bill;
    _gone.remove(id);
    received('bill:$id');
    if (_bills case final bills?) _bills = _with(bills, bill);
  }

  /// [item] di tempat lamanya, atau paling atas jika baharu.
  static List<GroupMap> _with(List<GroupMap> list, GroupMap item) {
    final at = list.indexWhere((other) => other['id'] == item['id']);
    return at < 0
        ? [item, ...list]
        : [...list.take(at), item, ...list.skip(at + 1)];
  }
}
