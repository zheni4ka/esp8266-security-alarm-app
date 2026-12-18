import 'package:shared_preferences/shared_preferences.dart';

class Settings {
  final String host;
  final String apiKey;

  const Settings(this.host, this.apiKey);

  bool get isComplete => host.trim().isNotEmpty && apiKey.isNotEmpty;

  static Future<Settings> load() async {
    final p = await SharedPreferences.getInstance();
    return Settings(p.getString('host') ?? '', p.getString('apiKey') ?? '1234');
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('host', host.trim());
    await p.setString('apiKey', apiKey);
  }
}
