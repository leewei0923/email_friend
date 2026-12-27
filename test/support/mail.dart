import 'dart:async';
import 'dart:typed_data';

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/data/credentials.dart';
import 'package:email_friend/data/mail_transport.dart';
import 'package:email_friend/data/storage.dart';

class MemoryCredentials implements CredentialStore {
  final values = <String, String>{};
  bool failWrite = false, failDelete = false;
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    if (failWrite) throw StateError('secure store unavailable');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failDelete) throw StateError('secure store unavailable');
    values.remove(key);
  }
}

class FakeMailTransport implements MailTransport {
  List<Json> incoming = [];
  List<Json> Function()? legacyIncoming;
  String Function()? simulatedFailure;
  MailFailure? verificationFailure, sendFailure, receiveFailure;
  Completer<void>? sendGate;
  int sent = 0, verified = 0, received = 0, readUpdates = 0;
  OutgoingMail? lastSent;
  Uint8List downloaded = Uint8List.fromList([1, 2, 3]);
  @override
  bool get supported => true;
  @override
  Future<void> verify(MailSettings settings, String authorizationCode) async {
    verified++;
    if (verificationFailure != null) throw verificationFailure!;
  }

  @override
  Future<List<Json>> receive(
    MailSettings settings,
    String authorizationCode,
    List<Json> penpals, {
    required Set<String> knownIds,
  }) async {
    received++;
    if (receiveFailure != null) throw receiveFailure!;
    final source = legacyIncoming?.call() ?? incoming;
    return source
        .map((row) => <String, dynamic>{...row, 'accountEmail': settings.email})
        .toList();
  }

  @override
  Future<void> send(
    MailSettings settings,
    String authorizationCode,
    OutgoingMail mail,
  ) async {
    if (simulatedFailure?.call() case final String failure
        when failure != 'ok') {
      throw MailFailure('当前网络已断开，信件未发出，已存入草稿箱。', kind: failure);
    }
    if (sendFailure != null) throw sendFailure!;
    sent++;
    lastSent = mail;
    await sendGate?.future;
  }

  @override
  Future<bool> markRead(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    bool read,
  ) async {
    readUpdates++;
    return true;
  }

  @override
  Future<Uint8List> download(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    Json attachment,
  ) async => downloaded;
}

// Existing UI fixtures describe visual states; transport behavior stays in tests.
MailController testController(LocalStore store) {
  final transport = FakeMailTransport();
  final credentials = _FixtureCredentials();
  final c = MailController(
    store,
    transport: transport,
    credentials: credentials,
    autoSync: false,
  );
  transport.legacyIncoming = () => c.inboxLetters.map(Json.from).toList();
  transport.simulatedFailure = () =>
      (c.state['sim'] as Map?)?['sendSim'] as String? ?? 'ok';
  return c;
}

class _FixtureCredentials extends MemoryCredentials {
  @override
  Future<String?> read(String key) async =>
      values[key] ?? 'fictional-test-authorization';
}
