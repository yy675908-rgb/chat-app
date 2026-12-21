import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class WebSearch {
  static const _flag = 'web_search_enabled_v1';
  static const _secret = 'linjian_search_tavily';
  static const _storage = FlutterSecureStorage();

  static Future<bool> enabled() async =>
      (await SharedPreferences.getInstance()).getBool(_flag) ?? false;

  static Future<String> key() async =>
      await _storage.read(key: _secret) ?? '';

  static Future<void> configure(bool active, String value) async {
    if (value.trim().isEmpty) {
      await _storage.delete(key: _secret);
    } else {
      await _storage.write(key: _secret, value: value.trim());
    }
    await (await SharedPreferences.getInstance())
        .setBool(_flag, active && value.trim().isNotEmpty);
  }

  static const tool = {
    'type': 'function',
    'function': {
      'name': 'search_web',
      'description': '用户需要实时信息、近期新闻、天气、查证公开资料时主动搜索。日常闲聊、虚构情节和用户要求不要联网时不搜索。只传公开关键词，不含私人信息、精确位置、原话或角色设定。',
      'parameters': {
        'type': 'object',
        'properties': {
          'query': {'type': 'string', 'description': '简短公开搜索关键词'},
        },
        'required': ['query'],
      },
    },
  };

  static bool allowed(String query) =>
      query.trim().isNotEmpty && query.length <= 100 &&
      !RegExp(r'@|https?://|\d{7}|\d+\.\d{4,}|[\r\n]|(?:sk|tvly)-|[a-zA-Z0-9_]{32,}|身份证|住址|手机号|病历号|密码',
          caseSensitive: false).hasMatch(query);

  static Future<List<Map<String, String>>> lookup(
    http.Client client,
    String apiKey,
    String query,
  ) async {
    if (!allowed(query)) return [];
    final response = await client.post(
      Uri.https('api.tavily.com', '/search'),
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'query': query.trim(),
        'max_results': 4,
        'search_depth': 'basic',
        'include_raw_content': false,
      }),
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw const FormatException('搜索服务不可用');
    }
    final data = jsonDecode(utf8.decode(response.bodyBytes)) as Map;
    final hits = <Map<String, String>>[];
    for (final item in (data['results'] as List).whereType<Map>().take(4)) {
      final uri = Uri.tryParse(item['url']?.toString() ?? '');
      final text = item['content']?.toString().trim() ?? '';
      if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
          uri.userInfo.isNotEmpty || text.isEmpty) {
        continue;
      }
      hits.add({
        'url': uri.toString(),
        'title': (item['title'] ?? uri.host).toString().split('\n').first,
        'snippet': text.length > 700 ? text.substring(0, 700) : text,
      });
    }
    return hits;
  }
}
