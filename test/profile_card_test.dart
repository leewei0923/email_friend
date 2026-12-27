import 'dart:io';
import 'dart:ui' as ui;

import 'package:email_friend/data/profile_card.dart';
import 'package:email_friend/main.dart';
import 'package:email_friend/ui/profile_card.dart';
import 'package:email_friend/ui/profile_card_preview.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/mail.dart';
import 'support/memory_store.dart';
import 'support/navigation.dart';

final seed = File('test/fixtures/seed.json').readAsStringSync();

class CardFilePicker extends FilePickerPlatform {
  Uint8List? bytes;
  Uri? result = Uri.parse('file:///card.png');
  bool fail = false;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    this.bytes = bytes;
    if (fail) throw StateError('disk full');
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('card uses the current account and safely restores the paper tone', () {
    final card = ProfileCardData.fromJson({
      'email': 'old@example.com',
      'name': '旧昵称',
      'paper': 123,
    }, email: ' current@163.com ');
    expect(card.email, 'current@163.com');
    expect(card.paper, cardTones.keys.first);
  });

  test(
    'paper tone retries failed saves and retains previous card data',
    () async {
      final store = MemoryStore();
      final c = testController(store);
      await c.initialize(seedJson: seed);
      final legacy = {
        'name': '之前填写的昵称',
        'email': 'old@example.com',
        'code': '旧书店',
        'paper': cardTones.keys.first,
      };
      c.state['profileCard'] = legacy;
      await c.save();
      c.state['profileCard'] = {...legacy, 'paper': 0xFF1C1C1E};
      store.failNext = true;
      await expectLater(c.save(), throwsStateError);
      await c.flush();
      expect(c.storageError, isNotNull);
      expect(c.state['profileCard']['paper'], 0xFF1C1C1E);
      await c.save();
      final restored = testController(store);
      await restored.initialize(seedJson: seed);
      expect(restored.state['profileCard'], {...legacy, 'paper': 0xFF1C1C1E});
      c.dispose();
      restored.dispose();
    },
  );

  testWidgets(
    'opening my card immediately shows and copies only the bound email',
    (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final c = testController(MemoryStore());
      await c.initialize(seedJson: seed);
      final email = c.account['email'] as String;
      final legacy = {
        'email': 'old@example.com',
        'name': '旧昵称',
        'bio': '旧介绍',
        'code': '旧口令',
      };
      c.state['profileCard'] = legacy;
      await tester.pumpWidget(MyApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(navigationTab('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的名片'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileCardPage), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(TextFormField), findsNothing);
      expect(find.text('更多设置'), findsNothing);
      expect(find.text('旧昵称'), findsNothing);
      expect(find.text('旧介绍'), findsNothing);
      expect(find.text('旧口令'), findsNothing);
      expect(find.text('old@example.com'), findsNothing);
      expect(find.text(email), findsOneWidget);
      expect(find.text('复制邮箱，加我为笔友'), findsOneWidget);
      expect(find.textContaining('扫码'), findsNothing);
      await tester.tap(find.text('复制邮箱'));
      await tester.pumpAndSettle();
      expect(copied, email);
      await tester.tap(find.byTooltip('夜读深灰'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ProfileCardPreview>(find.byType(ProfileCardPreview))
            .data
            .paper,
        0xFF1C1C1E,
      );
      expect(c.state['profileCard'], {...legacy, 'paper': 0xFF1C1C1E});
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileCardPage), findsNothing);
      c.account['email'] = 'new@163.com';
      c.changed();
      await tester.tap(find.text('我的名片'));
      await tester.pumpAndSettle();
      expect(find.text('new@163.com'), findsOneWidget);
      expect(find.text(email), findsNothing);
      expect(
        tester
            .widget<ProfileCardPreview>(find.byType(ProfileCardPreview))
            .data
            .paper,
        0xFF1C1C1E,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await c.flush();
      c.dispose();
    },
  );

  testWidgets(
    'an unbound account offers binding without exposing a stale card address',
    (tester) async {
      final c = testController(MemoryStore());
      await c.initialize(seedJson: seed);
      c.account['bound'] = false;
      c.state['page'] = 'profile-card';
      c.state['profileCard'] = {'email': 'old@example.com'};
      await tester.pumpWidget(MyApp(controller: c));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileCardPreview), findsNothing);
      expect(find.text('old@example.com'), findsNothing);
      expect(find.text('保存图片'), findsNothing);
      await tester.tap(find.text('绑定邮箱'));
      await tester.pumpAndSettle();
      expect(find.text('授权码指引'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'email-only card exports PNG and handles cancellation and failure',
    (tester) async {
      final previous = FilePickerPlatform.instance;
      final picker = CardFilePicker();
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);
      final c = testController(MemoryStore());
      await c.initialize(seedJson: seed);
      await tester.pumpWidget(MyApp(controller: c));
      await tester.pumpAndSettle();
      await tester.tap(navigationTab('我的'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('我的名片'));
      await tester.pumpAndSettle();
      Future<void> save() async {
        final action =
            tester
                    .widget<FilledButton>(
                      find.widgetWithText(FilledButton, '保存图片'),
                    )
                    .onPressed!
                as Future<void> Function();
        await tester.runAsync(() async {
          final pending = action();
          await tester.pump();
          await pending.timeout(const Duration(seconds: 10));
        });
        await tester.pumpAndSettle();
      }

      picker.result = null;
      await save();
      expect(picker.bytes!.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
      final png = ByteData.sublistView(picker.bytes!);
      expect(png.getUint32(16), 1020);
      expect(png.getUint32(20), 1368);
      expect(find.text('已保存名片图片'), findsNothing);
      picker.result = Uri.parse('file:///card.png');
      await save();
      expect(find.text('已保存名片图片'), findsOneWidget);
      picker.fail = true;
      await save();
      expect(find.text('图片保存失败，请重试'), findsOneWidget);
      expect(find.text('保存图片'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets('all three tones fit a small screen and export a long email', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final paper in cardTones.keys) {
      final key = GlobalKey();
      final data = ProfileCardData(
        email: '${'long-email' * 20}@example.com',
        paper: paper,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: FittedBox(
                child: RepaintBoundary(
                  key: key,
                  child: ProfileCardPreview(data: data),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text(data.email), findsOneWidget);
      expect(find.text('复制邮箱，加我为笔友'), findsOneWidget);
      final boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 3);
        try {
          expect(image.width, 1020);
          expect(image.height, 1368);
          expect(
            await image.toByteData(format: ui.ImageByteFormat.png),
            isNotNull,
          );
        } finally {
          image.dispose();
        }
      });
    }
  });
}
