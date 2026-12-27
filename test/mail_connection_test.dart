import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/data/mail_transport.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';

const code = 'fictional-authorization-code';

Future<MailController> controller(
  MemoryStore store,
  FakeMailTransport mail,
  MemoryCredentials vault,
) async {
  final c = MailController(
    store,
    transport: mail,
    credentials: vault,
    autoSync: false,
  );
  await c.initialize(seedJson: File('assets/seed.json').readAsStringSync());
  return c;
}

Future<void> bind(MailController c) => c.bindAccount({
  ...c.account,
  'email': 'owner@qq.com',
  'password': code,
  'authorizationCode': code,
}, code);

Map<String, dynamic> draft({String id = 'user-draft'}) => {
  'id': id,
  'toEmail': 'friend@example.com',
  'toName': '朋友',
  'subject': '真正的一封信',
  'body': '实际发送的中文正文',
  'status': 'draft',
  'reason': '',
  'savedAt': '12:00',
  'attachments': <Map<String, dynamic>>[],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('163 binding keeps a readable error until a successful retry', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const message = '邮箱服务器拒绝客户端访问（IMAP Unsafe Login），请检查账号安全限制。';
    final mail = FakeMailTransport()
      ..verificationFailure = const MailFailure(message, kind: 'policy');
    final vault = MemoryCredentials();
    final c = await controller(MemoryStore(), mail, vault);
    await tester.pumpWidget(MyApp(controller: c));
    await tester.pumpAndSettle();
    await tester.tap(find.text('163 邮箱'));
    await tester.pumpAndSettle();
    final email = find.descendant(
      of: find.byType(EmailAddressField),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(email.first);
    await tester.enterText(email.first, 'owner');
    final password = find.widgetWithText(TextField, '授权码 / 应用专用密码');
    await tester.ensureVisible(password);
    await tester.enterText(password, code);
    await tester.ensureVisible(find.text('连接并继续'));
    await tester.tap(find.text('连接并继续'));
    await tester.pumpAndSettle();
    final error = find.byKey(const ValueKey('bind-connection-error'));
    expect(tester.widget<SelectableText>(error).data, message);
    await tester.pump(const Duration(seconds: 3));
    expect(error, findsOneWidget);
    expect(c.account['bound'], false);
    expect(vault.values, isEmpty);
    mail.verificationFailure = null;
    await tester.ensureVisible(find.text('连接并继续'));
    await tester.tap(find.text('连接并继续'));
    await tester.pumpAndSettle();
    expect(error, findsNothing);
    expect(c.account['bound'], true);
    expect(c.account['email'], 'owner@163.com');
    expect(c.account['imapHost'], 'imap.163.com');
    expect(c.account['smtpHost'], 'smtp.163.com');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await c.flush();
    c.dispose();
  });

  test(
    'binding verifies both services and keeps authorization only in the vault',
    () async {
      final store = MemoryStore();
      final vault = MemoryCredentials();
      final mail = FakeMailTransport();
      final c = await controller(store, mail, vault);
      await bind(c);
      expect(mail.verified, 1);
      expect(c.account['bound'], true);
      expect(vault.values[MailSettings(c.account).credentialKey], code);
      expect(jsonEncode(c.state), isNot(contains(code)));
      expect(jsonEncode(await store.readAll()), isNot(contains(code)));
      expect(c.account.containsKey('password'), false);
      final reopened = MailController(
        store,
        transport: mail,
        credentials: vault,
        autoSync: false,
      );
      await reopened.initialize();
      await reopened.restoreAuthorization();
      expect(reopened.account['authExpired'], false);
      await reopened.diagnoseConnection();
      expect(mail.verified, 2);
      await reopened.unbindAccount();
      expect(vault.values, isEmpty);
      expect(reopened.account['bound'], false);
    },
  );

  test(
    'rejected login, missing TLS, and failed secure storage never bind',
    () async {
      final vault = MemoryCredentials();
      final mail = FakeMailTransport()
        ..verificationFailure = const MailFailure('授权失败', kind: 'auth');
      final c = await controller(MemoryStore(), mail, vault);
      await expectLater(bind(c), throwsA(isA<MailFailure>()));
      expect(c.account['bound'], false);
      expect(vault.values, isEmpty);
      mail.verificationFailure = null;
      await expectLater(
        c.bindAccount({
          ...c.account,
          'email': 'owner@qq.com',
          'ssl': false,
        }, code),
        throwsA(isA<MailFailure>()),
      );
      expect(mail.verified, 1);
      vault.failWrite = true;
      await expectLater(bind(c), throwsA(isA<MailFailure>()));
      expect(c.account['bound'], false);
      expect(vault.values, isEmpty);
    },
  );

  test(
    'failed binding commit restores the previous account and credential',
    () async {
      final store = MemoryStore();
      final vault = MemoryCredentials();
      final c = await controller(store, FakeMailTransport(), vault);
      await bind(c);
      final key = MailSettings(c.account).credentialKey;
      store.failNext = true;
      await expectLater(
        c.bindAccount({
          ...c.account,
          'provider': 'QQ 邮箱',
        }, 'replacement-test-code'),
        throwsA(isA<MailFailure>()),
      );
      expect(vault.values[key], code);
      expect(c.account['email'], 'owner@qq.com');
      expect(
        jsonEncode(await store.readAll()),
        isNot(contains('replacement-test-code')),
      );
    },
  );

  test(
    'sync merges stable UID records, preserves local folders, retries read flags',
    () async {
      final store = MemoryStore();
      final mail = FakeMailTransport();
      final c = await controller(store, mail, MemoryCredentials());
      await bind(c);
      c.penpals.add({
        'id': 'friend',
        'name': '朋友',
        'emails': ['friend@example.com'],
        'paused': false,
        'keyword': '',
      });
      mail.incoming = [
        {
          ...draft(id: 'imap:one'),
          'accountEmail': 'owner@qq.com',
          'fromName': '朋友',
          'fromEmail': 'friend@example.com',
          'toEmail': 'owner@qq.com',
          'direction': 'received',
          'remoteUid': 11,
          'remoteValidity': 77,
          'unread': true,
          'starred': false,
          'fullTime': '2026-12-26T12:00:00',
          'time': '12月26日',
          'preview': '正文',
          'rawHtml': '<p>正文</p>',
        },
      ];
      expect(await c.syncMailbox(), ['imap:one']);
      await c.updateLetter('imap:one', {
        'localFolder': 'archived',
        'starred': true,
        'unread': false,
      });
      expect(c.letters.single['readPending'], true);
      await c.syncMailbox();
      expect(mail.readUpdates, 1);
      expect(c.letters.length, 1);
      expect(c.letters.single['localFolder'], 'archived');
      expect(c.letters.single['starred'], true);
      expect(c.letters.single['readPending'], false);
      expect(c.inboxLetters, isEmpty);
      final stored = jsonEncode(await store.readAll());
      mail.receiveFailure = const MailFailure('网络失败');
      await expectLater(c.syncMailbox(), throwsA(isA<MailFailure>()));
      expect(jsonEncode(await store.readAll()), stored);
      expect(c.letters.single['localFolder'], 'archived');
    },
  );

  test('sync write failure keeps local mail and can be retried', () async {
    final store = MemoryStore();
    final mail = FakeMailTransport();
    final c = await controller(store, mail, MemoryCredentials());
    await bind(c);
    c.penpals.add({
      'id': 'friend',
      'name': '朋友',
      'emails': ['friend@example.com'],
      'paused': false,
      'keyword': '',
    });
    mail.incoming = [
      {
        ...draft(id: 'remote'),
        'accountEmail': 'owner@qq.com',
        'fromEmail': 'friend@example.com',
        'unread': true,
        'fullTime': '2026-12-26',
      },
    ];
    await c.save();
    store.failNext = true;
    await expectLater(c.syncMailbox(), throwsStateError);
    expect(c.letters, isEmpty);
    expect(c.sync['lastText'], '尚未同步');
    expect(await c.syncMailbox(), ['remote']);
    expect(c.letters.length, 1);
  });

  test(
    'sending validates real attachment bytes and persists before SMTP',
    () async {
      final store = MemoryStore();
      final mail = FakeMailTransport();
      final c = await controller(store, mail, MemoryCredentials());
      await bind(c);
      final source = draft();
      source['attachments'] = [
        {'name': 'note.bin', 'blobId': 'file', 'size': '3 B'},
      ];
      await expectLater(c.sendDraft(source), throwsA(isA<MailFailure>()));
      expect(mail.sent, 0);
      await store.putBlob('file', Uint8List.fromList([1, 2, 3]));
      store.failNext = true;
      await expectLater(c.sendDraft(source), throwsStateError);
      expect(mail.sent, 0);
      await c.sendDraft(source, addPenpal: true, nickname: '朋友');
      expect(mail.sent, 1);
      expect(mail.lastSent!.attachments.single.bytes, orderedEquals([1, 2, 3]));
      expect(mail.lastSent!.messageId, startsWith('<letter'));
      expect(c.drafts, isEmpty);
      expect(c.sentLetters.single['body'], source['body']);
      expect(c.penpals.single['name'], '朋友');
      await c.sendDraft(source);
      expect(mail.sent, 1);
    },
  );

  test('SMTP rejection keeps a durable retryable draft', () async {
    final store = MemoryStore();
    final mail = FakeMailTransport()
      ..sendFailure = const MailFailure('发信被拒', kind: 'bounce');
    final c = await controller(store, mail, MemoryCredentials());
    await bind(c);
    await expectLater(c.sendDraft(draft()), throwsA(isA<MailFailure>()));
    expect(c.drafts.single['deliveryState'], 'failed');
    expect(c.sentLetters, isEmpty);
    final reopened = MailController(
      store,
      transport: mail,
      credentials: c.credentials,
      autoSync: false,
    );
    await reopened.initialize();
    expect(reopened.drafts.single['body'], draft()['body']);
    mail.sendFailure = null;
    await reopened.sendDraft(reopened.drafts.single);
    expect(mail.sent, 1);
    expect(reopened.drafts, isEmpty);
  });

  test(
    'a lost final receipt and an interrupted send cannot be blindly retried',
    () async {
      final store = MemoryStore();
      final mail = FakeMailTransport()
        ..sendFailure = const MailFailure(
          '发送结果待确认',
          kind: 'unknown',
          uncertain: true,
        );
      final c = await controller(store, mail, MemoryCredentials());
      await bind(c);
      await expectLater(c.sendDraft(draft()), throwsA(isA<MailFailure>()));
      expect(c.drafts.single['deliveryState'], 'unknown');
      mail.sendFailure = null;
      await expectLater(
        c.sendDraft(c.drafts.single),
        throwsA(isA<MailFailure>()),
      );
      expect(mail.sent, 0);
      c.drafts.single['deliveryState'] = 'sending';
      await c.save();
      final reopened = MailController(
        store,
        transport: mail,
        credentials: c.credentials,
        autoSync: false,
      );
      await reopened.initialize();
      expect(reopened.drafts.single['deliveryState'], 'unknown');
      await expectLater(
        reopened.sendDraft(reopened.drafts.single),
        throwsA(isA<MailFailure>()),
      );
      expect(mail.sent, 0);
    },
  );

  test(
    'accepted SMTP delivery followed by a failed commit never sends twice',
    () async {
      final store = MemoryStore();
      final mail = FakeMailTransport()..sendGate = Completer<void>();
      final c = await controller(store, mail, MemoryCredentials());
      await bind(c);
      final sending = c.sendDraft(draft());
      while (mail.sent == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      await expectLater(c.sendDraft(draft()), throwsA(isA<MailFailure>()));
      store.failNext = true;
      final failed = expectLater(sending, throwsA(isA<MailFailure>()));
      mail.sendGate!.complete();
      await failed;
      expect(c.drafts.single['deliveryState'], 'accepted');
      expect(mail.sent, 1);
      await c.sendDraft(c.drafts.single);
      expect(mail.sent, 1);
      expect(c.sentLetters.length, 1);
      expect(c.drafts, isEmpty);
    },
  );

  test(
    'verified accounts are not mistaken for the previous sample account',
    () async {
      final store = MemoryStore();
      final vault = MemoryCredentials();
      final mail = FakeMailTransport();
      final c = await controller(store, mail, vault);
      await c.bindAccount({...c.account, 'email': 'linyuan@qq.com'}, code);
      final restored = MailController(
        store,
        transport: mail,
        credentials: vault,
        autoSync: false,
      );
      await restored.initialize();
      expect(restored.account['email'], 'linyuan@qq.com');
      expect(restored.account['bound'], true);
      await restored.restoreAuthorization();
      expect(restored.account['authExpired'], false);
    },
  );

  test('missing credentials after restore require reauthorization', () async {
    final store = MemoryStore();
    final vault = MemoryCredentials();
    final mail = FakeMailTransport();
    final c = await controller(store, mail, vault);
    await bind(c);
    vault.values.clear();
    final reopened = MailController(
      store,
      transport: mail,
      credentials: vault,
      autoSync: false,
    );
    await reopened.initialize();
    await reopened.restoreAuthorization();
    expect(reopened.account['authExpired'], true);
    await expectLater(reopened.sendDraft(draft()), throwsA(isA<MailFailure>()));
    expect(mail.sent, 0);
  });

  test(
    'remote attachment metadata survives UI copies, cache clearing and failed saves',
    () async {
      final store = MemoryStore();
      final c = await controller(
        store,
        FakeMailTransport(),
        MemoryCredentials(),
      );
      await bind(c);
      final attachment = <String, dynamic>{
        'name': 'note.bin',
        'remotePart': '2',
        'encodedSize': 4,
      };
      final letter = <String, dynamic>{
        ...draft(id: 'remote-file-letter'),
        'accountEmail': 'owner@qq.com',
        'remoteUid': 11,
        'remoteValidity': 77,
        'attachments': [attachment],
      };
      c.letters.add(letter);
      await c.save();
      await c.attachmentBytes(letter, Map<String, dynamic>.from(attachment));
      final id = attachment['blobId'] as String;
      expect(
        (await store.readAll())['letters']!.single['attachments'][0]['blobId'],
        id,
      );
      await store.deleteBlobs([id]);
      await c.attachmentBytes(letter, Map<String, dynamic>.from(attachment));
      expect(attachment['blobId'], isNot(id));
      final current = attachment['blobId'] as String;
      await store.deleteBlobs([current]);
      store.failNext = true;
      await expectLater(
        c.attachmentBytes(letter, Map<String, dynamic>.from(attachment)),
        throwsStateError,
      );
      expect(attachment['blobId'], current);
      expect(store.blobs, isEmpty);
    },
  );
}
