# Before the Play Store release

Code changes for Play policy are done. These steps need you, in a console or terminal.

## 1. Signing key (once, keep it safe forever)

```
keytool -genkey -v -keystore ~/sparkmate-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then create `android/key.properties` (git-ignored):

```
storePassword=<your password>
keyPassword=<your password>
keyAlias=upload
storeFile=/Users/<you>/sparkmate-upload.jks
```

Back up the .jks and passwords. Turn on Play App Signing when you create the app.

## 2. Google Play Billing (Premium + Boost)

1. Play Console → Monetize → Subscriptions: create `premium_1m`, `premium_3m`, `premium_12m`.
   In-app products: create a consumable `boost_1`.
2. RevenueCat: add the Play app (service-account JSON), import the products, make an
   entitlement `premium` on the three subscriptions, and a current offering with packages
   Monthly / Three Month / Annual (+ a package for `boost_1` in an offering, used by Boost).
3. RevenueCat → Integrations → Webhooks: URL of `revenueCatWebhook`, Authorization
   `Bearer <secret>`, and `firebase functions:secrets:set REVENUECAT_WEBHOOK_AUTH`.
4. Build with the public SDK key:

```
flutter build appbundle --release --dart-define=REVENUECAT_GOOGLE_KEY=goog_xxx
```

Razorpay stays off (`LaunchFlags.useRazorpay = false`). Turn it on only after enrolling
in User Choice Billing.

## 3. Firebase

- Enable the **Cloud Vision API** in Google Cloud for project sparkmate1 (photo moderation).
- Deploy: `firebase deploy --only functions,firestore:rules,storage,hosting`.
- App Check: register the Android app with Play Integrity (needs the SHA-256 from Play
  Console → App integrity). Watch App Check metrics for a few days, then turn on
  enforcement for Firestore, Storage and Functions.
- Crashlytics: open the Crashlytics page once in the console after the first release run.

## 4. Play Console forms

- Privacy policy: https://sparkmate1.web.app/privacy
- Account deletion URL: https://sparkmate1.web.app/delete-account
- Child safety standards: https://sparkmate1.web.app/child-safety
  (Policy → App content → Child safety standards; contact: the support email)
- Data safety: phone number, name, DOB, gender, photos, approximate + precise location,
  messages, voice recordings, app interactions, device IDs, purchase history, crash logs.
  Encrypted in transit; users can request deletion. Shared with no one for ads.
- Target audience: 18+ only. Content rating questionnaire: dating, user interaction,
  shares location.
- Permissions: declare foreground service types `phoneCall` and `microphone` (voice calls,
  with a short video), and full-screen intent (incoming calls).
- New personal developer account: run a **closed test with at least 12 testers for 14 days**
  before applying for production.
- Store listing: 512px icon, 1024×500 feature graphic, phone screenshots, short and full
  description.

## 5. Ongoing safety work

- Check `reports` (sort by `priority`, `urgent` first) and `moderation` in the Firestore
  console daily. Profiles with `underReview: true` are hidden; clear the flag or set
  `isBanned: true` after review.
- Child-safety reports: ban, keep evidence, report to cybercrime.gov.in.
