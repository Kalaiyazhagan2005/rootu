import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load mobile/.env if present (gracefully fallback if not found in CI/tests)
  try {
    await dotenv.load(fileName: ".env");
  } catch (_) {}

  // Configure high-contrast transparent status bar for sleek modern mobile UI
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(const RootUApp());
}

class RootUApp extends StatelessWidget {
  const RootUApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RootU',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const SplashScreen(),
    );
  }
}
