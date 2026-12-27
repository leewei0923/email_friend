import 'dart:typed_data';

import 'mail_transport.dart';
import 'storage.dart';

MailTransport createTransport() => UnsupportedMailTransport();

class UnsupportedMailTransport implements MailTransport {
  @override
  bool get supported => false;
  Never unavailable() => throw const MailFailure(
    '浏览器不能直连 QQ 的 IMAP/SMTP，请使用 Android 或其他原生客户端',
    kind: 'unsupported',
  );
  @override
  Future<void> verify(MailSettings settings, String authorizationCode) async =>
      unavailable();
  @override
  Future<List<Json>> receive(
    MailSettings settings,
    String authorizationCode,
    List<Json> penpals, {
    required Set<String> knownIds,
  }) async => unavailable();
  @override
  Future<void> send(
    MailSettings settings,
    String authorizationCode,
    OutgoingMail mail,
  ) async => unavailable();
  @override
  Future<bool> markRead(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    bool read,
  ) async => unavailable();
  @override
  Future<Uint8List> download(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    Json attachment,
  ) async => unavailable();
}
