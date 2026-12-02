import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'services/manager_api_service.dart';
import 'services/manager_push_service.dart';
import 'services/manager_reminder_service.dart';
import 'ui/manager_home_screen.dart';
import 'ui/manager_login_screen.dart';
import 'ui/watillo_splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Lance instantanément l'animation « Sceau Impulsion Prestige » pendant que SQLite/FCM démarrent en arrière-plan.
  runApp(const WatilloGerantApp());
}

Future<Widget> _bootstrapManagerApp() async {
  await initializeDateFormatting('fr_FR', null);

  final api = ManagerApiService();
  await api.initialize();
  await Future.wait([
    ManagerReminderService().initialize().catchError((_) {}),
    ManagerPushService().initialize().catchError((_) {}),
  ]);

  final session = await api.getStoredSession();
  if (session != null) {
    ManagerPushService().syncManagerSubscription(session.orgId);
    return ManagerHomeScreen(session: session);
  }
  return const ManagerLoginScreen();
}

class WatilloGerantApp extends StatelessWidget {
  const WatilloGerantApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Watillo Gérant',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1D4ED8),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      home: WatilloSplashScreen(
        resolveNextScreen: _bootstrapManagerApp,
        nextScreen: const ManagerLoginScreen(),
      ),
    );
  }
}
