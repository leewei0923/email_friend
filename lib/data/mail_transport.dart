import 'dart:convert';
import 'dart:typed_data';

import 'storage.dart';
import 'mail_transport_stub.dart'
    if (dart.library.io) 'mail_transport_native.dart'
    as platform;

class MailFailure implements Exception {
  const MailFailure(
    this.message, {
    this.kind = 'network',
    this.uncertain = false,
  });
  final String message, kind;
  final bool uncertain;
  @override
  String toString() => message;
}

class MailSettings {
  MailSettings(Json account)
    : email = (account['email'] as String).trim().toLowerCase(),
      imapHost = (account['imapHost'] as String).trim(),
      smtpHost = (account['smtpHost'] as String).trim(),
      imapPort = int.tryParse(account['imapPort'].toString()) ?? 0,
      smtpPort = int.tryParse(account['smtpPort'].toString()) ?? 0,
      secure = account['ssl'] == true;
  final String email, imapHost, smtpHost;
  final int imapPort, smtpPort;
  final bool secure;
  String get credentialKey =>
      'laixin.mail.${base64Url.encode(utf8.encode('$email|${imapHost.toLowerCase()}:$imapPort|${smtpHost.toLowerCase()}:$smtpPort|$secure'))}';
  void validate() {
    if (!RegExp(r'^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$').hasMatch(email) ||
        [
          imapHost,
          smtpHost,
        ].any((host) => host.isEmpty || RegExp(r'[\s/\\]').hasMatch(host)) ||
        [imapPort, smtpPort].any((port) => port < 1 || port > 65535)) {
      throw const MailFailure('请检查邮箱地址、服务器和端口', kind: 'config');
    }
    if (!secure) {
      throw const MailFailure('授权码仅允许通过 SSL/TLS 安全连接发送', kind: 'config');
    }
  }
}

class OutgoingAttachment {
  const OutgoingAttachment(this.name, this.bytes, this.mimeType);
  final String name, mimeType;
  final Uint8List bytes;
}

class OutgoingMail {
  const OutgoingMail({
    required this.to,
    required this.toName,
    required this.subject,
    required this.body,
    required this.messageId,
    required this.attachments,
  });
  final String to, toName, subject, body, messageId;
  final List<OutgoingAttachment> attachments;
}

abstract class MailTransport {
  static MailTransport create() => platform.createTransport();
  bool get supported;
  Future<void> verify(MailSettings settings, String authorizationCode);
  Future<List<Json>> receive(
    MailSettings settings,
    String authorizationCode,
    List<Json> penpals, {
    required Set<String> knownIds,
  });
  Future<void> send(
    MailSettings settings,
    String authorizationCode,
    OutgoingMail mail,
  );
  Future<bool> markRead(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    bool read,
  );
  Future<Uint8List> download(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    Json attachment,
  );
}
