# Сигналізація — Android-застосунок (Flutter)

Пульт для охоронної сигналізації на WeMos D1 R2. Застосунок звертається до плати по Wi-Fi через HTTP:

| Запит | Що робить |
| --- | --- |
| `GET /api/status?key=…` | стан системи, таймер, датчик руху, Wi-Fi, останні 10 подій |
| `POST /api/arm?key=…` | поставити на охорону |
| `POST /api/disarm?key=…` | зняти з охорони |
| `POST /api/panic?key=…` | тривожна кнопка |
| `POST /api/config?key=…&exit=N&entry=M` | змінити затримки на вихід і на вхід (5–120 с) |

Стан оновлюється кожні 2 секунди. Коли спрацьовує тривога або починається затримка на вхід, застосунок показує системне сповіщення Android (на Android 13+ потрібно дозволити сповіщення). Телефон (або комп'ютер з емулятором) має бути в тій самій Wi-Fi мережі, що й плата.

## Структура

```
lib/
  main.dart                    запуск застосунку, тема
  api.dart                     HTTP-клієнт і модель стану (AlarmStatus)
  notifications.dart           системні сповіщення про тривогу
  settings.dart                збереження IP-адреси та ключа
  screens/home_screen.dart     головний екран
  screens/settings_screen.dart налаштування
test/widget_test.dart          тести з імітацією плати
```

## Запуск на Windows без Android-телефона

1. Встановіть Flutter: https://docs.flutter.dev/get-started/install/windows/mobile
2. Встановіть Android Studio. У ньому: More Actions → Virtual Device Manager → Create Device → Pixel → завантажте образ системи → Finish. Запустіть емулятор кнопкою ▶.
3. Перевірте, що все готово:
   ```
   flutter doctor
   ```
4. У папці `alarm_app`:
   ```
   flutter pub get
   flutter run
   ```
5. У застосунку відкрийте ⚙ і введіть IP-адресу плати (її видно в Serial Monitor після підключення плати до Wi-Fi) і ключ `API_KEY` зі скетчу (за замовчуванням `1234`).

Емулятор виходить у мережу через комп'ютер, тому бачить плату, якщо комп'ютер підключений до того ж роутера.

## Версії Android

Цільова версія (`targetSdk`) — **Android 13 (API 33)**, мінімальна (`minSdk`) — Android 7 (API 24). Застосунок працює на Android 7–16. Для емулятора створюйте пристрій з образом Android 13 (API 33) або новішим.

## Готовий APK

```
flutter build apk --release
```

Файл: `build/app/outputs/flutter-apk/app-release.apk`. Його можна перетягнути у вікно емулятора або встановити на будь-який Android-телефон.

## Тести

```
flutter test
```
