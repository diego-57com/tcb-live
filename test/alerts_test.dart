import 'package:flutter_test/flutter_test.dart';
import 'package:tcb_live/services/carris_api.dart';

void main() {
  test('alertas da Carris sao parseados', () async {
    const api = CarrisApi();
    final alerts = await api.fetchAlerts();
    print('alertas=${alerts.length} primeiro=${alerts.isNotEmpty ? alerts.first.title : "-"}');
    expect(alerts.isNotEmpty, true);
    expect(alerts.first.title.isNotEmpty, true);
  });
}
