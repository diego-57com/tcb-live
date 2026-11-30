import 'package:flutter_test/flutter_test.dart';
import 'package:tcb_live/services/carris_api.dart';

void main() {
  test('pattern da Carris e convertido corretamente', () async {
    const api = CarrisApi();
    final p = await api.fetchPattern('1001_0_2');
    print('id=${p.id} route=${p.routeId} shape=${p.shapeId} '
        'stops=${p.path.length} trips=${p.tripIds.length} '
        'headsign=${p.headsign} direction=${p.directionId}');
    expect(p.id, '1001_0_2');
    expect(p.routeId, '1001_0');
    expect(p.lineId, '1001');
    expect(p.path.isNotEmpty, true);
  });
}
