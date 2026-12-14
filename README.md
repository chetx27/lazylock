# LazyLock

> **Write it once. LazyLock keeps bringing it back until it's done.**

LazyLock is an offline-first, zero-auth Android task engine engineered around three laws:
1. **Sub-5-Second Capture** — deterministic local NLP parser with zero multi-field forms.
2. **One-Screen Decision Engine** — one Hero NOW card, Later Today, and a collapsed Overdue drawer.
3. **High-Friction Procrastination, Zero-Shame Recovery** — 3-snooze lock + 2-minute focus unlock with safe escape hatches.

## Phase 1 Setup

```bash
flutter create . --platforms=android --org=com.lazylock
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter run
```
