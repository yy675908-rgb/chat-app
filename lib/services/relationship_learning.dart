import 'dart:convert';

import '../models/chat_message.dart';

class LearningCandidate {
  const LearningCandidate(this.text, this.evidence, this.isStyle, {
    this.sourceId = '',
    this.branch = '',
  });

  final String branch;

  final String sourceId;

  final String text;
  final String evidence;
  final bool isStyle;
}

class LearningWindow {
  const LearningWindow._(this.messages, this.focus);

  final List<ChatMessage> messages;
  final ChatMessage? focus;

  static final _explicit = RegExp(
    r'记住|记一下|记下来|别忘了|请记得|以后(?:都|别|不要|叫我|称呼我|跟我|和我|回复|说话)|从今以后|我们约好',
  );
  static final _exclude = RegExp(r'别记|不用记|不准记|不要记|别存|不要保存|不用保存|仅限这次');

  static LearningWindow? select(List<ChatMessage> visible) {
    final clean = visible.where((m) =>
        !m.isRetracted && m.author != MessageAuthor.system &&
        m.text.trim().isNotEmpty).toList();
    final users = <int>[
      for (var i = 0; i < clean.length; i++)
        if (clean[i].author == MessageAuthor.user) i,
    ];
    if (users.isEmpty) return null;
    // A burst of consecutive sends can cross a checkpoint without landing on it.
    final last = users.last;
    var first = last;
    while (first > 0 && clean[first - 1].author == MessageAuthor.user) {
      first--;
    }
    final batchSize = last - first + 1;
    if (clean.sublist(first, last + 1).any((m) => _exclude.hasMatch(m.text))) {
      return null;
    }
    ChatMessage? focus;
    for (var i = last; i >= first; i--) {
      if (_explicit.hasMatch(clean[i].text)) {
        focus = clean[i];
        break;
      }
    }
    final periodic = users.length ~/ 24 > (users.length - batchSize) ~/ 24;
    if (!periodic && focus == null) return null;
    final count = periodic ? 24 + users.length % 24 : batchSize + 2;
    final start = users.length > count ? users[users.length - count] : 0;
    final recent = clean.sublist(start);
    // Never propose a quotation from a turn explicitly excluded by the user.
    final boundary = recent.lastIndexWhere((m) =>
        m.author == MessageAuthor.user && _exclude.hasMatch(m.text));
    return LearningWindow._(recent.sublist(boundary + 1), focus);
  }

  String transcript(String character) => jsonEncode([
    for (var i = 0; i < messages.length; i++)
      {
        'id': i,
        'speaker': messages[i].author == MessageAuthor.user ? '用户' : '角色($character)',
        'text': messages[i].text,
        if (identical(messages[i], focus)) 'focus': true,
      },
  ]);

  LearningCandidate? parse(String raw, Iterable<String> existing, {
    String branch = '',
  }) {
    final body = raw.trim().replaceFirst(RegExp(r'^```(?:json)?\s*'), '')
        .replaceFirst(RegExp(r'\s*```$'), '');
    final Object? data;
    try {
      data = jsonDecode(body);
    } on FormatException {
      return null;
    }
    if (data is! Map) return null;
    final id = data['id'];
    final kind = data['kind'];
    final text = data['text'];
    final evidence = data['quote'];
    if (id is! int || id < 0 || id >= messages.length ||
        (kind != 'memory' && kind != 'style') ||
        text is! String || evidence is! String) {
      return null;
    }
    final source = messages[id];
    final value = text.trim();
    final quote = evidence.trim();
    if (source.author != MessageAuthor.user ||
        (focus != null && !identical(source, focus)) ||
        quote.runes.length < 2 || !source.text.contains(quote) ||
        value.isEmpty || value.runes.length > 80 || value.contains('\n') ||
        value.toUpperCase() == 'NONE' ||
        (kind == 'style' && !validStyle(value)) ||
        existing.any((item) => equivalent(item, value))) {
      return null;
    }
    return LearningCandidate(value, source.text.trim(), kind == 'style', sourceId: source.id, branch: branch);
  }

  static bool validStyle(String text) =>
      RegExp(r'^当[^：:\n]+时[：:]\s*\S').hasMatch(text);

  static bool equivalent(String a, String b) {
    String key(String s) => s.replaceAll(RegExp(r'[\s，,。！!：:、；;“”]'), '');
    return key(a) == key(b);
  }
}
