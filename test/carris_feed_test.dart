import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:tcb_live/models/gtfs_models.dart';
import 'package:tcb_live/services/carris_api.dart';

void main() {
  test('tripsForShortName encontra trips da Carris', () async {
    const api = CarrisApi();
    final routesList = await api.fetchRoutes();
    final feed = GtfsFeed(
      stops: const {},
      routes: {for (final r in routesList) r.id: r},
      trips: <String, Trip>{},
      stopTimesByStop: <String, List<StopTime>>{},
      stopTimesByTrip: <String, List<StopTime>>{},
      tripsByStop: <String, Set<String>>{},
      calendar: <String, ServiceCalendar>{},
      calendarDates: <String, List<CalendarDateException>>{},
      shapes: <String, List<LatLng>>{},
    );
    final p = await api.fetchPattern('1001_0_2');
    feed.trips[p.id] = p.toTrip();
    final rs = feed.routesForShortName('1001');
    final ts = feed.tripsForShortName('1001');
    print('routes=${rs.length} trips=${ts.length} '
        'routeIds=${rs.map((r) => r.id).take(3)} tripRoute=${p.routeId}');
    expect(rs.isNotEmpty, true);
    expect(ts.isNotEmpty, true);
  });
}
