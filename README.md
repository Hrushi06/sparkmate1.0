# SparkMate

A Flutter + Firebase dating app for Android (iOS project included).

## Features
- **Swipe deck** – like, pass, super like and rewind, with filters (age, distance, height, education, interests), search, a nearby map and 24-hour stories
- **Matching** – mutual likes become a match and open a chat; matching runs on the server so it can't be faked
- **Chat** – text, photos, GIFs, reactions, read receipts (premium), typing indicator, AI icebreakers and date ideas
- **Who liked you** – first 3 free, everyone with premium
- **Daily picks** – ranked suggestions with a 0–100% compatibility score
- **Daily Pulse** – one either/or question a day at 7:30 PM IST; answer to unlock everyone else's, react to send a Pulse Like
- **Safety** – block, unmatch, report, photo verification, banned-device checks
- **Premium** – Razorpay checkout verified on the server; boosts via RevenueCat

## Project layout
| Path | What's there |
|---|---|
| `lib/screens` | All app screens |
| `lib/services` | Firebase, matching, payments, location and AI helpers |
| `lib/theme` | Colors and type styles |
| `functions/` | Cloud Functions: matching, limits, notifications, payments, block/unmatch, AI |
| `firestore.rules`, `storage.rules` | Security rules (the client is never trusted with status, money or matching) |
| `tests/rules` | Emulator tests for the rules and the matching functions |
| `SECURITY_DEPLOY.md` | Step-by-step backend deployment |

## Getting started
1. Install Flutter and Node.js 20+.
2. **Firebase config is not in this repo.** Connect your own Firebase project:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```
   This creates `lib/firebase_options.dart` and `android/app/google-services.json`.
3. Install packages and run:
   ```bash
   flutter pub get
   flutter run
   ```
4. Deploy the backend (rules, indexes and functions) by following [SECURITY_DEPLOY.md](SECURITY_DEPLOY.md).

## Tests
```bash
cd tests/rules && npm install
npm test                 # security rules (Firestore + Storage emulators)
npm run test:functions   # matching, limits, blocking, Pulse likes
```

## Status
In testing. Before a Play Store release: release signing key, Play Billing for subscriptions, and server-side search/pagination for the swipe deck.
