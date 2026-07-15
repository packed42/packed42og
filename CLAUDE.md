# Packed3 Draft App — CLAUDE.md

## Project Overview

Flutter mobile app for meal planning, nutrition tracking, and community engagement. Backend is Firebase (Firestore, Auth, Functions, Storage, Messaging).

**App ID / Firebase project:** `packed42`
**Firestore region:** `asia-southeast1`

---

## Stack

| Layer | Technology |
|---|---|
| UI Framework | Flutter (Dart SDK ^3.8.1) |
| State Management | Provider + Riverpod (hooks_riverpod) |
| Backend | Firebase (Firestore, Auth, Storage, Functions, Messaging, App Check) |
| Cloud Functions | Node.js 22 (JavaScript) |
| Code Generation | freezed + json_serializable |

---

## Project Structure

```
lib/
├── main.dart                  # Entry point, Firebase init, FCM setup, auth routing
├── login_page.dart / signup_page.dart / welcome_page.dart
├── dashboard_page.dart        # Main dashboard
├── home/                      # Home screen UI
├── Menu/                      # Menu browsing, cart, checkout, meal scheduling
├── Nutrition/                 # Meal logging, nutrition tracking, goals
├── Community/                 # Events, challenges, social features
├── Profile/                   # User profile, account settings
│   └── Admin/                 # Admin panels (menu, users, orders, members)
├── data/services/             # Service layer (auth, deeplinks, images, membership, orders, users)
├── domain/models/             # Data models (cart, menu items, weekly orders)
├── presentation/              # UI providers and state
├── services/                  # Additional service implementations
└── core/                      # Logger, date/time utilities

functions/                     # Firebase Cloud Functions
├── index.js                   # Exports all functions
├── invites.js                 # Referral/invite link generation
├── membership.js              # Monthly order resets, membership updates
├── notifications.js           # FCM push notifications
├── autologger.js              # Auto-log nutrition on meal delivery
└── activityCleanup.js         # Clean up old activity records
```

---

## Common Commands

### Flutter
```bash
flutter pub get              # Install dependencies
flutter run                  # Run on connected device/emulator
flutter analyze              # Lint (analysis_options.yaml uses flutter_lints)
flutter build apk            # Android APK
flutter build ipa            # iOS
flutter build web            # Web
```

### Firebase / Cloud Functions
```bash
firebase emulators:start     # Local emulator (Firestore :8080, Functions :5001)
firebase deploy --only functions   # Deploy functions
npm run logs                 # View function logs (from /functions dir)
```

### Code Generation
```bash
flutter pub run build_runner build --delete-conflicting-outputs
```

---

## Key Patterns

- **State management:** Provider for simple state, Riverpod (hooks_riverpod) for complex async state.
- **Responsive layout:** `flutter_screenutil` and `responsive_sizer` — always size relative to screen, not hardcoded pixels.
- **Models:** Use `freezed` + `json_serializable` for immutable data classes with `fromJson`/`toJson`.
- **Firestore writes:** Go through service classes in `lib/data/services/` — do not write Firestore calls directly in widgets.
- **Navigation:** Uses `Navigator` (not go_router). Auth routing is handled in `main.dart` based on auth state stream.
- **Deep links:** Handled via `app_links` package, wired in the service layer.
- **Admin features:** Gated by user role field in Firestore. Admin UI lives under `lib/Profile/Admin/`.

---

## Platform Support

- Android (primary target)
- iOS
- Web
- Windows / macOS (supported but not primary)

---

## Notes

- ML Kit and Maps packages are commented out — do not re-add without discussion.
- Firebase App Check is in **debug mode** — switch to production before releasing.
- Firebase Messaging requires device (not emulator) for full FCM testing.
