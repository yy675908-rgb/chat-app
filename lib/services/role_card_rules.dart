class RoleCardRules {
  const RoleCardRules._();

  static String resolve(String card, String character, String user) {
    return card.replaceAllMapped(
      RegExp(r'\{\{\s*(char|user)\s*\}\}', caseSensitive: false),
      (m) => m[1]!.toLowerCase() == 'char'
          ? character
          : user.trim().isEmpty ? '当前用户' : user.trim(),
    );
  }

  static bool _separate(String card) =>
      card.contains('括号') &&
      RegExp(r'隔一段|空一行|分段|另起一段|隔一行').hasMatch(card) &&
      !RegExp(r'(不要|禁止|无需|不必|不许|不能).{0,6}(隔一段|空一行|分段|另起一段|隔一行)').hasMatch(card);

  static String reminder(String card) {
    final limit = RegExp(r'(?:不超过|最多|上限为?|≤|控制在|不多于)\s*(\d{1,5})\s*字|(\d{1,5})\s*字(?:以内|之内)').firstMatch(card);
    final length = limit?[1] ?? limit?[2];
    return [
      '写正文时自称“我”，对用户用“你”，动作和对白保持同一视角。不要代写用户的反应。',
      '按当前角色的口吻接住这轮话里的具体细节。被质疑时直接回答疑点，有错就纠正。'
          '说清实际能做的事，别把打算说成已经做完。不要无缘无故转去催吃饭或睡觉。',
      if (_separate(card))
        '动作、神态及眼前所见用全角括号（）单独成段，与对白之间空一行。对白放在括号外。',
      if (length != null) '按角色卡的篇幅要求，正文最多$length字。超出先精简再输出。',
      '发送前核对角色卡的人称、语气、格式和禁忌。不要输出核对过程。',
    ].join('\n');
  }

  static String formatReply(String text, String card) {
    if (!_separate(card) || text.contains('`')) return text;
    return text.replaceAllMapped(
      RegExp(r'(^|[。！？!?…」”\n])\s*(（[^（）\n]+）)\s*'),
      (m) {
        final before = text.substring(0, m.start).trimRight();
        final prefix = before.isEmpty && m[1]!.trim().isEmpty ? '' : '\n\n';
        final suffix = m.end == text.length ? '' : '\n\n';
        return m[1]!.trimRight() + prefix + m[2]! + suffix;
      },
    );
  }
}
