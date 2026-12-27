import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import '../data/controller.dart';
import '../data/capacity.dart';
import '../data/storage.dart';
import '../data/mail_transport.dart';
import 'design.dart';
import 'editors.dart';
import 'mail_list.dart';
import 'apple_page_transition.dart';
import 'paper_plane_send_transition.dart';
import 'received_letters_prompt.dart';
import 'paper_overlays.dart';
import 'letter_postmark.dart';
import 'letter_image.dart';
import 'letter_body.dart';
import 'profile_card.dart';

part 'screens.dart';

class MailApp extends StatefulWidget {
  const MailApp({super.key, required this.controller});
  final MailController controller;
  @override
  State<MailApp> createState() => _MailAppState();
}

class _MailAppState extends State<MailApp> with WidgetsBindingObserver {
  MailController get c => widget.controller;
  String page = 'inbox', currentLetter = '', search = '', emptyMode = 'normal';
  String? editingId, currentPenpal, toastText;
  String readReturnPage = 'inbox',
      editReturnPage = 'penpals',
      composeReturnPage = 'inbox';
  Json? compose;
  bool composeAsSheet = false;
  GlobalKey<ComposePageState> composeKey = GlobalKey<ComposePageState>();
  bool raw = false, headerOpen = false, syncing = false;
  bool sending = false, sentNoticeVisible = false;
  String sentRecipient = '';
  bool penpalHistorySent = false;
  List<String> receivedNoticeIds = [];
  bool receivedNoticeVisible = false;
  WidgetBuilder? drawer;
  String drawerTitle = '';
  bool drawerIsConfirmation = false;
  final phoneKey = GlobalKey();
  ({Json letter, Rect anchor})? quickMail;
  ({String id, Json before, String message})? undoMail;
  bool mailActionBusy = false, undoBusy = false, showRemovedLetters = false;
  Timer? toastTimer, syncTimer, sentNoticeTimer, undoTimer, autoSyncTimer;
  bool foreground = true, diagnosing = false;
  final pageTrail = <String>[];
  AppPageMotion pageMotion = AppPageMotion.push;
  int pageVisit = 0;
  final searchController = TextEditingController();
  MailPalette get p => palettes.first;
  @override
  void initState() {
    super.initState();
    page = c.state['page'] as String;
    c.addListener(refresh);
    WidgetsBinding.instance.addObserver(this);
    if (c.autoSync) {
      autoSyncTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => checkAutoSync(),
      );
    }
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  void change(VoidCallback action) => setState(action);
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) checkAutoSync();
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
    undoTimer?.cancel();
    autoSyncTimer?.cancel();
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

  void checkAutoSync() {
    if (!c.autoSync ||
        !foreground ||
        c.account['bound'] != true ||
        c.account['authExpired'] == true ||
        !c.transport.supported) {
      return;
    }
    final minutes = switch (c.sync['freq']) {
      '每 15 分钟' => 15,
      '每 30 分钟' => 30,
      '每小时' => 60,
      _ => null,
    };
    if (minutes == null) return;
    final last = DateTime.tryParse(c.sync['lastAt'] as String? ?? '');
    if (last == null || DateTime.now().difference(last).inMinutes >= minutes) {
      unawaited(triggerSync(showNotice: false));
    }
  }

  Future<void> diagnoseConnection() async {
    if (diagnosing) return;
    diagnosing = true;
    toast('正在验证 IMAP / SMTP 连接…');
    try {
      await c.diagnoseConnection();
      if (mounted) toast('IMAP / SMTP 连接正常');
    } on MailFailure catch (error) {
      if (mounted) toast(error.message);
    } catch (_) {
      if (mounted) toast('诊断未完成，请检查网络后重试');
    } finally {
      diagnosing = false;
    }
  }

  void go(
    String next, {
    String? id,
    Json? draft,
    AppPageMotion? motion,
    bool asSheet = false,
  }) {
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
          ((next == 'compose' && asSheet) ||
                  (page == 'compose' && composeAsSheet)
              ? AppPageMotion.none
              : tabSwitch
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
      quickMail = null;
      receivedNoticeIds = [];
      receivedNoticeVisible = false;
      if (next == 'inbox' &&
          emptyMode == 'emptyNoPenpal' &&
          c.penpals.isNotEmpty) {
        emptyMode = 'normal';
      }
      if (next == 'read') {
        readReturnPage = ['penpal-detail', 'organized'].contains(page)
            ? page
            : 'inbox';
        currentLetter = id ?? currentLetter;
        raw = false;
        headerOpen = false;
        unawaited(
          c
              .updateLetter(currentLetter, {'unread': false})
              .then((_) {
                return c.flushReadFlags();
              })
              .catchError((Object _) {
                if (mounted) toast('已在本机阅读，状态稍后同步；如本地保存失败请重试');
              }),
        );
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
        composeAsSheet = asSheet;
        composeKey = GlobalKey<ComposePageState>();
        sending = false;
        sentNoticeVisible = false;
        sentNoticeTimer?.cancel();
        composeReturnPage = asSheet
            ? page
            : ['penpal-detail', 'organized'].contains(page) ||
                  (page == 'read' &&
                      ['penpal-detail', 'organized'].contains(readReturnPage))
            ? (page == 'read' ? readReturnPage : page)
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
  }

  void leavePenpalEdit() => go(
    editReturnPage == 'penpal-detail' &&
            c.penpals.any((pal) => pal['id'] == currentPenpal)
        ? 'penpal-detail'
        : 'penpals',
    motion: AppPageMotion.pop,
  );

  // Toolbar and system back must use the same destinations and exit motions.
  // Overlays take priority; compose owns its save-before-leaving operation.
  void back() {
    if (sending) return;
    if (quickMail != null) {
      closeQuickMenu();
    } else if (receivedNoticeVisible) {
      closeReceivedNotice();
    } else if (drawer != null) {
      closeDrawer();
    } else {
      switch (page) {
        case 'penpal-detail':
          go('penpals', motion: AppPageMotion.pop);
        case 'penpal-edit':
          leavePenpalEdit();
        case 'read':
          go(readReturnPage, motion: AppPageMotion.pop);
        case 'compose':
          unawaited(composeKey.currentState?.back() ?? Future<void>.value());
        case 'drafts':
        case 'organized':
        case 'settings':
        case 'profile-card':
          go('profile', motion: AppPageMotion.pop);
        case 'bind':
          if (c.account['bound'] == true) {
            go(pageTrail.lastOrNull ?? 'settings', motion: AppPageMotion.pop);
          }
        default:
          go('inbox');
      }
    }
  }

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

  void showDrawer(String title, WidgetBuilder builder) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      drawerTitle = title;
      drawer = builder;
      drawerIsConfirmation = false;
      quickMail = null;
    });
  }

  void closeDrawer() => setState(() => drawer = null);
  void closeReceivedNotice() => setState(() {
    receivedNoticeIds = [];
    receivedNoticeVisible = false;
  });

  void openFirstReceivedLetter() {
    final first = c.inboxLetters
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
      (context) => FoldConfirmationCard(
        title: title,
        description: description,
        destructive: destructive,
        confirmLabel: ok,
        onCancel: closeDrawer,
        onConfirm: () {
          closeDrawer();
          action();
        },
      ),
    );
    drawerIsConfirmation = true;
  }

  void openQuickMenu(BuildContext rowContext, Json letter) {
    if (mailActionBusy || undoBusy || drawer != null || receivedNoticeVisible) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final row = rowContext.findRenderObject()! as RenderBox;
    final phone = phoneKey.currentContext!.findRenderObject()! as RenderBox;
    setState(
      () => quickMail = (
        letter: letter,
        anchor: row.localToGlobal(Offset.zero, ancestor: phone) & row.size,
      ),
    );
  }

  void closeQuickMenu() => setState(() => quickMail = null);

  Future<void> changeLetter(
    Json letter,
    Json fields,
    String message, {
    bool withUndo = false,
  }) async {
    if (mailActionBusy || undoBusy) return;
    setState(() => mailActionBusy = true);
    try {
      final before = await c.updateLetter(letter['id'] as String, fields);
      if (fields.containsKey('unread')) {
        unawaited(c.flushReadFlags().catchError((Object _) {}));
      }
      if (!mounted) return;
      if (withUndo) {
        undoTimer?.cancel();
        setState(
          () => undoMail = (
            id: letter['id'] as String,
            before: before,
            message: message,
          ),
        );
        startUndoTimer();
      } else {
        toast(message);
      }
    } catch (_) {
      if (mounted) toast('操作保存失败，信件保持原样，请重试');
    } finally {
      if (mounted) setState(() => mailActionBusy = false);
    }
  }

  void startUndoTimer() {
    undoTimer?.cancel();
    undoTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => undoMail = null);
    });
  }

  Future<void> undoLetterAction() async {
    final undo = undoMail;
    if (undo == null || undoBusy || mailActionBusy) return;
    undoTimer?.cancel();
    setState(() => undoBusy = true);
    try {
      await c.updateLetter(undo.id, undo.before);
      if (!mounted) return;
      setState(() => undoMail = null);
      toast('已撤销');
    } catch (_) {
      if (!mounted) return;
      toast('撤销保存失败，请重试');
      startUndoTimer();
    } finally {
      if (mounted) setState(() => undoBusy = false);
    }
  }

  void quickMailAction(String action) {
    final letter = quickMail?.letter;
    if (letter == null) return;
    closeQuickMenu();
    switch (action) {
      case 'read':
        final unread = letter['unread'] != true;
        unawaited(
          changeLetter(letter, {'unread': unread}, unread ? '已标为未读' : '已标为已读'),
        );
      case 'reply':
        go(
          'compose',
          draft: {
            'id': null,
            'toEmail': letter['fromEmail'],
            'toName': letter['fromName'],
            'subject':
                'Re: ${(letter['subject'] as String).replaceFirst(RegExp(r'^Re:\s*'), '')}',
            'body': '',
            'attachments': <Json>[],
          },
        );
      case 'star':
        final starred = letter['starred'] != true;
        unawaited(
          changeLetter(letter, {
            'starred': starred,
          }, starred ? '已添加星标' : '已取消星标'),
        );
      case 'archive':
        unawaited(
          changeLetter(
            letter,
            {'localFolder': 'archived'},
            '已归档这封信',
            withUndo: true,
          ),
        );
      case 'restore':
        unawaited(
          changeLetter(letter, {'localFolder': null}, '已放回信箱', withUndo: true),
        );
      case 'remove':
        confirm(
          '移出这封信？',
          '将《${letter['subject']}》移出本机信箱。之后可在“我的 · 归档与移出”找回；邮箱原邮件和笔友仍会保留。',
          () => unawaited(
            changeLetter(
              letter,
              {'localFolder': 'removed'},
              '已移出这封信',
              withUndo: true,
            ),
          ),
          destructive: true,
          ok: '移出',
        );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop:
        (page == 'inbox' || (page == 'bind' && c.account['bound'] != true)) &&
        !sending &&
        drawer == null &&
        quickMail == null &&
        !receivedNoticeVisible,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) back();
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
      key: phoneKey,
      children: [
        Positioned.fill(
          child: ExcludeFocus(
            excluding:
                receivedNoticeVisible || drawer != null || quickMail != null,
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
              backgroundColor: p.base[1],
              child: pageView(context),
            ),
          ),
        ),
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
        if (quickMail case final menu?)
          Positioned.fill(
            child: MailQuickMenu(
              anchor: menu.anchor,
              letter: letterRow(context, menu.letter, () {}),
              actions: [
                MailQuickAction(
                  'read',
                  menu.letter['unread'] == true ? '已读' : '未读',
                  Icons.done_rounded,
                ),
                MailQuickAction(
                  'reply',
                  '回信',
                  Icons.reply_rounded,
                  color: p.accent,
                ),
                MailQuickAction(
                  'star',
                  menu.letter['starred'] == true ? '取消星标' : '星标',
                  menu.letter['starred'] == true
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  color: menu.letter['starred'] == true ? p.accent : null,
                ),
                if (menu.letter['localFolder'] == 'archived' ||
                    menu.letter['localFolder'] == 'removed')
                  const MailQuickAction(
                    'restore',
                    '放回信箱',
                    Icons.unarchive_outlined,
                  )
                else
                  const MailQuickAction(
                    'archive',
                    '归档',
                    Icons.archive_outlined,
                  ),
                const MailQuickAction(
                  'remove',
                  '移出',
                  Icons.remove_circle_outline_rounded,
                  color: danger,
                ),
              ],
              onSelected: quickMailAction,
              onDismiss: closeQuickMenu,
            ),
          ),
        Positioned.fill(
          child: PaperModalHost(
            title: drawerTitle,
            identity: drawer,
            onDismiss: closeDrawer,
            child: drawer == null
                ? null
                : drawerIsConfirmation
                ? drawer!(context)
                : Padding(
                    padding: const EdgeInsets.all(20),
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
        if (undoMail case final undo?)
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Visibility(
              visible:
                  drawer == null && quickMail == null && !receivedNoticeVisible,
              maintainState: true,
              maintainAnimation: true,
              child: MailUndoNotice(
                key: ValueKey(undo),
                message: undo.message,
                onUndo: () => unawaited(undoLetterAction()),
                busy: undoBusy,
              ),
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

  Widget pageView(BuildContext context, {String? destination}) {
    final selected = destination ?? page;
    final content = view(context, destination: selected);
    if (!['inbox', 'penpals', 'profile'].contains(selected)) return content;
    // Keep the tab bar on its page during pushes and returns, so it follows
    // the same movement instead of appearing or disappearing on the first frame.
    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        navigation(context, selected: selected),
      ],
    );
  }

  Widget view(BuildContext context, {String? destination}) =>
      switch (destination ?? page) {
        'inbox' => inbox(context),
        'read' => read(context),
        'penpals' => penpals(context),
        'penpal-detail' => penpalDetail(context),
        'profile' => profile(context),
        'profile-card' => ProfileCardPage(
          controller: c,
          onBack: currentPageAction(back),
          onBind: currentPageAction(() => go('bind')),
          onToast: toast,
        ),
        'drafts' => drafts(context),
        'organized' => organizedLetters(context),
        'settings' => settings(context),
        'compose' => PaperPlaneSendTransition(
          sending: sending,
          background: pageView(context, destination: composeReturnPage),
          onNotice: currentPageAction(showSentNotice),
          onCompleted: currentPageAction(finishSend),
          child: ComposePage(
            key: composeKey,
            controller: c,
            sheetBackground: composeAsSheet
                ? pageView(context, destination: composeReturnPage)
                : null,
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
          onBack: currentPageAction(back),
          onToast: toast,
          confirm: confirm,
        ),
        'bind' => BindPage(
          controller: c,
          onBack: currentPageAction(back),
          onDone: currentPageAction(() {
            emptyMode = 'emptyNoPenpal';
            go('inbox');
            toast('邮箱连接成功，请添加笔友后同步来信');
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
      excluding: receivedNoticeVisible || drawer != null || quickMail != null,
      child: Row(
        children: [
          Expanded(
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
          const SizedBox(width: 12),
          ActionButton(
            '写信',
            icon: 'pen',
            kind: 'primary',
            onTap: () => go('compose', asSheet: true),
          ),
        ],
      ),
    ),
  );
}
