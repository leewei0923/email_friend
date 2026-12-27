import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../data/controller.dart';
import '../data/storage.dart';
import 'design.dart';
import 'letter_body.dart';

/// A nonmodal reference window; all draft fields remain mounted and editable.
class ComposeHistoryPreview extends StatefulWidget {
  const ComposeHistoryPreview({
    super.key,
    required this.controller,
    required this.recipient,
    required this.onClose,
  });

  final MailController controller;
  final String recipient;
  final VoidCallback onClose;

  @override
  State<ComposeHistoryPreview> createState() => _ComposeHistoryPreviewState();
}

class _ComposeHistoryPreviewState extends State<ComposeHistoryPreview> {
  final position = ValueNotifier<Offset?>(null);
  Offset? dragStartGlobal, dragStartWindow;
  bool collapsed = false;
  bool docked = true, dockRight = true;
  bool? sentOnly;
  String? selectedId;
  final scroll = ScrollController();

  String normalize(String address) => address.trim().toLowerCase();

  @override
  void didUpdateWidget(ComposeHistoryPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (normalize(oldWidget.recipient) != normalize(widget.recipient)) {
      selectedId = null;
      sentOnly = null;
      if (scroll.hasClients) scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    position.dispose();
    scroll.dispose();
    super.dispose();
  }

  void select(String? id) {
    setState(() => selectedId = id);
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final c = widget.controller;
      final address = normalize(widget.recipient);
      final hasRecipient = validEmail(address);
      final pal = c.penpals
          .where(
            (pal) => (pal['emails'] as List).any(
              (email) => normalize(email as String) == address,
            ),
          )
          .firstOrNull;
      final addresses = {
        address,
        if (pal != null)
          for (final email in pal['emails'] as List) normalize(email as String),
      };
      final history =
          c.letters.where((letter) {
            final sent = letter['direction'] == 'sent';
            final email =
                letter[sent ? 'toEmail' : 'fromEmail'] as String? ?? '';
            return hasRecipient && addresses.contains(normalize(email));
          }).toList()..sort(
            (a, b) => (b['fullTime'] as String? ?? '').compareTo(
              a['fullTime'] as String? ?? '',
            ),
          );
      final filtered = history
          .where(
            (letter) =>
                sentOnly == null || (letter['direction'] == 'sent') == sentOnly,
          )
          .toList();
      final selected = history
          .where((letter) => letter['id'] == selectedId)
          .firstOrNull;
      final name = pal?['name'] as String? ?? widget.recipient.trim();
      final p = context.palette;

      return LayoutBuilder(
        builder: (context, constraints) {
          final width = math.min(
            collapsed ? 44.0 : 288.0,
            math.max(0.0, constraints.maxWidth - 16),
          );
          final height = collapsed
              ? math.min(64.0, constraints.maxHeight)
              : math.min(
                  math.max(192.0, constraints.maxHeight * .38),
                  math.min(288.0, math.max(0.0, constraints.maxHeight - 16)),
                );
          final maxX = math.max(0.0, constraints.maxWidth - width);
          final maxY = math.max(0.0, constraints.maxHeight - height - 8);
          Offset constrain(Offset offset) =>
              Offset(offset.dx.clamp(0.0, maxX), offset.dy.clamp(0.0, maxY));
          Offset currentOffset() {
            final preferred = position.value ?? Offset(maxX, maxY);
            return constrain(
              Offset(
                docked ? (dockRight ? maxX : 0) : preferred.dx,
                preferred.dy,
              ),
            );
          }

          void snapToEdge() {
            final offset = currentOffset();
            dockRight = offset.dx >= maxX / 2;
            docked = true;
            position.value = Offset(dockRight ? maxX : 0, offset.dy);
            dragStartGlobal = dragStartWindow = null;
          }

          void resize(bool nextCollapsed) {
            snapToEdge();
            setState(() => collapsed = nextCollapsed);
          }

          Widget dragHandle(Widget child, {VoidCallback? onTap}) => MouseRegion(
            cursor: SystemMouseCursors.move,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onPanStart: (details) {
                dragStartGlobal = details.globalPosition;
                dragStartWindow = currentOffset();
                docked = false;
              },
              onPanUpdate: (details) {
                if (dragStartGlobal == null || dragStartWindow == null) return;
                // Retain all pointer events before the next display frame.
                position.value = constrain(
                  dragStartWindow! + details.globalPosition - dragStartGlobal!,
                );
              },
              onPanEnd: (_) => snapToEdge(),
              onPanCancel: snapToEdge,
              onTap: onTap,
              child: child,
            ),
          );
          return ValueListenableBuilder<Offset?>(
            valueListenable: position,
            builder: (context, preferred, child) {
              final offset = currentOffset();
              return Stack(
                children: [
                  Positioned(
                    left: offset.dx,
                    top: offset.dy,
                    width: width,
                    height: height,
                    child: child!,
                  ),
                ],
              );
            },
            // Pointer events only rebuild the position wrapper. Keep mail
            // queries, layout and the painted paper surface out of that loop.
            child: RepaintBoundary(
              child: TextFieldTapRegion(
                child: Semantics(
                  container: true,
                  explicitChildNodes: true,
                  label: '历史来往预览小窗',
                  child: Material(
                    key: const ValueKey('compose-history-window'),
                    color: PastelStyle.paper,
                    elevation: 8,
                    shadowColor: p.ink.withValues(alpha: .18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: p.accent.withValues(alpha: .25)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: collapsed
                        ? dragHandle(
                            Tooltip(
                              message: '展开历史小窗',
                              child: Semantics(
                                button: true,
                                label: '展开与$name的历史来往',
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.mail_outline,
                                        size: 20,
                                        color: p.accent,
                                      ),
                                      const SizedBox(height: 4),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '历史',
                                          style: TextStyle(
                                            fontSize: 11,
                                            height: 1.1,
                                            color: p.accent,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            onTap: () => resize(false),
                          )
                        : Column(
                            children: [
                              SizedBox(
                                height: 48,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: dragHandle(
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 14,
                                          ),
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.drag_indicator,
                                                size: 16,
                                                color: p.muted,
                                              ),
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  '历史来往',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: p.ink,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: '收起历史小窗',
                                      onPressed: () => resize(true),
                                      icon: const Icon(Icons.remove, size: 19),
                                      color: p.secondary,
                                      constraints:
                                          const BoxConstraints.tightFor(
                                            width: 40,
                                            height: 48,
                                          ),
                                      padding: EdgeInsets.zero,
                                    ),
                                    IconButton(
                                      tooltip: '关闭历史小窗',
                                      onPressed: widget.onClose,
                                      icon: const Icon(Icons.close, size: 18),
                                      color: p.secondary,
                                      constraints:
                                          const BoxConstraints.tightFor(
                                            width: 40,
                                            height: 48,
                                          ),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ],
                                ),
                              ),
                              if (!collapsed) ...[
                                Divider(
                                  height: 1,
                                  color: p.accent.withValues(alpha: .12),
                                ),
                                Expanded(
                                  child: Scrollbar(
                                    controller: scroll,
                                    child: ListView(
                                      controller: scroll,
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        10,
                                        14,
                                        16,
                                      ),
                                      children: [
                                        Text(
                                          name.isEmpty ? '尚未选择收件人' : name,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: p.secondary,
                                            height: 1.5,
                                          ),
                                        ),
                                        if (pal != null)
                                          Text(
                                            '合并 ${addresses.length} 个邮箱的来往记录',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: p.muted,
                                              height: 1.6,
                                            ),
                                          ),
                                        const SizedBox(height: 6),
                                        if (selected != null)
                                          ...letterDetails(context, selected)
                                        else ...[
                                          Wrap(
                                            spacing: 4,
                                            runSpacing: 4,
                                            children: [
                                              for (final (filter, label)
                                                  in <(bool?, String)>[
                                                    (null, '全部'),
                                                    (false, '已接收'),
                                                    (true, '已发送'),
                                                  ])
                                                Semantics(
                                                  selected: sentOnly == filter,
                                                  child: ActionButton(
                                                    label,
                                                    small: true,
                                                    kind: sentOnly == filter
                                                        ? 'tint'
                                                        : 'soft',
                                                    onTap: () => setState(
                                                      () => sentOnly = filter,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            '共 ${filtered.length} 封 · 最近来往在前',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: p.muted,
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          if (filtered.isEmpty)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 18,
                                                  ),
                                              child: Text(
                                                !validEmail(address)
                                                    ? '填写收件人邮箱后，可查看历史来往。'
                                                    : sentOnly == true
                                                    ? '还没有寄给对方的信'
                                                    : sentOnly == false
                                                    ? '还没有收到对方的信'
                                                    : '还没有与对方的历史来往',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  color: p.secondary,
                                                  height: 1.6,
                                                ),
                                              ),
                                            ),
                                          for (final letter in filtered)
                                            historyRow(context, letter),
                                        ],
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );

  Widget historyRow(BuildContext context, Json letter) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => select(letter['id'] as String),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${letter['direction'] == 'sent' ? '寄出' : '收到'} · ${letter['fullTime'] ?? ''}',
                style: TextStyle(fontSize: 11, color: p.muted, height: 1.5),
              ),
              const SizedBox(height: 4),
              Text(
                subjectOf(letter),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: p.ink,
                  fontWeight: FontWeight.w500,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                letterPreview(letter),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.secondary, height: 1.6),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String subjectOf(Json letter) =>
      (letter['subject'] as String? ?? '').trim().isEmpty
      ? '无主题'
      : letter['subject'] as String;

  List<Widget> letterDetails(BuildContext context, Json letter) {
    final p = context.palette;
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextAction('返回历史列表', size: 12, onTap: () => select(null)),
      ),
      const SizedBox(height: 8),
      Text(
        subjectOf(letter),
        style: TextStyle(
          fontSize: 15,
          color: p.ink,
          fontWeight: FontWeight.w600,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        '${letter['direction'] == 'sent' ? '我寄给对方' : '对方寄给我'} · ${letter['fullTime'] ?? ''}',
        style: TextStyle(fontSize: 11, color: p.muted, height: 1.6),
      ),
      const SizedBox(height: 14),
      SelectableText(
        letter['direction'] == 'sent'
            ? letter['body'] as String? ?? letter['preview'] as String? ?? ''
            : cleanLetterBody(
                letter['body'] as String? ?? letter['preview'] as String? ?? '',
              ),
        style: TextStyle(fontSize: 13, color: p.ink, height: 1.8),
      ),
      for (final attachment in letter['attachments'] as List? ?? [])
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            '附件 · ${attachment['name']} (${attachment['size'] ?? ''})',
            style: TextStyle(fontSize: 11, color: p.secondary, height: 1.5),
          ),
        ),
    ];
  }
}
