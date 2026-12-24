import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import '../data/controller.dart';
import '../data/capacity.dart';
import '../data/storage.dart';
import 'design.dart';
import 'editors.dart';

part 'screens.dart';

class MailApp extends StatefulWidget {
  const MailApp({super.key, required this.controller});
  final MailController controller;
  @override
  State<MailApp> createState() => _MailAppState();
}

class _MailAppState extends State<MailApp> with WidgetsBindingObserver {
  MailController get c => widget.controller;
  String page = 'inbox',
      currentLetter = 'l1',
      search = '',
      emptyMode = 'normal';
  String? editingId, toastText;
  Json? compose;
  bool raw = false, headerOpen = false, demoOpen = false, syncing = false;
  WidgetBuilder? drawer;
  String drawerTitle = '';
  Timer? toastTimer, syncTimer;
  final searchController = TextEditingController();
  MailPalette get p => palettes.firstWhere(
    (x) => x.id == c.state['theme'],
    orElse: () => palettes.first,
  );
  bool get compare => c.state['viewMode'] == 'compare';
  @override
  void initState() {
    super.initState();
    page = c.state['page'] as String;
    c.addListener(refresh);
    WidgetsBinding.instance.addObserver(this);
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  void change(VoidCallback action) => setState(action);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(c.flush());
    }
  }

  @override
  void dispose() {
    c.removeListener(refresh);
    WidgetsBinding.instance.removeObserver(this);
    toastTimer?.cancel();
    syncTimer?.cancel();
    searchController.dispose();
    super.dispose();
  }

  void toast(String message) {
    toastTimer?.cancel();
    setState(() => toastText = message);
    toastTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => toastText = null);
    });
  }

  void setTheme(MailPalette palette) {
    c.state['theme'] = palette.id;
    c.changed();
  }

  void go(String next, {String? id, Json? draft}) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      drawer = null;
      demoOpen = false;
      if (next == 'inbox' &&
          emptyMode == 'emptyNoPenpal' &&
          c.penpals.isNotEmpty) {
        emptyMode = 'normal';
      }
      if (next == 'read') {
        currentLetter = id ?? currentLetter;
        raw = false;
        headerOpen = false;
        for (final l in c.letters) {
          if (l['id'] == currentLetter) l['unread'] = false;
        }
      }
      if (next == 'penpal-edit') editingId = id;
      if (next == 'compose') {
        compose =
            draft ??
            {
              'id': null,
              'toEmail': '',
              'toName': '',
              'subject': '',
              'body': '',
              'attachments': <Json>[],
            };
      }
      page = next;
    });
    c.changed();
  }

  void enter(MailPalette palette, {String? letter, String target = 'inbox'}) {
    c.state['theme'] = palette.id;
    c.state['viewMode'] = 'full';
    go(letter != null ? 'read' : target, id: letter);
  }

  void showDrawer(String title, WidgetBuilder builder) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      drawerTitle = title;
      drawer = builder;
    });
  }

  void closeDrawer() => setState(() => drawer = null);
  void confirm(
    String title,
    String description,
    VoidCallback action, {
    bool destructive = false,
    String ok = '确定',
  }) {
    showDrawer(
      title,
      (context) => columnGap([
        Text(
          description,
          style: TextStyle(fontSize: 13.5, color: p.secondary, height: 1.7),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(child: ActionButton('取消', onTap: closeDrawer)),
            const SizedBox(width: 10),
            Expanded(
              child: ActionButton(
                ok,
                kind: destructive ? 'danger' : 'primary',
                onTap: () {
                  closeDrawer();
                  action();
                },
              ),
            ),
          ],
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: page == 'inbox' && drawer == null,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) {
        if (drawer != null) {
          closeDrawer();
        } else {
          go('inbox');
        }
      }
    },
    child: Scaffold(
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final mobile = box.maxWidth <= 520;
            final nativeMobile =
                !kIsWeb &&
                (defaultTargetPlatform == TargetPlatform.android ||
                    defaultTargetPlatform == TargetPlatform.iOS);
            if (nativeMobile && !compare) {
              return PhoneSurface(palette: p, child: phone());
            }
            final phoneHeight = mobile
                ? math.max(620.0, box.maxHeight - 120)
                : 780.0;
            return SizedBox(
              width: box.maxWidth,
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    mobile ? 12 : 16,
                    mobile ? 14 : 20,
                    mobile ? 12 : 16,
                    32,
                  ),
                  child: Column(
                    children: [
                      modeSwitch(),
                      SizedBox(height: mobile ? 14 : 20),
                      if (compare)
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 26,
                          runSpacing: 26,
                          children: palettes
                              .map(
                                (palette) => preview(
                                  palette,
                                  mobile
                                      ? math.min(336.0, box.maxWidth - 24)
                                      : 326,
                                  mobile ? 620 : 672,
                                ),
                              )
                              .toList(),
                        )
                      else
                        Column(
                          children: [
                            SizedBox(
                              width: math.min(390, box.maxWidth - 24),
                              height: phoneHeight,
                              child: PhoneSurface(palette: p, child: phone()),
                            ),
                            const SizedBox(height: 14),
                            controls(),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget modeSwitch() => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .9),
      borderRadius: BorderRadius.circular(99),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0D141E2D),
          blurRadius: 12,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final item in [('compare', '三色对比'), ('full', '完整体验')])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Material(
              color: (compare ? item.$1 == 'compare' : item.$1 == 'full')
                  ? const Color(0xFF1E2B38)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () {
                  c.state['viewMode'] = item.$1;
                  demoOpen = false;
                  c.changed();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 7,
                  ),
                  child: Text(
                    item.$2,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                      color:
                          (compare ? item.$1 == 'compare' : item.$1 == 'full')
                          ? Colors.white
                          : const Color(0xFF6B7885),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget preview(MailPalette palette, double width, double height) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: width,
        height: height,
        child: PhoneSurface(
          palette: palette,
          child: Builder(
            builder: (context) => GestureDetector(
              onTap: () => enter(palette),
              child: Stack(
                children: [
                  Column(
                    children: [
                      inboxHeader(context, preview: palette),
                      PageScroll(
                        child: columnGap(
                          c.letters
                              .take(5)
                              .map(
                                (l) => letterCard(
                                  context,
                                  l,
                                  () =>
                                      enter(palette, letter: l['id'] as String),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    ],
                  ),
                  navigation(context, preview: palette),
                ],
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 12),
      InkWell(
        onTap: () => enter(palette),
        child: Column(
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                dot(palette.dot, 9),
                const SizedBox(width: 6),
                Text(
                  palette.label,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF26323F),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            const Text(
              '点击进入此配色完整 9 页',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.2,
                color: Color(0xFF8A95A1),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget phone() => Builder(
    builder: (context) => Stack(
      children: [
        Positioned.fill(
          child: KeyedSubtree(
            key: ValueKey('$page-$editingId'),
            child: view(context),
          ),
        ),
        if (['inbox', 'penpals', 'profile'].contains(page)) navigation(context),
        if (drawer != null)
          Positioned.fill(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onTap: closeDrawer,
                    child: const ColoredBox(color: Color(0x471E2B38)),
                  ),
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    widthFactor: 1,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .72,
                      ),
                      child: Frosted(
                        radius: 22,
                        opacity: .96,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      drawerTitle,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  IconSquare(
                                    'close',
                                    onTap: closeDrawer,
                                    label: '关闭',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              drawer!(context),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (c.storageError != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 80,
            child: Panel(
              color: const Color(0xFFFFEEEE),
              child: Column(
                children: [
                  Text(
                    c.storageError!,
                    style: const TextStyle(fontSize: 12, color: danger),
                  ),
                  TextAction(
                    '重试保存',
                    onTap: () => unawaited(c.save().catchError((Object _) {})),
                    color: danger,
                  ),
                ],
              ),
            ),
          ),
        if (toastText != null)
          Positioned(
            top: 18,
            left: 12,
            right: 12,
            child: IgnorePointer(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xE61E2B38),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    toastText!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12.5, color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget view(BuildContext context) => switch (page) {
    'inbox' => inbox(context),
    'read' => read(context),
    'penpals' => penpals(context),
    'profile' => profile(context),
    'drafts' => drafts(context),
    'settings' => settings(context),
    'compose' => ComposePage(
      controller: c,
      initial: compose!,
      onBack: () => go('inbox'),
      onToast: toast,
      showDrawer: showDrawer,
      closeDrawer: closeDrawer,
      onDrafts: () => go('drafts'),
      onSent: () {
        go('inbox');
        toast('演示信件已发送');
      },
    ),
    'penpal-edit' => PenpalEditPage(
      controller: c,
      id: editingId,
      onBack: () => go('penpals'),
      onToast: toast,
      confirm: confirm,
    ),
    'bind' => BindPage(
      controller: c,
      onBack: () => go('settings'),
      onDone: () {
        emptyMode = 'emptyNoPenpal';
        go('inbox');
        toast('演示账号已保存，请添加笔友');
      },
      onToast: toast,
      showDrawer: showDrawer,
    ),
    _ => inbox(context),
  };

  Widget dot(Color color, double size) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
  Widget navigation(BuildContext context, {MailPalette? preview}) {
    final palette = context.palette;
    return Positioned(
      left: 16,
      right: 16,
      bottom: 14,
      child: Frosted(
        child: SizedBox(
          height: 54,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Row(
              children: [
                for (final item in [
                  ('inbox', 'mail', '信箱'),
                  ('penpals', 'penpals', '笔友'),
                  ('profile', 'me', '我的'),
                ])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Material(
                        color:
                            (preview != null
                                ? item.$1 == 'inbox'
                                : page == item.$1)
                            ? palette.tint
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(13),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(13),
                          onTap: () => preview != null
                              ? enter(preview, target: item.$1)
                              : go(item.$1),
                          child: Stack(
                            children: [
                              Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    LineIcon(
                                      item.$2,
                                      size: 19,
                                      color:
                                          (preview != null
                                              ? item.$1 == 'inbox'
                                              : page == item.$1)
                                          ? palette.accent
                                          : palette.muted,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.$3,
                                      style: TextStyle(
                                        fontSize: 11,
                                        height: 1.1,
                                        fontWeight: FontWeight.w500,
                                        color:
                                            (preview != null
                                                ? item.$1 == 'inbox'
                                                : page == item.$1)
                                            ? palette.accent
                                            : palette.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (preview == null &&
                                  item.$1 == 'profile' &&
                                  c.drafts.any((d) => d['status'] != 'draft'))
                                Positioned(
                                  top: 6,
                                  left: 54,
                                  child: dot(danger, 6),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget controls() => PaletteScope(
    palette: p,
    child: Builder(
      builder: (context) => Column(
        children: [
          if (demoOpen)
            Container(
              width: 318,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: demoPanel(context),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
                child: InkWell(
                  borderRadius: BorderRadius.circular(99),
                  onTap: () => setState(() => demoOpen = !demoOpen),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    child: Text(
                      '演示状态 ▾',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF4D5B69),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: palettes.map(themeDot).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  Widget themeDot(MailPalette palette) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 3.5),
    child: Tooltip(
      message: palette.name,
      child: InkWell(
        onTap: () => setTheme(palette),
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: palette.dot,
            shape: BoxShape.circle,
            border: p.id == palette.id
                ? Border.all(
                    color: const Color(0x661E2B38),
                    width: 2,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  )
                : null,
          ),
        ),
      ),
    ),
  );

  Widget demoPanel(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('页面跳转', style: TextStyle(fontSize: 11, color: p.muted)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in [
            ('bind', '1. 绑定'),
            ('inbox', '2. 信箱'),
            ('read', '3. 阅读'),
            ('compose', '4. 写信'),
            ('drafts', '5. 草稿'),
            ('penpals', '6. 笔友'),
            ('penpal-edit', '7. 编辑'),
            ('profile', '8. 我的'),
            ('settings', '9. 设置'),
          ])
            SizedBox(
              width: 92,
              child: ActionButton(
                item.$2,
                small: true,
                kind: page == item.$1 ? 'primary' : 'soft',
                onTap: () => go(item.$1),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      Text('空态与异常', style: TextStyle(fontSize: 11, color: p.muted)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in [
            ('normal', '正常信箱'),
            ('emptyNoPenpal', '还没加笔友'),
            ('emptyNoLetters', '暂无来信'),
            ('syncing', '同步骨架屏'),
            ('expired', '授权失效横幅'),
          ])
            SizedBox(
              width: 142,
              child: ActionButton(
                item.$2,
                small: true,
                onTap: () {
                  go('inbox');
                  setState(() {
                    emptyMode = item.$1.startsWith('empty')
                        ? item.$1
                        : 'normal';
                    syncing = item.$1 == 'syncing';
                  });
                  c.account['authExpired'] = item.$1 == 'expired';
                  c.changed();
                },
              ),
            ),
          SizedBox(
            width: 142,
            child: ActionButton(
              '重置演示数据',
              small: true,
              onTap: () => confirm(
                '重置演示数据',
                '将清除你在本应用添加的笔友、草稿与附件，恢复 HTML 原型数据。',
                () async {
                  try {
                    await c.resetDemo();
                    go('inbox');
                    emptyMode = 'normal';
                    toast('已重置演示数据');
                  } catch (_) {
                    toast('重置失败，请重试');
                  }
                },
                destructive: true,
                ok: '重置',
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text('发信失败模拟', style: TextStyle(fontSize: 11, color: p.muted)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in [
            ('ok', '正常发出'),
            ('network', '网络断开未发出'),
            ('size', '附件超限被拒'),
            ('bounce', '地址不存在退信'),
          ])
            SizedBox(
              width: 142,
              child: ActionButton(
                item.$2,
                small: true,
                kind: c.sim['sendSim'] == item.$1 ? 'primary' : 'soft',
                onTap: () {
                  c.sim['sendSim'] = item.$1;
                  c.changed();
                },
              ),
            ),
        ],
      ),
    ],
  );
}
