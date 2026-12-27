import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:email_friend/data/controller.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/letter_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';

class ImageStore extends MemoryStore {
  final reads = <String, int>{};
  final failures = <String>{};

  @override
  Future<Uint8List?> getBlob(String id) async {
    reads.update(id, (n) => n + 1, ifAbsent: () => 1);
    if (failures.contains(id)) throw StateError('read failed');
    return super.getBlob(id);
  }
}

Future<Uint8List> picture() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(const Color(0xFFB5CBD0), BlendMode.src);
  final drawing = recorder.endRecording();
  final image = await drawing.toImage(80, 60);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  drawing.dispose();
  return data!.buffer.asUint8List();
}

Future<MailController> readLetter(
  WidgetTester tester,
  ImageStore store,
  List<Map<String, dynamic>> attachments, {
  bool sent = false,
}) async {
  await tester.binding.setSurfaceSize(const Size(320, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = testController(store);
  await c.initialize(
    seedJson: File('test/fixtures/seed.json').readAsStringSync(),
  );
  c.letters.first.addAll({
    'direction': 'received',
    'toName': '林远',
    'body': '正文中的文字。',
    'attachments': attachments,
  });
  await tester.pumpWidget(MyApp(controller: c));
  await tester.pumpAndSettle();
  await tester.tap(find.text(c.letters.first['fromName'] as String));
  c.letters.first['direction'] = sent ? 'sent' : 'received';
  c.changed();
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
  return c;
}

void main() {
  for (final sent in [false, true]) {
    testWidgets(
      'images flow before files in ${sent ? 'sent' : 'received'} mail',
      (tester) async {
        final store = ImageStore();
        final bytes = (await tester.runAsync(picture))!;
        await store.putBlob('photo', bytes);
        final c = await readLetter(tester, store, [
          {'name': '笔记.pdf', 'size': '20 KB'},
          {'name': '照片.JPG', 'size': '1 KB', 'blobId': 'photo'},
          {'name': '图片无后缀', 'kind': 'image', 'blobId': 'photo'},
          {'name': '邮件图片.bin', 'mimeType': 'image/png', 'blobId': 'photo'},
        ], sent: sent);
        expect(find.byType(LetterImage), findsNWidgets(3));
        expect(find.byType(Image), findsNWidgets(3));
        await tester.runAsync(() async {
          for (final element in find.byType(Image).evaluate()) {
            await precacheImage((element.widget as Image).image, element);
          }
        });
        await tester.pumpAndSettle();
        expect(find.textContaining('无法预览'), findsNothing);
        expect(
          tester.getTopLeft(find.byType(SelectableText)).dy,
          lessThan(tester.getTopLeft(find.byType(LetterImage).first).dy),
        );
        expect(
          tester.getBottomLeft(find.byType(LetterImage).last).dy,
          lessThan(tester.getTopLeft(find.text('附件')).dy),
        );
        expect(find.text('笔记.pdf'), findsOneWidget);
        expect(find.text('照片.JPG'), findsNothing); // No duplicate file row.
        final reads = store.reads['photo'];
        await tester.tap(find.bySemanticsLabel('星标收藏'));
        await tester.pumpAndSettle();
        expect(store.reads['photo'], reads);
        expect(c.letters.first['starred'], true);
        await tester.scrollUntilVisible(
          find.text('笔记.pdf'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('笔记.pdf'));
        await tester.pumpAndSettle();
        expect(find.text('附件缺少文件内容，请重新选择实际文件'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('missing, unreadable and invalid images retain save actions', (
    tester,
  ) async {
    final store = ImageStore()..failures.add('unreadable');
    await store.putBlob('invalid', Uint8List.fromList([1, 2, 3]));
    await readLetter(tester, store, [
      {'name': '演示.jpg', 'size': '1 KB'},
      {'name': '未下载.png', 'blobId': 'missing'},
      {'name': '读取失败.gif', 'blobId': 'unreadable'},
      {'name': '损坏.webp', 'blobId': 'invalid'},
    ]);
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage(
          (element.widget as Image).image,
          element,
          onError: (_, _) {},
        );
      }
    });
    await tester.pumpAndSettle();
    expect(find.text('图片尚未下载，点击保存图片获取原图'), findsOneWidget);
    expect(find.text('图片尚未下载到本机'), findsOneWidget);
    expect(find.text('图片读取失败，仍可尝试保存原文件'), findsOneWidget);
    expect(find.text('图片无法预览，仍可保存原文件'), findsOneWidget);
    expect(find.text('保存图片'), findsNWidgets(4));
    expect(find.text('附件'), findsNothing);
    await tester.ensureVisible(find.text('保存图片').first);
    await tester.tap(find.text('保存图片').first);
    await tester.pumpAndSettle();
    expect(find.text('附件缺少文件内容，请重新选择实际文件'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
