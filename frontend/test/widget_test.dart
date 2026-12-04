import 'package:flutter_test/flutter_test.dart';
import 'package:stark_vms_app/config/api_config.dart';
import 'package:stark_vms_app/main.dart';

void main() {
  testWidgets('the app boots and names the API it was built against', (
    tester,
  ) async {
    await tester.pumpWidget(const StarkVmsApp());
    await tester.pumpAndSettle();

    expect(find.text('Stark VMS'), findsOneWidget);
    expect(find.text('API: ${ApiConfig.baseUrl}'), findsOneWidget);
  });

  group('ApiConfig', () {
    test('the health probe sits beside the API root, not inside it', () {
      expect(ApiConfig.healthUrl, 'http://localhost:9001/actuator/health');
    });

    test('the default page size is one the backend will accept', () {
      expect(ApiConfig.defaultPageSize, lessThanOrEqualTo(ApiConfig.maxPageSize));
    });
  });
}
