import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'models/employee_session.dart';
import 'services/offline_sync_service.dart';
import 'services/push_notification_service.dart';
import 'services/smart_reminder_service.dart';
import 'ui/enrollment_screen.dart';
import 'ui/main_navigation_screen.dart';
import 'ui/watillo_splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Lancement immédiat de l'interface animée pendant que l'initialisation SQLite/FCM s'exécute en parallèle.
  runApp(const PointageApp());
}

Future<Widget> _bootstrapEmployeeApp() async {
  await initializeDateFormatting('fr_FR', null);

  final syncService = OfflineSyncService();
  await syncService.initialize();

  final pushService = PushNotificationService();
  final reminderService = SmartReminderService();
  await Future.wait([
    pushService.initialize().catchError((_) {}),
    reminderService.initialize().catchError((_) {}),
  ]);

  final EmployeeSession? activeSession = await syncService.getStoredEmployeeSession();
  if (activeSession != null) {
    pushService.syncOrganizationSubscription(activeSession.orgId, employeeId: activeSession.id);
    reminderService.scheduleForSession(activeSession);
    return MainNavigationScreen(session: activeSession);
  }
  return const EnrollmentScreen();
}

class PointageApp extends StatelessWidget {
  const PointageApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Watillo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1D4ED8),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4F7FD),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      // Sceau Impulsion Prestige (#4 + #5) immédiat puis redirection vers l'espace pointage ou enrôlement
      home: WatilloSplashScreen(
        resolveNextScreen: _bootstrapEmployeeApp,
        nextScreen: const EnrollmentScreen(),
      ),
    );
  }
}
