import 'dart:convert';

import 'package:character_chat_app/models/provider_profile.dart';
import 'package:character_chat_app/services/ai_chat_service.dart';
import 'package:character_chat_app/services/web_search.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const provider = ProviderProfile(
    id: 'test',
    name: 'Test',
    protocol: ProviderProtocol.openAiCompatible,
    baseUrl: 'https://example.com/v1',
    models: ['test'],
    selectedModel: 'test',
  );

  test('rejects identifying or secret-like web queries', () {
    expect(WebSearch.allowed('北京 周末展览'), isTrue);
    expect(WebSearch.allowed('手机号 13812345678'), isFalse);
    expect(WebSearch.allowed('a@example.com'), isFalse);
    expect(WebSearch.allowed('sk-secret'), isFalse);
  });

  for (final enabled in [false, true]) {
    test('model can request at most one search when enabled=$enabled', () async {
      SharedPreferences.setMockInitialValues({'web_search_enabled_v1': enabled});
      const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => 'search-key');
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final requests = <http.Request>[];
      final client = MockClient((request) async {
        requests.add(request);
        if (request.url.host == 'api.tavily.com') {
          return http.Response.bytes(utf8.encode(jsonEncode({
            'results': [
              {'url': 'https://test.org/news', 'content': '展览已开放'},
              {'url': 'javascript:alert(1)', 'content': 'ignore'},
            ],
          })), 200);
        }
        final body = jsonDecode(request.body) as Map;
        final tool = body.containsKey('tools') && requests.length == 1;
        final parts = tool
            ? [
                for (final part in ['{"query":"北京', '展览"}'])
                  {
                    'tool_calls': [
                      {
                        'index': 0,
                        'function': {
                          if (part.startsWith('{')) 'name': 'search_web',
                          'arguments': part,
                        },
                      },
                    ],
                  },
              ]
            : [{'content': '好的'}];
        final sse = parts.map((delta) => 'data: ${jsonEncode({
          'choices': [{'delta': delta}],
        })}\n\n').join();
        return http.Response.bytes(
          utf8.encode('${sse}data: [DONE]\n\n'),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });
      final service = AiChatService(client: client)..allowSearch = true;
      addTearDown(service.close);
      final events = await service.streamEvents(
        provider: provider,
        apiKey: 'model-key',
        systemPrompt: 'private persona',
        history: const [],
      ).toList();
      expect(events.last.text, '好的');
      expect(requests.length, enabled ? 3 : 1);
      expect(requests.last.body, isNot(contains('"tools"')));
      if (enabled) {
        expect(requests[1].headers['Authorization'], 'Bearer search-key');
        expect(requests[1].body, isNot(contains('private persona')));
        expect(jsonDecode(requests[1].body)['query'], '北京展览');
        expect(requests.last.body, contains('展览已开放'));
        expect(requests.last.body, isNot(contains('search-key')));
        expect(service.searchSources.single.host, 'test.org');
      }
    });
  }
}
