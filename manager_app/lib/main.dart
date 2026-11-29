import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'services/manager_api_service.dart';
import 'services/manager_push_service.dart';
import 'services/manager_reminder_service.dart';
import 'ui/manager_home_screen.dart';
import 'ui/manager_login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR', null);

  final api = ManagerApiService();
  await api.initialize();
  await ManagerReminderService().initialize();
  await ManagerPushService().initialize();
  final session = await api.getStoredSession();
  if (session != null) {
    ManagerPushService().syncManagerSubscription(session.orgId);
  }

  runApp(WatilloGerantApp(initialSession: session));
}

class WatilloGerantApp extends StatelessWidget {
  final ManagerSession? initialSession;

  const WatilloGerantApp({super.key, this.initialSession});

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
      home: initialSession != null
          ? ManagerHomeScreen(session: initialSession!)
          : const ManagerLoginScreen(),
    );
  }
}
