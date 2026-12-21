import 'package:character_chat_app/models/user_profile.dart';
import 'package:character_chat_app/screens/app_settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('settings shows the installed package version at the top', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    const channel = MethodChannel('linjian/app');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'installedVersion');
      return '1.2.3（构建号 456）';
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      MaterialApp(
        home: AppSettingsScreen(
          reasoningExpanded: false,
          contextTokenBudget: 32000,
          autoMemoryEnabled: true,
          userProfile: const UserProfile(),
          onSave: (expanded, budget, memory, profile) async {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text('林间 · 当前版本 1.2.3（构建号 456）');
    expect(label, findsOneWidget);
    expect(tester.getTopLeft(label).dy, lessThan(tester.getTopLeft(find.text('显示')).dy));
  });
}
