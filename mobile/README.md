# MedChain mobile client

Flutter client for the MedChain backend. State is managed with Riverpod and
routing with go_router.

## Features

- Firebase Authentication: email/password and Google Sign-In.
- Cloud Firestore: appointments and in-app notifications under
  `users/{uid}/{collection}`.
- Firebase Cloud Messaging: foreground, background and tap-to-open handling.
  An in-app action (appointment confirmation) also raises a notification.
- Forms with validation on every input screen.
- French, English and Arabic (RTL), switchable in Settings.
- Persistent light/dark theme, Drawer, BottomNavigationBar and TabBar.
- Fourteen named screens with nested navigation and argument passing.
- Hero, AnimatedContainer, AnimatedOpacity and Lottie animations.
- Dio REST client with FutureBuilder/ListView.builder, loading, empty and
  error states.
- Google Mobile Ads banner and interstitial using Google test unit IDs.

## Configuration

Firebase and ad configuration are passed at build time; nothing sensitive is
stored in source:

```powershell
flutter run ^
  --dart-define=API_BASE_URL=http://10.0.2.2:8000/api ^
  --dart-define=FIREBASE_API_KEY=<api-key> ^
  --dart-define=FIREBASE_APP_ID=<android-app-id> ^
  --dart-define=FIREBASE_IOS_APP_ID=<ios-app-id> ^
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=<sender-id> ^
  --dart-define=FIREBASE_PROJECT_ID=<project-id> ^
  --dart-define=FIREBASE_STORAGE_BUCKET=<bucket> ^
  --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-client-id>
```

Add the Firebase project's `google-services.json` under `android/app/` before
building an Android APK. When Firebase defines are absent the REST-only flows
still work; Firebase-backed screens show their empty state.

Ad unit IDs default to Google's published test IDs and can be overridden with
`ADMOB_BANNER_ID` and `ADMOB_INTERSTITIAL_ID`.

## Verification

```bash
flutter gen-l10n
flutter analyze
flutter test
```
