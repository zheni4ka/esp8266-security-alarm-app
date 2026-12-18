import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../notifications.dart';
import '../settings.dart';
import 'settings_screen.dart';

typedef ApiFactory = AlarmApi Function(Settings s);

class HomeScreen extends StatefulWidget {
  final Settings? settings;
  final ApiFactory? apiFactory;

  final AlarmNotifier? notifier;

  const HomeScreen({super.key, this.settings, this.apiFactory, this.notifier});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _pollInterval = Duration(seconds: 2);

  late final AlarmNotifier _notifier = widget.notifier ?? LocalAlarmNotifier();
  Settings? _settings;
  AlarmApi? _api;
  AlarmStatus? _status;
  String? _error;
  bool _busy = false;
  bool _loading = false;
  int _fails = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _notifier.init();
    _init();
  }

  Future<void> _init() async {
    final s = widget.settings ?? await Settings.load();
    if (!mounted) return;
    if (s.isComplete) {
      _apply(s);
    } else {
      setState(() => _settings = s);
      WidgetsBinding.instance.addPostFrameCallback((_) => _openSettings());
    }
  }

  void _apply(Settings s) {
    _timer?.cancel();
    _api?.close();
    setState(() {
      _settings = s;
      _api = (widget.apiFactory ?? _defaultApi)(s);
      _status = null;
      _error = null;
      _fails = 0;
    });
    _refresh();
    _timer = Timer.periodic(_pollInterval, (_) => _refresh());
  }

  static AlarmApi _defaultApi(Settings s) =>
      AlarmApi(host: s.host, apiKey: s.apiKey);

  void _setStatus(AlarmStatus st) {
    final prev = _status?.state;
    if (st.state != prev) {
      switch (st.state) {
        case AlarmState.alarm:
          _notifier.showAlarm(st.reason);
        case AlarmState.entryDelay:
          _notifier.showEntryDelay(st.secondsLeft);
        case AlarmState.disarmed:
          if (prev != null) _notifier.clear();
        default:
          break;
      }
    }
    setState(() {
      _status = st;
      _error = null;
    });
  }

  Future<void> _refresh() async {
    final api = _api;
    if (api == null || _loading) return;
    _loading = true;
    try {
      final st = await api.status();
      if (mounted && api == _api) {
        _fails = 0;
        _setStatus(st);
      }
    } on AlarmApiException catch (e) {
      _fails++;
      if (mounted && api == _api && (_fails >= 2 || _status == null)) {
        setState(() => _error = e.message);
      }
    } finally {
      _loading = false;
    }
  }

  Future<void> _command(Future<AlarmStatus> Function(AlarmApi) action) async {
    final api = _api;
    if (api == null || _busy) return;
    setState(() => _busy = true);
    try {
      final st = await action(api);
      if (mounted) _setStatus(st);
    } on AlarmApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmPanic() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Увімкнути тривогу?'),
        content: const Text(
          'Сирена спрацює одразу, а подія з’явиться в журналі.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Тривога'),
          ),
        ],
      ),
    );
    if (ok == true) _command((a) => a.panic());
  }

  Future<void> _editDelays() async {
    final st = _status;
    if (st == null || st.exitDelay < 0) return;
    final result = await showDialog<(int, int)>(
      context: context,
      builder: (_) =>
          _DelaysDialog(exit: st.exitDelay, entry: st.entryDelay),
    );
    if (result == null) return;
    final (exit, entry) = result;
    await _command((a) => a.setDelays(exit: exit, entry: entry));
  }

  Future<void> _openSettings() async {
    final s = await Navigator.push<Settings>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            SettingsScreen(initial: _settings ?? const Settings('', '1234')),
      ),
    );
    if (s != null) _apply(s);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _api?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = _status;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Охоронна сигналізація'),
        actions: [
          IconButton(
            tooltip: 'Затримки',
            icon: const Icon(Icons.timer_outlined),
            onPressed:
                st == null || st.exitDelay < 0 || _busy || _error != null
                ? null
                : _editDelays,
          ),
          IconButton(
            tooltip: 'Налаштування',
            icon: const Icon(Icons.settings),
            onPressed: _openSettings,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              _ErrorBanner(message: _error!, host: _settings?.host ?? ''),
            if (st == null && _error == null && _api != null)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (st != null) ...[
              _StatusCard(status: st, stale: _error != null),
              const SizedBox(height: 12),
              _InfoRow(status: st),
              const SizedBox(height: 20),
              _Controls(
                status: st,
                busy: _busy || _error != null,
                onArm: () => _command((a) => a.arm()),
                onDisarm: () => _command((a) => a.disarm()),
                onPanic: _confirmPanic,
              ),
              const SizedBox(height: 24),
              Text(
                'Останні події',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (st.events.isEmpty)
                const Text('Подій ще немає')
              else
                ...st.events.map((e) => _EventTile(event: e)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Look {
  final Color color;
  final IconData icon;

  const _Look(this.color, this.icon);
}

_Look _lookFor(AlarmState s) {
  switch (s) {
    case AlarmState.disarmed:
      return const _Look(Colors.green, Icons.lock_open);
    case AlarmState.arming:
      return const _Look(Colors.amber, Icons.timer);
    case AlarmState.armed:
      return const _Look(Colors.indigo, Icons.shield);
    case AlarmState.entryDelay:
      return const _Look(Colors.orange, Icons.directions_walk);
    case AlarmState.alarm:
      return const _Look(Colors.red, Icons.warning_amber);
    case AlarmState.unknown:
      return const _Look(Colors.grey, Icons.help_outline);
  }
}

class _StatusCard extends StatelessWidget {
  final AlarmStatus status;
  final bool stale;

  const _StatusCard({required this.status, required this.stale});

  @override
  Widget build(BuildContext context) {
    final look = _lookFor(status.state);
    final onColor = look.color.computeLuminance() > 0.5
        ? Colors.black
        : Colors.white;
    String? sub;
    if (status.state == AlarmState.arming)
      sub = 'На охорону через ${status.secondsLeft} с';
    if (status.state == AlarmState.entryDelay)
      sub = 'Тривога через ${status.secondsLeft} с';
    if (status.state == AlarmState.alarm) {
      sub = status.reason.isEmpty ? null : 'Причина: ${status.reason}';
    }

    return Opacity(
      opacity: stale ? 0.5 : 1,
      child: Card(
        color: look.color,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
          child: Column(
            children: [
              Icon(look.icon, size: 64, color: onColor),
              const SizedBox(height: 12),
              Text(
                status.stateText,
                key: const Key('stateText'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(color: onColor, fontWeight: FontWeight.bold),
              ),
              if (sub != null) ...[
                const SizedBox(height: 6),
                Text(
                  sub,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: onColor),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

String _cm(int v) => v < 0 ? 'понад 4 м' : '$v см';

String _distanceText(AlarmStatus s) {
  final now = 'Відстань: ${_cm(s.distance)}';
  return s.baseline < 0 && s.state != AlarmState.armed
      ? now
      : '$now (база ${_cm(s.baseline)})';
}

class _InfoRow extends StatelessWidget {
  final AlarmStatus status;

  const _InfoRow({required this.status});

  @override
  Widget build(BuildContext context) {
    final h = status.uptime ~/ 3600, m = (status.uptime % 3600) ~/ 60;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      children: [
        Chip(
          avatar: const Icon(Icons.straighten, size: 18),
          label: Text(_distanceText(status)),
        ),
        Chip(
          avatar: const Icon(Icons.wifi, size: 18),
          label: Text('${status.rssi} dBm'),
        ),
        Chip(
          avatar: const Icon(Icons.schedule, size: 18),
          label: Text('Працює $h год $m хв'),
        ),
        if (status.exitDelay >= 0)
          Chip(
            avatar: const Icon(Icons.timer_outlined, size: 18),
            label: Text(
              'Вихід ${status.exitDelay} с · вхід ${status.entryDelay} с',
            ),
          ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  final AlarmStatus status;
  final bool busy;
  final VoidCallback onArm, onDisarm, onPanic;

  const _Controls({
    required this.status,
    required this.busy,
    required this.onArm,
    required this.onDisarm,
    required this.onPanic,
  });

  @override
  Widget build(BuildContext context) {
    final disarmed = status.state == AlarmState.disarmed;
    const pad = EdgeInsets.symmetric(vertical: 16);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (disarmed)
          FilledButton.icon(
            style: FilledButton.styleFrom(padding: pad),
            onPressed: busy ? null : onArm,
            icon: const Icon(Icons.lock),
            label: const Text('Поставити на охорону'),
          )
        else
          FilledButton.icon(
            style: FilledButton.styleFrom(
              padding: pad,
              backgroundColor: Colors.green,
            ),
            onPressed: busy ? null : onDisarm,
            icon: const Icon(Icons.lock_open),
            label: const Text('Зняти з охорони'),
          ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            padding: pad,
            foregroundColor: Colors.red,
            side: const BorderSide(color: Colors.red),
          ),
          onPressed: busy || status.state == AlarmState.alarm ? null : onPanic,
          icon: const Icon(Icons.campaign),
          label: const Text('Тривожна кнопка'),
        ),
      ],
    );
  }
}

class _DelaysDialog extends StatefulWidget {
  final int exit, entry;

  const _DelaysDialog({required this.exit, required this.entry});

  @override
  State<_DelaysDialog> createState() => _DelaysDialogState();
}

class _DelaysDialogState extends State<_DelaysDialog> {
  late int _exit = _clamp(widget.exit), _entry = _clamp(widget.entry);

  static int _clamp(int v) => v.clamp(AlarmApi.delayMin, AlarmApi.delayMax);

  Widget _slider(String title, String hint, int value, ValueChanged<int> set) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$title: $value с', style: Theme.of(context).textTheme.titleSmall),
        Text(hint, style: Theme.of(context).textTheme.bodySmall),
        Slider(
          value: value.toDouble(),
          min: AlarmApi.delayMin.toDouble(),
          max: AlarmApi.delayMax.toDouble(),
          divisions: AlarmApi.delayMax - AlarmApi.delayMin,
          label: '$value с',
          onChanged: (v) => setState(() => set(v.round())),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Затримки'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _slider(
            'На вхід',
            'Скільки часу є, щоб зняти охорону після виявлення проникнення',
            _entry,
            (v) => _entry = v,
          ),
          const SizedBox(height: 8),
          _slider(
            'На вихід',
            'Скільки часу є, щоб вийти після постановки на охорону',
            _exit,
            (v) => _exit = v,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Скасувати'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (_exit, _entry)),
          child: const Text('Зберегти'),
        ),
      ],
    );
  }
}

class _EventTile extends StatelessWidget {
  final AlarmEvent event;

  const _EventTile({required this.event});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.circle, size: 10),
      title: Text(event.message),
      subtitle: Text(event.time),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  final String host;

  const _ErrorBanner({required this.message, required this.host});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      color: cs.errorContainer,
      child: ListTile(
        leading: Icon(Icons.wifi_off, color: cs.onErrorContainer),
        title: Text(message, style: TextStyle(color: cs.onErrorContainer)),
        subtitle: Text(
          'Адреса: $host',
          style: TextStyle(color: cs.onErrorContainer),
        ),
      ),
    );
  }
}
