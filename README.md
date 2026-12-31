# Smart Ration Android App (Flutter + Firebase)

This is a starter implementation for the Smart Ration Distribution System.

## Included
- Android phone-number OTP sign-in using Firebase Authentication
- Consumer dashboard: profile, family count, wheat/rice quota, transactions, shop stock
- Family member add/remove request submission
- Admin dashboard: stock, recent transactions, mismatch flags, pending family requests
- Firestore live streams

## Important
This source is not yet connected to your Firebase project. You must create a Firebase project and add its Android configuration before it can run. Do not share `google-services.json` publicly.

## Setup
1. Install Flutter SDK and Android Studio.
2. Create a Firebase project at https://console.firebase.google.com/
3. Add an Android app using your Android package name (set one in your Flutter project, e.g. `com.example.smart_ration_app`).
4. Enable **Phone** sign-in in Firebase Authentication. For admin, the current starter also uses phone sign-in; set the admin user's Firestore `role` to `admin`.
5. Create a Firestore database.
6. From the project folder run:
   ```bash
   flutter pub get
   dart pub global activate flutterfire_cli
   flutterfire configure
   flutter run
   ```
   `flutterfire configure` generates `lib/firebase_options.dart`. Then update `main.dart` to initialize with:
   ```dart
   await Firebase.initializeApp(
     options: DefaultFirebaseOptions.currentPlatform,
   );
   ```
   and add `import 'firebase_options.dart';`
7. Publish `firestore.rules` to Firebase Rules.

## Firestore document structure

`users/{firebaseAuthUid}`:
```json
{
  "role": "consumer",
  "name": "Example Consumer",
  "familyMembers": 4,
  "quota": { "wheat": 10, "rice": 8 }
}
```

Admin profile uses `"role": "admin"`.

`inventory/shop1`:
```json
{ "wheatKg": 250, "riceKg": 180 }
```

`transactions/{autoId}`:
```json
{
  "consumerUid": "firebase-auth-uid",
  "grain": "wheat",
  "quantityKg": 10,
  "status": "completed",
  "mismatchFlag": false,
  "createdAt": "Firestore server timestamp"
}
```

`familyRequests/{autoId}`:
```json
{
  "consumerUid": "firebase-auth-uid",
  "type": "Add member",
  "details": "Request details",
  "status": "pending",
  "createdAt": "Firestore server timestamp"
}
```

## Hardware integration
The app currently reads Firebase data. ESP32 integration should be done through a trusted HTTPS API or Cloud Function. Do not put Firebase Admin credentials or database secrets in ESP32 firmware. The ESP32 should submit a signed/authorized transaction event with a unique transaction ID; backend logic should validate weight readings, update inventory and quota atomically, and set `mismatchFlag` for admin review.

## Production checklist
- Add verified admin provisioning (never let a user self-assign admin role).
- Add Cloud Functions/API for ESP32 transaction writes and quota deduction.
- Add Firestore indexes if Firebase asks for them.
- Add audit logs, retry handling, duplicate transaction protection and secure device authentication.
- Test Firebase phone auth with test numbers before live SMS use.
