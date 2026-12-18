import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

abstract class AlarmNotifier {
  Future<void> init();

  Future<void> showAlarm(String reason);

  Future<void> showEntryDelay(int secondsLeft);

  Future<void> clear();
}

class LocalAlarmNotifier implements AlarmNotifier {
  static const _alarmId = 1;
  static const _entryId = 2;

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Future<void>? _initFuture;

  static const _alarmDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'alarm',
      'Тривога',
      channelDescription: 'Спрацювання охоронної сигналізації',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      ticker: 'ТРИВОГА',
      playSound: true,
      enableVibration: true,
    ),
  );

  static const _entryDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'entry',
      'Затримка на вхід',
      channelDescription: 'Виявлено проникнення, час зняти охорону',
      importance: Importance.high,
      priority: Priority.high,
    ),
  );

  @override
  Future<void> init() => _initFuture ??= _doInit();

  Future<void> _doInit() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('Сповіщення недоступні: $e');
    }
  }

  Future<void> _safe(Future<void> Function() action) async {
    await init();
    if (!_ready) return;
    try {
      await action();
    } catch (e) {
      debugPrint('Помилка сповіщення: $e');
    }
  }

  @override
  Future<void> showAlarm(String reason) => _safe(() async {
    await _plugin.cancel(id: _entryId);
    await _plugin.show(
      id: _alarmId,
      title: '🚨 ТРИВОГА',
      body: reason.isEmpty ? 'Спрацювала сигналізація' : reason,
      notificationDetails: _alarmDetails,
    );
  });

  @override
  Future<void> showEntryDelay(int secondsLeft) => _safe(
    () => _plugin.show(
      id: _entryId,
      title: '👣 Виявлено проникнення',
      body: 'Затримка на вхід: $secondsLeft с',
      notificationDetails: _entryDetails,
    ),
  );

  @override
  Future<void> clear() => _safe(() async {
    await _plugin.cancel(id: _alarmId);
    await _plugin.cancel(id: _entryId);
  });
}
