import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../data/controller.dart';
import '../data/storage.dart';
import 'design.dart';
import 'compose_history_preview.dart';
import 'paper_plane_send_transition.dart';
import 'compose_sheet.dart';

typedef DrawerOpener = void Function(String title, WidgetBuilder builder);
typedef ConfirmAction =
    void Function(
      String title,
      String description,
      VoidCallback action, {
      bool destructive,
      String ok,
    });

class ComposePage extends StatefulWidget {
  const ComposePage({
    super.key,
    required this.controller,
    required this.initial,
    required this.onBack,
    required this.onToast,
    required this.showDrawer,
    required this.closeDrawer,
    required this.onDrafts,
    required this.onSent,
    this.sheetBackground,
  });
  final MailController controller;
  final Json initial;
  final VoidCallback onBack, closeDrawer, onDrafts;
  final ValueChanged<String> onSent;
  final ValueChanged<String> onToast;
  final DrawerOpener showDrawer;
  final Widget? sheetBackground;
  @override
  ComposePageState createState() => ComposePageState();
}

class ComposePageState extends State<ComposePage> with WidgetsBindingObserver {
  final sheetKey = GlobalKey<ComposeSheetState>();
  MailController get c => widget.controller;
  late final TextEditingController to, subject, body, nick;
  late List<Json> attachments;
  String? id, error;
  String toName = '', tip = '输入后自动存草稿', status = 'draft';
  bool addWhitelist = true, busy = false, sent = false;
  bool historyOpen = false;
  bool leaving = false;
  Timer? debounce;
  @override
  void initState() {
    super.initState();
    final d = widget.initial;
    id = d['id'] as String?;
    toName = d['toName'] as String? ?? '';
    to = TextEditingController(text: d['toEmail'] as String? ?? '');
    subject = TextEditingController(text: d['subject'] as String? ?? '');
    body = TextEditingController(text: d['body'] as String? ?? '');
    nick = TextEditingController();
    attachments = (d['attachments'] as List? ?? [])
        .map((a) => Json.from(a as Map))
        .toList();
    error = (d['reason'] as String?)?.isNotEmpty == true
        ? d['reason'] as String
        : null;
    status = d['status'] as String? ?? 'draft';
    if (id != null) tip = '已存草稿 ${clock()}';
    WidgetsBinding.instance.addObserver(this);
  }

  bool get isNew => validEmail(to.text) && !c.knownEmail(to.text);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(persist().catchError((Object _) {}));
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    if (!sent) unawaited(persist(updateUi: false).catchError((Object _) {}));
    to.dispose();
    subject.dispose();
    body.dispose();
    nick.dispose();
    super.dispose();
  }

  void edited(String _) {
    debounce?.cancel();
    setState(() => tip = '正在保存…');
    debounce = Timer(const Duration(milliseconds: 500), () {
      unawaited(persist().catchError((Object _) {}));
    });
  }

  Future<void> persist({
    String? failure,
    String reason = '',
    bool updateUi = true,
  }) async {
    if (sent) return;
    if (id == null &&
        to.text.trim().isEmpty &&
        body.text.trim().isEmpty &&
        subject.text.trim().isEmpty &&
        attachments.isEmpty) {
      return;
    }
    id ??= newId('d');
    if (failure != null) status = failure;
    final pal = c.penpals
        .where(
          (p) => (p['emails'] as List).any(
            (e) => e.toString().toLowerCase() == to.text.trim().toLowerCase(),
          ),
        )
        .firstOrNull;
    final record = <String, dynamic>{
      'id': id,
      'toEmail': to.text.trim(),
      'toName': pal?['name'] ?? toName,
      'subject': subject.text,
      'body': body.text,
      'attachments': attachments.map((a) => Json.from(a)).toList(),
      'status': status,
      'reason': reason.isNotEmpty ? reason : error ?? '',
      'savedAt': clock(),
    };
    final index = c.drafts.indexWhere((d) => d['id'] == id);
    if (index < 0) {
      c.drafts.insert(0, record);
    } else {
      c.drafts[index] = record;
    }
    try {
      await c.save();
      if (mounted && updateUi) setState(() => tip = '已存草稿 ${clock()}');
    } catch (_) {
      if (mounted && updateUi) setState(() => tip = '保存失败，请重试');
      rethrow;
    }
  }

  Future<void> back() async {
    if (leaving || busy || sent) return;
    setState(() => leaving = true);
    FocusManager.instance.primaryFocus?.unfocus();
    debounce?.cancel();
    try {
      await persist();
      if (!mounted) return;
      await sheetKey.currentState?.dismiss();
      if (mounted) widget.onBack();
    } catch (_) {
      if (!mounted) return;
      setState(() => leaving = false);
      widget.onToast('草稿保存失败，内容仍保留，请重试');
    }
  }

  Future<void> send() async {
    if (busy || sent) return;
    if (!validEmail(to.text)) {
      widget.onToast('请填写有效的收件人邮箱');
      return;
    }
    if (body.text.trim().isEmpty) {
      widget.onToast('请先写点内容');
      return;
    }
    debounce?.cancel();
    setState(() {
      busy = true;
      historyOpen = false;
    });
    try {
      final tooLarge =
          attachments.fold<num>(0, (sum, a) => sum + (a['mb'] as num? ?? 0)) >
          20;
      final failure = tooLarge ? 'size' : c.sim['sendSim'] as String;
      if (failure != 'ok' || c.account['authExpired'] == true) {
        status = c.account['authExpired'] == true ? 'network' : failure;
        error = switch (status) {
          'size' => '附件超过 20 MB 上限，已存入草稿箱。',
          'bounce' => '收件地址不存在，退信（550）：${to.text.trim()}',
          _ =>
            c.account['authExpired'] == true
                ? '邮箱授权失效，请重新连接后发送。'
                : '当前网络已断开，信件未发出，已存入草稿箱。',
        };
        await persist(failure: status, reason: error!);
        return;
      }
      final oldPenpals = List<Json>.from(c.penpals);
      if (isNew && addWhitelist) {
        c.penpals.add({
          'id': newId('p'),
          'name': nick.text.trim().isEmpty
              ? to.text.split('@').first
              : nick.text.trim(),
          'emails': [to.text.trim()],
          'keyword': '',
          'paused': false,
        });
      }
      // Keep the draft until the local demo transaction has committed successfully.
      final oldDrafts = List<Json>.from(c.drafts);
      final oldLetters = List<Json>.from(c.letters);
      final recipient = c.penpals
          .where(
            (p) => (p['emails'] as List).any(
              (e) => e.toString().toLowerCase() == to.text.trim().toLowerCase(),
            ),
          )
          .firstOrNull;
      final recipientName =
          recipient?['name'] as String? ??
          (toName.isEmpty ? to.text.trim() : toName);
      final now = DateTime.now();
      c.state['letters'] = [
        ...oldLetters,
        {
          'id': newId('l'),
          'direction': 'sent',
          'fromName': '我',
          'fromEmail': c.account['email'],
          'toName': recipientName,
          'toEmail': to.text.trim(),
          'time': clock(),
          'fullTime': now
              .toIso8601String()
              .substring(0, 19)
              .replaceFirst('T', ' '),
          'subject': subject.text,
          'body': body.text,
          'preview': body.text.trim().replaceAll(RegExp(r'\s+'), ' '),
          'rawHtml': '<pre>${const HtmlEscape().convert(body.text)}</pre>',
          'unread': false,
          'starred': false,
          'attachments': attachments.map((a) => Json.from(a)).toList(),
        },
      ];
      c.state['drafts'] = c.drafts.where((d) => d['id'] != id).toList();
      try {
        await c.save();
      } catch (_) {
        c.state['drafts'] = oldDrafts;
        c.state['penpals'] = oldPenpals;
        c.state['letters'] = oldLetters;
        rethrow;
      }
      sent = true;
      if (mounted) {
        FocusManager.instance.primaryFocus?.unfocus();
        widget.onSent(recipientName);
      }
    } catch (_) {
      if (mounted) widget.onToast('保存失败，信件内容仍保留，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void selectPenpal(Json pal) {
    to.text = (pal['emails'] as List).first as String;
    toName = pal['name'] as String;
    edited('');
  }

  void pickPenpal() => widget.showDrawer(
    '选择笔友',
    (context) => columnGap([
      if (c.penpals.isEmpty) const Text('还没有笔友，请先添加。'),
      ...c.penpals.map(
        (p) => Panel(
          onTap: () {
            selectPenpal(p);
            widget.closeDrawer();
          },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  p['name'] as String,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Flexible(
                child: Text(
                  (p['emails'] as List).first as String,
                  style: TextStyle(fontSize: 12, color: context.palette.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    ], 8),
  );

  void previewHistory() {
    if (!validEmail(to.text)) {
      widget.onToast('请先填写收件人邮箱或选择笔友');
      return;
    }
    setState(() => historyOpen = true);
  }

  Future<void> pickFiles() async {
    try {
      final result = await FilePicker.pickFiles();
      if (result.isEmpty || !mounted) return;
      for (final file in result) {
        final fileSize = await file.length();
        if (fileSize == null) {
          widget.onToast('无法读取文件大小');
          continue;
        }

        final current = attachments.fold<num>(
          0,
          (sum, a) => sum + (a['mb'] as num? ?? 0),
        );
        if (fileSize > 20 * 1024 * 1024 ||
            current + fileSize / (1024 * 1024) > 20) {
          widget.onToast('附件总大小不能超过 20 MB');
          continue;
        }

        final fileBytes = await file.readAsBytes();
        final blobId = newId('file');
        await c.store.putBlob(blobId, fileBytes);
        attachments.add({
          'name': file.name,
          'size': fileSize < 1024 * 1024
              ? '${(fileSize / 1024).toStringAsFixed(0)} KB'
              : '${(fileSize / 1024 / 1024).toStringAsFixed(1)} MB',
          'mb': fileSize / (1024 * 1024),
          'blobId': blobId,
        });
      }
      await persist();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) widget.onToast('附件保存失败，请检查可用空间后重试');
    }
  }

  void attachmentDrawer() => widget.showDrawer(
    '添加图片或附件',
    (context) => columnGap([
      ActionButton(
        '从设备选择文件',
        kind: 'primary',
        full: true,
        onTap: () {
          widget.closeDrawer();
          unawaited(pickFiles());
        },
      ),
      Text(
        '以下为原型演示附件，不包含实际文件',
        style: TextStyle(fontSize: 12, color: context.palette.muted),
      ),
      for (final item in [
        {'name': '河边晚霞.jpg', 'size': '1.8 MB', 'mb': 1.8},
        {'name': '读书笔记.pdf', 'size': '3.6 MB', 'mb': 3.6},
        {'name': '原画视频.mov', 'size': '24.5 MB · 超限测试', 'mb': 24.5},
      ])
        Panel(
          onTap: () {
            attachments.add(Json.from(item));
            widget.closeDrawer();
            edited('');
          },
          child: Row(
            children: [
              Expanded(
                child: Text(
                  item['name'] as String,
                  style: const TextStyle(fontSize: 13.5),
                ),
              ),
              Text(
                item['size'] as String,
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              ),
            ],
          ),
        ),
    ], 8),
  );

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: leaving,
    child: ExcludeFocus(
      excluding: leaving,
      child: widget.sheetBackground == null
          ? contents(context)
          : ComposeSheet(
              key: sheetKey,
              background: widget.sheetBackground!,
              onDismiss: () => unawaited(back()),
              builder: (context, scroll) => contents(context, scroll: scroll),
            ),
    ),
  );

  Widget contents(BuildContext context, {ScrollController? scroll}) => Stack(
    children: [
      editor(context, scroll: scroll),
      if (historyOpen)
        Positioned.fill(
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: to,
            builder: (context, value, _) => ComposeHistoryPreview(
              controller: c,
              recipient: value.text,
              onClose: () => setState(() => historyOpen = false),
            ),
          ),
        ),
    ],
  );

  Widget editor(BuildContext context, {ScrollController? scroll}) {
    final p = context.palette;
    final recipient = c.penpals
        .where(
          (pal) => (pal['emails'] as List).any(
            (email) =>
                email.toString().trim().toLowerCase() ==
                to.text.trim().toLowerCase(),
          ),
        )
        .firstOrNull;
    final quickPals = c.penpals
        .where(
          (pal) => pal['paused'] != true && (pal['emails'] as List).isNotEmpty,
        )
        .take(4)
        .toList();
    Widget rule() => Divider(height: 1, color: p.ink.withValues(alpha: .08));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              SizedBox(
                width: 74,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: IconSquare(
                    widget.sheetBackground == null ? 'back' : 'close',
                    label: '返回',
                    onTap: () => unawaited(back()),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  widget.initial['id'] != null
                      ? '继续写信'
                      : (widget.initial['subject'] as String? ?? '').startsWith(
                          'Re:',
                        )
                      ? '回信'
                      : '写新信',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              SizedBox(
                width: 74,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ActionButton(
                    busy ? '处理中…' : '发送',
                    small: true,
                    kind: 'primary',
                    onTap: busy ? null : () => unawaited(send()),
                  ),
                ),
              ),
            ],
          ),
        ),
        rule(),
        PageScroll(
          noTab: true,
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: PaperPlaneComposeBody(
            child: columnGap([
              if (error != null)
                Panel(
                  highlight: true,
                  highlightColor: danger,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        failLabel(status),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: danger,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        error!,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.6,
                          color: danger,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          ActionButton(
                            '去草稿箱',
                            small: true,
                            onTap: widget.onDrafts,
                          ),
                          const SizedBox(width: 8),
                          ActionButton(
                            '重试',
                            small: true,
                            kind: 'primary',
                            onTap: () => unawaited(send()),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 8, 6, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          '收件人',
                          style: TextStyle(fontSize: 12, color: p.secondary),
                        ),
                        if (recipient != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '给 ${recipient['name']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: p.ink),
                            ),
                          ),
                          Semantics(
                            label: '移除收件人',
                            button: true,
                            child: InkWell(
                              onTap: () {
                                to.clear();
                                toName = '';
                                edited('');
                              },
                              borderRadius: BorderRadius.circular(12),
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: LineIcon('close', size: 12),
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        TextAction(
                          '历史来往',
                          size: 12,
                          color: p.accent,
                          onTap: previewHistory,
                        ),
                        TextAction(
                          '选笔友',
                          size: 12,
                          color: p.accent,
                          onTap: pickPenpal,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    EmailAddressField(
                      controller: to,
                      label: '收件人',
                      onChanged: (v) {
                        toName = '';
                        edited(v);
                      },
                    ),
                  ],
                ),
              ),
              if (to.text.trim().isEmpty && quickPals.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Text(
                          '笔友',
                          style: TextStyle(fontSize: 11, color: p.muted),
                        ),
                        const SizedBox(width: 8),
                        for (final pal in quickPals)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Semantics(
                              button: true,
                              label: '写信给${pal['name']}',
                              child: InkWell(
                                key: ValueKey('compose-penpal-${pal['id']}'),
                                onTap: () => selectPenpal(pal),
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: p.ink.withValues(alpha: .12),
                                    ),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    pal['name'] as String,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.secondary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              rule(),
              if (isNew)
                Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: Checkbox(
                              value: addWhitelist,
                              activeColor: p.accent,
                              onChanged: (v) =>
                                  setState(() => addWhitelist = v ?? false),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '同时加入白名单',
                            style: TextStyle(fontSize: 13, color: p.secondary),
                          ),
                        ],
                      ),
                      if (addWhitelist) ...[
                        const SizedBox(height: 8),
                        MailField(
                          controller: nick,
                          hint: '备注昵称（选填）',
                          bare: true,
                          onChanged: edited,
                        ),
                      ],
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 10,
                ),
                child: TextField(
                  key: const ValueKey('compose-subject'),
                  controller: subject,
                  onChanged: edited,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(fontSize: 18, height: 1.5, color: p.ink),
                  cursorColor: p.accent,
                  decoration: InputDecoration(
                    hintText: '给这封信起个标题（选填）',
                    hintStyle: TextStyle(color: p.muted),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                ),
              ),
              rule(),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 12, 6, 16),
                child: TextField(
                  key: const ValueKey('compose-body'),
                  controller: body,
                  minLines: 8,
                  maxLines: null,
                  onChanged: edited,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.95,
                    letterSpacing: .3,
                    color: p.ink,
                  ),
                  cursorColor: p.accent,
                  decoration: InputDecoration(
                    hintText: '写点什么吧……',
                    hintStyle: TextStyle(color: p.muted),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  ),
                ),
              ),
              for (var i = 0; i < attachments.length; i++)
                Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${attachments[i]['name']} (${attachments[i]['size']})',
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      IconSquare(
                        'close',
                        label: '移除附件',
                        onTap: () async {
                          final removed = attachments.removeAt(i);
                          setState(() {});
                          try {
                            await persist();
                            if (removed['blobId'] != null) {
                              await c.store.deleteBlobs([
                                removed['blobId'] as String,
                              ]);
                            }
                          } catch (_) {
                            attachments.insert(i, removed);
                            if (mounted) setState(() {});
                          }
                        },
                      ),
                    ],
                  ),
                ),
            ], 0),
          ),
        ),
        rule(),
        Padding(
          key: const ValueKey('compose-toolbar'),
          padding: const EdgeInsets.fromLTRB(10, 4, 18, 6),
          child: Row(
            children: [
              IconSquare('file', label: '添加图片或附件', onTap: attachmentDrawer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tip,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 10.5, color: p.muted),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 1,
                height: 12,
                color: p.ink.withValues(alpha: .12),
              ),
              const SizedBox(width: 12),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: body,
                builder: (context, value, _) => Text(
                  '${value.text.characters.where((c) => c.trim().isNotEmpty).length} 字',
                  key: const ValueKey('compose-character-count'),
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class PenpalEditPage extends StatefulWidget {
  const PenpalEditPage({
    super.key,
    required this.controller,
    required this.id,
    required this.onBack,
    required this.onToast,
    required this.confirm,
  });
  final MailController controller;
  final String? id;
  final VoidCallback onBack;
  final ValueChanged<String> onToast;
  final ConfirmAction confirm;
  @override
  State<PenpalEditPage> createState() => _PenpalEditPageState();
}

class _PenpalEditPageState extends State<PenpalEditPage> {
  late TextEditingController name, keyword;
  late List<TextEditingController> emails;
  bool backfill = false, busy = false;
  Json? get pal =>
      widget.controller.penpals.where((p) => p['id'] == widget.id).firstOrNull;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: pal?['name'] as String? ?? '');
    keyword = TextEditingController(text: pal?['keyword'] as String? ?? '');
    emails = (pal?['emails'] as List? ?? [''])
        .map((e) => TextEditingController(text: e as String))
        .toList();
  }

  @override
  void dispose() {
    name.dispose();
    keyword.dispose();
    for (final e in emails) {
      e.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    final addresses = emails
        .map((e) => e.text.trim().toLowerCase())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    if (name.text.trim().isEmpty) {
      widget.onToast('请填写昵称');
      return;
    }
    if (addresses.isEmpty || !addresses.every(validEmail)) {
      widget.onToast('请填写有效邮箱');
      return;
    }
    if (widget.controller.penpals.any(
      (p) =>
          p['id'] != widget.id &&
          (p['emails'] as List).any(
            (e) => addresses.contains(e.toString().toLowerCase()),
          ),
    )) {
      widget.onToast('此邮箱已绑定其他笔友');
      return;
    }
    setState(() => busy = true);
    final record = {
      'id': widget.id ?? newId('p'),
      'name': name.text.trim(),
      'emails': addresses,
      'keyword': keyword.text.trim(),
      'paused': pal?['paused'] ?? false,
    };
    final old = List<Json>.from(widget.controller.penpals);
    final index = widget.controller.penpals.indexWhere(
      (p) => p['id'] == widget.id,
    );
    if (index < 0) {
      widget.controller.penpals.add(record);
    } else {
      widget.controller.penpals[index] = record;
    }
    try {
      await widget.controller.save();
      if (mounted) {
        widget.onToast(backfill ? '已保存，历史回溯将在接入邮箱后可用' : '已保存');
        widget.onBack();
      }
    } catch (_) {
      widget.controller.state['penpals'] = old;
      if (mounted) widget.onToast('保存失败，请重试');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SubHeader(
        title: pal == null ? '添加笔友' : '编辑笔友',
        onBack: widget.onBack,
        trailing: ActionButton(
          busy ? '保存中…' : '保存',
          small: true,
          kind: 'primary',
          onTap: busy ? null : () => unawaited(save()),
        ),
      ),
      PageScroll(
        noTab: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionLabel('昵称备注'),
            MailField(controller: name, hint: '例如 陈默'),
            const SectionLabel('绑定邮箱地址'),
            columnGap([
              for (var i = 0; i < emails.length; i++)
                Row(
                  children: [
                    Expanded(
                      child: EmailAddressField(
                        key: ObjectKey(emails[i]),
                        controller: emails[i],
                        label: i == 0 ? '主邮箱' : '备用邮箱 $i',
                      ),
                    ),
                    if (i > 0) ...[
                      const SizedBox(width: 8),
                      IconSquare(
                        'close',
                        label: '移除备用邮箱',
                        onTap: () {
                          final removed = emails.removeAt(i);
                          setState(() {});
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => removed.dispose(),
                          );
                        },
                      ),
                    ],
                  ],
                ),
            ], 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextAction(
                '+ 添加备用邮箱',
                size: 12.5,
                color: context.palette.accent,
                onTap: () =>
                    setState(() => emails.add(TextEditingController())),
              ),
            ),
            const SectionLabel('标题关键词 / 暗号（选填）'),
            MailField(controller: keyword, hint: '例如 长信'),
            const SizedBox(height: 12),
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: Checkbox(
                      value: backfill,
                      activeColor: context.palette.accent,
                      onChanged: (v) => setState(() => backfill = v ?? false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '保存后回溯拉取历史邮件',
                      style: TextStyle(fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
            if (pal != null) ...[
              const SizedBox(height: 16),
              ActionButton(
                '移除笔友',
                kind: 'danger',
                full: true,
                onTap: () => widget.confirm(
                  '移除笔友',
                  '不会删除邮箱服务器上的原邮件，仅停止在来信中展示。',
                  () async {
                    final before = List<Json>.from(widget.controller.penpals);
                    widget.controller.penpals.removeWhere(
                      (p) => p['id'] == widget.id,
                    );
                    try {
                      await widget.controller.save();
                      if (mounted) {
                        widget.onToast('已移除笔友');
                        widget.onBack();
                      }
                    } catch (_) {
                      widget.controller.state['penpals'] = before;
                      widget.onToast('移除失败，请重试');
                    }
                  },
                  destructive: true,
                  ok: '移除笔友',
                ),
              ),
            ],
          ],
        ),
      ),
    ],
  );
}

const providers = [
  {
    'id': 'qq',
    'domain': 'qq.com',
    'name': 'QQ 邮箱',
    'sub': '16位授权码',
    'imap': 'imap.qq.com',
    'smtp': 'smtp.qq.com',
    'port': '465',
    'guide': [
      '登录网页版 QQ 邮箱，进入「设置」→「账户」。',
      '下滑找到「POP3/IMAP/SMTP 服务」。',
      '开启 IMAP/SMTP 服务并完成短信验证。',
      '复制生成的 16 位授权码填入本页。',
    ],
  },
  {
    'id': '163',
    'domain': '163.com',
    'name': '163 邮箱',
    'sub': '授权密码',
    'imap': 'imap.163.com',
    'smtp': 'smtp.163.com',
    'port': '465',
    'guide': [
      '登录网页版 163 邮箱，打开「设置」。',
      '选择「POP3/SMTP/IMAP」开启服务。',
      '新增授权密码并复制，回到本页粘贴。',
    ],
  },
  {
    'id': 'gmail',
    'domain': 'gmail.com',
    'name': 'Gmail',
    'sub': 'OAuth / 应用密码',
    'imap': 'imap.gmail.com',
    'smtp': 'smtp.gmail.com',
    'port': '465',
    'guide': ['推荐直接使用 OAuth 一键授权。', '手动配置请先开启 Google 两步验证并生成 16 位应用专用密码。'],
  },
  {
    'id': 'outlook',
    'domain': 'outlook.com',
    'name': 'Outlook',
    'sub': 'OAuth / IMAP',
    'imap': 'outlook.office365.com',
    'smtp': 'smtp-mail.outlook.com',
    'port': '587',
    'guide': ['推荐使用 Outlook OAuth 授权登录。', '授权后应用仅拉取白名单笔友来信。'],
  },
  {
    'id': 'icloud',
    'domain': 'icloud.com',
    'name': 'iCloud',
    'sub': '专用密码',
    'imap': 'imap.mail.me.com',
    'smtp': 'smtp.mail.me.com',
    'port': '587',
    'guide': ['登录 Apple ID 账号页，在「登录和安全」中生成「App 专用密码」。'],
  },
];

class BindPage extends StatefulWidget {
  const BindPage({
    super.key,
    required this.controller,
    required this.onBack,
    required this.onDone,
    required this.onToast,
    required this.showDrawer,
  });
  final MailController controller;
  final VoidCallback onBack, onDone;
  final ValueChanged<String> onToast;
  final DrawerOpener showDrawer;
  @override
  State<BindPage> createState() => _BindPageState();
}

class _BindPageState extends State<BindPage> {
  late final TextEditingController email,
      password,
      imap,
      imapPort,
      smtp,
      smtpPort;
  int selected = 0;
  bool manual = false, ssl = true;
  @override
  void initState() {
    super.initState();
    final a = widget.controller.account;
    email = TextEditingController(text: a['email'] as String);
    password = TextEditingController();
    imap = TextEditingController(text: a['imapHost'] as String);
    imapPort = TextEditingController(text: a['imapPort'] as String);
    smtp = TextEditingController(text: a['smtpHost'] as String);
    smtpPort = TextEditingController(text: a['smtpPort'] as String);
    ssl = a['ssl'] == true;
    selected = providers.indexWhere((p) => p['name'] == a['provider']);
    if (selected < 0) selected = 0;
  }

  @override
  void dispose() {
    for (final c in [email, password, imap, imapPort, smtp, smtpPort]) {
      c.dispose();
    }
    super.dispose();
  }

  void select(int i) {
    setState(() {
      selected = i;
      final username = email.text.split('@').first;
      email.text = '$username@${providers[i]['domain']}';
      imap.text = providers[i]['imap'] as String;
      smtp.text = providers[i]['smtp'] as String;
      imapPort.text = '993';
      smtpPort.text = providers[i]['port'] as String;
    });
  }

  void emailEdited(String address) {
    final domain = address.split('@').last.toLowerCase();
    final provider = providers.indexWhere((p) => p['domain'] == domain);
    if (provider >= 0 && provider != selected) select(provider);
  }

  void guide() {
    var tab = selected;
    widget.showDrawer(
      '授权码开启指引',
      (context) => StatefulBuilder(
        builder: (context, setLocal) => columnGap([
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < providers.length; i++)
                ActionButton(
                  providers[i]['name'] as String,
                  small: true,
                  kind: i == tab ? 'primary' : 'soft',
                  onTap: () => setLocal(() => tab = i),
                ),
            ],
          ),
          ...List.generate(
            (providers[tab]['guide'] as List).length,
            (i) => Text(
              '${i + 1}. ${(providers[tab]['guide'] as List)[i]}',
              style: TextStyle(
                fontSize: 13.5,
                color: context.palette.secondary,
                height: 1.9,
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Future<void> submit() async {
    if (!validEmail(email.text)) {
      widget.onToast('请填写有效的邮箱地址');
      return;
    }
    if (manual &&
        [imapPort, smtpPort].any((p) {
          final v = int.tryParse(p.text);
          return v == null || v < 1 || v > 65535;
        })) {
      widget.onToast('端口应为 1 到 65535 的数字');
      return;
    }
    final a = widget.controller.account;
    a.addAll({
      'email': email.text.trim(),
      'provider': providers[selected]['name'],
      'imapHost': imap.text.trim(),
      'imapPort': imapPort.text,
      'smtpHost': smtp.text.trim(),
      'smtpPort': smtpPort.text,
      'ssl': ssl,
      'bound': true,
      'authExpired': false,
    });
    // This is a UI prototype: credentials are never persisted or transmitted.
    try {
      await widget.controller.save();
      password.clear();
      if (mounted) widget.onDone();
    } catch (_) {
      widget.onToast('账号配置保存失败，请重试');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      children: [
        SubHeader(
          title: '绑定邮箱',
          onBack: widget.controller.account['bound'] == true
              ? widget.onBack
              : null,
          trailing: TextAction('授权码指引', color: p.accent, onTap: guide),
        ),
        PageScroll(
          noTab: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '底层使用你的个人邮箱收发信，应用只放行白名单笔友来信，不拉取、不展示完整收件箱。',
                style: TextStyle(fontSize: 13, color: p.secondary, height: 1.7),
              ),
              const SectionLabel('选择常见邮箱'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (var i = 0; i < providers.length; i++)
                    LayoutBuilder(
                      builder: (context, box) => SizedBox(
                        width: (box.maxWidth - 8) / 2,
                        child: Panel(
                          onTap: () => select(i),
                          highlight: i == selected,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      providers[i]['name'] as String,
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (i == selected)
                                    Container(
                                      width: 5.5,
                                      height: 5.5,
                                      decoration: BoxDecoration(
                                        color: p.accent,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                providers[i]['sub'] as String,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: p.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SectionLabel('账号与授权码'),
              columnGap([
                EmailAddressField(
                  controller: email,
                  label: '绑定邮箱',
                  onChanged: emailEdited,
                ),
                MailField(
                  controller: password,
                  hint: '授权码 / 应用专用密码',
                  password: true,
                ),
              ], 8),
              const SizedBox(height: 10),
              Panel(
                onTap: () => setState(() => manual = !manual),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '手动填写 IMAP / SMTP 服务器',
                        style: TextStyle(fontSize: 13, color: p.secondary),
                      ),
                    ),
                    Text(
                      manual ? '收起' : '展开',
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
              if (manual) ...[
                const SizedBox(height: 8),
                columnGap([
                  Row(
                    children: [
                      Expanded(
                        child: MailField(controller: imap, hint: 'IMAP 服务器'),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 82,
                        child: MailField(
                          controller: imapPort,
                          hint: '端口',
                          keyboard: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: MailField(controller: smtp, hint: 'SMTP 服务器'),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 82,
                        child: MailField(
                          controller: smtpPort,
                          hint: '端口',
                          keyboard: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  Panel(
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '启用 SSL / TLS 加密',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        PillToggle(
                          value: ssl,
                          label: '启用 SSL / TLS 加密',
                          onChanged: (v) => setState(() => ssl = v),
                        ),
                      ],
                    ),
                  ),
                ], 8),
              ],
              const SizedBox(height: 16),
              ActionButton(
                '连接并继续',
                kind: 'primary',
                full: true,
                onTap: () => unawaited(submit()),
              ),
              const SizedBox(height: 10),
              Text(
                '当前为本地演示，授权码不会保存或发送。',
                style: TextStyle(fontSize: 11.5, color: p.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
