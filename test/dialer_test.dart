import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:vani/main.dart';

class _PhoneLauncher extends UrlLauncherPlatform {
  String? lastUrl;
  @override
  Null get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    lastUrl = url;
    return true;
  }
}

Future<void> _openOnPhone(WidgetTester tester) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(const VaniApp());
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  testWidgets('Keypad enters, removes, and clears digits', (tester) async {
    await _openOnPhone(tester);

    String number() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    await tester.longPress(find.text('0'));
    await tester.tap(find.text('4'));
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(number(), '+42');

    await tester.tap(find.byTooltip('Delete digit'));
    await tester.pumpAndSettle();
    expect(number(), '+4');

    await tester.longPress(find.byIcon(Icons.backspace_outlined));
    await tester.pumpAndSettle();
    expect(number(), '');
  });

  testWidgets('Recents starts empty and keeps the current number on return', (
    tester,
  ) async {
    await _openOnPhone(tester);

    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recents'));
    await tester.pumpAndSettle();
    expect(find.text('No recent numbers'), findsOneWidget);

    await tester.tap(find.text('Keypad'));
    await tester.pumpAndSettle();
    final keypad = tester.widget<TextField>(find.byType(TextField));
    expect(keypad.controller!.text, '2');
  });

  testWidgets('Call opens a normalized number and saves it for redial', (
    tester,
  ) async {
    final original = UrlLauncherPlatform.instance;
    final phone = _PhoneLauncher();
    UrlLauncherPlatform.instance = phone;
    addTearDown(() => UrlLauncherPlatform.instance = original);
    await _openOnPhone(tester);

    await tester.enterText(find.byType(TextField), '+1 (202) 555-0100');
    await tester.pump();
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
    expect(phone.lastUrl, 'tel:+12025550100');

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const VaniApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+12025550100'));
    await tester.pumpAndSettle();
    final keypad = tester.widget<TextField>(find.byType(TextField));
    expect(keypad.controller!.text, '+12025550100');
  });
}
