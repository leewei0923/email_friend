import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import '../data/controller.dart';
import '../data/capacity.dart';
import '../data/storage.dart';
import 'design.dart';
import 'editors.dart';
import 'mail_list.dart';
import 'apple_page_transition.dart';
import 'paper_plane_send_transition.dart';
import 'received_letters_prompt.dart';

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
  String? editingId, currentPenpal, toastText;
  String readReturnPage = 'inbox',
      editReturnPage = 'penpals',
      composeReturnPage = 'inbox';
  Json? compose;
  bool raw = false, headerOpen = false, syncing = false;
  bool sending = false, sentNoticeVisible = false;
  String sentRecipient = '';
  bool penpalHistorySent = false;
  bool importingDemo = false;
  List<String> receivedNoticeIds = [];
  bool receivedNoticeVisible = false;
  WidgetBuilder? drawer;
  String drawerTitle = '';
  Timer? toastTimer, syncTimer, sentNoticeTimer;
  final pageTrail = <String>[];
  AppPageMotion pageMotion = AppPageMotion.push;
  int pageVisit = 0;
  final searchController = TextEditingController();
  MailPalette get p => palettes.firstWhere(
    (x) => x.id == c.state['theme'],
    orElse: () => palettes.first,
  );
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
    sentNoticeTimer?.cancel();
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

  void go(String next, {String? id, Json? draft, AppPageMotion? motion}) {
    if (next == page && id == null && draft == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      pageVisit++;
      const tabs = ['inbox', 'penpals', 'profile'];
      final tabSwitch = tabs.contains(page) && tabs.contains(next);
      final returnIndex = pageTrail.lastIndexOf(next);
      final returning = returnIndex >= 0;
      pageMotion =
          motion ??
          (tabSwitch
              ? AppPageMotion.tabs
              : next == 'compose'
              ? AppPageMotion.present
              : page == 'compose'
              ? AppPageMotion.dismiss
              : returning
              ? AppPageMotion.pop
              : AppPageMotion.push);
      if (tabSwitch || next == 'inbox') {
        pageTrail.clear();
      } else if (returning) {
        pageTrail.removeRange(returnIndex, pageTrail.length);
      } else if (next != page) {
        pageTrail.add(page);
      }
      drawer = null;
      receivedNoticeIds = [];
      receivedNoticeVisible = false;
      if (next == 'inbox' &&
          emptyMode == 'emptyNoPenpal' &&
          c.penpals.isNotEmpty) {
        emptyMode = 'normal';
      }
      if (next == 'read') {
        readReturnPage = page == 'penpal-detail' ? page : 'inbox';
        currentLetter = id ?? currentLetter;
        raw = false;
        headerOpen = false;
        for (final l in c.letters) {
          if (l['id'] == currentLetter) l['unread'] = false;
        }
      }
      if (next == 'penpal-detail') {
        if (page == 'penpals' || (id != null && id != currentPenpal)) {
          penpalHistorySent = false;
        }
        currentPenpal = id ?? currentPenpal;
      }
      if (next == 'penpal-edit') {
        editingId = id;
        editReturnPage = page == 'penpal-detail' ? page : 'penpals';
      }
      if (next == 'compose') {
        sending = false;
        sentNoticeVisible = false;
        sentNoticeTimer?.cancel();
        composeReturnPage =
            page == 'penpal-detail' ||
                (page == 'read' && readReturnPage == 'penpal-detail')
            ? 'penpal-detail'
            : 'inbox';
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

  void leavePenpalEdit() => go(
    editReturnPage == 'penpal-detail' &&
            c.penpals.any((pal) => pal['id'] == currentPenpal)
        ? 'penpal-detail'
        : 'penpals',
  );

  void startSend(String recipient) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      sending = true;
      if (composeReturnPage == 'penpal-detail') penpalHistorySent = true;
      sentRecipient = recipient;
      toastText = null;
    });
  }

  void showSentNotice() {
    setState(() => sentNoticeVisible = true);
    sentNoticeTimer?.cancel();
    sentNoticeTimer = Timer(const Duration(milliseconds: 2200), () {
      if (mounted) setState(() => sentNoticeVisible = false);
    });
  }

  void finishSend() {
    sending = false;
    go(composeReturnPage, motion: AppPageMotion.none);
  }

  Future<void> importDemoData() async {
    if (importingDemo) return;
    setState(() => importingDemo = true);
    try {
      final added = await c.importDemoData();
      if (!mounted) return;
      toast(
        added.penpals + added.letters + added.drafts == 0
            ? '演示数据已齐全，无需重复添加'
            : '已补充 ${added.letters} 封信、${added.penpals} 位笔友、${added.drafts} 份草稿',
      );
    } catch (_) {
      if (mounted) toast('演示数据保存失败，请重试');
    } finally {
      if (mounted) setState(() => importingDemo = false);
    }
  }

  void showDrawer(String title, WidgetBuilder builder) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      drawerTitle = title;
      drawer = builder;
    });
  }

  void closeDrawer() => setState(() => drawer = null);
  void closeReceivedNotice() => setState(() {
    receivedNoticeIds = [];
    receivedNoticeVisible = false;
  });

  void openFirstReceivedLetter() {
    final first = c.receivedLetters
        .where(
          (letter) =>
              receivedNoticeIds.contains(letter['id']) &&
              letter['unread'] == true,
        )
        .firstOrNull;
    if (first == null) {
      closeReceivedNotice();
      return;
    }
    go('read', id: first['id'] as String);
  }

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
    canPop: page == 'inbox' && drawer == null && !receivedNoticeVisible,
    onPopInvokedWithResult: (didPop, result) {
      if (sending) return;
      if (!didPop) {
        if (receivedNoticeVisible) {
          closeReceivedNotice();
        } else if (drawer != null) {
          closeDrawer();
        } else {
          switch (page) {
            case 'penpal-detail':
              go('penpals');
            case 'penpal-edit':
              leavePenpalEdit();
            case 'read':
              go(readReturnPage);
            default:
              go('inbox');
          }
        }
      }
    },
    child: Scaffold(
      resizeToAvoidBottomInset: true,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: PhoneSurface(
            palette: p,
            child: SafeArea(child: phone()),
          ),
        ),
      ),
    ),
  );

  Widget phone() => Builder(
    builder: (context) => Stack(
      children: [
        Positioned.fill(
          child: ExcludeFocus(
            excluding: receivedNoticeVisible,
            child: ApplePageSwitcher(
              pageKey: (
                page,
                switch (page) {
                  'read' => currentLetter,
                  'penpal-detail' => currentPenpal,
                  'penpal-edit' => editingId,
                  'compose' => compose?['id'],
                  _ => null,
                },
              ),
              motion: pageMotion,
              child: view(context),
            ),
          ),
        ),
        if (['inbox', 'penpals', 'profile'].contains(page)) navigation(context),
        if (sentNoticeVisible)
          Positioned(
            top: sentNoticeTop(context),
            left: 24,
            right: 24,
            child: IgnorePointer(
              child: Center(
                child: PaperPlaneSentNotice(recipient: sentRecipient),
              ),
            ),
          ),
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
                      child: PaperSheet(
                        radius: 22,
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
        if (receivedNoticeVisible)
          Positioned.fill(
            child: ReceivedLettersPrompt(
              count: receivedNoticeIds.length,
              onOpen: openFirstReceivedLetter,
              onCancel: closeReceivedNotice,
            ),
          ),
        if (c.storageError != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 80,
            child: Panel(
              highlight: true,
              highlightColor: danger,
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
                child: PastelSurface(
                  color: const Color(0xE61E2B38),
                  finish: PastelFinish.wax,
                  radius: 99,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 8,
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

  // An outgoing editor can still finish an async operation during its exit.
  // Its callback must not navigate over a newer user selection.
  VoidCallback currentPageAction(VoidCallback action) {
    final visit = pageVisit;
    return () {
      if (mounted && visit == pageVisit) action();
    };
  }

  ValueChanged<String> currentPageSendAction() {
    final visit = pageVisit;
    return (recipient) {
      if (mounted && visit == pageVisit) startSend(recipient);
    };
  }

  // The prototype's 56 px toast offset includes its 44 px mock status bar.
  double sentNoticeTop(BuildContext context) =>
      (56 - MediaQuery.viewPaddingOf(context).top).clamp(12.0, 56.0);

  Widget view(BuildContext context, {String? destination}) =>
      switch (destination ?? page) {
        'inbox' => inbox(context),
        'read' => read(context),
        'penpals' => penpals(context),
        'penpal-detail' => penpalDetail(context),
        'profile' => profile(context),
        'drafts' => drafts(context),
        'settings' => settings(context),
        'compose' => PaperPlaneSendTransition(
          sending: sending,
          background: Stack(
            fit: StackFit.expand,
            children: [
              view(context, destination: composeReturnPage),
              if (composeReturnPage == 'inbox')
                navigation(context, selected: composeReturnPage),
            ],
          ),
          onNotice: currentPageAction(showSentNotice),
          onCompleted: currentPageAction(finishSend),
          child: ComposePage(
            controller: c,
            initial: compose!,
            onBack: currentPageAction(() => go(composeReturnPage)),
            onToast: toast,
            showDrawer: showDrawer,
            closeDrawer: closeDrawer,
            onDrafts: currentPageAction(() => go('drafts')),
            onSent: currentPageSendAction(),
          ),
        ),
        'penpal-edit' => PenpalEditPage(
          controller: c,
          id: editingId,
          onBack: currentPageAction(leavePenpalEdit),
          onToast: toast,
          confirm: confirm,
        ),
        'bind' => BindPage(
          controller: c,
          onBack: currentPageAction(() => go('settings')),
          onDone: currentPageAction(() {
            emptyMode = 'emptyNoPenpal';
            go('inbox');
            toast('演示账号已保存，请添加笔友');
          }),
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
  Widget navigation(BuildContext context, {String? selected}) => Positioned(
    left: 16,
    right: 16,
    bottom: 14,
    child: ExcludeFocus(
      excluding: receivedNoticeVisible,
      child: PastelNavigation(
        selected: selected ?? page,
        onSelected: (id) => go(id),
        destinations: [
          const PastelDestination('inbox', 'mail', '信箱'),
          const PastelDestination('penpals', 'penpals', '笔友'),
          PastelDestination(
            'profile',
            'me',
            '我的',
            badge: c.drafts.any((d) => d['status'] != 'draft'),
          ),
        ],
      ),
    ),
  );
}
