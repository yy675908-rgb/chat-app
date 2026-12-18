import 'dart:convert';

import 'package:character_chat_app/models/character_profile.dart';
import 'package:character_chat_app/models/chat_message.dart';
import 'package:character_chat_app/services/chat_auxiliary_ai_service.dart';
import 'package:character_chat_app/services/chat_context_builder.dart';
import 'package:character_chat_app/services/relationship_learning.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ChatMessage line(String text, [String speaker = '']) => ChatMessage(
    id: text,
    text: text,
    author: speaker.isEmpty ? MessageAuthor.user : MessageAuthor.character,
    speakerCharacterId: speaker,
    sentAt: DateTime.utc(2026),
  );

  test('group history reserves assistant for the active speaker', () {
    final lin = CharacterProfile.lin(DateTime.utc(2026));
    final history = ChatContextBuilder.groupHistory(
      [line('我来了'), line('我先走了', 'other'), line('再见', lin.id)],
      lin,
      (m) => m.speakerCharacterId == lin.id ? '林' : '叶',
    );
    expect(history.map((m) => m.author),
        [MessageAuthor.user, MessageAuthor.user, MessageAuthor.character]);
    expect(history.map((m) => m.text), ['【用户】我来了', '【角色·叶】我先走了', '【角色·林】再见']);
  });

  test('a burst crossing 24 retains the first turn and latest correction', () {
    final messages = [
      for (var i = 1; i <= 23; i++) ...[line('问题$i'), line('回答$i', '林')],
    ];
    expect(LearningWindow.select(messages), isNull);
    final window = LearningWindow.select([
      ...messages, line('周六看展'), line('改成周日'), line('好', '林'),
    ])!;
    expect(window.messages.first.text, '问题1');
    expect(window.messages.length, 49);
    expect(window.transcript('林'), contains('改成周日'));
  });

  test('learning accepts only the focused user source and exact evidence', () {
    final window = LearningWindow.select([
      line('她说她喜欢辣'), line('你喜欢辣', '林'),
      line('记住，我不吃辣'), line('好', '林'),
    ])!;
    String result(int id, String quote) => jsonEncode({
      'kind': 'memory', 'id': id, 'quote': quote, 'text': '用户不吃辣',
    });
    expect(window.parse(result(0, '她喜欢辣'), []), isNull);
    expect(window.parse(result(1, '你喜欢辣'), []), isNull);
    expect(window.parse(result(2, '我吃辣'), []), isNull);
    expect(window.parse(result(2, '不吃辣'), ['用户不吃辣。']), isNull);
    expect(window.parse(result(2, '我不吃辣'), [])?.evidence, '记住，我不吃辣');
    expect(window.parse('NONE', []), isNull);
    expect(window.parse('不是 JSON', []), isNull);
  });

  test('explicit style can be learned early and exclusions take priority', () {
    final request = line('以后别说教，难过时先听我说');
    final window = LearningWindow.select([request])!;
    final candidate = window.parse(jsonEncode({
      'kind': 'style', 'id': 0, 'quote': '难过时先听我说',
      'text': '当用户难过时：先倾听，不说教',
    }), []);
    expect(candidate?.isStyle, isTrue);
    expect(LearningWindow.select([request, line('这句不要记住')]), isNull);
    expect(ChatAuxiliaryAiService.normalizeStylePreference('NONE'), isEmpty);
    expect(ChatAuxiliaryAiService.normalizeStylePreference('用户今天很累'), isEmpty);
  });
}
