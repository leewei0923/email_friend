"""Regenerate the optional, fictional mail fixtures: python tool/generate_mock_mail.py."""
import copy
import datetime as dt
import html
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
seed = json.loads((ROOT / "test/fixtures/seed.json").read_text(encoding="utf-8"))
penpals = copy.deepcopy(seed["penpals"]) + [
    {"id": "mock-pal-wenning", "name": "温宁", "emails": ["wenning@letters.example", "wenning.notes@letters.example"], "keyword": "远方", "paused": False},
    {"id": "mock-pal-linyu", "name": "林屿", "emails": ["linyu@postcards.example"], "keyword": "照片", "paused": False},
    {"id": "mock-pal-songchi", "name": "宋迟", "emails": ["songchi@kitchen.example"], "keyword": "", "paused": False},
]

# Each penpal has two received letters followed by two sent letters.
stories = [
    [
        ("河岸的银杏终于落完了", "今天又走了一遍河边那条路，银杏叶差不多落完了，树枝间能看见很大一片天空。", "上次说的小咖啡馆还开着，靠窗的位置空了两张椅子。等你不忙，我们就坐在那里聊聊这一年的事。"),
        ("从备用邮箱寄来的一张周末清单", "工作邮箱的通知太多，这次换个安静的地址写给你。周末想做的事只有买花、晒被子和读完那本散文。", "没有哪一项非做不可。如果下雨，就把清单放到下周，先煮一锅热汤。"),
        ("Re: 河岸的银杏终于落完了", "你说的那片天空，我好像已经能想象出来了。最近总是低头赶路，确实很久没有认真看过树。", "周六下午我有空，带上上次答应借你的那本书，我们在咖啡馆碰面。"),
        ("给你留了一个靠窗的位置", "店里比想象中安静，我先点了一杯热拿铁，给你留了靠窗的位置。", "不用赶路，我还想把桌上这本画册慢慢翻完。到了给我发个消息就好。"),
    ],
    [
        ("关于下个月一起去看展、逛旧书店和在傍晚慢慢散步的一点小计划", "把想去的展览和书店记在了一起，发现刚好能串成一条不太赶的路线。", "上午看展，中午随便吃点，下午再去旧书店。要是遇到喜欢的书，就在那里多待一会儿。"),
        ("今天只想寄一句很短的话", "路边的梅花开了。", "愿你今天也能遇见一件小小的好事。"),
        ("Re: 那份不着急的小计划", "这条路线我很喜欢，尤其是把下午整个留给旧书店这件事。", "我会带一个足够装书的帆布袋。要是展览结束得早，我们还可以去附近吃碗热面。"),
        ("那本书里夹着一张车票", "今天翻书时掉出一张旧车票，才想起来它是去年那次短途旅行留下的。", "我把它重新夹回原来的页码。下次见面带给你，看看你还记不记得当时路上的那场雨。"),
    ],
    [
        ("第一杯手冲，比预想中顺利", "照着你写的步骤试了一次手冲，虽然水流还不太稳，但闻起来已经很像那么回事。", "我把冲煮记录放在附件里了。下次见面你帮我看看，是不是还能再磨细一点。"),
        ("山里的雾，一直到中午才散", "周日去了一趟城外，早上满山都是雾，走到半路鞋子就沾湿了。", "没有看到原本想看的日出，不过在山脚吃到了一碗很好吃的面，也算没有白跑。"),
        ("Re: 第一杯手冲，比预想中顺利", "第一次就能喝得开心已经很好了，别急着把每个数字都调到标准答案。", "磨度可以先保持不变，下次只调整水温，这样比较容易知道差别从哪里来。"),
        ("下次去山里，记得叫上我", "你描述的那段山路很吸引人，雾里的树应该特别好看。", "下次不一定要追日出，睡饱以后再出发。带一壶热茶，走到哪里算哪里。"),
    ],
    [
        ("暂缓收信之前，留下一张书单", "这段时间想把注意力放回日常生活，邮箱可能会安静一阵子。", "把最近喜欢的几本书放在附件里。你慢慢看，等我回来再一起交换读后感。"),
        ("读到结尾的时候，窗外刚好下雪", "最后两章是在一个下午读完的。合上书以后抬头，发现窗外已经飘起了细细的雪。", "我没有马上起身，坐着看了好一会儿。这样的下午，应该很适合写进信里。"),
        ("你慢慢来，信会留在这里", "书单收到了，第一本正好也是我一直想读的。", "不用惦记回信，先照顾好自己的节奏。等你想写的时候，我的信箱一直在。"),
        ("寄去几页冬天的读书摘录", "这几页是最近读到的片段，我在页边写了很短的感想。", "有些句子现在未必能懂，等天气再暖一些，或许会有不同的感觉。"),
    ],
    [
        ("老电影院最后一排的位置", "昨晚去看了一场修复版老电影，坐在最后一排，银幕的光落在前面空着的椅背上。", "散场时大家都没有急着走，像是还想在那个故事里多留一会儿。"),
        ("一张没能寄出去的明信片", "整理抽屉找到一张买了很久的明信片，背面只写了日期，还没来得及写收件地址。", "现在补上或许也不晚。纸上的城市已经变了很多，不过那天的心情我还记得。"),
        ("Re: 老电影院最后一排的位置", "看到你的描述，也想找一家小影院坐一下午。", "你把片名告诉我吧。我会挑个不用早起的周末，把手机调成静音再看。"),
        ("那张明信片，可以慢慢写完", "我也存着几张没写完的明信片，大概是觉得只有特别的日子才值得寄。", "后来想想，普通的一天也很好。写一句今天吃了什么，就已经是一段生活了。"),
    ],
    [
        ("京都的雨季结束后，院子里亮了一点", "清晨推开窗，院子里的青苔晒出很浅的绿色。连续下了好多天的雨，今天总算可以把被子搬到廊下。", "下午去了巷口的文具店，挑到一叠带细纹的信纸。店主把它们放进牛皮纸袋，还认真地折好了袋口。"),
        ("从远方写来的一封很长的冬日信", "最近学会了一个人去菜市场，慢慢认清不同季节的蔬菜，也开始记得哪家摊主总会多送一小把葱。", "以前旅行时总想把每天排满，现在反而喜欢留出一整段空白。沿着河边走，找一家没去过的小店，或者干脆坐在窗前，看人把自行车停好又骑走。\n\n上周试着给自己做一顿正式的晚饭，汤煮得有些淡，米饭却意外地很香。吃完没有急着洗碗，开着小灯读了几页书。\n\n写到这里，才发现这些事都很小。但正是这些小事，让一个陌生的地方渐渐有了家的样子。也想听听你的近况，不必挑特别的事情，普通的一天就很好。"),
        ("Re: 院子里亮起来的那一点绿色", "你写的文具店和牛皮纸袋，让我想起小时候家附近那家小书店。", "这边也放晴了，我把书桌挪到窗边，终于有一个可以安心写信的角落。"),
        ("把这里的冬天分一点给你", "今早出门时路边结了一层薄霜，早餐店的玻璃全是热气。", "我拍了几张照片附在信里，都是很普通的街道，却觉得你会喜欢这些细节。"),
    ],
    [
        ("老唱片店换了新的灯串", "傍晚路过巷口，发现老板给橱窗挂了一串暖黄的小灯，柜台上还放着一盘正在播放的磁带。", "顺手要了一份新到的唱片清单，附在信后。也许下次可以一起去挑一张，只看封面来选。"),
        ("相机里留住的四个傍晚", "整理存储卡时挑了四张照片，拍的都是同一条街，却有完全不同的天色。", "有一张其实有点失焦，不过车窗上的反光很好看，所以还是留了下来。"),
        ("Re: 橱窗里的暖黄灯串", "只看封面挑唱片这个主意不错，不过我大概会选到最奇怪的那一张。", "周末要是天气好，我带着相机来，我们顺便把附近的小巷走一遍。"),
        ("失焦的那张，我最喜欢", "四张照片都看过了，反而最喜欢你说失焦的那张。", "有些时候记忆也是这样，细节不很清楚，但那个傍晚的颜色会一直留下来。"),
    ],
    [
        ("一份不需要精确称量的热饮配方", "橙子切片，放两小段肉桂，再添一点苹果汁，小火慢慢温着就好。", "不必认真计时，闻到香气就可以关火。要是家里有丁香，放一两颗也很好。"),
        ("烤箱里，第一盘饼干有点焦", "原本想烤一盘带去给大家分，结果第一盘边缘全焦了。第二盘少烤三分钟，才终于像样。", "留了几块不太甜的给你。配茶刚好，吃的时候别笑它们长得不够整齐。"),
        ("Re: 不用称量的热饮配方", "昨晚照着做了一小锅，没有肉桂就放了一片姜，也很好喝。", "厨房里香了很久，喝完感觉整个人都暖起来了。下次试试你说的苹果版本。"),
        ("饼干收到了，形状很有性格", "饼干安全到达，一块也没碎。我配着红茶吃了两块，剩下的打算留到明天。", "不整齐也挺好，看得出来是有人认真做给朋友的。谢谢你把厨房里的快乐分给我。"),
    ],
]

letters = []
for index, (pal, entries) in enumerate(zip(penpals, stories)):
    pal["mock"] = True
    for offset, (subject, opening, paragraph) in enumerate(entries):
        sent = offset >= 2
        address = pal["emails"][offset % len(pal["emails"])]
        stamp = dt.datetime(2026, 12, 26, 9, 0) - dt.timedelta(days=index * 2 + offset, hours=offset * 2)
        if index == 5 and offset == 1:
            paragraph += "\n\n前几天在旧书店买到一本二手画册，扉页写着十几年前的日期，旁边还有一句很轻的祝福。不知道原来的主人现在住在哪里，也不知道这本书经过了多少人的手，才来到我这里。\n\n回家的路上买了一束快要谢掉的花，店主只收了很少的钱。我把它们分插在几个旧玻璃瓶里，桌面一下子热闹起来。有时候让生活变得好一点，并不需要做很大的改变，只要给今天留一点可以喜欢的东西。"
        body = f"{pal['name'] if sent else '林远'}：\n\n{opening}\n\n{paragraph}\n\n{'林远' if sent else pal['name']}"
        attachments = []
        if (index + offset) % 3 == 0:
            attachments = [{"name": "冬日街景.jpg" if index % 2 == 0 else "随信笔记.pdf", "size": "1.2 MB" if index % 2 == 0 else "286 KB", "kind": "image" if index % 2 == 0 else "doc", "mb": 1.2 if index % 2 == 0 else .28}]
        if index == 6 and offset == 1:
            attachments += [{"name": f"傍晚-{n}.jpg", "size": "840 KB", "kind": "image", "mb": .82} for n in range(1, 5)]
        letters.append({
            "id": f"mock-letter-{index + 1:02d}-{offset + 1:02d}", "mock": True,
            "direction": "sent" if sent else "received",
            "fromName": "我" if sent else pal["name"],
            "fromEmail": seed["account"]["email"] if sent else address,
            "toName": pal["name"] if sent else "林远",
            "toEmail": address if sent else seed["account"]["email"],
            "time": stamp.strftime("%H:%M") if stamp.day == 26 else f"12月{stamp.day}日",
            "fullTime": stamp.strftime("%Y-%m-%d %H:%M"), "subject": subject,
            "unread": not sent and index % 3 == 0,
            "starred": (index + offset) % 5 == 0,
            "needsReply": not sent and index in (0, 2, 5),
            "preview": opening, "body": body,
            "rawHtml": "<p>" + html.escape(body).replace("\n", "<br>") + "</p>",
            "attachments": attachments,
        })

# More history for the first penpal, including an empty subject and short reply.
for offset, subject in enumerate(["那次没赶上的末班车", "", "Re: 那次没赶上的末班车", "一封只有一句话的信"]):
    letter = copy.deepcopy(letters[offset])
    letter.update({"id": f"mock-letter-extra-{offset + 1}", "subject": subject, "time": f"11月{20 - offset}日", "fullTime": f"2026-11-{20 - offset} 18:30", "unread": False, "attachments": []})
    text = ["还记得那次没赶上末班车吗？我们沿着街边慢慢走，最后买了两碗关东煮，反而聊得比平时更久。", "没有特别的主题，只是今天想起你，就写了这封信。愿你这一周轻松一点。", "当然记得。后来每次路过那家便利店，都会想起那天热气腾腾的晚饭。", "路上小心，到了记得报个平安。"][offset]
    letter.update({"preview": text, "body": text, "rawHtml": f"<p>{html.escape(text)}</p>"})
    letters.append(letter)

drafts = []
for index, (status, subject, reason) in enumerate([
    ("draft", "还没写完的一封周末信", ""),
    ("network", "等网络恢复后寄给你", "网络断开未发出，恢复连接后可重试发送"),
    ("bounce", "想确认一下你的新邮箱", "演示退信：收件地址不存在（550），请检查邮箱后重试"),
    ("size", "这组照片想分享给你", "附件超过 20 MB 上限，请移除部分附件后重试"),
]):
    pal = penpals[5 + index % 3]
    drafts.append({"id": f"mock-draft-{index + 1}", "mock": True, "toEmail": pal["emails"][0], "toName": pal["name"], "subject": subject, "body": "刚泡好一杯茶，想把这几天的小事写给你。\n\n窗外的树叶少了一些，街角的花店倒是换上了新的花束。等这封信写完，再把后面的故事慢慢讲给你听。", "savedAt": f"12月{26 - index}日 08:30", "status": status, "reason": reason, "attachments": [{"name": "旅行照片合集.zip", "size": "24.5 MB", "kind": "doc", "mb": 24.5}] if status == "size" else []})

output = {"penpals": penpals, "letters": sorted(letters, key=lambda letter: letter["fullTime"], reverse=True), "drafts": drafts}
(ROOT / "test/fixtures/mock_mail.json").write_text(json.dumps(output, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(f"Generated {len(penpals)} penpals, {len(letters)} letters, {len(drafts)} drafts")
