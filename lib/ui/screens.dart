part of 'mail_app.dart';

extension _MailScreens on _MailAppState {
  Widget inboxHeader(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PastelHeading('信箱'),
              const SizedBox(height: 3),
              Row(
                children: [
                  if (syncing) ...[
                    dot(context.palette.accent, 6),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    syncing ? '正在同步…' : c.sync['lastText'] as String,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.palette.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        IconSquare('refresh', onTap: triggerSync, label: '刷新同步'),
      ],
    ),
  );

  Widget letterRow(
    BuildContext context,
    Json l,
    VoidCallback onTap, {
    bool quickActions = false,
  }) => Builder(
    key: ValueKey(l['id']),
    builder: (rowContext) => MailListRow(
      sender: l['fromName'] as String,
      subject: l['subject'] as String,
      preview: l['preview'] as String,
      time: l['time'] as String,
      unread: l['unread'] == true,
      starred: l['starred'] == true,
      needsReply: l['needsReply'] == true || l['tag'] == '需回复',
      onTap: onTap,
      onLongPress: quickActions ? () => openQuickMenu(rowContext, l) : null,
    ),
  );

  Widget inbox(BuildContext context) => Column(
    children: [
      inboxHeader(context),
      if (c.account['authExpired'] == true)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Panel(
            highlight: true,
            highlightColor: warn,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '邮箱授权已失效，无法收发新信',
                    style: TextStyle(fontSize: 12.5, color: warn),
                  ),
                ),
                TextAction(
                  '重连',
                  color: warn,
                  onTap: () {
                    c.account['authExpired'] = false;
                    c.changed();
                    toast('演示授权已恢复');
                  },
                ),
              ],
            ),
          ),
        ),
      PageScroll(
        key: const PageStorageKey('inbox-scroll'),
        child: emptyMode == 'emptyNoPenpal'
            ? empty(context, '还没有添加笔友', '不会拉取或展示完整收件箱。添加第一位笔友后，只放行对方来信。', [
                ActionButton(
                  '添加第一位笔友',
                  kind: 'primary',
                  onTap: () => go('penpal-edit'),
                ),
              ])
            : emptyMode == 'emptyNoLetters' || c.inboxLetters.isEmpty
            ? empty(context, '暂无白名单来信', '白名单过滤已开启，目前没有新的往来信件。', [
                ActionButton(
                  '写一封信',
                  kind: 'primary',
                  onTap: () => go('compose'),
                ),
                ActionButton('检查同步', onTap: triggerSync),
              ])
            : syncing
            ? columnGap(
                List.generate(
                  4,
                  (_) => Padding(
                    padding: const EdgeInsets.all(17),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        skeleton(80),
                        const SizedBox(height: 11),
                        skeleton(240),
                      ],
                    ),
                  ),
                ),
              )
            : columnGap(
                c.inboxLetters
                    .map(
                      (l) => letterRow(
                        context,
                        l,
                        () => go('read', id: l['id'] as String),
                        quickActions: true,
                      ),
                    )
                    .toList(),
                4,
              ),
      ),
    ],
  );
  Widget skeleton(double width) => Container(
    width: width,
    height: 11,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .65),
      borderRadius: BorderRadius.circular(99),
    ),
  );
  Widget empty(
    BuildContext context,
    String title,
    String desc,
    List<Widget> actions,
  ) => Padding(
    padding: const EdgeInsets.fromLTRB(26, 76, 26, 32),
    child: Column(
      children: [
        const SizedBox(
          width: 52,
          height: 52,
          child: Center(child: LineIcon('inboxEmpty', size: 32)),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          desc,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: context.palette.secondary,
            height: 1.7,
          ),
        ),
        const SizedBox(height: 22),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: actions,
        ),
      ],
    ),
  );
  void triggerSync() {
    if (c.account['authExpired'] == true) {
      toast('请先点击横幅重新连接邮箱');
      return;
    }
    if (syncing || receivedNoticeVisible) return;
    final visit = pageVisit;
    change(() => syncing = true);
    syncTimer?.cancel();
    syncTimer = Timer(const Duration(milliseconds: 850), () {
      if (!mounted) return;
      change(() => syncing = false);
      c.sync['lastText'] = '刚刚同步';
      c.changed();
      // Sync remains a demo: report pending unread mail, never invent arrivals.
      // A completed background refresh must not interrupt another page or form.
      if (page != 'inbox' ||
          pageVisit != visit ||
          drawer != null ||
          quickMail != null) {
        return;
      }
      if (c.account['authExpired'] == true) {
        toast('邮箱授权已失效，请重新连接');
        return;
      }
      final unreadIds = emptyMode == 'normal'
          ? c.inboxLetters
                .where((letter) => letter['unread'] == true)
                .map((letter) => letter['id'] as String)
                .toList()
          : <String>[];
      toastTimer?.cancel();
      change(() {
        toastText = null;
        receivedNoticeIds = unreadIds;
        receivedNoticeVisible = true;
      });
    });
  }

  Widget read(BuildContext context) {
    final l = c.letters.where((x) => x['id'] == currentLetter).firstOrNull;
    if (l == null) {
      return Column(
        children: [SubHeader(title: '信件不存在', onBack: currentPageAction(back))],
      );
    }
    final isSent = l['direction'] == 'sent';
    final attachments = (l['attachments'] as List)
        .map((a) => Json.from(a as Map))
        .toList();
    final images = attachments.where(isImageAttachment).toList();
    final files = attachments.where((a) => !isImageAttachment(a)).toList();
    return Stack(
      children: [
        Column(
          children: [
            SubHeader(
              onBack: currentPageAction(back),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconSquare(
                    l['starred'] == true ? 'starFill' : 'star',
                    highlight: l['starred'] == true,
                    color: l['starred'] == true ? null : p.secondary,
                    label: '星标收藏',
                    onTap: () {
                      l['starred'] = l['starred'] != true;
                      c.changed();
                      toast(l['starred'] == true ? '已星标收藏' : '已取消星标');
                    },
                  ),
                  const SizedBox(width: 8),
                  ActionButton(
                    '纯净正文',
                    small: true,
                    kind: raw ? 'soft' : 'tint',
                    onTap: () => change(() => raw = false),
                  ),
                  const SizedBox(width: 8),
                  ActionButton(
                    '原始 HTML',
                    small: true,
                    kind: raw ? 'tint' : 'soft',
                    onTap: () => change(() => raw = true),
                  ),
                ],
              ),
            ),
            PageScroll(
              noTab: true,
              child: raw
                  ? Panel(
                      child: HtmlWidget(
                        l['rawHtml'] as String,
                        textStyle: const TextStyle(
                          fontFamily: 'Consolas',
                          fontSize: 11.5,
                          height: 1.65,
                          color: Color(0xFF3D464F),
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(10, 20, 10, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            (l['subject'] as String).trim().isEmpty
                                ? '无主题'
                                : l['subject'] as String,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w600,
                              height: 1.5,
                              letterSpacing: .35,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isSent
                                          ? '寄给 ${l['toName'] ?? l['toEmail']}'
                                          : l['fromName'] as String,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        height: 1.5,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      (isSent ? l['toEmail'] : l['fromEmail'])
                                          as String,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: p.secondary,
                                        height: 1.6,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      l['fullTime'] as String,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: p.muted,
                                        height: 1.6,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              LetterPostmark(
                                key: ValueKey('postmark-${l['id']}'),
                                senderEmail: l['fromEmail'] as String,
                                sentAt: l['fullTime'] as String,
                              ),
                            ],
                          ),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextAction(
                              headerOpen ? '收起邮件头' : '查看邮件头',
                              size: 12,
                              color: p.muted,
                              onTap: () =>
                                  change(() => headerOpen = !headerOpen),
                            ),
                          ),
                          if (headerOpen) ...[
                            Panel(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              child: Text(
                                '发件：${l['fromEmail']}\n收件：${l['toEmail']}\n已剥离历史引用与签名档',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: p.secondary,
                                  height: 1.7,
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          const SizedBox(height: 10),
                          Divider(
                            height: 1,
                            color: p.ink.withValues(alpha: .08),
                          ),
                          const SizedBox(height: 28),
                          SelectableText(
                            l['body'] as String,
                            style: const TextStyle(
                              fontSize: 16,
                              height: 1.95,
                              letterSpacing: .3,
                            ),
                          ),
                          for (final image in images) ...[
                            const SizedBox(height: 24),
                            LetterImage(
                              key: ValueKey(
                                'letter-image-${l['id']}-${images.indexOf(image)}',
                              ),
                              attachment: image,
                              store: c.store,
                              onSave: () => saveAttachment(image),
                            ),
                          ],
                          if (files.isNotEmpty) ...[
                            const SizedBox(height: 28),
                            Divider(
                              height: 1,
                              color: p.ink.withValues(alpha: .08),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              '附件',
                              style: TextStyle(fontSize: 12, color: p.muted),
                            ),
                            const SizedBox(height: 4),
                            columnGap(
                              files
                                  .map(
                                    (a) => Panel(
                                      onTap: () =>
                                          saveAttachment(Json.from(a as Map)),
                                      radius: 12,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 13,
                                        vertical: 11,
                                      ),
                                      child: Row(
                                        children: [
                                          const LineIcon('file', size: 15),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              a['name'] as String,
                                              style: const TextStyle(
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            '${a['size']} · 保存',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: p.muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                  .toList(),
                              8,
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
        Positioned(
          left: 80,
          right: 80,
          bottom: 16,
          child: ActionButton(
            isSent ? '再写一封' : '回信',
            kind: 'primary',
            full: true,
            icon: 'reply',
            onTap: () => go(
              'compose',
              draft: {
                'id': null,
                'toEmail': isSent ? l['toEmail'] : l['fromEmail'],
                'toName': isSent ? l['toName'] : l['fromName'],
                'subject':
                    'Re: ${(l['subject'] as String).replaceFirst(RegExp(r'^Re:\s*'), '')}',
                'body': '',
                'attachments': <Json>[],
              },
            ),
          ),
        ),
      ],
    );
  }

  Future<void> saveAttachment(Json attachment) async {
    if (attachment['blobId'] == null) {
      toast('这是演示附件，原型未提供文件内容');
      return;
    }
    try {
      final bytes = await c.store.getBlob(attachment['blobId'] as String);
      if (bytes == null) {
        toast('附件尚未下载到本机');
        return;
      }
      final path = await FilePicker.saveFile(
        fileName: attachment['name'] as String,
        bytes: bytes,
        dialogTitle: '保存附件',
      );
      if (path != null) toast('已保存附件');
    } catch (_) {
      toast('保存附件失败，请重试');
    }
  }

  Widget penpalDetail(BuildContext context) {
    final pal = c.penpals
        .where((pal) => pal['id'] == currentPenpal)
        .firstOrNull;
    if (pal == null) {
      return Column(
        children: [SubHeader(title: '笔友不存在', onBack: currentPageAction(back))],
      );
    }
    final emails = (pal['emails'] as List).cast<String>();
    final addresses = emails.map((email) => email.trim().toLowerCase()).toSet();
    final history =
        (penpalHistorySent ? c.sentLetters : c.receivedLetters)
            .where(
              (letter) => addresses.contains(
                (letter[penpalHistorySent ? 'toEmail' : 'fromEmail'] as String)
                    .trim()
                    .toLowerCase(),
              ),
            )
            .toList()
          ..sort(
            (a, b) =>
                (b['fullTime'] as String).compareTo(a['fullTime'] as String),
          );
    final unread = history.where((letter) => letter['unread'] == true).length;
    return Column(
      children: [
        SubHeader(
          title: '笔友详情',
          onBack: currentPageAction(back),
          trailing: IconSquare(
            'pen',
            label: '编辑笔友',
            onTap: () => go('penpal-edit', id: pal['id'] as String),
          ),
        ),
        PageScroll(
          noTab: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                seed: pastelSeed(pal['id'] as String),
                radius: 16,
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pal['name'] as String,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tag(
                          pal['paused'] == true ? '已暂缓接收' : '接收中',
                          color: pal['paused'] == true ? p.secondary : p.accent,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (final email in emails)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Text(
                          email,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: p.secondary,
                            height: 1.5,
                          ),
                        ),
                      ),
                    if ((pal['keyword'] as String).isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Tag('暗号：${pal['keyword']}'),
                      ),
                    ],
                    if (pal['paused'] == true) ...[
                      const SizedBox(height: 8),
                      Text(
                        '已暂缓新信，历史来信仍保留在这里。',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ActionButton(
                      '写一封信',
                      icon: 'pen',
                      kind: 'primary',
                      full: true,
                      onTap: () => go(
                        'compose',
                        draft: {
                          'id': null,
                          'toEmail': emails.first,
                          'toName': pal['name'],
                          'subject': '',
                          'body': '',
                          'attachments': <Json>[],
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  const Expanded(child: PastelHeading('历史信')),
                  for (final (sent, label) in [
                    (true, '已发送'),
                    (false, '已接收'),
                  ]) ...[
                    if (!sent) const SizedBox(width: 6),
                    Semantics(
                      selected: penpalHistorySent == sent,
                      child: ActionButton(
                        label,
                        small: true,
                        kind: penpalHistorySent == sent ? 'tint' : 'soft',
                        onTap: () => change(() => penpalHistorySent = sent),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '共 ${history.length} 封${unread > 0 ? ' · $unread 封未读' : ''} · ${penpalHistorySent ? '最近寄出在前' : '最近来信在前'}',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
              const SizedBox(height: 12),
              if (history.isEmpty)
                Panel(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 30,
                  ),
                  child: Column(
                    children: [
                      const LineIcon('inboxEmpty', size: 32),
                      const SizedBox(height: 12),
                      Text(penpalHistorySent ? '还没有已发送的信' : '还没有历史来信'),
                      const SizedBox(height: 8),
                      Text(
                        penpalHistorySent
                            ? '寄给这位笔友的信会保留在这里，\n写一封信，记录你们的交流。'
                            : '这位笔友的本地来信会保留在这里，\n也可以先写一封信，开启你们的交流。',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: p.secondary,
                          height: 1.7,
                        ),
                      ),
                    ],
                  ),
                )
              else
                columnGap([
                  for (final letter in history)
                    Panel(
                      seed: pastelSeed(letter['id'] as String),
                      onTap: () => go('read', id: letter['id'] as String),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  letter['fullTime'] as String,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: p.muted,
                                  ),
                                ),
                              ),
                              if (letter['starred'] == true) ...[
                                const LineIcon('starFill', size: 14),
                                const SizedBox(width: 8),
                              ],
                              if (letter['unread'] == true) const Tag('未读'),
                            ],
                          ),
                          const SizedBox(height: 9),
                          Text(
                            (letter['subject'] as String).isEmpty
                                ? '无主题'
                                : letter['subject'] as String,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: letter['unread'] == true
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            letter['preview'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: p.secondary,
                              height: 1.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget penpals(BuildContext context) {
    final q = search.toLowerCase();
    final list = c.penpals
        .where(
          (p) =>
              '${p['name']} ${(p['emails'] as List).join(' ')} ${p['keyword']}'
                  .toLowerCase()
                  .contains(q),
        )
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PastelHeading('笔友'),
                    const SizedBox(height: 3),
                    Text(
                      '仅接收下列白名单来信',
                      style: TextStyle(fontSize: 11.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 32,
                child: ActionButton(
                  '添加',
                  kind: 'primary',
                  small: true,
                  icon: 'plus',
                  onTap: () => go('penpal-edit'),
                ),
              ),
            ],
          ),
        ),
        PageScroll(
          child: Column(
            children: [
              MailField(
                controller: searchController,
                hint: '搜索昵称、邮箱或暗号',
                prefix: LineIcon('search', size: 15, color: p.muted),
                onChanged: (v) => change(() => search = v),
              ),
              const SizedBox(height: 12),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    q.isEmpty ? '还没有笔友，添加第一位吧。' : '没有找到匹配的笔友',
                    style: TextStyle(color: p.muted, fontSize: 13),
                  ),
                ),
              columnGap(
                list
                    .map(
                      (pal) => Panel(
                        onTap: () =>
                            go('penpal-detail', id: pal['id'] as String),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        pal['name'] as String,
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      if (pal['keyword'] != '')
                                        Tag('暗号：${pal['keyword']}'),
                                      if (pal['paused'] == true)
                                        Tag('已暂缓', color: p.secondary),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${(pal['emails'] as List).length} 个邮箱 · ${(pal['emails'] as List).first}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: p.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '暂缓',
                              style: TextStyle(fontSize: 11.5, color: p.muted),
                            ),
                            const SizedBox(width: 7),
                            PillToggle(
                              value: pal['paused'] == true,
                              label: '暂缓接收 ${pal['name']}',
                              onChanged: (v) {
                                pal['paused'] = v;
                                c.changed();
                                toast(v ? '已暂缓新信，保留历史记录' : '已恢复接收');
                              },
                            ),
                            const SizedBox(width: 10),
                            LineIcon('chev', size: 14, color: p.muted),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget profile(BuildContext context) {
    final failCount = c.drafts.where((d) => d['status'] != 'draft').length;
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 20, 18, 14),
          child: Align(
            alignment: Alignment.centerLeft,
            child: PastelHeading('我的'),
          ),
        ),
        PageScroll(
          child: columnGap([
            Panel(
              onTap: () => go('settings'),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.account['email'] as String,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            dot(
                              c.account['authExpired'] == true ? warn : okay,
                              6,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${c.account['provider']} · ${c.account['authExpired'] == true ? '授权已失效' : '连接正常'}',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.secondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  LineIcon('chev', size: 15, color: p.muted),
                ],
              ),
            ),
            Panel(
              onTap: () => go('drafts'),
              child: Row(
                children: [
                  const Expanded(child: Text('草稿箱')),
                  if (failCount > 0) ...[
                    Tag('$failCount 待处理', color: danger),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    '${c.drafts.length}',
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                  const SizedBox(width: 6),
                  LineIcon('chev', size: 15, color: p.muted),
                ],
              ),
            ),
            menu('归档与移出', () => go('organized')),
            menu('邮箱账号与同步设置', () => go('settings')),
            menu('重新绑定 / 切换账号', () => go('bind')),
          ]),
        ),
      ],
    );
  }

  Widget menu(String label, VoidCallback action) => Panel(
    onTap: action,
    child: Row(
      children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
        LineIcon('chev', size: 15, color: p.muted),
      ],
    ),
  );

  Widget organizedLetters(BuildContext context) {
    final folder = showRemovedLetters ? 'removed' : 'archived';
    final letters = c.receivedLetters
        .where((l) => l['localFolder'] == folder)
        .toList();
    return Column(
      children: [
        SubHeader(title: '归档与移出', onBack: currentPageAction(back)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              ActionButton(
                '已归档',
                kind: showRemovedLetters ? 'soft' : 'primary',
                onTap: () => change(() => showRemovedLetters = false),
              ),
              const SizedBox(width: 8),
              ActionButton(
                '已移出',
                kind: showRemovedLetters ? 'primary' : 'soft',
                onTap: () => change(() => showRemovedLetters = true),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '仅整理本机信件，长按可放回信箱。',
              style: TextStyle(fontSize: 12, height: 1.5, color: p.secondary),
            ),
          ),
        ),
        PageScroll(
          noTab: true,
          child: letters.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 64),
                  child: Text(
                    showRemovedLetters ? '还没有移出的信件' : '还没有归档的信件',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                )
              : columnGap([
                  for (final l in letters)
                    letterRow(
                      context,
                      l,
                      () => go('read', id: l['id'] as String),
                      quickActions: true,
                    ),
                ], 4),
        ),
      ],
    );
  }

  Widget drafts(BuildContext context) => Column(
    children: [
      SubHeader(
        title: '草稿箱',
        onBack: currentPageAction(back),
        trailing: Text(
          '${c.drafts.length}',
          style: TextStyle(fontSize: 12.5, color: p.muted),
        ),
      ),
      PageScroll(
        noTab: true,
        child: c.drafts.isEmpty
            ? Padding(
                padding: const EdgeInsets.fromLTRB(26, 76, 26, 32),
                child: Text(
                  '暂时没有草稿或未发出的信件。',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: p.secondary),
                ),
              )
            : columnGap(
                c.drafts
                    .map(
                      (d) => Panel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    (d['toName'] as String?)?.isNotEmpty == true
                                        ? d['toName'] as String
                                        : d['toEmail'] as String,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Flexible(
                                  child: Tag(
                                    failLabel(d['status'] as String),
                                    color: d['status'] == 'draft'
                                        ? p.secondary
                                        : danger,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              d['body'] as String,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: p.secondary,
                                height: 1.55,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (d['reason'] != '') ...[
                              Text(
                                d['reason'] as String,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: danger,
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            Text(
                              d['savedAt'] as String,
                              style: TextStyle(fontSize: 11.5, color: p.muted),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              alignment: WrapAlignment.end,
                              children: [
                                ActionButton(
                                  '继续编辑',
                                  small: true,
                                  onTap: () => go(
                                    'compose',
                                    draft: Json.from(
                                      jsonDecode(jsonEncode(d)) as Map,
                                    ),
                                  ),
                                ),
                                if (d['status'] != 'draft')
                                  ActionButton(
                                    '重试',
                                    small: true,
                                    kind: 'primary',
                                    onTap: () => go(
                                      'compose',
                                      draft: Json.from(
                                        jsonDecode(jsonEncode(d)) as Map,
                                      ),
                                    ),
                                  ),
                                TextAction(
                                  '删除',
                                  size: 12,
                                  color: danger,
                                  onTap: () => confirm(
                                    '删除草稿',
                                    '仅删除本机保存的草稿。邮箱服务器上的原邮件不会被删除。',
                                    () async {
                                      try {
                                        await c.deleteDraft(d['id'] as String);
                                        toast('已删除草稿');
                                      } catch (_) {
                                        toast('删除失败，请重试');
                                      }
                                    },
                                    destructive: true,
                                    ok: '删除',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
      ),
    ],
  );

  Widget settings(BuildContext context) => Column(
    children: [
      SubHeader(title: '账号与同步', onBack: currentPageAction(back)),
      PageScroll(
        noTab: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionLabel('连接状态诊断'),
            Panel(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          c.account['email'] as String,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'IMAP / SMTP · ${c.account['authExpired'] == true ? '授权已失效' : '正常'}',
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  ActionButton(
                    '诊断连接',
                    small: true,
                    kind: 'tint',
                    onTap: () => toast('当前为本地演示，尚未连接邮箱服务器'),
                  ),
                ],
              ),
            ),
            const SectionLabel('同步偏好'),
            columnGap([
              Panel(
                child: Row(
                  children: [
                    const Expanded(child: Text('收信频率')),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: c.sync['freq'] as String,
                        isDense: true,
                        style: TextStyle(
                          fontFamily: 'Microsoft YaHei',
                          fontSize: 13,
                          color: p.secondary,
                        ),
                        items: ['每 15 分钟', '每 30 分钟', '每小时', '仅手动']
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          c.sync['freq'] = v;
                          c.changed();
                          toast('收信频率：$v');
                        },
                      ),
                    ),
                  ],
                ),
              ),
              Panel(
                child: Row(
                  children: [
                    const Expanded(child: Text('仅 Wi-Fi 下载附件')),
                    PillToggle(
                      value: c.sync['wifiOnly'] == true,
                      label: '仅 Wi-Fi 下载附件',
                      onChanged: (v) {
                        c.sync['wifiOnly'] = v;
                        c.changed();
                      },
                    ),
                  ],
                ),
              ),
            ], 8),
            const SectionLabel('账号操作'),
            columnGap([
              Panel(
                onTap: () {
                  c.account['authExpired'] = false;
                  c.changed();
                  toast('演示授权已恢复');
                },
                child: const Text('重新授权'),
              ),
              Panel(
                onTap: () => confirm(
                  '清除本地缓存',
                  '将清理本机已缓存的来信附件。笔友、草稿、正文和草稿附件会保留。',
                  () async {
                    try {
                      final ids = <String>[];
                      for (final l in c.receivedLetters) {
                        for (final a in l['attachments'] as List) {
                          if (a['blobId'] != null) {
                            ids.add(a['blobId'] as String);
                          }
                        }
                      }
                      await c.store.deleteBlobs(ids);
                      c.sync['cacheMB'] = 0;
                      c.changed();
                      toast('已清除本地缓存');
                    } catch (_) {
                      toast('清理失败，请重试');
                    }
                  },
                  ok: '清除',
                ),
                child: Row(
                  children: [
                    const Expanded(child: Text('清除本地缓存')),
                    Text(
                      '${(c.sync['cacheMB'] as num).toStringAsFixed(1)} MB',
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
              Panel(
                onTap: () => confirm(
                  '解绑账号',
                  '仅解除本应用与当前邮箱的连接。邮箱服务器上的原邮件不会被删除。',
                  () {
                    c.account['bound'] = false;
                    c.changed();
                    go('bind');
                  },
                  destructive: true,
                  ok: '解绑',
                ),
                child: const Text('解绑当前账号', style: TextStyle(color: danger)),
              ),
            ], 8),
            const SectionLabel('本地存储'),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('演示数据'),
                  const SizedBox(height: 6),
                  Text(
                    '补充笔友、往来信件和草稿，看看不同内容的展示效果。现有记录会保留，重复点击不会重复添加。',
                    style: TextStyle(
                      fontSize: 12,
                      color: p.secondary,
                      height: 1.7,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ActionButton(
                    importingDemo ? '正在添加…' : '补充演示数据',
                    kind: 'primary',
                    onTap: importingDemo
                        ? null
                        : () => unawaited(importDemoData()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Panel(
              child: Text(
                '${c.store.engine} · 正文与附件独立保存\n演示模式 · 邮箱收发尚未接入服务器',
                style: TextStyle(fontSize: 12, color: p.secondary, height: 1.7),
              ),
            ),
            if (kIsWeb) ...[
              const SizedBox(height: 8),
              FutureBuilder<String?>(
                future: storageCapacity(),
                builder: (context, snapshot) => Panel(
                  child: Text(
                    snapshot.data ?? '正在读取浏览器存储配额…',
                    style: TextStyle(
                      fontSize: 12,
                      color: p.secondary,
                      height: 1.7,
                    ),
                  ),
                ),
              ),
              TextAction(
                '申请持久化存储保护',
                color: p.accent,
                onTap: () async {
                  final retained = await retainStorage();
                  if (!mounted) return;
                  toast(retained ? '浏览器已启用持久化保护' : '浏览器未授予持久化保护，可继续正常保存');
                  refresh();
                },
              ),
            ],
          ],
        ),
      ),
    ],
  );
}
