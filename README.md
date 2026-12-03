# Vani

Vani is a Flutter phone dialer for Android and iOS. It has a keypad, searchable device contacts, and local recents. Tap **Call** to open the system calling interface. Recents records that handoff and cannot tell whether the call connected.

## Run

Install Flutter 3.44 or later and set up the Android SDK or Xcode for your target. Connect a phone, then run:

```sh
flutter pub get
flutter devices
flutter run -d <device-id>
```

Open **Contacts** and grant read access to use saved numbers. A physical phone with calling service is required to verify a live call. The Flutter version stores its own recents and does not import history from the Expo app.

The browser target runs the keypad and recents. Calling requires a registered telephone handler, and device contacts are available in the mobile app.

```sh
flutter analyze
flutter test
flutter build web
flutter build apk --debug
```
