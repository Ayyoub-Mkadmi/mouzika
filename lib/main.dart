import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:mouzika/models/track.dart';
import 'package:mouzika/providers/music_player_provider.dart';
import 'package:mouzika/providers/theme_provider.dart';
import 'package:mouzika/screens/home_navigation.dart';
import 'package:provider/provider.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'theme/mouzika_theme.dart';
import 'services/listening_history.dart';
import 'services/personal_library.dart';
import 'services/playback_coordinator.dart';

Future<void> main() async {
  // Make main async

  WidgetsFlutterBinding.ensureInitialized(); // Ensure bindings are initialized
  await Firebase.initializeApp();

  // Initialize ThemeProvider *before* other initializations that might need it,
  // and definitely before runApp.
  final themeProvider = ThemeProvider();
  await themeProvider.init(); // Load the saved theme preference

  // Background audio initialization
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.example.mouzika.channel.audio',
    androidNotificationChannelName: 'Audio Playback',
    androidNotificationOngoing: true,
  );

  // Hive initialization
  final docs = await getApplicationDocumentsDirectory();
  await Hive.initFlutter(docs.path);
  Hive.registerAdapter(TrackAdapter());
  await Hive.openBox<Track>('tracks');
  await ListeningHistory.instance.initialize();
  await PersonalLibrary.instance.likedTracks();
  await PlaybackCoordinator().restoreQueue();

  runApp(
    MultiProvider(
      providers: [
        // Use ChangeNotifierProvider.value for the pre-initialized themeProvider
        ChangeNotifierProvider.value(value: themeProvider),
        // Keep other providers as they were
        ChangeNotifierProvider(create: (_) => MusicPlayerProvider()),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Access the themeProvider instance provided by MultiProvider
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Mouzika',
      theme: MouzikaTheme.light(),
      darkTheme: MouzikaTheme.dark(),
      themeMode: themeProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: const HomeNavigation(),
    );
  }
}
