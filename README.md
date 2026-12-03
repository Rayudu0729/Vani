# Vani

Vani is an Expo phone dialer for Android and iOS. It includes a keypad, searchable device contacts, and a local list of numbers opened for calling. The operating system handles call placement and the call screen. Recents records the handoff to the operating system and cannot tell whether the call connected.

## Develop

Install Node.js 22.13+ (22.x) or 24.3+ (24.x recommended) and run:

```sh
npm ci
npm start
```

Open the project on a physical Android or iOS device with an Expo Go client for SDK 58 or an Expo development build. For local native builds, run `npx expo run:android` with the Android SDK or `npx expo run:ios` on macOS with Xcode.

Select **Contacts** and grant read access to use contacts. Select a number, then tap **Call**. Follow the confirmation or call controls shown by the operating system. Use a physical phone with calling service to verify the complete flow.

## Checks

```sh
npm run check
npx expo export --platform all
npm run web
```

The browser can run the keypad and recents. Call handoff requires a registered telephone handler, and device contacts are available in the mobile app.
