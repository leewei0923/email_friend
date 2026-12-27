import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:email_friend/data/mail_transport.dart';
import 'package:email_friend/data/mail_transport_native.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_test/flutter_test.dart';

class LocalImap extends ImapClient {
  LocalImap(this.port, this.tlsRequests)
    : super(defaultResponseTimeout: const Duration(seconds: 3));
  final int port;
  final List<bool> tlsRequests;
  @override
  connectToServer(
    String host,
    int port, {
    bool isSecure = true,
    Duration timeout = const Duration(seconds: 20),
  }) {
    tlsRequests.add(isSecure);
    return super.connectToServer(
      '127.0.0.1',
      this.port,
      isSecure: false,
      timeout: const Duration(seconds: 3),
    );
  }
}

class LocalSmtp extends SmtpClient {
  LocalSmtp(this.port, this.tlsRequests) : super('test.local');
  final int port;
  final List<bool> tlsRequests;
  @override
  connectToServer(
    String host,
    int port, {
    bool isSecure = true,
    Duration timeout = const Duration(seconds: 20),
  }) {
    tlsRequests.add(isSecure);
    return super.connectToServer(
      '127.0.0.1',
      this.port,
      isSecure: false,
      timeout: const Duration(seconds: 3),
    );
  }
}

class LocalMailServers {
  late ServerSocket imap, smtp;
  final sockets = <Socket>{};
  final imapCommands = <String>[];
  final deliveries = <String>[];
  final tlsRequests = <bool>[];
  bool rejectLogin = false, rejectRecipient = false;
  bool dropReceipt = false;
  bool inlineCapabilities = true, advertisesId = true;
  bool requireIdentity = false, rejectMailbox = false, rejectSmtpLogin = false;
  String subject = 'A real subject';
  bool singlePart = false;
  static const body = '这是一封真正解析的中文邮件。';
  Future<void> start() async {
    imap = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    smtp = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    imap.listen((socket) {
      sockets.add(socket);
      var identified = false;
      final capabilities = 'IMAP4rev1${advertisesId ? ' ID' : ''}';
      socket.write(
        inlineCapabilities
            ? '* OK [CAPABILITY $capabilities] test server\r\n'
            : '* OK test server\r\n',
      );
      socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              imapCommands.add(line);
              final split = line.indexOf(' ');
              final tag = line.substring(0, split);
              final command = line.substring(split + 1);
              if (command.startsWith('CAPABILITY')) {
                socket.write('* CAPABILITY $capabilities\r\n$tag OK done\r\n');
              } else if (command.startsWith('ID ')) {
                identified =
                    command.contains('"name" "Email Friend"') &&
                    command.contains('"version" "1.0.0"') &&
                    command.contains('"vendor" "icenew"');
                socket.write('* ID NIL\r\n$tag OK identified\r\n');
              } else if (command.startsWith('LIST')) {
                socket.write(
                  '* LIST (\\HasNoChildren) "/" "INBOX"\r\n$tag OK listed\r\n',
                );
              } else if (command.startsWith('LOGIN')) {
                socket.write(
                  rejectLogin
                      ? '$tag NO [AUTHENTICATIONFAILED] rejected fictional-secret\r\n'
                      : inlineCapabilities
                      ? '$tag OK [CAPABILITY $capabilities] logged in\r\n'
                      : '$tag OK logged in\r\n',
                );
              } else if (command.startsWith('SELECT')) {
                if (rejectMailbox || (requireIdentity && !identified)) {
                  socket.write(
                    '$tag NO SELECT Unsafe Login fictional-secret\r\n',
                  );
                  return;
                }
                socket.write(
                  '* FLAGS (\\Seen \\Flagged)\r\n* 2 EXISTS\r\n* OK [UIDVALIDITY 77] valid\r\n* OK [UIDNEXT 13] next\r\n$tag OK [READ-WRITE] selected\r\n',
                );
              } else if (command.startsWith('UID SEARCH')) {
                socket.write('* SEARCH 11 12\r\n$tag OK searched\r\n');
              } else if (command.startsWith('UID STORE')) {
                socket.write('$tag OK stored\r\n');
              } else if (command.startsWith('UID FETCH') &&
                  command.contains('BODYSTRUCTURE')) {
                for (final uid in [11, 12]) {
                  final from = uid == 11
                      ? 'friend@example.com'
                      : 'not-friend@example.com';
                  final header =
                      'From: Friend <$from>\r\nTo: owner@qq.com\r\nSubject: $subject\r\nDate: Sat, 26 Dec 2026 12:00:00 +0800\r\nMessage-ID: <$uid@test.local>\r\nContent-Type: ${singlePart ? 'text/plain; charset=UTF-8' : 'multipart/mixed; boundary=b'}\r\n\r\n';
                  final textPart =
                      '("TEXT" "PLAIN" ("CHARSET" "UTF-8") NIL NIL "8BIT" ${utf8.encode(body).length} 1 NIL NIL NIL NIL)';
                  final structure = singlePart
                      ? textPart
                      : '($textPart ("APPLICATION" "OCTET-STREAM" ("NAME" "note.bin") NIL NIL "BASE64" 4 NIL ("ATTACHMENT" ("FILENAME" "note.bin")) NIL NIL) "MIXED" ("BOUNDARY" "b") NIL NIL NIL)';
                  socket.write(
                    '* ${uid - 10} FETCH (UID $uid FLAGS () RFC822.SIZE 1500 BODYSTRUCTURE $structure BODY[HEADER] {${utf8.encode(header).length}}\r\n$header)\r\n',
                  );
                }
                socket.write('$tag OK fetched\r\n');
              } else if (command.startsWith('UID FETCH')) {
                final part = command.contains('[2]') ? '2' : '1';
                final mime = part == '1'
                    ? 'Content-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: 8bit\r\n\r\n'
                    : 'Content-Type: application/octet-stream\r\nContent-Transfer-Encoding: base64\r\n\r\n';
                final contents = part == '1' ? body : 'AQID';
                socket.write(
                  '* 1 FETCH (UID 11 BODY[$part.MIME] {${utf8.encode(mime).length}}\r\n$mime BODY[$part] {${utf8.encode(contents).length}}\r\n$contents)\r\n$tag OK fetched\r\n',
                );
              } else {
                socket.write('$tag BAD unsupported\r\n');
              }
            },
            onError: (_) {},
            onDone: () => sockets.remove(socket),
          );
    });
    smtp.listen((socket) {
      sockets.add(socket);
      var authStep = 0, data = false;
      final message = StringBuffer();
      socket.write('220 test.local ready\r\n');
      socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (data) {
                if (line == '.') {
                  deliveries.add(message.toString());
                  data = false;
                  if (dropReceipt) {
                    socket.destroy();
                    return;
                  }
                  socket.write('250 accepted\r\n');
                } else {
                  message.writeln(
                    line.startsWith('..') ? line.substring(1) : line,
                  );
                }
                return;
              }
              if (authStep > 0) {
                authStep++;
                if (authStep == 2) {
                  socket.write('334 UGFzc3dvcmQ6\r\n');
                } else {
                  authStep = 0;
                  socket.write(
                    rejectLogin || rejectSmtpLogin
                        ? '535 auth rejected fictional-secret\r\n'
                        : '235 logged in\r\n',
                  );
                }
              } else if (line.startsWith('EHLO')) {
                socket.write('250-test.local\r\n250 AUTH LOGIN PLAIN\r\n');
              } else if (line.startsWith('AUTH LOGIN')) {
                authStep = 1;
                socket.write('334 VXNlcm5hbWU6\r\n');
              } else if (line.startsWith('MAIL FROM')) {
                socket.write('250 sender ok\r\n');
              } else if (line.startsWith('RCPT TO')) {
                socket.write(
                  rejectRecipient
                      ? '550 recipient rejected\r\n'
                      : '250 recipient ok\r\n',
                );
              } else if (line == 'DATA') {
                data = true;
                socket.write('354 send data\r\n');
              } else if (line == 'QUIT') {
                socket.write('221 bye\r\n');
              } else {
                socket.write('500 unsupported\r\n');
              }
            },
            onError: (_) {},
            onDone: () => sockets.remove(socket),
          );
    });
  }

  NativeMailTransport get transport => NativeMailTransport(
    imapFactory: () => LocalImap(imap.port, tlsRequests),
    smtpFactory: () => LocalSmtp(smtp.port, tlsRequests),
  );
  Future<void> close() async {
    for (final socket in sockets.toList()) {
      socket.destroy();
    }
    await imap.close();
    await smtp.close();
  }
}

MailSettings get settings => MailSettings({
  'email': 'owner@qq.com',
  'imapHost': 'imap.qq.com',
  'imapPort': '993',
  'smtpHost': 'smtp.qq.com',
  'smtpPort': '465',
  'ssl': true,
});

MailSettings get neteaseSettings => MailSettings({
  'email': 'owner@163.com',
  'imapHost': 'imap.163.com',
  'imapPort': '993',
  'smtpHost': 'smtp.163.com',
  'smtpPort': '465',
  'ssl': true,
});

void main() {
  test(
    '163 binding discovers capabilities and identifies before SELECT',
    () async {
      final servers = LocalMailServers()
        ..inlineCapabilities = false
        ..requireIdentity = true;
      await servers.start();
      try {
        await servers.transport.verify(neteaseSettings, 'fictional-secret');
        final commands = servers.imapCommands;
        final login = commands.indexWhere((line) => line.contains(' LOGIN '));
        final capability = commands.indexWhere(
          (line) => line.contains(' CAPABILITY'),
        );
        final id = commands.indexWhere((line) => line.contains(' ID ('));
        final select = commands.indexWhere((line) => line.contains(' SELECT '));
        expect(login, greaterThanOrEqualTo(0));
        expect(capability, greaterThan(login));
        expect(id, greaterThan(capability));
        expect(select, greaterThan(id));
        expect(servers.tlsRequests, [true, true]);
        expect(servers.deliveries, isEmpty);
      } finally {
        await servers.close();
      }
    },
  );

  test(
    'servers without ID still bind without receiving the extension',
    () async {
      final servers = LocalMailServers()..advertisesId = false;
      await servers.start();
      try {
        await servers.transport.verify(settings, 'fictional-secret');
        expect(
          servers.imapCommands.where((line) => line.contains(' ID ')),
          isEmpty,
        );
      } finally {
        await servers.close();
      }
    },
  );

  test(
    '163 unsafe access reports policy separately from invalid credentials',
    () async {
      final servers = LocalMailServers()..rejectMailbox = true;
      await servers.start();
      try {
        await expectLater(
          servers.transport.verify(neteaseSettings, 'fictional-secret'),
          throwsA(
            isA<MailFailure>()
                .having((error) => error.kind, 'kind', 'policy')
                .having(
                  (error) => error.message,
                  'message',
                  contains('Unsafe Login'),
                )
                .having(
                  (error) => error.message,
                  'message',
                  isNot(contains('fictional-secret')),
                ),
          ),
        );
      } finally {
        await servers.close();
      }
    },
  );

  test(
    '163 SMTP credential failures name the correct service and hide secrets',
    () async {
      final servers = LocalMailServers()..rejectSmtpLogin = true;
      await servers.start();
      try {
        await expectLater(
          servers.transport.verify(neteaseSettings, 'fictional-secret'),
          throwsA(
            isA<MailFailure>()
                .having((error) => error.kind, 'kind', 'auth')
                .having((error) => error.message, 'message', contains('SMTP'))
                .having(
                  (error) => error.message,
                  'message',
                  isNot(contains('QQ')),
                )
                .having(
                  (error) => error.message,
                  'message',
                  isNot(contains('fictional-secret')),
                ),
          ),
        );
      } finally {
        await servers.close();
      }
    },
  );

  test(
    'native binding performs IMAP and SMTP login and requests TLS',
    () async {
      final servers = LocalMailServers();
      await servers.start();
      try {
        await servers.transport.verify(settings, 'fictional-secret');
        expect(
          servers.imapCommands.any((line) => line.contains('LOGIN')),
          true,
        );
        expect(
          servers.imapCommands.any((line) => line.contains(' ID (')),
          true,
        );
        expect(servers.tlsRequests, [true, true]);
        expect(servers.deliveries, isEmpty);
      } finally {
        await servers.close();
      }
    },
  );

  for (final single in [false, true]) {
    test(
      'native IMAP parses ${single ? 'single-part' : 'multipart'} mail and filters exact senders',
      () async {
        final servers = LocalMailServers()..singlePart = single;
        await servers.start();
        try {
          final transport = servers.transport;
          final mail = await transport.receive(settings, 'fictional-secret', [
            {
              'emails': ['friend@example.com'],
              'paused': false,
              'keyword': '',
            },
            {
              'emails': ['paused@example.com'],
              'paused': true,
              'keyword': '',
            },
          ], knownIds: {});
          expect(mail.length, 1);
          expect(mail.single['body'], LocalMailServers.body);
          expect(mail.single['remoteUid'], 11);
          expect(mail.single['unread'], true);
          expect(
            servers.imapCommands.any(
              (line) => line.contains('paused@example.com'),
            ),
            false,
          );
          expect(
            servers.imapCommands.any(
              (line) => RegExp(r'UID FETCH 12 ').hasMatch(line),
            ),
            false,
          );
          expect(
            servers.imapCommands.where(
              (line) => line.contains('BODY[') && !line.contains('BODY.PEEK'),
            ),
            isEmpty,
          );
          if (!single) {
            final attachment =
                (mail.single['attachments'] as List).single
                    as Map<String, dynamic>;
            expect(attachment['name'], 'note.bin');
            expect(attachment['blobId'], null);
            expect(
              await transport.download(
                settings,
                'fictional-secret',
                mail.single,
                attachment,
              ),
              orderedEquals([1, 2, 3]),
            );
          }
          await transport.markRead(
            settings,
            'fictional-secret',
            mail.single,
            true,
          );
          await transport.markRead(
            settings,
            'fictional-secret',
            mail.single,
            false,
          );
          expect(
            servers.imapCommands.any(
              (line) => line.contains('+FLAGS.SILENT (\\Seen)'),
            ),
            true,
          );
          expect(
            servers.imapCommands.any(
              (line) => line.contains('-FLAGS.SILENT (\\Seen)'),
            ),
            true,
          );
        } finally {
          await servers.close();
        }
      },
    );
  }

  test(
    'known UIDs refresh flags without downloading bodies, and keyword filtering is enforced',
    () async {
      final servers = LocalMailServers();
      await servers.start();
      try {
        final transport = servers.transport;
        final records = await transport.receive(
          settings,
          'fictional-secret',
          [
            {
              'emails': ['friend@example.com'],
              'keyword': 'A real',
              'paused': false,
            },
          ],
          knownIds: {'imap:owner@qq.com:77:11'},
        );
        expect(records.length, 1);
        expect(records.single.containsKey('body'), false);
        expect(
          servers.imapCommands.any((line) => line.contains('BODY.PEEK[1]')),
          false,
        );
        final noMatch = await transport.receive(settings, 'fictional-secret', [
          {
            'emails': ['friend@example.com'],
            'keyword': 'different',
            'paused': false,
          },
        ], knownIds: {});
        expect(noMatch, isEmpty);
      } finally {
        await servers.close();
      }
    },
  );

  test(
    'native SMTP transmits UTF-8 MIME and actual attachment bytes once',
    () async {
      final servers = LocalMailServers();
      await servers.start();
      try {
        await servers.transport.send(
          settings,
          'fictional-secret',
          OutgoingMail(
            to: 'friend@example.com',
            toName: '朋友',
            subject: '中文标题',
            body: '中文正文\n.line',
            messageId: '<stable-id@test.local>',
            attachments: [
              OutgoingAttachment(
                '附件.bin',
                Uint8List.fromList([1, 2, 3]),
                'application/octet-stream',
              ),
            ],
          ),
        );
        expect(servers.deliveries.length, 1);
        final message = MimeMessage.parseFromText(servers.deliveries.single);
        expect(message.decodeSubject(), '中文标题');
        expect(message.decodeTextPlainPart(), contains('中文正文'));
        expect(message.getHeaderValue('Message-ID'), '<stable-id@test.local>');
        expect(
          message.parts!.last.decodeContentBinary(),
          orderedEquals([1, 2, 3]),
        );
      } finally {
        await servers.close();
      }
    },
  );

  test('login and recipient failures expose only sanitized messages', () async {
    final servers = LocalMailServers()..rejectLogin = true;
    await servers.start();
    try {
      await expectLater(
        servers.transport.verify(settings, 'fictional-secret'),
        throwsA(
          isA<MailFailure>()
              .having((error) => error.kind, 'kind', 'auth')
              .having(
                (error) => error.toString(),
                'message',
                isNot(contains('fictional-secret')),
              ),
        ),
      );
      servers
        ..rejectLogin = false
        ..rejectRecipient = true;
      await expectLater(
        servers.transport.send(
          settings,
          'fictional-secret',
          const OutgoingMail(
            to: 'friend@example.com',
            toName: '朋友',
            subject: '标题',
            body: '正文',
            messageId: '<id@test.local>',
            attachments: [],
          ),
        ),
        throwsA(
          isA<MailFailure>().having((error) => error.kind, 'kind', 'bounce'),
        ),
      );
      expect(servers.deliveries, isEmpty);
    } finally {
      await servers.close();
    }
  });

  test(
    'lost SMTP acknowledgement is uncertain instead of safe to resend',
    () async {
      final servers = LocalMailServers()..dropReceipt = true;
      await servers.start();
      try {
        await expectLater(
          servers.transport.send(
            settings,
            'fictional-secret',
            const OutgoingMail(
              to: 'friend@example.com',
              toName: '朋友',
              subject: '测试',
              body: '正文',
              messageId: '<lost@test.local>',
              attachments: [],
            ),
          ),
          throwsA(
            isA<MailFailure>().having(
              (error) => error.uncertain,
              'uncertain',
              true,
            ),
          ),
        );
        expect(servers.deliveries.length, 1);
      } finally {
        await servers.close();
      }
    },
  );

  test(
    'production transport refuses a non-TLS server before sending credentials',
    () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      server.listen((socket) {
        sockets.add(socket);
        socket.write('* OK plaintext server\r\n');
        socket.listen((_) {}, onError: (_) {});
      });
      try {
        final target = MailSettings({
          'email': 'owner@qq.com',
          'imapHost': '127.0.0.1',
          'imapPort': '${server.port}',
          'smtpHost': '127.0.0.1',
          'smtpPort': '465',
          'ssl': true,
        });
        await expectLater(
          NativeMailTransport().verify(target, 'fictional-secret'),
          throwsA(
            isA<MailFailure>().having((error) => error.kind, 'kind', 'tls'),
          ),
        );
      } finally {
        for (final socket in sockets) {
          socket.destroy();
        }
        await server.close();
      }
    },
  );
}
