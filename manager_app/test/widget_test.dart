import 'package:flutter_test/flutter_test.dart';
import 'package:watillo_gerant/main.dart';
import 'package:watillo_gerant/services/manager_api_service.dart';

void main() {
  testWidgets('WatilloGerantApp login screen renders cleanly', (WidgetTester tester) async {
    await tester.pumpWidget(const WatilloGerantApp());
    expect(find.byType(WatilloGerantApp), findsOneWidget);
  });

  test('ManagerApiService.translateFraudReason maps all 6 anti-fraud codes in French', () {
    expect(
      ManagerApiService.translateFraudReason('FAKE_GPS_APP_INSTALLED'),
      contains('Fake GPS'),
    );
    expect(
      ManagerApiService.translateFraudReason('ROOT_HOOK_DETECTED'),
      contains('Magisk'),
    );
    expect(
      ManagerApiService.translateFraudReason('GPS_NETWORK_DIVERGENCE'),
      contains('réseau'),
    );
    expect(
      ManagerApiService.translateFraudReason('GNSS_SPOOF_ANOMALY'),
      contains('GNSS'),
    );
    expect(
      ManagerApiService.translateFraudReason('TELEPORT_SPEED_ANOMALY'),
      contains('Téléportation'),
    );
    expect(
      ManagerApiService.translateFraudReason('MOCK_GPS_DETECTED', 'Label personnalisé backend'),
      'Label personnalisé backend',
    );
    expect(
      ManagerApiService.translateFraudReason('FACE_DUPLICATE_ATTEMPT'),
      contains('visage'),
    );
    expect(
      ManagerApiService.translateFraudReason('DAY_REOPENED_EXCEPTION'),
      contains('Réouverture'),
    );
  });
}
