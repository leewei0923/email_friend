import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../data/controller.dart';
import '../data/profile_card.dart';
import '../data/storage.dart';
import 'design.dart';
import 'profile_card_preview.dart';

class ProfileCardPage extends StatefulWidget {
  const ProfileCardPage({
    super.key,
    required this.controller,
    required this.onBack,
    required this.onBind,
    required this.onToast,
  });

  final MailController controller;
  final VoidCallback onBack, onBind;
  final ValueChanged<String> onToast;

  @override
  State<ProfileCardPage> createState() => _ProfileCardPageState();
}

class _ProfileCardPageState extends State<ProfileCardPage> {
  final previewKey = GlobalKey();
  bool exporting = false;

  ProfileCardData get data {
    final saved = widget.controller.state['profileCard'];
    return ProfileCardData.fromJson(
      saved is Map ? Json.from(saved) : {},
      email: widget.controller.account['bound'] == true
          ? widget.controller.account['email'] as String? ?? ''
          : '',
    );
  }

  void selectPaper(int paper) {
    final saved = widget.controller.state['profileCard'];
    // Keep previously saved card information intact while updating the tone.
    widget.controller.state['profileCard'] = {
      if (saved is Map) ...Json.from(saved),
      'paper': paper,
    };
    setState(() {});
    widget.controller.changed();
  }

  Future<void> copyEmail() async {
    final email = data.email;
    if (!validEmail(email)) return;
    try {
      await Clipboard.setData(ClipboardData(text: email));
      if (mounted) widget.onToast('已复制邮箱');
    } catch (_) {
      if (mounted) widget.onToast('复制失败，请重试');
    }
  }

  Future<void> export() async {
    if (exporting || !validEmail(data.email)) return;
    setState(() => exporting = true);
    try {
      unawaited(Scrollable.ensureVisible(previewKey.currentContext!));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary =
          previewKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final ByteData? png;
      try {
        png = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
      if (!mounted) return;
      if (png == null) throw StateError('PNG encoding failed');
      final uri = await FilePicker.saveFile(
        fileName: 'laixin-card.png',
        bytes: png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        mimeType: 'image/png',
        dialogTitle: '保存名片图片',
      );
      if (mounted && uri != null) widget.onToast('已保存名片图片');
    } catch (_) {
      if (mounted) widget.onToast('图片保存失败，请重试');
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  Widget tones(ProfileCardData card) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final entry in cardTones.entries)
        Semantics(
          button: true,
          selected: card.paper == entry.key,
          label: entry.value,
          child: Tooltip(
            message: entry.value,
            child: InkResponse(
              onTap: exporting ? null : () => selectPaper(entry.key),
              radius: 22,
              child: SizedBox(
                width: 32,
                height: 44,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: card.paper == entry.key
                            ? const Color(0xFF2C2C2E)
                            : Colors.transparent,
                      ),
                    ),
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Color(entry.key),
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0x332C2C2E)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final card = data;
    final ready = validEmail(card.email);
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: const Color(0xFF4F4B45),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      minimumSize: const Size(0, 36),
      textStyle: const TextStyle(
        fontSize: 11.5,
        fontFamily: 'Microsoft YaHei',
        fontFamilyFallback: ['PingFang SC', 'Noto Sans SC', 'sans-serif'],
      ),
      shape: const StadiumBorder(),
    );
    return ColoredBox(
      color: const Color(0xFFEFECE6),
      child: Column(
        children: [
          SubHeader(title: '我的名片', onBack: widget.onBack),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 48).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 340),
                      child: ready
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AspectRatio(
                                  aspectRatio: 340 / 456,
                                  child: FittedBox(
                                    child: RepaintBoundary(
                                      key: previewKey,
                                      child: ProfileCardPreview(
                                        data: card,
                                        onCopyEmail: exporting
                                            ? null
                                            : copyEmail,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 24),
                                Material(
                                  color: Colors.transparent,
                                  child: Wrap(
                                    alignment: WrapAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 8,
                                    runSpacing: 12,
                                    children: [
                                      tones(card),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          OutlinedButton(
                                            style: buttonStyle.copyWith(
                                              side:
                                                  const WidgetStatePropertyAll(
                                                    BorderSide(
                                                      color: Color(0x262C2C2E),
                                                    ),
                                                  ),
                                            ),
                                            onPressed: exporting
                                                ? null
                                                : copyEmail,
                                            child: const Text('复制邮箱'),
                                          ),
                                          const SizedBox(width: 8),
                                          FilledButton(
                                            style: buttonStyle.copyWith(
                                              backgroundColor:
                                                  const WidgetStatePropertyAll(
                                                    Color(0xFF2C2C2E),
                                                  ),
                                              foregroundColor:
                                                  const WidgetStatePropertyAll(
                                                    Color(0xFFFFFDF9),
                                                  ),
                                            ),
                                            onPressed: exporting
                                                ? null
                                                : export,
                                            child: Text(
                                              exporting ? '生成中…' : '保存图片',
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text('绑定邮箱后，即可生成我的名片。'),
                                const SizedBox(height: 16),
                                FilledButton(
                                  onPressed: widget.onBind,
                                  child: const Text('绑定邮箱'),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
