import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/storage.dart';
import 'design.dart';

bool isImageAttachment(Json attachment) {
  final kind = (attachment['kind'] as String? ?? '').toLowerCase();
  final mime =
      (attachment['mimeType'] as String? ??
              attachment['contentType'] as String? ??
              '')
          .toLowerCase();
  final name = (attachment['name'] as String? ?? '').trim().toLowerCase();
  return kind == 'image' ||
      mime.startsWith('image/') ||
      RegExp(
        r'\.(jpe?g|png|gif|webp|bmp|wbmp|avif|heic|heif|tiff?|svg|ico)$',
      ).hasMatch(name);
}

/// Image attachments flow with the letter, while retaining their save action.
class LetterImage extends StatefulWidget {
  const LetterImage({
    super.key,
    required this.attachment,
    required this.store,
    required this.onSave,
  });

  final Json attachment;
  final LocalStore store;
  final VoidCallback onSave;

  @override
  State<LetterImage> createState() => _LetterImageState();
}

class _LetterImageState extends State<LetterImage> {
  late Future<Uint8List?> bytes;

  void load() {
    final id = widget.attachment['blobId'] as String?;
    bytes = id == null ? Future.value() : widget.store.getBlob(id);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(LetterImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.attachment['blobId'] != widget.attachment['blobId']) {
      load();
    }
  }

  Widget placeholder(String message) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
    color: context.palette.ink.withValues(alpha: .035),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.image_outlined, size: 28, color: context.palette.muted),
        const SizedBox(height: 10),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            color: context.palette.secondary,
            height: 1.6,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final name = widget.attachment['name'] as String? ?? '图片';
    final size = widget.attachment['size'] as String? ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: FutureBuilder<Uint8List?>(
            future: bytes,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return placeholder('正在读取图片…');
              }
              if (snapshot.hasError) return placeholder('图片读取失败，仍可尝试保存原文件');
              final data = snapshot.data;
              if (data == null) {
                return placeholder(
                  widget.attachment['blobId'] == null
                      ? '图片尚未下载，点击保存图片获取原图'
                      : '图片尚未下载到本机',
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) => ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 520),
                  child: Image.memory(
                    data,
                    width: double.infinity,
                    fit: BoxFit.contain,
                    cacheWidth:
                        (constraints.maxWidth *
                                MediaQuery.devicePixelRatioOf(context))
                            .ceil()
                            .clamp(1, 1600),
                    semanticLabel: name,
                    errorBuilder: (context, error, stackTrace) =>
                        placeholder('图片无法预览，仍可保存原文件'),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  size.isEmpty ? name : '$name · $size',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: context.palette.secondary,
                    height: 1.6,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextAction('保存图片', size: 12, onTap: widget.onSave),
          ],
        ),
      ],
    );
  }
}
