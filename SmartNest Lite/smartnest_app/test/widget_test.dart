import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartnest_app/api.dart';
import 'package:smartnest_app/main.dart';

void main() {
  testWidgets('sign in, see temperature, turn the fan on, open statistics', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final sent = <Map<String, dynamic>>[];
    final now = DateTime.now().millisecondsSinceEpoch;
    final client = MockClient((r) async {
      Object? body = {};
      if (r.url.path.contains('signInWithPassword')) {
        body = {'idToken': 't', 'refreshToken': 'r', 'expiresIn': '3600'};
      } else if (r.method == 'PATCH') {
        sent.add(jsonDecode(r.body) as Map<String, dynamic>);
      } else if (r.url.path.endsWith('/state.json')) {
        body = {
          'temp': 24.9, 'motion': 1, 'light': 1, 'fan': 0, 'alarm': 0, 'lightMode': 'A',
          'fanMode': 'A', 'fanTemp': 30.0, 'fireTemp': 50.0, 'ts': now,
        };
      } else if (r.url.path.endsWith('/daily.json')) {
        body = {
          dayKey(DateTime.now()): {
            'sum': 50, 'count': 2, 'min': 24, 'max': 26.5,
            'lightCount': 3, 'fanCount': 1, 'alarmCount': 0, 'motionCount': 4,
          }
        };
      }
      return http.Response(jsonEncode(body), 200);
    });

    await tester.pumpWidget(SmartNestApp(api: Api(client: client)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'a@b.c');
    await tester.enterText(find.byType(TextField).last, 'x');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('24.9 °C'), findsOneWidget);

    final fan = find.byKey(const ValueKey('fanMode'));
    await tester.ensureVisible(fan);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: fan, matching: find.text('On')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(sent.single['settings/fanMode'], '1');

    await tester.tap(find.text('Statistics'));
    await tester.pumpAndSettle();
    expect(find.text('25.0 °C'), findsWidgets);
    expect(find.text('3 times'), findsWidgets);

    await tester.pumpWidget(const SizedBox()); // stops the refresh timer
  });
}
