# Focus Pulse

**Focus. Track. Thrive.**

Focus Pulse is a student productivity application built with Flutter and Firebase. It combines structured focus sessions, anti-cheat session integrity, study analytics, gamification, daily challenges, a real-time leaderboard, and nearby study-place discovery.

---

## Features

- **Focus Timer & Session Persistence**: 25, 45, and 60-minute presets plus custom durations, backed by monotonic `Stopwatch` timing and local restart recovery.
- **Anti-Cheat Session Integrity**: UUID `sessionId` idempotency keys, app lifecycle monitoring (`WidgetsBindingObserver`), multi-device session protection, and atomic Firestore transactions for XP awards.
- **Gamification & Daily Challenges**: XP rewards per completed 5-minute interval, streak multipliers, achievement badges, and rotating daily challenges.
- **Nearby Study Places**: Location-aware discovery of libraries, study centres, and cafés using `Geolocator`, Google Places API (New), and Haversine distance sorting, with list and Google Maps views.
- **Favourites & Reviews**: Offline-cached favourite study places (`users/{uid}/favourites/{placeId}`) and live 1–5 star student reviews (`places/{placeId}/reviews/{reviewId}`).
- **Progress Analytics & Leaderboard**: 7-day study bar chart (`fl_chart`), daily goal tracking, session history, and real-time Firestore leaderboard.
- **Authentication & Themes**: Firebase Email/Password authentication, Light/Dark/System themes, and responsive layouts.

---

## Tech Stack

- **Frontend**: Flutter, Dart, Material 3, Riverpod, GoRouter, `fl_chart`, `lottie`
- **Backend**: Firebase Authentication, Cloud Firestore, Firestore Security Rules
- **Location & Maps**: `geolocator`, `google_maps_flutter`, Google Places API (New)
- **Local Persistence**: `shared_preferences`, Firestore offline persistence

---

## Setup & Running

### 1. Prerequisites
- Flutter SDK (`>=3.50.0`)
- Firebase CLI & FlutterFire CLI

### 2. Clone the Repository
```bash
git clone https://github.com/SaadNafees007/focus-pulse.git
cd focus-pulse
```

### 3. Install Dependencies
```bash
flutter pub get
```

### 4. Firebase Configuration
The project is configured for Firebase (`lib/firebase_options.dart`, `firestore.rules`, `firestore.indexes.json`). To deploy Firestore rules and indexes:
```bash
firebase use focus-pulse-1
firebase deploy --only firestore:rules,firestore:indexes
```

### 5. Run the App
Provide your Google Places API key via `--dart-define`:
```bash
flutter run --dart-define=PLACES_API_KEY=YOUR_PLACES_API_KEY
```

### 6. Run Tests & Analysis
```bash
flutter analyze
flutter test
```

---

## Author & Ownership

**Saad Nafees** ([@SaadNafees007](https://github.com/SaadNafees007)) — Sole Creator, Owner, and Maintainer of **Focus Pulse**.

All rights reserved.
