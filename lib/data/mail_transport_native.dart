import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart';

import 'mail_transport.dart';
import 'storage.dart';

MailTransport createTransport() => NativeMailTransport();

class NativeMailTransport implements MailTransport {
  NativeMailTransport({
    ImapClient Function()? imapFactory,
    SmtpClient Function()? smtpFactory,
  }) : _imapFactory =
           imapFactory ??
           (() => ImapClient(
             isLogEnabled: false,
             defaultResponseTimeout: const Duration(seconds: 30),
             defaultWriteTimeout: const Duration(seconds: 30),
           )),
       _smtpFactory =
           smtpFactory ?? (() => SmtpClient('localhost', isLogEnabled: false));
  final ImapClient Function() _imapFactory;
  final SmtpClient Function() _smtpFactory;
  static const _timeout = Duration(seconds: 30);
  @override
  bool get supported => true;

  Future<T> _imap<T>(
    MailSettings settings,
    String code,
    Future<T> Function(ImapClient client) action,
  ) async {
    settings.validate();
    final client = _imapFactory();
    var step = '连接';
    try {
      await client.connectToServer(
        settings.imapHost,
        settings.imapPort,
        isSecure: settings.imapPort != 143,
        timeout: _timeout,
      );
      if (settings.imapPort == 143) await client.startTls();
      step = '登录';
      await client.login(settings.email, code);
      // A greeting or LOGIN response need not include capabilities. Discover
      // them after authentication before deciding whether to identify the app.
      step = '查询收件服务';
      await client.capability();
      if (client.serverInfo.supportsId) {
        step = '客户端身份声明';
        await client.id(
          clientId: const Id(
            name: 'Email Friend',
            version: '1.0.0',
            vendor: 'icenew',
          ),
        );
      }
      step = '访问收件箱';
      return await action(client);
    } on MailFailure {
      rethrow;
    } on HandshakeException {
      throw const MailFailure('邮箱安全连接失败，请检查服务器证书和手机时间', kind: 'tls');
    } on ImapException catch (error) {
      // Never surface the server's raw response: it may echo credentials.
      final message = error.message ?? '';
      if (message.toLowerCase().contains('unsafe login')) {
        throw const MailFailure(
          '邮箱服务器拒绝客户端访问（IMAP Unsafe Login）。请在邮箱网页版确认 IMAP/SMTP 服务、客户端授权密码及账号安全限制。',
          kind: 'policy',
        );
      }
      if (RegExp(
        r'connection|socket|timeout|timed out|closed|disconnected',
        caseSensitive: false,
      ).hasMatch(message)) {
        throw MailFailure('收件服务器连接中断或超时（IMAP，$step），请检查网络后重试');
      }
      if (step == '登录') {
        throw const MailFailure(
          'IMAP 登录失败，请确认已开启 IMAP/SMTP，并填写客户端授权码（不是邮箱登录密码）',
          kind: 'auth',
        );
      }
      throw MailFailure(
        '收件服务器拒绝“$step”请求（IMAP），请检查邮箱服务或稍后重试',
        kind: 'protocol',
      );
    } on TimeoutException {
      throw MailFailure('收件服务器连接超时（IMAP，$step），请检查网络后重试');
    } catch (_) {
      throw const MailFailure('连接收件服务器失败，请检查网络、服务器和端口后重试');
    } finally {
      if (client.isConnected) {
        try {
          await client.disconnect();
        } catch (_) {
          /* Already closed. */
        }
      }
    }
  }

  Future<T> _smtp<T>(
    MailSettings settings,
    String code,
    Future<T> Function(SmtpClient client) action,
  ) async {
    settings.validate();
    final client = _smtpFactory();
    try {
      await client.connectToServer(
        settings.smtpHost,
        settings.smtpPort,
        isSecure: settings.smtpPort == 465,
        timeout: _timeout,
      );
      await client.ehlo().timeout(_timeout);
      if (settings.smtpPort != 465) {
        if (!client.serverInfo.supportsStartTls) {
          throw const MailFailure('发件服务器未提供 STARTTLS，已停止连接以保护授权码', kind: 'tls');
        }
        await client.startTls().timeout(_timeout);
        await client.ehlo().timeout(_timeout);
      }
      try {
        final mechanism = client.serverInfo.supportsAuth(AuthMechanism.login)
            ? AuthMechanism.login
            : AuthMechanism.plain;
        await client
            .authenticate(settings.email, code, mechanism)
            .timeout(_timeout);
      } on SmtpException catch (error) {
        if (![530, 534, 535].contains(error.response.code)) {
          throw const MailFailure('发件服务器暂时无法验证，请稍后重试');
        }
        throw MailFailure(
          'SMTP 授权失败（${error.response.code}），请确认已开启 SMTP，并填写客户端授权码（不是邮箱登录密码）',
          kind: 'auth',
        );
      }
      return await action(client);
    } on MailFailure {
      rethrow;
    } on HandshakeException {
      throw const MailFailure('发件服务器安全连接失败，请检查证书和手机时间', kind: 'tls');
    } catch (_) {
      throw const MailFailure('连接发件服务器失败，请检查网络和 SMTP 设置');
    } finally {
      if (client.isConnected) {
        try {
          await client.disconnect();
        } catch (_) {
          /* Receipt is authoritative. */
        }
      }
    }
  }

  @override
  Future<void> verify(MailSettings settings, String authorizationCode) async {
    await _imap(settings, authorizationCode, (client) async {
      await client.selectInbox();
    });
    await _smtp(settings, authorizationCode, (client) async {});
  }

  String _quote(String value) =>
      '"${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  @override
  Future<List<Json>> receive(
    MailSettings settings,
    String authorizationCode,
    List<Json> penpals, {
    required Set<String> knownIds,
  }) => _imap(settings, authorizationCode, (client) async {
    final inbox = await client.selectInbox();
    final validity = inbox.uidValidity;
    if (validity == null) throw const MailFailure('服务器未返回邮箱标识，请稍后重试');
    final addresses = {
      for (final pal in penpals.where((pal) => pal['paused'] != true))
        for (final email in pal['emails'] as List)
          (email as String).trim().toLowerCase(),
    };
    final ids = <int>{};
    for (final address in addresses) {
      final result = await client.uidSearchMessages(
        searchCriteria: 'FROM ${_quote(address)}',
      );
      ids.addAll(result.matchingSequence?.toList() ?? []);
    }
    if (ids.isEmpty) return <Json>[];
    final recent = (ids.toList()..sort()).reversed.take(100).toList();
    final headers = await client.uidFetchMessages(
      MessageSequence.fromIds(recent, isUid: true),
      '(UID FLAGS RFC822.SIZE BODYSTRUCTURE BODY.PEEK[HEADER])',
    );
    final records = <Json>[];
    for (final message in headers.messages) {
      final sender = message.from?.firstOrNull;
      final email = sender?.email.toLowerCase();
      if (email == null || !addresses.contains(email) || message.uid == null) {
        continue;
      }
      final subject = message.decodeSubject() ?? '';
      final matchingPals = penpals.where(
        (pal) =>
            pal['paused'] != true &&
            (pal['emails'] as List).any(
              (item) => item.toString().toLowerCase() == email,
            ),
      );
      if (!matchingPals.any(
        (pal) => subject.contains(pal['keyword'] as String? ?? ''),
      )) {
        continue;
      }
      final id = 'imap:${settings.email}:$validity:${message.uid}';
      final record = <String, dynamic>{
        'id': id,
        'unread': !message.isSeen,
        'remoteUid': message.uid,
        'remoteValidity': validity,
        'accountEmail': settings.email,
      };
      if (knownIds.contains(id)) {
        records.add(record);
        continue;
      }
      String? plain, html;
      final attachments = <Json>[];
      Future<void> loadPart(BodyPart part) async {
        final type = part.contentType?.mediaType.toString().toLowerCase() ?? '';
        final disposition = part.contentDisposition;
        final name =
            disposition?.filename ?? part.contentType?.parameters['name'];
        final attached =
            disposition?.disposition == ContentDisposition.attachment ||
            (name != null && name.isNotEmpty) ||
            (!type.startsWith('text/') && !type.startsWith('multipart/'));
        final fetchId =
            part.fetchId ?? ((part.parts?.isEmpty ?? true) ? '1' : null);
        if (attached && fetchId != null) {
          final size = part.size ?? 0;
          attachments.add({
            'name': MailCodec.decodeHeader(name) ?? '附件',
            'mimeType': type,
            'kind': type.startsWith('image/') ? 'image' : 'doc',
            'remotePart': fetchId,
            'encodedSize': size,
            'size': size > 0
                ? '${(size / 1024).toStringAsFixed(1)} KB'
                : '大小未知',
          });
          return;
        }
        if (part.parts != null) {
          for (final child in part.parts!) {
            await loadPart(child);
          }
        } else if (fetchId != null &&
            (part.size ?? 0) <= 2 * 1024 * 1024 &&
            ((type == 'text/plain' && plain == null) ||
                (type == 'text/html' && html == null))) {
          final fetched = await _part(client, message.uid!, fetchId);
          final text = fetched.decodeContentText();
          if (type == 'text/plain') {
            plain = text;
          } else {
            html = text;
          }
        }
      }

      if (message.body != null) await loadPart(message.body!);
      final body =
          plain ??
          (html == null
              ? '正文暂不可用或超过 2 MB，请在 QQ 邮箱查看原信。'
              : html!
                    .replaceAll(RegExp(r'<[^>]*>'), ' ')
                    .replaceAll('&nbsp;', ' ')
                    .replaceAll('&lt;', '<')
                    .replaceAll('&gt;', '>')
                    .replaceAll('&amp;', '&'));
      final date = message.decodeDate()?.toLocal();
      record.addAll({
        'direction': 'received',
        'fromName': sender?.personalName?.trim().isNotEmpty == true
            ? sender!.personalName
            : email,
        'fromEmail': email,
        'toEmail': settings.email,
        'subject': subject,
        'body': body,
        'preview': body.replaceAll(RegExp(r'\s+'), ' ').trim(),
        'rawHtml': html ?? '<pre>${const HtmlEscape().convert(body)}</pre>',
        'time': date == null ? '时间未知' : '${date.month}月${date.day}日',
        'fullTime': (date ?? DateTime.fromMillisecondsSinceEpoch(0))
            .toIso8601String(),
        'starred': message.isFlagged,
        'attachments': attachments,
      });
      records.add(record);
    }
    return records;
  });

  Future<MimePart> _part(ImapClient client, int uid, String partId) async {
    if (!RegExp(r'^[1-9][0-9]*(\.[1-9][0-9]*)*$').hasMatch(partId)) {
      throw const MailFailure('邮件附件标识无效');
    }
    final result = await client.uidFetchMessage(
      uid,
      '(UID BODY.PEEK[$partId.MIME] BODY.PEEK[$partId])',
    );
    if (result.messages.isEmpty) throw const MailFailure('原邮件已不存在，请刷新信箱');
    final message = result.messages.single;
    final part = message.getPart(partId);
    if (part == null) throw const MailFailure('无法读取邮件内容，请稍后重试');
    final header = message.getPart('$partId.MIME')?.decodeContentBinary();
    if (header != null) {
      part.headers = MimeMessage.parseFromData(header).headers;
    }
    return part;
  }

  @override
  Future<void> send(
    MailSettings settings,
    String authorizationCode,
    OutgoingMail mail,
  ) => _smtp(settings, authorizationCode, (client) async {
    final builder = MessageBuilder()
      ..from = [MailAddress(null, settings.email)]
      ..to = [MailAddress(mail.toName, mail.to)]
      ..subject = mail.subject
      ..messageId = mail.messageId;
    if (mail.attachments.isEmpty) {
      builder.text = mail.body;
    } else {
      builder.addTextPlain(mail.body);
      for (final file in mail.attachments) {
        builder.addBinary(
          file.bytes,
          MediaType.fromText(file.mimeType),
          filename: file.name,
        );
      }
    }
    try {
      await client.sendMessage(builder.buildMimeMessage()).timeout(_timeout);
    } on SmtpException catch (error) {
      final code = error.response.code ?? 0;
      if (code == 500 &&
          RegExp(
            r'connection|socket|disconnect|timeout|closed',
            caseSensitive: false,
          ).hasMatch(error.message ?? '')) {
        throw const MailFailure(
          '发送连接中断，结果尚未确认。请先在 QQ 邮箱“已发送”中核对，避免重复发送。',
          kind: 'unknown',
          uncertain: true,
        );
      }
      throw MailFailure(
        code == 552 ? 'QQ 邮箱拒收：邮件或附件过大' : 'QQ 邮箱拒绝发送（SMTP $code），请检查收件地址或稍后重试',
        kind: code == 552 ? 'size' : 'bounce',
      );
    } catch (_) {
      throw const MailFailure(
        '发送连接中断，结果尚未确认。请先在 QQ 邮箱“已发送”中核对，避免重复发送。',
        kind: 'unknown',
        uncertain: true,
      );
    }
  });

  @override
  Future<bool> markRead(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    bool read,
  ) => _imap(settings, authorizationCode, (client) async {
    final inbox = await client.selectInbox();
    if (inbox.uidValidity != letter['remoteValidity']) return false;
    await client.uidStore(
      MessageSequence.fromId(letter['remoteUid'] as int, isUid: true),
      [MessageFlags.seen],
      action: read ? StoreAction.add : StoreAction.remove,
      silent: true,
    );
    return true;
  });

  @override
  Future<Uint8List> download(
    MailSettings settings,
    String authorizationCode,
    Json letter,
    Json attachment,
  ) => _imap(settings, authorizationCode, (client) async {
    final inbox = await client.selectInbox();
    if (inbox.uidValidity != letter['remoteValidity']) {
      throw const MailFailure('邮箱标识已变化，请刷新信箱后重试');
    }
    if ((attachment['encodedSize'] as num? ?? 0) > 30 * 1024 * 1024) {
      throw const MailFailure('附件过大，请在 QQ 邮箱中下载', kind: 'size');
    }
    final part = await _part(
      client,
      letter['remoteUid'] as int,
      attachment['remotePart'] as String,
    );
    final bytes = part.decodeContentBinary();
    if (bytes == null || bytes.length > 20 * 1024 * 1024) {
      throw const MailFailure('附件无法读取或超过 20 MB，请在 QQ 邮箱中下载', kind: 'size');
    }
    return bytes;
  });
}
