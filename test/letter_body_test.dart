import 'dart:io';

import 'package:email_friend/main.dart';
import 'package:email_friend/ui/letter_body.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';

void main() {
  test('cleans nested quote prefixes without dropping quoted content', () {
    expect(
      cleanLetterBody('> ssss\n>> 第二行\n > > 第三行\n>\n> 新段落'),
      'ssss\n第二行\n第三行\n\n新段落',
    );
  });

  test('normalizes line endings and excess blank lines, preserving layout', () {
    expect(
      cleanLetterBody('\r\n> 第一段  \r\n>\r\n>\r\n>\r\n> 第二段\r结尾\r\n'),
      '第一段\n\n第二段\n结尾',
    );
    expect(
      cleanLetterBody('开头\n  缩进\n1 > 0\n<原样> & 内容'),
      '开头\n  缩进\n1 > 0\n<原样> & 内容',
    );
    expect(cleanLetterBody('>\n>>\n  '), isEmpty);
  });

  test('preview cleans the body before collapsing its lines', () {
    expect(
      letterPreview({
        'body': '> ssss\n>> 下一行\n>\n> 1 > 0',
        'preview': '> ssss >> 下一行 > > 1 > 0',
      }),
      'ssss 下一行 1 > 0',
    );
    expect(letterPreview({'preview': ' >> ssss  '}), 'ssss');
    expect(letterPreview({'body': '  ', 'preview': '> 摘要'}), '摘要');
    expect(letterPreview({'body': '正常正文\n1 > 0', 'preview': '已有摘要'}), '已有摘要');
    expect(letterPreview({}), isEmpty);
    expect(
      letterPreview({
        'direction': 'sent',
        'body': '> 寄出的原文',
        'preview': '> 寄出的摘要',
      }),
      '> 寄出的摘要',
    );
  });

  testWidgets(
    'inbox cleans an existing flattened preview without storing edits',
    (tester) async {
      final c = testController(MemoryStore());
      await c.initialize(
        seedJson: File('test/fixtures/seed.json').readAsStringSync(),
      );
      final letter = c.letters.first;
      const body = '> ssss\r\n>> 下一行\r\n>\r\n> 1 > 0';
      const preview = '> ssss >> 下一行 > > 1 > 0';
      letter.addAll({'body': body, 'preview': preview});
      await tester.pumpWidget(MyApp(controller: c));
      await tester.pumpAndSettle();
      expect(find.text('ssss 下一行 1 > 0'), findsOneWidget);
      expect(find.text(preview), findsNothing);
      expect(letter['body'], body);
      expect(letter['preview'], preview);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  for (final sent in [false, true]) {
    testWidgets(
      '${sent ? 'sent' : 'received'} body retains its source when switching views',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final c = testController(MemoryStore());
        await c.initialize(
          seedJson: File('test/fixtures/seed.json').readAsStringSync(),
        );
        const source = '> ssss\r\n>\r\n>> 下一段';
        const html = '<p>原始格式 &gt; ssss</p>';
        final letter = c.letters.first;
        letter.addAll({
          'body': source,
          'rawHtml': html,
          'attachments': <Map<String, dynamic>>[],
        });
        await tester.pumpWidget(MyApp(controller: c));
        await tester.pumpAndSettle();
        await tester.tap(find.text(letter['fromName'] as String));
        letter['direction'] = sent ? 'sent' : 'received';
        c.changed();
        await tester.pumpAndSettle();
        expect(
          tester.widget<SelectableText>(find.byType(SelectableText)).data,
          sent ? source : 'ssss\n\n下一段',
        );
        await tester.tap(find.text('原始 HTML'));
        await tester.pumpAndSettle();
        expect(find.text('原始格式 > ssss', findRichText: true), findsOneWidget);
        await tester.tap(find.text('纯净正文'));
        await tester.pumpAndSettle();
        expect(
          tester.widget<SelectableText>(find.byType(SelectableText)).data,
          sent ? source : 'ssss\n\n下一段',
        );
        expect(letter['body'], source);
        expect(letter['rawHtml'], html);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
}
