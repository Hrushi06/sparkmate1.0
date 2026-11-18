# Deploying the security update

Do the steps in this order. Changing the order can leave the app broken for a few minutes.

1. **Install the Firebase CLI** (if you don't have it): `npm install -g firebase-tools`, then `firebase login`.
2. **Set the secrets** (you'll be asked to paste each value):
   ```bash
   firebase functions:secrets:set RAZORPAY_KEY_ID
   firebase functions:secrets:set RAZORPAY_KEY_SECRET
   firebase functions:secrets:set REVENUECAT_WEBHOOK_AUTH
   firebase functions:secrets:set GEMINI_API_KEY
   ```
   - The Razorpay values come from Dashboard → Settings → API Keys. Use test keys first.
   - `REVENUECAT_WEBHOOK_AUTH` is any long random string. Put it in RevenueCat → Integrations → Webhooks as the Authorization header (`Bearer <value>`), and use the `revenueCatWebhook` function URL.
   - If you have no Gemini key yet, enter any placeholder. The app then falls back to template messages.
3. **Deploy functions and indexes:** `firebase deploy --only functions,firestore:indexes`
4. **Migrate existing data:** `cd functions && node scripts/migrate-security.js --dry-run`, check the output, then run it again without `--dry-run`. This needs `gcloud auth application-default login` or a service-account key.
5. **Deploy the rules:** `firebase deploy --only firestore:rules,storage`
6. **Ship the new app build.** Old app versions will stop matching, paying and blocking correctly once the rules are live, so release the update promptly.

## Testing premium without paying
With Razorpay **test** keys, use Razorpay's test cards and UPI ids. To grant premium by hand, set `isPremium: true` on the user in the Firebase Console (Admin access bypasses the rules).

## Running the tests
```bash
cd tests/rules && npm install
npm test                 # 30 security-rules tests (Firestore + Storage emulators)
npm run test:functions   # matching, limits, blocking, reveal flows
```
