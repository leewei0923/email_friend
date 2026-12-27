import 'package:flutter/material.dart';

import 'design.dart';

/// Paper-first mail row with the prototype's small, hand-drawn highlights.
class MailListRow extends StatelessWidget {
  const MailListRow({
    super.key,
    required this.sender,
    required this.subject,
    required this.preview,
    required this.time,
    required this.onTap,
    this.onLongPress,
    this.unread = false,
    this.starred = false,
    this.needsReply = false,
  });

  final String sender, subject, preview, time;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool unread, starred, needsReply;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      value: unread ? '未读' : '已读',
      hint: onLongPress == null ? null : '长按显示快捷操作',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          onSecondaryTap: onLongPress,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 5,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            sender,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.45,
                              fontWeight: unread
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: p.ink,
                            ),
                          ),
                          if (unread)
                            ExcludeSemantics(
                              child: CrayonLabel(
                                '未读',
                                color: p.accent,
                                textColor: p.ink,
                                fontSize: 10,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                              ),
                            ),
                          if (needsReply)
                            CrayonLabel(
                              '需回复',
                              color: p.accent,
                              textColor: p.ink,
                              fontSize: 10,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                            ),
                          if (starred)
                            CrayonLabel(
                              '标星',
                              color: p.accent,
                              textColor: p.ink,
                              fontSize: 10,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 84),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          time,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            height: 1.5,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  subject.trim().isEmpty ? '无主题' : subject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.4,
                    fontWeight: unread ? FontWeight.w500 : FontWeight.w400,
                    color: p.ink.withValues(alpha: unread ? 1 : .85),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  preview,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.55,
                    color: p.secondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
