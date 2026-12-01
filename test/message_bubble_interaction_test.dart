import 'package:character_chat_app/models/chat_message.dart';
import 'package:character_chat_app/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reply = ChatMessage(
    id: 'reply',
    author: MessageAuthor.character,
    text: '你好',
    sentAt: DateTime.utc(2026),
  );

  Widget view({
    ChatMessage? message,
    bool pending = false,
    bool learned = false,
    VoidCallback? onDelete,
    bool withRetry = false,
  }) => MaterialApp(
    home: Scaffold(
      body: MessageBubble(
        message: message ?? reply,
        characterName: '阿野',
        showActions: true,
        onEdit: () {},
        onDelete: onDelete,
        onLearnStyle: () {},
        retryModels: withRetry
            ? const [
                RetryModelOption(
                  providerId: 'test',
                  providerName: 'Test',
                  modelId: 'model',
                ),
              ]
            : const [],
        onRetryWithModel: withRetry ? (_) {} : null,
        styleExtractionPending: pending,
        styleExtractionLearned: learned,
      ),
    ),
  );

  testWidgets('edit aligns with the reply body below reasoning', (tester) async {
    final withReasoning = reply.copyWith(reasoning: '先梳理上下文。');
    await tester.pumpWidget(view(message: withReasoning, pending: true));

    final editTop = tester.getTopLeft(find.byTooltip('编辑')).dy;
    final replyTop = tester.getTopLeft(find.byType(MarkdownBody)).dy;
    final reasoningBottom = tester.getBottomLeft(find.byType(ExpansionTile)).dy;
    expect(editTop, closeTo(replyTop, 0.1));
    expect(editTop, greaterThan(reasoningBottom));

    final pendingButton = find.byTooltip('正在提炼回应偏好');
    expect(pendingButton, findsOneWidget);
    expect(
      find.descendant(
        of: pendingButton,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    final pendingBackground = tester.widget<Container>(
      find.descendant(of: pendingButton, matching: find.byType(Container)),
    );
    expect((pendingBackground.decoration as BoxDecoration).color, isNotNull);

    await tester.pumpWidget(view(learned: true));
    expect(find.byTooltip('已提炼回应偏好'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a visible message can request deletion', (tester) async {
    var deleted = false;
    await tester.pumpWidget(view(onDelete: () => deleted = true));

    final deleteButton = find.byTooltip('删除消息');
    expect(deleteButton, findsOneWidget);
    await tester.tap(deleteButton);

    expect(deleted, isTrue);
  });

  testWidgets('assistant actions stay on one row with regenerate first', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(240, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final withVariants = reply
        .addVariant(
          ReplyVariant(
            id: 'variant-2',
            text: '第二版',
            generatedAt: DateTime.utc(2026, 1, 1, 0, 1),
          ),
        )
        .addVariant(
          ReplyVariant(
            id: 'variant-3',
            text: '第三版',
            generatedAt: DateTime.utc(2026, 1, 1, 0, 2),
          ),
        );
    await tester.pumpWidget(
      view(message: withVariants, withRetry: true, onDelete: () {}),
    );

    final editY = tester.getTopLeft(find.byTooltip('编辑')).dy;
    final retry = tester.getTopLeft(find.byTooltip('选择模型重新生成'));
    final previous = tester.getTopLeft(find.byTooltip('上一版'));
    final copyX = tester.getTopLeft(find.byTooltip('复制')).dx;
    final retryCenterY = tester
        .getCenter(find.byTooltip('选择模型重新生成'))
        .dy;
    final actionCenterY = [
      tester.getCenter(find.byTooltip('上一版')).dy,
      tester.getCenter(find.byTooltip('复制')).dy,
      tester.getCenter(find.byTooltip('收藏')).dy,
      tester.getCenter(find.byTooltip('学习这条回复风格')).dy,
      tester.getCenter(find.byTooltip('删除消息')).dy,
    ];

    expect(editY, lessThan(retry.dy));
    expect(retry.dx, lessThan(previous.dx));
    expect(retry.dx, lessThan(copyX));
    for (final y in actionCenterY) {
      expect(y, closeTo(retryCenterY, 0.1));
    }
  });
}
