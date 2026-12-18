import 'dart:convert';

import 'package:http/http.dart' as http;

enum AlarmState { disarmed, arming, armed, entryDelay, alarm, unknown }

AlarmState parseState(String s) {
  switch (s) {
    case 'DISARMED':
      return AlarmState.disarmed;
    case 'ARMING':
      return AlarmState.arming;
    case 'ARMED':
      return AlarmState.armed;
    case 'ENTRY_DELAY':
      return AlarmState.entryDelay;
    case 'ALARM':
      return AlarmState.alarm;
    default:
      return AlarmState.unknown;
  }
}

class AlarmEvent {
  final String time;
  final String message;

  const AlarmEvent(this.time, this.message);
}

class AlarmStatus {
  final AlarmState state;
  final String stateText;
  final String reason;
  final int secondsLeft;
  final int distance;
  final int baseline;
  final int rssi;
  final int uptime;
  final int exitDelay;
  final int entryDelay;
  final List<AlarmEvent> events;

  const AlarmStatus({
    required this.state,
    required this.stateText,
    required this.reason,
    required this.secondsLeft,
    required this.distance,
    required this.baseline,
    required this.rssi,
    required this.uptime,
    this.exitDelay = -1,
    this.entryDelay = -1,
    required this.events,
  });

  factory AlarmStatus.fromJson(Map<String, dynamic> j) {
    final events = (j['events'] as List? ?? [])
        .map((e) => AlarmEvent('${e['time'] ?? ''}', '${e['msg'] ?? ''}'))
        .toList();
    return AlarmStatus(
      state: parseState('${j['state']}'),
      stateText: '${j['stateText'] ?? ''}',
      reason: '${j['reason'] ?? ''}',
      secondsLeft: (j['secondsLeft'] as num?)?.toInt() ?? 0,
      distance: (j['distance'] as num?)?.toInt() ?? -1,
      baseline: (j['baseline'] as num?)?.toInt() ?? -1,
      rssi: (j['rssi'] as num?)?.toInt() ?? 0,
      uptime: (j['uptime'] as num?)?.toInt() ?? 0,
      exitDelay: (j['exitDelay'] as num?)?.toInt() ?? -1,
      entryDelay: (j['entryDelay'] as num?)?.toInt() ?? -1,
      events: events,
    );
  }
}

class AlarmApiException implements Exception {
  final String message;

  AlarmApiException(this.message);

  @override
  String toString() => message;
}

class AlarmApi {
  final String host;
  final String apiKey;
  final http.Client _client;

  AlarmApi({required this.host, required this.apiKey, http.Client? client})
      : _client = client ?? http.Client();

  static const _timeout = Duration(seconds: 4);

  static const delayMin = 5, delayMax = 120;

  Uri _uri(String path, [Map<String, String> params = const {}]) {
    final h = host.trim().replaceFirst(RegExp(r'^https?://'), '');
    return Uri.parse(
      'http://$h$path',
    ).replace(queryParameters: {'key': apiKey, ...params});
  }

  Future<AlarmStatus> status() => _call('GET', '/api/status');
  Future<AlarmStatus> arm() => _call('POST', '/api/arm');
  Future<AlarmStatus> disarm() => _call('POST', '/api/disarm');
  Future<AlarmStatus> panic() => _call('POST', '/api/panic');

  Future<AlarmStatus> setDelays({required int exit, required int entry}) =>
      _call('POST', '/api/config', {'exit': '$exit', 'entry': '$entry'});

  Future<AlarmStatus> _call(
    String method,
    String path, [
    Map<String, String> params = const {},
  ]) async {
    final http.Response r;
    try {
      final uri = _uri(path, params);
      r = await (method == 'GET' ? _client.get(uri) : _client.post(uri))
          .timeout(_timeout);
    } catch (_) {
      throw AlarmApiException('Плата не відповідає. Перевірте IP-адресу та Wi-Fi.');
    }
    if (r.statusCode == 401) {
      throw AlarmApiException('Невірний ключ доступу.');
    }
    if (r.statusCode == 400) {
      throw AlarmApiException(
        'Затримка має бути від $delayMin до $delayMax с.',
      );
    }
    if (r.statusCode == 404 && path == '/api/config') {
      throw AlarmApiException('Прошивка плати застаріла: оновіть скетч.');
    }
    if (r.statusCode != 200) {
      throw AlarmApiException('Помилка плати: код ${r.statusCode}.');
    }
    final body = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    return AlarmStatus.fromJson(body);
  }

  void close() => _client.close();
}
