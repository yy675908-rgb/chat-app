import 'dart:async';
import 'dart:convert';

import 'package:character_chat_app/models/character_profile.dart';
import 'package:character_chat_app/models/chat_message.dart';
import 'package:character_chat_app/models/conversation.dart';
import 'package:character_chat_app/models/provider_profile.dart';
import 'package:character_chat_app/models/world_book_entry.dart';
import 'package:character_chat_app/screens/chat_screen.dart';
import 'package:character_chat_app/services/ai_chat_service.dart';
import 'package:character_chat_app/services/chat_store.dart';
import 'package:character_chat_app/services/chat_auxiliary_ai_service.dart';
import 'package:character_chat_app/services/location_context_service.dart';
import 'package:character_chat_app/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const provider = ProviderProfile(
    id: 'test',
    name: 'Test',
    protocol: ProviderProtocol.openAiCompatible,
    baseUrl: 'https://example.com/v1',
    models: ['model'],
    selectedModel: 'model',
  );

  setUp(() {
    final character = CharacterProfile.lin(DateTime.utc(2026))
        .copyWith(greeting: '你好');
    SharedPreferences.setMockInitialValues({
      'character_profiles_v2': jsonEncode([character.toJson()]),
      'selected_character_v2': character.id,
      'providers_v2': jsonEncode([provider.toJson()]),
      'selected_provider_v2': provider.id,
      'auto_memory_enabled_v1': false,
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => call.method == 'read' ? 'test-key' : null,
        );
  });

  Future<void> openChat(
    WidgetTester tester,
    List<_ControlledReply> services, {
    AiChatService Function()? replyServiceFactory,
    ChatAuxiliaryAiService auxiliary = const ChatAuxiliaryAiService(),
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          auxiliaryAiService: auxiliary,
          replyServiceFactory: replyServiceFactory ??
              () {
                final service = _ControlledReply();
                services.add(service);
                return service;
              },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  }

  Future<void> send(WidgetTester tester, String text) async {
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
    await tester.tap(find.byTooltip('发送'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
  }

  testWidgets('suggestions wait for review and respect edits', (tester) async {
    final store = ChatStore();
    await store.saveAutoMemoryEnabled(true);
    final services = <_ControlledReply>[];
    await openChat(tester, services, auxiliary: const _LearningReply());
    await send(tester, '记住，我不吃辣');
    services.first.finish('好');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(await store.loadMemories(characterId: 'character-lin'), isEmpty);
    await tester.tap(find.textContaining('记忆待确认'));
    await tester.pumpAndSettle();
    expect(find.text('你的原话'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '用户平时不吃辣');
    await tester.tap(find.text('确认保存'));
    await tester.pumpAndSettle();
    expect(await store.loadMemories(characterId: 'character-lin'), ['用户平时不吃辣']);
    expect(find.textContaining('记忆待确认'), findsNothing);
  });

  testWidgets('swiping right inside the chat opens conversations', (tester) async {
    await openChat(tester, <_ControlledReply>[]);
    final scaffold = tester.state<ScaffoldState>(find.byType(Scaffold));
    expect(scaffold.isDrawerOpen, isFalse);

    await tester.dragFrom(const Offset(28, 320), const Offset(220, 0));
    await tester.pumpAndSettle();
    expect(scaffold.isDrawerOpen, isFalse);

    // Start beyond Android's system Back gesture area.
    await tester.dragFrom(const Offset(120, 320), const Offset(220, 0));
    await tester.pumpAndSettle();
    expect(scaffold.isDrawerOpen, isTrue);
  });

  testWidgets('a preparation failure clears the blank reply and can retry', (
    tester,
  ) async {
    final services = <_ControlledReply>[];
    var starts = 0;
    await openChat(
      tester,
      services,
      replyServiceFactory: () {
        starts++;
        if (starts == 1) throw StateError('preparation failed');
        final service = _ControlledReply();
        services.add(service);
        return service;
      },
    );
    await send(tester, '还在吗');
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byTooltip('停止当前回复'), findsNothing);
    expect(find.text('重试'), findsOneWidget);
    expect(find.textContaining('回复未能开始'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(services, hasLength(1));
    expect(
      services.first.history.map((message) => message.text),
      contains('还在吗'),
    );
    services.first.finish('我在');
    await tester.pumpAndSettle();
    expect(find.text('我在'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a saved fact reaches the model without keyword overlap', (
    tester,
  ) async {
    const memory = '你有用户家的钥匙，不需要敲门，也不需要用户开门，直接进';
    const anotherMemory = '我们约好明年一起看海';
    final store = ChatStore();
    final characters = await store.loadCharacters();
    expect(
      await store.saveMemories(
        [memory, anotherMemory],
        characterId: characters.first.id,
      ),
      isTrue,
    );

    final services = <_ControlledReply>[];
    await openChat(tester, services);
    await send(tester, '今天怎么样？');
    expect(services, hasLength(1));
    expect(services.first.systemPrompt, contains(memory));
    expect(services.first.systemPrompt, contains(anotherMemory));
    expect(services.first.systemPrompt, contains('情境相关时据此行动'));
    expect(services.first.systemPrompt, contains('不得按惯常情节要求用户做那个动作'));
    expect(services.first.systemPrompt, contains('都用“你”指代正在聊天的用户'));
    services.first.finish('我自己开门进来了');
    await tester.pumpAndSettle();
  });

  testWidgets('a newly selected character uses its own identity and memory', (
    tester,
  ) async {
    final now = DateTime.utc(2026);
    final lin = CharacterProfile.lin(now);
    final other = CharacterProfile.newCharacter(now).copyWith(
      name: '阿野',
      greeting: '来了',
      systemPrompt: '喜欢慢慢说话。',
    );
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'character_profiles_v2',
      jsonEncode([lin.toJson(), other.toJson()]),
    );
    await preferences.setString('selected_character_v2', other.id);
    await preferences.setStringList(
      'relationship_memories_v1_${other.id}',
      ['约好周六看展'],
    );
    await preferences.setStringList(
      'relationship_memories_v1_${lin.id}',
      ['林自己的记忆'],
    );
    final services = <_ControlledReply>[];
    await openChat(tester, services);
    await send(tester, '继续说');
    expect(services.single.systemPrompt, contains('当前角色的名字是“阿野”'));
    expect(services.single.systemPrompt, contains('约好周六看展'));
    expect(services.single.systemPrompt, isNot(contains('林自己的记忆')));
    services.single.finish('周六见');
    await tester.pumpAndSettle();
  });

  testWidgets('deleting one message keeps saved memory and response preference', (
    tester,
  ) async {
    final store = ChatStore();
    final conversation =
        (await store.loadConversations(characterId: 'character-lin')).first;
    final now = DateTime.utc(2026, 11, 30, 12);
    await store.saveMessages(conversation.id, [
      ChatMessage(
        id: 'greeting',
        author: MessageAuthor.character,
        text: '你好',
        sentAt: now,
        speakerCharacterId: 'character-lin',
      ),
      ChatMessage(
        id: 'delete-target',
        author: MessageAuthor.user,
        text: '请删掉这条',
        sentAt: now.add(const Duration(minutes: 1)),
      ),
      ChatMessage(
        id: 'kept-reply',
        author: MessageAuthor.character,
        text: '这条保留',
        sentAt: now.add(const Duration(minutes: 2)),
        speakerCharacterId: 'character-lin',
      ),
    ]);
    await store.addMemory(
      '已经提炼的共同记忆',
      characterId: 'character-lin',
      sourceConversationId: conversation.id,
    );
    await store.addStylePreference(
      '回答保持简洁',
      sourceConversationId: conversation.id,
      sourceCharacterId: 'character-lin',
    );

    await openChat(tester, <_ControlledReply>[]);
    final target = find.byKey(const ValueKey('chat-message-delete-target'));
    await tester.ensureVisible(target);
    final deleteButton = find.descendant(
      of: target,
      matching: find.byTooltip('删除消息'),
    );
    expect(deleteButton, findsOneWidget);
    await tester.tap(deleteButton);
    await tester.pumpAndSettle();
    expect(find.text('删除这条消息？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('请删掉这条'), findsNothing);
    expect(find.text('这条保留'), findsOneWidget);
    expect(
      (await store.loadMessages(conversation.id)).map((message) => message.id),
      isNot(contains('delete-target')),
    );
    expect(await store.loadMemories(characterId: 'character-lin'), [
      '已经提炼的共同记忆',
    ]);
    expect(
      await store.loadStylePreferences(characterId: 'character-lin'),
      ['回答保持简洁'],
    );
  });

  testWidgets('long press selects conversations for batch deletion', (
    tester,
  ) async {
    final store = ChatStore();
    final now = DateTime.utc(2026, 11, 30, 13);
    final conversations = [
      Conversation(
        id: 'conversation-delete-a',
        characterId: 'character-lin',
        title: '第一段对话',
        createdAt: now,
        updatedAt: now,
      ),
      Conversation(
        id: 'conversation-delete-b',
        characterId: 'character-lin',
        title: '第二段对话',
        createdAt: now.subtract(const Duration(minutes: 1)),
        updatedAt: now.subtract(const Duration(minutes: 1)),
      ),
      Conversation(
        id: 'conversation-keep',
        characterId: 'character-lin',
        title: '保留的对话',
        createdAt: now.subtract(const Duration(minutes: 2)),
        updatedAt: now.subtract(const Duration(minutes: 2)),
      ),
    ];
    await store.saveConversations(
      conversations,
      characterId: 'character-lin',
    );
    await store.addMemory(
      '批量删除后仍保留的记忆',
      characterId: 'character-lin',
      sourceConversationId: conversations.first.id,
    );
    await store.addStylePreference(
      '批量删除后仍保留的偏好',
      sourceConversationId: conversations.first.id,
      sourceCharacterId: 'character-lin',
    );

    await openChat(tester, <_ControlledReply>[]);
    await tester.tap(find.byTooltip('会话'));
    await tester.pumpAndSettle();
    expect(find.text('最近对话'), findsOneWidget);

    await tester.longPress(find.text('第一段对话'));
    await tester.pumpAndSettle();
    expect(find.text('已选择 1 个'), findsOneWidget);
    expect(find.byTooltip('多选聊天记录'), findsNothing);

    await tester.tap(find.text('第二段对话'));
    await tester.pump();
    expect(find.text('已选择 2 个'), findsOneWidget);

    await tester.tap(find.byTooltip('删除选中对话'));
    await tester.pumpAndSettle();
    expect(find.text('删除选中的 2 个对话？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('第一段对话'), findsNothing);
    expect(find.text('第二段对话'), findsNothing);
    expect(find.text('保留的对话'), findsOneWidget);
    expect(
      (await store.loadConversations(characterId: 'character-lin'))
          .map((item) => item.id),
      ['conversation-keep'],
    );
    expect(await store.loadMemories(characterId: 'character-lin'), [
      '批量删除后仍保留的记忆',
    ]);
    expect(
      await store.loadStylePreferences(characterId: 'character-lin'),
      ['批量删除后仍保留的偏好'],
    );
  });

  testWidgets('retry uses the requested model prompt', (tester) async {
    final preferences = await SharedPreferences.getInstance();
    final multiModel = provider.copyWith(
      models: ['model', 'other'],
      modelSystemPrompts: {'model': '原模型规则', 'other': '目标模型规则'},
    );
    await preferences.setString('providers_v2', jsonEncode([multiModel.toJson()]));
    final services = <_ControlledReply>[];
    await openChat(tester, services);
    await send(tester, '在吗');
    expect(services.single.systemPrompt, contains('原模型规则'));
    services.single.finish('在');
    await tester.pumpAndSettle();
    final retryButton = find.byTooltip('选择模型重新生成').last;
    await tester.ensureVisible(retryButton);
    await tester.tap(retryButton);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(PopupMenuItem<RetryModelOption>),
        matching: find.text('other'),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(services, hasLength(2));
    expect(services.last.systemPrompt, contains('目标模型规则'));
    expect(services.last.systemPrompt, isNot(contains('原模型规则')));
    services.last.finish('还在');
    await tester.pumpAndSettle();
  });

  testWidgets('world-book match uses four real messages before the blank reply', (
    tester,
  ) async {
    final store = ChatStore();
    final conversation =
        (await store.loadConversations(characterId: 'character-lin')).first;
    final now = DateTime.utc(2026, 10, 18);
    await store.saveWorldBooks(const [
      WorldBookEntry(
        id: 'sea',
        title: '海边',
        keywords: ['海边'],
        content: '周日再去海边',
      ),
    ]);
    await store.saveMessages(conversation.id, [
      ChatMessage(id: 'greeting', author: MessageAuthor.character, text: '你好', sentAt: now),
      ChatMessage(id: 'sea', author: MessageAuthor.user, text: '海边', sentAt: now),
      ChatMessage(id: 'answer', author: MessageAuthor.character, text: '记得', sentAt: now),
      ChatMessage(id: 'next', author: MessageAuthor.user, text: '好', sentAt: now),
    ]);
    final services = <_ControlledReply>[];
    await openChat(tester, services);
    await send(tester, '继续');
    expect(services, hasLength(1));
    expect(services.first.systemPrompt, contains('周日再去海边'));
    services.first.finish('周日见');
    await tester.pumpAndSettle();
  });

  testWidgets(
    'character refreshes location after the settings preview',
    (tester) async {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool('location_context_enabled_v1', true);
      var locationCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('linjian/location'),
            (call) async {
              if (call.method == 'currentPlace') {
                locationCalls++;
                return locationCalls == 1 ? '北京市 朝阳区' : '北京市 海淀区';
              }
              return true;
            },
          );
      addTearDown(() async {
        await const LocationContextService().setEnabled(false);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel('linjian/location'), null);
      });
      const location = LocationContextService();
      expect(await location.currentPlace(), '北京市 朝阳区');

      final services = <_ControlledReply>[];
      await openChat(tester, services);
      await send(tester, '你知道我在哪吗？');
      expect(services, hasLength(1));
      expect(services.first.systemPrompt, contains('本次回复前获取'));
      expect(services.first.systemPrompt, contains('北京市 海淀区'));
      expect(location.lastSharedPlace, '北京市 海淀区');
      expect(locationCalls, 2);
      services.first.finish('你在海淀区');
      await tester.pumpAndSettle();
    },
  );

  testWidgets('failed fresh fix does not share the previous location', (
    tester,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('location_context_enabled_v1', true);
    var locationCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('linjian/location'), (
          call,
        ) async {
          if (call.method == 'currentPlace') {
            locationCalls++;
            return locationCalls == 1 ? '北京市 朝阳区' : null;
          }
          return true;
        });
    addTearDown(() async {
      await const LocationContextService().setEnabled(false);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('linjian/location'), null);
    });
    const location = LocationContextService();
    expect(await location.currentPlace(), '北京市 朝阳区');

    final services = <_ControlledReply>[];
    await openChat(tester, services);
    await send(tester, '你知道我现在在哪吗？');
    expect(services, hasLength(1));
    expect(services.first.systemPrompt, contains('本次回复前未能取得'));
    expect(services.first.systemPrompt, isNot(contains('北京市 朝阳区')));
    expect(location.lastSharedPlace, isNull);
    expect(locationCalls, 2);
    services.first.finish('本次没有取得定位');
    await tester.pumpAndSettle();
  });

  testWidgets(
    'streamed text leaves header and composer mounted without rebuilding them',
    (tester) async {
      final services = <_ControlledReply>[];
      await openChat(tester, services);
      await send(tester, '测试逐字回复');
      await tester.pump(const Duration(milliseconds: 180));
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final field = tester.widget<TextField>(find.byType(TextField));
      services.first.fragment('回复第一段');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 40));
      expect(
        identical(tester.widget<AppBar>(find.byType(AppBar)), appBar),
        isTrue,
      );
      expect(
        identical(tester.widget<TextField>(find.byType(TextField)), field),
        isTrue,
      );
      expect(find.text('回复第一段'), findsOneWidget);
      services.first.finish('继续');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sending during generation is retained and receives the next reply',
    (tester) async {
      final services = <_ControlledReply>[];
      await openChat(tester, services);
      await send(tester, '第一句话');
      expect(services.length, 1);
      await send(tester, '第二句话');
      expect(services.length, 1);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );

      services.first.finish('第一条回复');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(services.length, 2);
      expect(services.last.history.map((m) => m.text), contains('第二句话'));
      expect(services.last.history.map((m) => m.text), contains('第一条回复'));
      services.last.finish('第二条回复');
      await tester.pumpAndSettle();
      expect(find.byTooltip('停止当前回复'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'stop cancels queued generation and a later send starts normally',
    (tester) async {
      final services = <_ControlledReply>[];
      await openChat(tester, services);
      await send(tester, '先说一句');
      await send(tester, '追加一句');
      services.first.fragment('刚刚收到的正文');
      await tester.pump();
      await tester.tap(find.byTooltip('停止当前回复'));
      await tester.pumpAndSettle();
      expect(services.length, 1);
      expect(find.byTooltip('停止当前回复'), findsNothing);
      expect(find.text('刚刚收到的正文'), findsOneWidget);
      await send(tester, '重新开始');
      expect(services.length, 2);
      services.last.finish('重新收到');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'messages sent during a cancelled retry remain in the conversation',
    (tester) async {
      final services = <_ControlledReply>[];
      await openChat(tester, services);
      await send(tester, '原消息');
      services.first.finish('原回复');
      await tester.pumpAndSettle();
      final retryButton = find.byTooltip('选择模型重新生成').last;
      await tester.ensureVisible(retryButton);
      await tester.tap(retryButton);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(PopupMenuItem<RetryModelOption>),
          matching: find.text('model'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(services.length, 2);
      await send(tester, '重试时追加');
      expect(services.length, 2);
      await tester.tap(find.byTooltip('停止当前回复'));
      await tester.pumpAndSettle();
      await send(tester, '取消后继续');
      expect(services.length, 3);
      expect(services.last.history.map((m) => m.text), contains('重试时追加'));
      expect(services.last.history.map((m) => m.text), contains('原回复'));
      services.last.finish('收到追加');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'top character controls edit and switch while keyboard keeps composer visible',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      await openChat(tester, <_ControlledReply>[]);
      await tester.tap(find.byKey(const ValueKey('chat-character-switch')));
      await tester.pumpAndSettle();
      expect(find.text('切换角色'), findsOneWidget);
      expect(find.text('添加新角色'), findsOneWidget);
      Navigator.of(tester.element(find.text('切换角色'))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('chat-character-edit')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('角色设定'),
        ),
        findsOneWidget,
      );
      Navigator.of(tester.element(find.byType(AppBar))).pop();
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomRight(find.byType(TextField)).dy,
        lessThanOrEqualTo(480),
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _ControlledReply extends AiChatService {
  final _events = StreamController<AiStreamEvent>();
  List<ChatMessage> history = const [];
  String systemPrompt = '';

  @override
  Stream<AiStreamEvent> streamEvents({
    required ProviderProfile provider,
    required String apiKey,
    required String systemPrompt,
    required List<ChatMessage> history,
    double temperature = 0.85,
    int contextTokenBudget = 0,
    bool recoverPartialContent = true,
  }) {
    this.history = history;
    this.systemPrompt = systemPrompt;
    return _events.stream;
  }

  void finish(String text) {
    _events.add(
      AiStreamEvent(kind: AiStreamEventKind.content, text: '$text\n[[心绪:平静]]'),
    );
    unawaited(_events.close());
  }

  void fragment(String text) {
    _events.add(AiStreamEvent(kind: AiStreamEventKind.content, text: text));
  }

  @override
  void close() {
    unawaited(_events.close());
    super.close();
  }
}

class _LearningReply extends ChatAuxiliaryAiService {
  const _LearningReply();

  @override
  Future<String> suggestRelationshipMemory({
    required ProviderProfile provider,
    required String apiKey,
    required String existingText,
    required String transcript,
  }) async {
    final rows = jsonDecode(transcript) as List;
    final row = rows.firstWhere((m) => m['focus'] == true);
    return jsonEncode({
      'kind': 'memory',
      'id': row['id'],
      'quote': '我不吃辣',
      'text': '用户不吃辣',
    });
  }
}
