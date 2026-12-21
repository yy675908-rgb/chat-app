import 'package:character_chat_app/services/role_card_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const card = '括号内外隔一段，200字以内';
  test('resolve the current speaker and user independently', () {
    expect(RoleCardRules.resolve('{{char}}与{{User}}', '甲', '乙'), '甲与乙');
    expect(RoleCardRules.resolve('{{user}}', '甲', ''), '当前用户');
    expect(RoleCardRules.reminder(card), contains('最多200字'));
  });
  test('action spacing is opt-in and keeps inline parentheses', () {
    const raw = '（我抬头）你来了。';
    const formatted = '（我抬头）\n\n你来了。';
    expect(RoleCardRules.formatReply(raw, card), formatted);
    expect(RoleCardRules.formatReply(formatted, card), formatted);
    expect(RoleCardRules.formatReply(raw, ''), raw);
    expect(RoleCardRules.formatReply('周五（明天）见', card), '周五（明天）见');
  });
}
