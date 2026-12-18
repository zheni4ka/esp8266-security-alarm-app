import 'dart:convert';

import 'package:alarm_app/api.dart';
import 'package:alarm_app/notifications.dart';
import 'package:alarm_app/screens/home_screen.dart';
import 'package:alarm_app/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeBoard {
  String state = 'DISARMED';
  int exitDelay = 20, entryDelay = 15;
  final List<String> calls = [];

  static const names = {
    'DISARMED': 'Знято з охорони',
    'ARMING': 'Постановка (затримка на вихід)',
    'ALARM': 'ТРИВОГА',
  };

  http.Client client() => MockClient((req) async {
    calls.add('${req.method} ${req.url.path}');
    if (req.url.queryParameters['key'] != '1234') {
      return http.Response('{"error":"bad key"}', 401);
    }
    if (req.url.path == '/api/arm' && state == 'DISARMED') state = 'ARMING';
    if (req.url.path == '/api/disarm') state = 'DISARMED';
    if (req.url.path == '/api/panic') state = 'ALARM';
    if (req.url.path == '/api/config') {
      final q = req.url.queryParameters;
      final ex = int.parse(q['exit']!), en = int.parse(q['entry']!);
      if (ex < 5 || ex > 120 || en < 5 || en > 120) {
        return http.Response('{"error":"range"}', 400);
      }
      exitDelay = ex;
      entryDelay = en;
    }
    final body = jsonEncode({
      'state': state,
      'stateText': names[state],
      'reason': state == 'ALARM' ? 'тривожна кнопка в застосунку' : '',
      'secondsLeft': state == 'ARMING' ? 20 : 0,
      'distance': 182,
      'baseline': -1,
      'rssi': -58,
      'uptime': 3725,
      'exitDelay': exitDelay,
      'entryDelay': entryDelay,
      'events': [
        {'time': '16.12 12:00:00', 'msg': 'Сигналізацію ввімкнено'},
      ],
    });
    return http.Response.bytes(
      utf8.encode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  });
}

class FakeNotifier implements AlarmNotifier {
  final shown = <String>[];
  @override
  Future<void> init() async {}
  @override
  Future<void> showAlarm(String reason) async => shown.add('alarm: $reason');
  @override
  Future<void> showEntryDelay(int secondsLeft) async =>
      shown.add('entry: $secondsLeft');
  @override
  Future<void> clear() async => shown.add('clear');
}

Widget app(FakeBoard board, {String key = '1234', AlarmNotifier? notifier}) =>
    MaterialApp(
      home: HomeScreen(
        settings: Settings('192.168.0.105', key),
        notifier: notifier ?? FakeNotifier(),
        apiFactory: (s) =>
            AlarmApi(host: s.host, apiKey: s.apiKey, client: board.client()),
      ),
    );

void main() {
  testWidgets('показує стан і ставить на охорону', (tester) async {
    final board = FakeBoard();
    await tester.pumpWidget(app(board));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Знято з охорони'), findsOneWidget);
    expect(find.text('Сигналізацію ввімкнено'), findsOneWidget);
    expect(find.text('Відстань: 182 см'), findsOneWidget);

    await tester.tap(find.text('Поставити на охорону'));
    await tester.pump(const Duration(milliseconds: 100));

    expect(board.calls, contains('POST /api/arm'));
    expect(find.text('Постановка (затримка на вихід)'), findsOneWidget);
    expect(find.text('На охорону через 20 с'), findsOneWidget);
    expect(find.text('Зняти з охорони'), findsOneWidget);

    await tester.tap(find.text('Зняти з охорони'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Знято з охорони'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('тривожна кнопка питає підтвердження', (tester) async {
    final board = FakeBoard();
    final notifier = FakeNotifier();
    await tester.pumpWidget(app(board, notifier: notifier));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.text('Тривожна кнопка'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Увімкнути тривогу?'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Тривога'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(board.calls, contains('POST /api/panic'));
    expect(find.text('ТРИВОГА'), findsOneWidget);
    expect(find.text('Причина: тривожна кнопка в застосунку'), findsOneWidget);
    expect(notifier.shown, [
      'alarm: тривожна кнопка в застосунку',
    ]);

    await tester.pump(const Duration(seconds: 3));
    expect(notifier.shown.length, 1);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('затримки показуються і зберігаються на платі', (tester) async {
    final board = FakeBoard();
    await tester.pumpWidget(app(board));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Вихід 20 с · вхід 15 с'), findsOneWidget);

    await tester.tap(find.byTooltip('Затримки'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('На вхід: 15 с'), findsOneWidget);
    expect(find.text('На вихід: 20 с'), findsOneWidget);

    final slider = find.byType(Slider).first;
    await tester.drag(slider, const Offset(1000, 0));
    await tester.pump();
    expect(find.text('На вхід: 120 с'), findsOneWidget);

    await tester.tap(find.text('Зберегти'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(board.calls, contains('POST /api/config'));
    expect(board.entryDelay, 120);
    expect(board.exitDelay, 20);
    expect(find.text('Вихід 20 с · вхід 120 с'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('невірний ключ показує помилку', (tester) async {
    await tester.pumpWidget(app(FakeBoard(), key: '0000'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Невірний ключ доступу.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
