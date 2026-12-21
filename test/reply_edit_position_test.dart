import 'package:character_chat_app/models/chat_message.dart';
import 'package:character_chat_app/widgets/message_bubble.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final compact in [true, false]) {
    for (final expanded in [true, false]) {
      testWidgets('edit stays left of first line compact=$compact expanded=$expanded', (tester) async {
        var edits = 0;
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: MessageBubble(
                message: ChatMessage(
                  id: 'm1',
                  author: MessageAuthor.character,
                  text: '第一行',
                  reasoning: '想法',
                  sentAt: DateTime(2026),
                ),
                characterName: '林',
                compact: compact,
                reasoningInitiallyExpanded: expanded,
                showActions: true,
                onEdit: () => edits++,
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final edit = find.byIcon(Icons.edit_outlined);
        expect(edit, findsOneWidget);
        final body = find.text('第一行', findRichText: true);
        final icon = tester.getCenter(edit);
        expect(icon.dx, lessThan(tester.getTopLeft(body).dx));
        expect(icon.dy, greaterThan(tester.getBottomLeft(find.byType(ExpansionTile)).dy));
        expect((icon.dy - tester.getCenter(body).dy).abs(), lessThan(9));
        expect(icon.dy, lessThan(tester.getCenter(find.byIcon(Icons.copy_rounded)).dy));
        await tester.tap(edit);
        await tester.pump();
        expect(edits, 1);
      });
    }
  }
}
