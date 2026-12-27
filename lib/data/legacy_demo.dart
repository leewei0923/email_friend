import 'package:flutter/foundation.dart';

import 'storage.dart';

// These IDs were reserved by the old bundled fixtures. User-created records
// use timestamp IDs. Keep samples that now contain user files or edited drafts.
const _addresses = {
  '1': ['chenmo@gmail.com', 'cm_notes@qq.com'],
  '2': ['linzhi@outlook.com'],
  '3': ['zhouyu@163.com'],
  '4': ['xuqing@icloud.com'],
  '5': ['shenan@qq.com'],
};
const _names = {'1': '陈默', '2': '林栀', '3': '周屿', '4': '许清', '5': '沈安'};
const _draftBodies = {
  'd1': '我这周也刚翻出羽绒服，那本书不急，等你看完慢慢还就行。',
  'd2': '周三或者周四晚上我都可以，看你那边方便。',
};

Json withoutLegacyDemo(Json state, Json defaults) {
  bool hasFiles(Json row) => (row['attachments'] as List? ?? []).any(
    (attachment) => attachment['blobId'] != null,
  );
  bool isImported(Json row, String prefix) =>
      row['mock'] == true && (row['id'] as String).startsWith(prefix);

  final letters = (state['letters'] as List).cast<Json>().where((row) {
    if (hasFiles(row)) return true;
    final id = row['id'] as String;
    final legacyAddress = id.startsWith('l')
        ? _addresses[id.substring(1)]?.first
        : null;
    return !isImported(row, 'mock-letter-') &&
        !(legacyAddress != null && row['fromEmail'] == legacyAddress);
  }).toList();
  final drafts = (state['drafts'] as List).cast<Json>().where((row) {
    if (hasFiles(row)) return true;
    final id = row['id'];
    final untouchedSeed =
        _draftBodies.containsKey(id) &&
        row['body'] == _draftBodies[id] &&
        row['savedAt'] == (id == 'd1' ? '12月23日 22:05' : '12月24日 13:20');
    return !isImported(row, 'mock-draft-') && !untouchedSeed;
  }).toList();
  // Retain contacts used by the user's remaining drafts and sent letters.
  final usedAddresses = {
    for (final row in [...letters, ...drafts])
      for (final key in ['fromEmail', 'toEmail'])
        if (row[key] is String) (row[key] as String).toLowerCase(),
  };
  final penpals = (state['penpals'] as List).cast<Json>().where((row) {
    final emails = (row['emails'] as List).cast<String>();
    if (emails.any((email) => usedAddresses.contains(email.toLowerCase()))) {
      return true;
    }
    final id = row['id'] as String;
    final suffix = id.startsWith('p') ? id.substring(1) : '';
    final untouchedSeed =
        _addresses.containsKey(suffix) &&
        row['name'] == _names[suffix] &&
        listEquals(emails, _addresses[suffix]);
    return !isImported(row, 'mock-pal-') && !untouchedSeed;
  }).toList();
  final account = state['account'] as Json;
  final sampleAccount =
      account['connectionMode'] != 'imap-smtp' &&
      account['email'] == 'linyuan@qq.com' &&
      account['imapHost'] == 'imap.qq.com' &&
      account['smtpHost'] == 'smtp.qq.com';
  return {
    ...state,
    'penpals': penpals,
    'letters': letters,
    'drafts': drafts,
    if (sampleAccount) ...{
      'account': Json.from(defaults['account'] as Map),
      'sync': <String, dynamic>{
        ...Json.from(state['sync'] as Map),
        'lastText': '尚未同步',
        'cacheMB': 0,
        'diag': null,
      },
    },
  };
}
