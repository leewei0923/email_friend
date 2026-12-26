import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'storage.dart';

class MailController extends ChangeNotifier {
  MailController(this.store);
  final LocalStore store;
  Json state = {};
  String? storageError;
  final _written = <String, Map<String, String>>{};
  Future<void> _pending = Future.value();

  Json get account => state['account'] as Json;
  Json get sync => state['sync'] as Json;
  Json get sim => state['sim'] as Json;
  List<Json> get penpals => (state['penpals'] as List).cast<Json>();
  List<Json> get letters => (state['letters'] as List).cast<Json>();
  Iterable<Json> get receivedLetters =>
      letters.where((letter) => letter['direction'] != 'sent');
  Iterable<Json> get inboxLetters => receivedLetters.where(
    (letter) => !['archived', 'removed'].contains(letter['localFolder']),
  );
  Iterable<Json> get sentLetters =>
      letters.where((letter) => letter['direction'] == 'sent');
  List<Json> get drafts => (state['drafts'] as List).cast<Json>();

  Future<void> initialize({String? seedJson}) async {
    state = Json.from(
      jsonDecode(seedJson ?? await rootBundle.loadString('assets/seed.json'))
          as Map,
    );
    final stored = await store.readAll();
    for (final name in collections) {
      _written[name] = {
        for (final row in stored[name]!) row['id'] as String: jsonEncode(row),
      };
    }
    if (stored['settings']!.isNotEmpty) {
      for (final row in stored['settings']!) {
        state[row['id'] as String] = row['value'];
      }
      for (final name in ['penpals', 'letters', 'drafts']) {
        final rows = stored[name]!;
        rows.sort(
          (a, b) =>
              ((a['_order'] ?? 0) as int).compareTo((b['_order'] ?? 0) as int),
        );
        state[name] = rows;
      }
    }
    // Navigation and temporary simulation state never restore a half edited form.
    state['page'] = account['bound'] == true ? 'inbox' : 'bind';
    sync['syncing'] = false;
    await save();
  }

  bool knownEmail(String email) => penpals.any(
    (p) => (p['emails'] as List).any(
      (e) => (e as String).toLowerCase() == email.trim().toLowerCase(),
    ),
  );

  Future<void> save() {
    // Snapshot at enqueue time; a failed transaction is retried by the next save.
    final snapshot = <String, List<Json>>{
      'settings': [
        for (final key in ['theme', 'account', 'sync', 'sim', 'viewMode'])
          {'id': key, 'value': jsonDecode(jsonEncode(state[key]))},
      ],
      for (final name in ['penpals', 'letters', 'drafts'])
        name: [
          for (var i = 0; i < (state[name] as List).length; i++)
            {
              ...Json.from(jsonDecode(jsonEncode(state[name][i])) as Map),
              '_order': i,
            },
        ],
    };
    final completion = _pending.then((_) async {
      final upserts = <String, List<Json>>{};
      final deletes = <String, List<String>>{};
      final next = <String, Map<String, String>>{};
      for (final name in collections) {
        next[name] = {
          for (final row in snapshot[name]!)
            row['id'] as String: jsonEncode(row),
        };
        upserts[name] = snapshot[name]!
            .where(
              (row) => _written[name]?[row['id']] != next[name]![row['id']],
            )
            .toList();
        deletes[name] = (_written[name]?.keys ?? <String>[])
            .where((id) => !next[name]!.containsKey(id))
            .toList();
      }
      await store.commit(upserts, deletes);
      _written
        ..clear()
        ..addAll(next);
      if (storageError != null) {
        storageError = null;
        notifyListeners();
      }
    });
    _pending = completion.catchError((Object error) {
      storageError = '本地保存失败，请检查可用空间后重试。内容仍保留在当前页面。';
      notifyListeners();
    });
    return completion;
  }

  void changed() {
    unawaited(save().catchError((Object _) {}));
    notifyListeners();
  }

  Future<void> flush() => _pending;

  /// Persist local mail actions without dropping the message or attachments.
  /// Return the previous fields so an undo changes only the affected values.
  Future<Json> updateLetter(String id, Json fields) async {
    final letter = letters.where((letter) => letter['id'] == id).firstOrNull;
    if (letter == null) throw StateError('Letter no longer exists');
    final before = <String, dynamic>{
      for (final key in fields.keys) key: letter[key],
    };
    letter.addAll(fields);
    try {
      await save();
    } catch (_) {
      for (final key in fields.keys) {
        if (letter[key] == fields[key]) letter[key] = before[key];
      }
      notifyListeners();
      rethrow;
    }
    notifyListeners();
    return before;
  }

  /// Add stable demo records without replacing existing mail or preferences.
  Future<({int penpals, int letters, int drafts})> importDemoData({
    String? json,
  }) async {
    final demo = Json.from(
      jsonDecode(json ?? await rootBundle.loadString('assets/mock_mail.json'))
          as Map,
    );
    final oldPenpals = penpals;
    final oldLetters = letters;
    final oldDrafts = drafts;
    final knownIds = {
      for (final row in [...oldPenpals, ...oldLetters, ...oldDrafts]) row['id'],
    };
    final addresses = {
      for (final pal in oldPenpals)
        for (final email in pal['emails'] as List)
          email.toString().trim().toLowerCase(),
    };
    List<Json> records(String key) =>
        (demo[key] as List).map((row) => Json.from(row as Map)).toList();
    final extraPenpals = <Json>[];
    for (final pal in records('penpals')) {
      final emails = (pal['emails'] as List).map(
        (e) => e.toString().trim().toLowerCase(),
      );
      if (knownIds.contains(pal['id']) || emails.any(addresses.contains)) {
        continue;
      }
      knownIds.add(pal['id']);
      addresses.addAll(emails);
      extraPenpals.add(pal);
    }
    final extraLetters = <Json>[];
    for (final letter in records('letters')) {
      if (!knownIds.add(letter['id'])) continue;
      letter[letter['direction'] == 'sent' ? 'fromEmail' : 'toEmail'] =
          account['email'];
      extraLetters.add(letter);
    }
    final extraDrafts = <Json>[];
    for (final draft in records('drafts')) {
      if (knownIds.add(draft['id'])) extraDrafts.add(draft);
    }
    final counts = (
      penpals: extraPenpals.length,
      letters: extraLetters.length,
      drafts: extraDrafts.length,
    );
    if (counts.penpals + counts.letters + counts.drafts == 0) return counts;
    state['penpals'] = [...oldPenpals, ...extraPenpals];
    state['letters'] = [...oldLetters, ...extraLetters]
      ..sort(
        (a, b) => (b['fullTime'] as String).compareTo(a['fullTime'] as String),
      );
    state['drafts'] = [...oldDrafts, ...extraDrafts];
    try {
      await save();
    } catch (_) {
      state['penpals'] = oldPenpals;
      state['letters'] = oldLetters;
      state['drafts'] = oldDrafts;
      rethrow;
    }
    notifyListeners();
    return counts;
  }

  Future<void> deleteDraft(String id) async {
    final removed = drafts.where((d) => d['id'] == id).firstOrNull;
    if (removed == null) return;
    final old = List<Json>.from(drafts);
    state['drafts'] = drafts.where((d) => d['id'] != id).toList();
    try {
      await save();
    } catch (_) {
      state['drafts'] = old;
      rethrow;
    }
    notifyListeners();
    await store.deleteBlobs(
      (removed['attachments'] as List)
          .where((a) => a['blobId'] != null)
          .map((a) => a['blobId'] as String),
    );
  }

  Future<void> resetDemo() async {
    final blobIds = <String>[];
    for (final row in [...letters, ...drafts]) {
      for (final a in (row['attachments'] as List? ?? [])) {
        if (a['blobId'] != null) blobIds.add(a['blobId'] as String);
      }
    }
    state = Json.from(
      jsonDecode(await rootBundle.loadString('assets/seed.json')) as Map,
    );
    state['viewMode'] = 'full';
    await save();
    await store.deleteBlobs(blobIds);
    notifyListeners();
  }
}

bool validEmail(String value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim());
String newId(String prefix) =>
    '$prefix${DateTime.now().microsecondsSinceEpoch}';
String clock() {
  final d = DateTime.now();
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String failLabel(String status) => switch (status) {
  'network' => '网络断开未发出',
  'size' => '附件超限被拒（>20MB）',
  'bounce' => '收件地址不存在退信（550）',
  _ => '草稿',
};
