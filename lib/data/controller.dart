import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'storage.dart';
import 'legacy_demo.dart';
import 'mail_transport.dart';
import 'credentials.dart';

class MailController extends ChangeNotifier {
  MailController(
    this.store, {
    MailTransport? transport,
    CredentialStore? credentials,
    this.autoSync = true,
  }) : transport = transport ?? MailTransport.create(),
       credentials = credentials ?? const SecureCredentialStore();
  final LocalStore store;
  final MailTransport transport;
  final CredentialStore credentials;
  final bool autoSync;
  bool _syncBusy = false, _readBusy = false, _sending = false, _binding = false;
  int _accountEpoch = 0;
  Json state = {};
  String? storageError;
  final _written = <String, Map<String, String>>{};
  Future<void> _pending = Future.value();

  Json get account => state['account'] as Json;
  Json get sync => state['sync'] as Json;
  List<Json> get penpals => (state['penpals'] as List).cast<Json>();
  List<Json> get letters => (state['letters'] as List).cast<Json>();
  Iterable<Json> get receivedLetters => letters.where(
    (letter) => letter['direction'] != 'sent' && _belongsToAccount(letter),
  );
  Iterable<Json> get inboxLetters => receivedLetters.where(
    (letter) => !['archived', 'removed'].contains(letter['localFolder']),
  );
  Iterable<Json> get sentLetters => letters.where(
    (letter) => letter['direction'] == 'sent' && _belongsToAccount(letter),
  );
  List<Json> get drafts => (state['drafts'] as List).cast<Json>();

  Future<void> initialize({String? seedJson}) async {
    final defaults = Json.from(
      jsonDecode(seedJson ?? await rootBundle.loadString('assets/seed.json'))
          as Map,
    );
    state = Json.from(defaults);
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
    final loaded = state;
    if (seedJson == null) state = withoutLegacyDemo(state, defaults);
    // Never auto-retry a delivery interrupted before its receipt was persisted.
    for (final draft in drafts) {
      if (draft['deliveryState'] == 'sending') {
        draft.addAll({
          'deliveryState': 'unknown',
          'status': 'unknown',
          'reason': '上次发送结果尚未确认，请先在 QQ 邮箱“已发送”中核对，避免重复发送。',
        });
      }
    }
    // Navigation and temporary simulation state never restore a half edited form.
    state['page'] = account['bound'] == true ? 'inbox' : 'bind';
    sync['syncing'] = false;
    try {
      await save();
    } catch (_) {
      state = loaded;
      rethrow;
    }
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
        for (final key in [
          'theme',
          'account',
          'sync',
          'viewMode',
          if (state['profileCard'] is Map) 'profileCard',
        ])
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
    final updates = <String, dynamic>{
      ...fields,
      if (fields.containsKey('unread') && letter['remoteUid'] != null)
        'readPending': true,
    };
    final before = <String, dynamic>{
      for (final key in updates.keys) key: letter[key],
    };
    letter.addAll(updates);
    try {
      await save();
    } catch (_) {
      for (final key in updates.keys) {
        if (letter[key] == updates[key]) letter[key] = before[key];
      }
      notifyListeners();
      rethrow;
    }
    notifyListeners();
    return before;
  }

  bool _belongsToAccount(Json row) =>
      row['accountEmail'] == null ||
      row['accountEmail'] == (account['email'] as String).toLowerCase();

  Future<String> _authorization(MailSettings settings) async {
    if (!transport.supported) {
      throw const MailFailure(
        '请使用原生客户端连接邮箱；浏览器不支持直连 IMAP/SMTP',
        kind: 'unsupported',
      );
    }
    String? code;
    try {
      code = await credentials.read(settings.credentialKey);
    } catch (_) {
      throw const MailFailure('无法读取系统安全存储，请解锁设备后重试', kind: 'credentials');
    }
    if (code == null || code.isEmpty) {
      throw const MailFailure('尚未保存邮箱授权码，请重新绑定邮箱', kind: 'auth');
    }
    return code;
  }

  Future<void> restoreAuthorization() async {
    if (account['bound'] != true || !transport.supported) return;
    try {
      await _authorization(MailSettings(account));
    } on MailFailure catch (error) {
      if (error.kind == 'auth') {
        account['authExpired'] = true;
        await save();
      }
    }
  }

  Future<void> bindAccount(Json configuration, String authorizationCode) async {
    if (_binding) throw const MailFailure('邮箱正在验证，请稍后再试');
    _binding = true;
    try {
      await _bindAccount(configuration, authorizationCode);
    } finally {
      _binding = false;
    }
  }

  Future<void> _bindAccount(
    Json configuration,
    String authorizationCode,
  ) async {
    if (_syncBusy || _sending || _readBusy) {
      throw const MailFailure('邮箱操作正在进行，请稍后再绑定');
    }
    final settings = MailSettings(configuration)..validate();
    final code = authorizationCode.replaceAll(RegExp(r'\s'), '');
    if (code.isEmpty) {
      throw const MailFailure('请填写客户端授权码，不是邮箱登录密码', kind: 'auth');
    }
    if (!transport.supported) {
      throw const MailFailure('浏览器不能直连邮箱，请在原生客户端中绑定', kind: 'unsupported');
    }
    await transport.verify(settings, code);
    final previous = Json.from(account);
    String? previousCode;
    try {
      previousCode = await credentials.read(settings.credentialKey);
      await credentials.write(settings.credentialKey, code);
    } catch (_) {
      throw const MailFailure('授权码无法保存到系统安全存储，账号未绑定', kind: 'credentials');
    }
    state['account'] = {
      for (final key in [
        'provider',
        'imapHost',
        'imapPort',
        'smtpHost',
        'smtpPort',
        'ssl',
      ])
        key: configuration[key],
      'email': settings.email,
      'bound': true,
      'authExpired': false,
      'connectionMode': 'imap-smtp',
    };
    try {
      await save();
    } catch (_) {
      state['account'] = previous;
      try {
        if (previousCode == null) {
          await credentials.delete(settings.credentialKey);
        } else {
          await credentials.write(settings.credentialKey, previousCode);
        }
      } catch (_) {
        /* Never copy credentials to the database as a fallback. */
      }
      throw const MailFailure('账号配置保存失败，请重试', kind: 'storage');
    }
    _accountEpoch++;
    if (previous['email'] != null &&
        previous['email'] != '' &&
        MailSettings(previous).credentialKey != settings.credentialKey) {
      try {
        await credentials.delete(MailSettings(previous).credentialKey);
      } catch (_) {
        /* Old key is never used for the new configuration. */
      }
    }
    notifyListeners();
  }

  Future<void> unbindAccount() async {
    if (_syncBusy || _sending || _readBusy || _binding) {
      throw const MailFailure('邮箱操作正在进行，请稍后再解绑');
    }
    final settings = MailSettings(account);
    try {
      await credentials.delete(settings.credentialKey);
    } catch (_) {
      throw const MailFailure('无法移除安全存储中的授权码，请重试', kind: 'credentials');
    }
    _accountEpoch++;
    account['bound'] = false;
    account['authExpired'] = true;
    await save();
    notifyListeners();
  }

  Future<void> diagnoseConnection() async {
    if (_binding) throw const MailFailure('邮箱正在验证，请稍后再诊断');
    final settings = MailSettings(account)..validate();
    final code = await _authorization(settings);
    try {
      await transport.verify(settings, code);
    } on MailFailure catch (error) {
      if (error.kind == 'auth') {
        account['authExpired'] = true;
        changed();
      }
      rethrow;
    }
    account['authExpired'] = false;
    await save();
    notifyListeners();
  }

  Future<void> flushReadFlags() async {
    if (_readBusy || _binding || account['bound'] != true) return;
    final pending = receivedLetters
        .where((row) => row['readPending'] == true)
        .toList();
    if (pending.isEmpty) return;
    _readBusy = true;
    final epoch = _accountEpoch;
    try {
      final settings = MailSettings(account);
      final code = await _authorization(settings);
      for (final row in pending) {
        final unread = row['unread'];
        await transport.markRead(settings, code, row, unread != true);
        if (epoch != _accountEpoch) return;
        if (row['unread'] == unread) row['readPending'] = false;
      }
      await save();
    } finally {
      _readBusy = false;
    }
  }

  Future<List<String>> syncMailbox() async {
    if (_binding) throw const MailFailure('正在验证邮箱，请稍后同步');
    if (_syncBusy) return [];
    if (account['bound'] != true) {
      throw const MailFailure('请先绑定 QQ 邮箱', kind: 'auth');
    }
    _syncBusy = true;
    final epoch = _accountEpoch;
    try {
      final settings = MailSettings(account)..validate();
      final code = await _authorization(settings);
      await flushReadFlags();
      final active = penpals.where((pal) => pal['paused'] != true).toList();
      final remote = active.isEmpty
          ? <Json>[]
          : await transport.receive(
              settings,
              code,
              active,
              knownIds: receivedLetters
                  .map((row) => row['id'] as String)
                  .toSet(),
            );
      if (epoch != _accountEpoch) return [];
      final beforeLetters = List<Json>.from(letters);
      final beforeSync = Json.from(sync);
      final next = letters.map(Json.from).toList();
      final unreadIds = <String>[];
      for (final item in remote) {
        if (item['accountEmail'] != settings.email) continue;
        final index = next.indexWhere((row) => row['id'] == item['id']);
        if (index < 0) {
          final allowed = penpals.any(
            (pal) =>
                pal['paused'] != true &&
                (pal['emails'] as List).any(
                  (email) =>
                      email.toString().trim().toLowerCase() ==
                      (item['fromEmail'] as String? ?? '').trim().toLowerCase(),
                ) &&
                (item['subject'] as String? ?? '').contains(
                  pal['keyword'] as String? ?? '',
                ),
          );
          if (!allowed) continue;
          next.add(item);
        } else {
          final existing = next[index];
          next[index] = {
            ...existing,
            ...item,
            if (existing['readPending'] == true) 'unread': existing['unread'],
            'starred': existing['starred'],
            'localFolder': existing['localFolder'],
          };
        }
        final updated = index < 0 ? next.last : next[index];
        if (updated['unread'] == true &&
            !['archived', 'removed'].contains(updated['localFolder'])) {
          unreadIds.add(updated['id'] as String);
        }
      }
      next.sort(
        (a, b) => (b['fullTime'] as String? ?? '').compareTo(
          a['fullTime'] as String? ?? '',
        ),
      );
      state['letters'] = next;
      sync.addAll({
        'lastText': '刚刚同步',
        'lastAt': DateTime.now().toIso8601String(),
      });
      try {
        await save();
      } catch (_) {
        state['letters'] = beforeLetters;
        state['sync'] = beforeSync;
        rethrow;
      }
      notifyListeners();
      return unreadIds;
    } on MailFailure catch (error) {
      if (error.kind == 'auth') {
        account['authExpired'] = true;
        changed();
      }
      rethrow;
    } finally {
      _syncBusy = false;
    }
  }

  Future<Uint8List> attachmentBytes(Json letter, Json attachment) async {
    final storedAttachment =
        (letter['attachments'] as List)
            .cast<Json>()
            .where(
              (row) =>
                  (attachment['remotePart'] != null &&
                      row['remotePart'] == attachment['remotePart']) ||
                  (attachment['blobId'] != null &&
                      row['blobId'] == attachment['blobId']),
            )
            .firstOrNull ??
        attachment;
    final blobId = storedAttachment['blobId'] as String?;
    if (blobId != null) {
      final bytes = await store.getBlob(blobId);
      if (bytes != null) return bytes;
    }
    if (attachment['remotePart'] == null || letter['remoteUid'] == null) {
      throw const MailFailure('附件缺少文件内容，请重新选择实际文件');
    }
    final settings = MailSettings(account);
    if (letter['accountEmail'] != settings.email) {
      throw const MailFailure('请先切换到这封信所属的邮箱');
    }
    final bytes = await transport.download(
      settings,
      await _authorization(settings),
      letter,
      attachment,
    );
    final id = newId('remote-file');
    await store.putBlob(id, bytes);
    final old = storedAttachment['blobId'];
    final cacheMB = sync['cacheMB'];
    storedAttachment['blobId'] = id;
    try {
      sync['cacheMB'] = await store.blobSize() / (1024 * 1024);
      await save();
    } catch (_) {
      storedAttachment['blobId'] = old;
      sync['cacheMB'] = cacheMB;
      try {
        await store.deleteBlobs([id]);
      } catch (_) {
        /* Metadata was not committed. */
      }
      rethrow;
    }
    notifyListeners();
    return bytes;
  }

  Future<void> sendDraft(
    Json source, {
    bool addPenpal = false,
    String nickname = '',
  }) async {
    if (_binding) throw const MailFailure('正在验证邮箱，请稍后发送');
    if (_sending) throw const MailFailure('信件正在发送，请勿重复点击');
    if (account['bound'] != true) {
      throw const MailFailure('请先绑定 QQ 邮箱', kind: 'auth');
    }
    if (!_belongsToAccount(source)) throw const MailFailure('请切换到草稿所属的邮箱再发送');
    if (sentLetters.any((row) => row['id'] == 'sent:${source['id']}')) return;
    final existing = drafts
        .where((row) => row['id'] == source['id'])
        .firstOrNull;
    final phase = existing?['deliveryState'];
    if (phase == 'unknown' || phase == 'sending') {
      throw const MailFailure(
        '这封信的发送结果尚未确认，请先到 QQ 邮箱核对。确认未发送后可另写一封。',
        kind: 'unknown',
      );
    }
    _sending = true;
    try {
      final settings = MailSettings(account)..validate();
      final id = source['id'] as String? ?? newId('d');
      final messageId =
          existing?['outgoingMessageId'] as String? ??
          '<${newId('letter')}@${settings.email.split('@').last}>';
      final draft = <String, dynamic>{
        ...source,
        'id': id,
        'accountEmail': settings.email,
        'outgoingMessageId': messageId,
        'deliveryState': phase ?? 'draft',
      };
      final to = (draft['toEmail'] as String).trim();
      if (!validEmail(to) || RegExp(r'[\r\n<>]').hasMatch(to)) {
        throw const MailFailure('请填写有效的收件人邮箱');
      }
      final files = <OutgoingAttachment>[];
      if (phase != 'accepted') {
        final code = await _authorization(settings);
        var total = 0;
        for (final attachment in (draft['attachments'] as List).cast<Json>()) {
          if (attachment['blobId'] == null) {
            throw const MailFailure('附件没有实际文件内容，请移除后重新选择', kind: 'attachment');
          }
          final bytes = await store.getBlob(attachment['blobId'] as String);
          if (bytes == null) {
            throw const MailFailure('附件文件已丢失，请移除后重新选择', kind: 'attachment');
          }
          total += bytes.length;
          if (total > 20 * 1024 * 1024) {
            throw const MailFailure('附件超过 20 MB 上限，请移除部分附件', kind: 'size');
          }
          files.add(
            OutgoingAttachment(
              attachment['name'] as String,
              bytes,
              attachment['mimeType'] as String? ?? 'application/octet-stream',
            ),
          );
        }
        final previousDrafts = List<Json>.from(drafts);
        draft.addAll({
          'deliveryState': 'sending',
          'status': 'draft',
          'reason': '',
        });
        state['drafts'] = [draft, ...drafts.where((row) => row['id'] != id)];
        try {
          await save();
        } catch (_) {
          state['drafts'] = previousDrafts;
          rethrow;
        }
        try {
          await transport.send(
            settings,
            code,
            OutgoingMail(
              to: to,
              toName: draft['toName'] as String? ?? '',
              subject: draft['subject'] as String? ?? '',
              body: draft['body'] as String,
              messageId: messageId,
              attachments: files,
            ),
          );
        } on MailFailure catch (error) {
          draft.addAll({
            'deliveryState': error.uncertain ? 'unknown' : 'failed',
            'status': error.kind,
            'reason': error.message,
          });
          try {
            await save();
          } catch (_) {
            /* Draft remains in memory; disk still has the guarded sending state. */
          }
          if (error.kind == 'auth') account['authExpired'] = true;
          notifyListeners();
          rethrow;
        }
        draft.addAll({
          'deliveryState': 'accepted',
          'sentAt': DateTime.now().toIso8601String(),
        });
      } else {
        draft.addAll({
          'deliveryState': 'accepted',
          'sentAt': existing?['sentAt'],
        });
      }
      final oldLetters = List<Json>.from(letters);
      final oldPenpals = List<Json>.from(penpals);
      final oldDrafts = List<Json>.from(drafts);
      final recipient = penpals
          .where(
            (pal) => (pal['emails'] as List).any(
              (email) => email.toString().toLowerCase() == to.toLowerCase(),
            ),
          )
          .firstOrNull;
      final name =
          recipient?['name'] ??
          (nickname.trim().isEmpty ? draft['toName'] ?? to : nickname.trim());
      if (addPenpal && recipient == null) {
        state['penpals'] = [
          ...penpals,
          {
            'id': newId('p'),
            'name': name.toString().isEmpty ? to : name,
            'emails': [to],
            'keyword': '',
            'paused': false,
          },
        ];
      }
      final sentId = 'sent:$id';
      state['letters'] = [
        ...letters.where((row) => row['id'] != sentId),
        {
          'id': sentId,
          'direction': 'sent',
          'accountEmail': settings.email,
          'fromName': '我',
          'fromEmail': settings.email,
          'toName': name.toString().isEmpty ? to : name,
          'toEmail': to,
          'time': clock(),
          'fullTime': draft['sentAt'] ?? DateTime.now().toIso8601String(),
          'subject': draft['subject'],
          'body': draft['body'],
          'preview': (draft['body'] as String).trim().replaceAll(
            RegExp(r'\s+'),
            ' ',
          ),
          'rawHtml':
              '<pre>${const HtmlEscape().convert(draft['body'] as String)}</pre>',
          'unread': false,
          'starred': false,
          'attachments': draft['attachments'],
          'messageId': messageId,
        },
      ];
      state['drafts'] = drafts.where((row) => row['id'] != id).toList();
      try {
        await save();
      } catch (_) {
        state['letters'] = oldLetters;
        state['penpals'] = oldPenpals;
        state['drafts'] = [draft, ...oldDrafts.where((row) => row['id'] != id)];
        draft.addAll({
          'status': 'accepted',
          'reason': 'QQ 已接收这封信，本机记录保存失败。再次点击发送只会补存记录，不会重复寄出。',
        });
        notifyListeners();
        throw const MailFailure(
          'QQ 已接收信件，但本机保存失败。请重试保存，不要另写一封重复发送。',
          kind: 'accepted',
        );
      }
      notifyListeners();
    } finally {
      _sending = false;
    }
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
  'unknown' => '发送结果待确认',
  'accepted' => '已发送，待保存',
  'auth' => '邮箱授权失效',
  'attachment' => '附件不可用',
  _ => '草稿',
};
