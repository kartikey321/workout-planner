import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_config.dart';
import 'firebase_options.dart';
import 'models.dart';
import 'screens/home.dart';
import 'screens/sign_in.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Keep the whole history on the phone: stats are computed from it.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );
  // Must come after the settings above, which would otherwise undo it.
  if (useEmulator) {
    await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);
  }
  runApp(
    WorkoutApp(
      exercises: await Store.loadSeedExercises(),
      prefs: await SharedPreferences.getInstance(),
    ),
  );
}

class WorkoutApp extends StatefulWidget {
  const WorkoutApp({super.key, required this.exercises, required this.prefs});

  final List<Exercise> exercises;
  final SharedPreferences prefs;

  @override
  State<WorkoutApp> createState() => _WorkoutAppState();
}

class _WorkoutAppState extends State<WorkoutApp> {
  final _auth = FirebaseAuth.instance.authStateChanges();
  Store? _store;

  Store? _storeFor(User? user) {
    if (user?.uid != _store?.uid) {
      final old = _store;
      _store = user == null
          ? null
          : Store(
              FirebaseFirestore.instance,
              user.uid,
              widget.exercises,
              widget.prefs,
            );
      // Dispose once the screens using it are gone.
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    }
    return _store;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _auth,
      initialData: FirebaseAuth.instance.currentUser,
      builder: (context, snapshot) {
        final store = _storeFor(snapshot.data);
        // The navigator is keyed by user so no screen outlives a sign-out,
        // and the store sits above it so pushed screens can reach it.
        return MaterialApp(
          key: ValueKey(store?.uid),
          title: 'Workout',
          theme: ThemeData(colorSchemeSeed: Colors.teal),
          darkTheme: ThemeData(
            colorSchemeSeed: Colors.teal,
            brightness: Brightness.dark,
          ),
          builder: (context, child) =>
              store == null ? child! : StoreScope(store: store, child: child!),
          home: store == null ? const SignInScreen() : const HomeScreen(),
        );
      },
    );
  }
}

class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child})
    : super(notifier: store);

  /// Rebuilds the caller whenever the data changes.
  static Store of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// For callbacks and initState.
  static Store read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
