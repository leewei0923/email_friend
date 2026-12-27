import 'storage.dart';

const cardTones = {0xFFFFFDF9: '暖白宣纸', 0xFFF6F3EE: '米灰棉纸', 0xFF1C1C1E: '夜读深灰'};

class ProfileCardData {
  ProfileCardData({required String email, int? paper, DateTime? date})
    : email = email.trim(),
      paper = cardTones.containsKey(paper) ? paper! : cardTones.keys.first,
      date = date ?? DateTime.now();

  // Only the paper tone is restored. The address always comes from the current
  // account, so a previous card cannot accidentally share an old mailbox.
  factory ProfileCardData.fromJson(Json json, {required String email}) =>
      ProfileCardData(
        email: email,
        paper: json['paper'] is int ? json['paper'] as int : null,
      );

  final String email;
  final int paper;
  final DateTime date;
  String get month => '${date.year}.${date.month.toString().padLeft(2, '0')}';
}
