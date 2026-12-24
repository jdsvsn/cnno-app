# Firebase setup

Do this once per Firebase project. Commands run from the repository folder.

## 1. Tools

```
npm install -g firebase-tools
dart pub global activate flutterfire_cli
firebase login
```

## 2. Project and app config

```
firebase projects:create cnno-app-<suffix> --display-name "CNNO App"
flutterfire configure --project=cnno-app-<suffix> --platforms=android --android-package-name=com.cinnamoncodes.cnno_app
```

This writes `lib/firebase_options.dart` and `android/app/google-services.json`. These hold the Firebase client config, which is not secret: access is controlled by `firestore.rules`.

## 3. Turn on the services (Firebase console)

1. **Authentication > Sign-in method**: enable **Email/Password**.
2. **Firestore Database > Create database**: production mode, location **asia-southeast1 (Singapore)**.

Then deploy the rules:

```
firebase use cnno-app-<suffix>
firebase deploy --only firestore:rules
```

## 4. Make an admin

Register in the app, then in **Firestore > users > (uid)** set `role` to `admin`. Log in again and use **Settings > Load CNNO menu**.

## 5. AI (Firebase AI Logic, free Spark plan)

The app calls Gemini through **Firebase AI Logic** with the **Gemini Developer API**, which needs no billing account. Firebase holds the Gemini key; it is never in the app or the repository.

1. **AI Logic > Get started > Gemini Developer API > Enable API.**
2. **App Check > APIs > Firebase AI Logic**: setup turns enforcement on. Sideloaded APKs cannot pass Play Integrity, so for the class build set it to **Unenforced** (more_vert menu). Abuse is limited by the 50-calls-per-user daily limit (`aiUsage`) and the free tier's own rate limits; on Spark nothing is ever billed. If the app is later published on Google Play, register the Android app with Play Integrity and enforce again.

The model is set in `lib/config.dart` (`AppConfig.aiModel`).

## 6. Email receipts (EmailJS, free plan)

1. Create an account at https://www.emailjs.com and add an **Email Service** (for example CNNO's Gmail).
2. Create an **Email Template**:
   - To Email: `{{to_email}}`, To Name: `{{to_name}}`
   - Subject: `{{subject}}`
   - Content (HTML): `{{{receipt_html}}}` (three braces). Plain text fallback: `{{receipt_text}}`
3. **Account > Security**: turn on **Allow EmailJS API for non-browser applications** (needed for the Android app).
4. Put the IDs in `emailjs.json` in the repository folder (it is git-ignored):
   ```json
   {
     "EMAILJS_SERVICE_ID": "service_...",
     "EMAILJS_TEMPLATE_ID": "template_...",
     "EMAILJS_PUBLIC_KEY": "..."
   }
   ```
5. Build or run with `--dart-define-from-file=emailjs.json`.

The free plan sends about 200 emails a month. Without these settings the app still works and the order screen says the receipt could not be sent.

## Free Spark plan: what is not used

No Cloud Functions, Cloud Storage or Firebase extensions. Admin product photos are resized on the phone and stored in the product's Firestore document (`imageData`, under 700 KB, checked by the rules). Order status notifications (FR-15) are shown by the app itself while it is open or in the background.
