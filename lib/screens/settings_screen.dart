import 'package:flutter/material.dart';

import '../settings.dart';

class SettingsScreen extends StatefulWidget {
  final Settings initial;

  const SettingsScreen({super.key, required this.initial});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _form = GlobalKey<FormState>();
  late final _host = TextEditingController(text: widget.initial.host);
  late final _key = TextEditingController(text: widget.initial.apiKey);

  @override
  void dispose() {
    _host.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final s = Settings(_host.text.trim(), _key.text);
    await s.save();
    if (mounted) Navigator.pop(context, s);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Налаштування')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _host,
              decoration: const InputDecoration(
                labelText: 'IP-адреса плати',
                hintText: '192.168.0.105',
                helperText: 'Адресу видно в Serial Monitor після підключення плати до Wi-Fi',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.url,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Введіть IP-адресу' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _key,
              decoration: const InputDecoration(
                labelText: 'Ключ доступу',
                helperText: 'Значення API_KEY зі скетчу',
                border: OutlineInputBorder(),
              ),
              obscureText: true,
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Введіть ключ' : null,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Зберегти'),
            ),
          ],
        ),
      ),
    );
  }
}
