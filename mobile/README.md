# E-Logbook mobile app

This is a native Flutter Android/iOS app based on the supplied interactive
iPhone prototype. It uses Flutter widgets and a bundled Lottie pulse animation,
not a WebView. Student sign-in and data use the Laravel Sanctum mobile API.
Bearer tokens are stored with platform secure storage.

## Run on Android

Start Laravel so the phone or emulator can reach the server:

```powershell
php artisan serve --host=0.0.0.0
```

The production app connects to the UiTM Render service automatically, so users
only need their email and password. To run against a local Laravel server,
override the default with `--dart-define=API_BASE_URL=http://10.0.2.2:8000` on
an Android emulator, or your computer's LAN address on a physical phone. Use
HTTPS for production and for iOS.

Publish and apply the Sanctum token migration before using mobile sign-in. Do
not run migrations against production until you have a backup and have reviewed
the migration.

```powershell
cd mobile
flutter pub get
flutter run
```

Developers can override the default server at build time with
`--dart-define=API_BASE_URL=https://your-domain.example`. The server address is
not shown or editable in the sign-in screen.

## Validate

```powershell
cd mobile
flutter analyze
flutter test
```
