# Workout

A personal, offline-first workout tracker for Android. Flutter writes straight
to Cloud Firestore, whose on-device cache is the offline store. Sign-in is
Google via Firebase Auth.

## Layout

| Path | What is in it |
| --- | --- |
| `lib/models.dart` | Data classes |
| `lib/stats.dart` | Weekly totals, records, last performance, 7-day average |
| `lib/store.dart` | Firestore reads and writes, the in-progress draft, export |
| `lib/screens/` | UI |
| `lib/device.dart` | Keep the screen on and vibrate, for the stopwatch |
| `assets/plan.json` | The Push, Pull and Legs routines behind "Add my plan" |
| `assets/exercises.json` | Exercise list, built by `tool/gen_exercises.py` |
| `firestore.rules` | Each user can reach only `users/{their uid}/**` |

Data under `users/{uid}/`: `workouts`, `routines`, `exercises` (custom only),
`lastPerf` (one per exercise, rewritten on every workout change) and `body`
(one per date). Stats are derived from the workouts and never stored.

Weeks run Monday to Sunday in Asia/Kolkata. A hard set is a ticked, non-warm-up
set with at least one rep, second or metre. Timed and carried sets add nothing
to reps or volume.

A device still on 1.0.0 reads timed and distance sets as weighted ones, and
saving an edit there drops the seconds and metres. Update every device.

## Run

```bash
flutter test
flutter run                 # against the real project
flutter build apk --release # signed with this machine's debug key
```

Against local emulators, with no real account or data involved:

```bash
firebase emulators:start
flutter run --dart-define=EMULATOR=true
```

Use an Android emulator for this (the app looks for the host at `10.0.2.2`), and
uninstall the app before switching back to the real project so test data does
not linger in the on-device cache. The installed Firebase CLI 13 runs the
emulators on Java 17; CLI 16 needs Java 25 for them.

## Releases

Pushing a version tag builds the APKs on GitHub Actions and attaches them to a
release:

| File | For |
| --- | --- |
| `workout-v1.0.0.apk` | Any phone (largest) |
| `workout-v1.0.0-arm64-v8a.apk` | Modern phones |
| `workout-v1.0.0-armeabi-v7a.apk` | Old 32-bit phones |
| `workout-v1.0.0-x86_64.apk` | x86 emulators and devices |

```bash
git tag v1.0.0
git push origin v1.0.0
```

It signs with the same key as local builds, which must be stored once as a
repository secret. Keep a backup of that file: without it, a new APK cannot
update the installed app.

```bash
base64 -i ~/.android/debug.keystore | gh secret set KEYSTORE_BASE64 -R kartikey321/workout-planner
```

A release has a higher build number than a local build, so uninstall the app
first if you want to put a local build over a release.

## Firebase

Project `workout-planner-5268e` (Spark plan), Firestore in `asia-south1`.

```bash
npx -y firebase-tools@latest deploy --only firestore,auth
```

Google sign-in only works for builds signed with a key whose SHA-1 is registered
on the Android app (`firebase apps:android:sha:list <appId>`).

## Exercise data

From [free-exercise-db](https://github.com/yuhonas/free-exercise-db), public
domain (`assets/exercises.LICENSE`). Stretching and cardio are left out.
