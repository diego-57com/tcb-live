import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../models/carris_models.dart';
import '../models/gtfs_models.dart';
import '../models/service_alert.dart';
import '../models/vehicle.dart';

/// URL base da API pública da Carris Metropolitana.
const String kCarrisBaseUrl = 'https://api.carrismetropolitana.pt/v2';

/// Cliente da API JSON da Carris Metropolitana (Alternativa ao GTFS de ~1 GB,
/// que é impraticável num telemóvel).
class CarrisApi {
  const CarrisApi({this.baseUrl = kCarrisBaseUrl});

  final String baseUrl;

  Future<dynamic> _get(String path) async {
    final resp = await http
        .get(Uri.parse('$baseUrl$path'))
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode != 200) {
      throw Exception('Carris HTTP ${resp.statusCode} em $path');
    }
    return jsonDecode(utf8.decode(resp.bodyBytes));
  }

  /// Todas as paragens da rede (≈12 700).
  Future<List<Stop>> fetchStops() async {
    final data = await _get('/stops') as List;
    return data.whereType<Map>().map((m) {
      return Stop(
        id: m['id'].toString(),
        name: (m['long_name'] ?? m['short_name'] ?? '').toString().trim(),
        lat: (m['lat'] as num?)?.toDouble() ?? 0,
        lon: (m['lon'] as num?)?.toDouble() ?? 0,
        code: (m['short_name'] as String?)?.trim().isEmpty ?? true
            ? null
            : m['short_name'] as String,
      );
    }).toList();
  }

  /// Rotas (variantes). O `short_name` é o número da linha.
  Future<List<GtfsRoute>> fetchRoutes() async {
    final data = await _get('/routes') as List;
    return data.whereType<Map>().map((m) {
      return GtfsRoute(
        id: m['id'].toString(),
        shortName: (m['short_name'] ?? m['line_id'] ?? '').toString().trim(),
        longName: (m['long_name'] ?? '').toString().trim(),
        color: _hex(m['color']),
        textColor: _hex(m['text_color']),
      );
    }).toList();
  }

  /// Linhas: devolvemos os mapas para aceder a `pattern_ids`, `color`, etc.
  Future<List<Map<String, dynamic>>> fetchLines() async {
    final data = await _get('/lines') as List;
    return data
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();
  }

  /// Um padrão (variante) com percurso, horários e shape.
  Future<CarrisPattern> fetchPattern(String id) async {
    // A API devolve um array com um unico elemento, nao um objeto simples.
    final decoded = await _get('/patterns/${Uri.encodeComponent(id)}');
    final m = decoded is List
        ? (decoded.isNotEmpty ? decoded.first as Map : const <dynamic, dynamic>{})
        : decoded as Map;
    final path = <CarrisPathStop>[];
    final rawPath = (m['path'] as List?) ?? const [];

    // Tempos da primeira viagem do padrão (são todos iguais no GTFS da Carris).
    final trips = (m['trips'] as List?) ?? const [];
    final firstSchedule = trips.isNotEmpty
        ? ((trips.first as Map)['schedule'] as List?) ?? const []
        : const <dynamic>[];
    final secondsByStop = <String, int>{};
    for (final s in firstSchedule) {
      if (s is! Map) continue;
      secondsByStop[s['stop_id'].toString()] = _timeToSeconds(s['arrival_time'] ?? '');
    }

    for (final p in rawPath) {
      if (p is! Map) continue;
      final stopId = p['stop_id']?.toString();
      if (stopId == null || stopId.isEmpty) continue;
      path.add(CarrisPathStop(
        stopId: stopId,
        seconds: secondsByStop[stopId] ?? 0,
      ));
    }

    final tripIds = <String>[];
    for (final t in trips) {
      if (t is! Map) continue;
      for (final id in ((t['trip_ids'] as List?) ?? const [])) {
        tripIds.add(id.toString());
      }
    }

    return CarrisPattern(
      id: m['id'].toString(),
      lineId: (m['line_id'] ?? '').toString(),
      routeId: (m['route_id'] ?? '').toString(),
      headsign: (m['headsign'] ?? '').toString().trim(),
      directionId: m['direction_id'] == null ? null : (m['direction_id'] as num).toInt(),
      shapeId: m['shape_id']?.toString(),
      path: path,
      tripIds: tripIds,
    );
  }

  /// Pontos de um shape (GeoJSON simplificado para LatLng).
  Future<List<LatLng>> fetchShape(String id) async {
    final m = await _get('/shapes/${Uri.encodeComponent(id)}') as Map;
    final points = (m['points'] as List?) ?? const [];
    final indexed = <int, LatLng>{};
    for (final p in points) {
      if (p is! Map) continue;
      final lat = (p['shape_pt_lat'] as num?)?.toDouble();
      final lon = (p['shape_pt_lon'] as num?)?.toDouble();
      final seq = (p['shape_pt_sequence'] as num?)?.toInt() ?? 0;
      if (lat == null || lon == null) continue;
      indexed[seq] = LatLng(lat, lon);
    }
    final keys = indexed.keys.toList()..sort();
    return keys.map((k) => indexed[k]!).toList();
  }

  /// Posições em tempo real (≈1 000 veículos).
  Future<List<LiveVehicle>> fetchVehicles() async {
    final data = await _get('/vehicles') as List;
    return data.whereType<Map>().map((m) {
      return LiveVehicle(
        id: m['id'].toString(),
        lat: (m['lat'] as num?)?.toDouble() ?? 0,
        lon: (m['lon'] as num?)?.toDouble() ?? 0,
        routeId: m['route_id']?.toString(),
        routeName: m['line_id']?.toString(),
        headsign: null,
        routeColor: null,
        bearing: (m['bearing'] as num?)?.toDouble(),
        speedKmh: (m['speed'] as num?)?.toDouble(),
        tripId: m['trip_id']?.toString(),
        directionId: m['direction_id'] == null
            ? null
            : (m['direction_id'] as num).toInt(),
        updatedAt: m['timestamp'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((m['timestamp'] as num).toInt()),
      );
    }).toList();
  }

  /// Avisos de serviço ativos (GTFS-RT em JSON).
  Future<List<ServiceAlert>> fetchAlerts() async {
    final data = await _get('/alerts') as List;
    return data.whereType<Map>().toList().asMap().entries.map((entry) {
      final i = entry.key;
      final m = entry.value;
      String translate(dynamic node) {
        final translations = (node?['translation'] as List?) ?? const [];
        for (final t in translations) {
          if (t is Map && (t['language'] == 'pt' || t['language'] == 'pt-PT')) {
            return (t['text'] ?? '').toString();
          }
        }
        if (translations.isNotEmpty && translations.first is Map) {
          return (translations.first['text'] ?? '').toString();
        }
        return '';
      }

      final periods = (m['active_period'] as List?) ?? const [];
      final first = periods.isNotEmpty && periods.first is Map ? periods.first : null;
      final lineIds = <String>[];
      for (final e in ((m['informed_entity'] as List?) ?? const [])) {
        if (e is Map && e['route_id'] != null) lineIds.add(e['route_id'].toString());
      }

      return ServiceAlert(
        id: (m['id'] ?? 'alert-$i').toString(),
        title: translate(m['header_text']),
        description: translate(m['description_text']),
        effect: (m['effect'] ?? 'UNKNOWN_EFFECT').toString(),
        cause: (m['cause'] ?? 'UNKNOWN_CAUSE').toString(),
        lineIds: lineIds,
        start: first?['start'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((first!['start'] as num).toInt() * 1000),
        end: first?['end'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((first!['end'] as num).toInt() * 1000),
      );
    }).toList();
  }

  /// Próximas chegadas de uma paragem (com estimativas em tempo real).
  Future<List<CarrisArrival>> fetchArrivals(String stopId) async {
    final data = await _get('/arrivals/by_stop/${Uri.encodeComponent(stopId)}') as List;
    return data.whereType<Map>().map((m) {
      return CarrisArrival(
        lineId: (m['line_id'] ?? '').toString(),
        headsign: (m['headsign'] ?? '').toString().trim(),
        scheduled: _unixToSeconds(m['scheduled_arrival_unix']),
        estimated: m['estimated_arrival_unix'] == null
            ? null
            : _unixToSeconds(m['estimated_arrival_unix']),
        observed: m['observed_arrival_unix'] == null
            ? null
            : _unixToSeconds(m['observed_arrival_unix']),
        stopSequence: (m['stop_sequence'] as num?)?.toInt() ?? 0,
        tripId: (m['trip_id'] ?? '').toString(),
        routeId: m['route_id']?.toString(),
        shapeId: null,
        directionId: m['direction_id'] == null
            ? null
            : (m['direction_id'] as num).toInt(),
      );
    }).toList();
  }

  static int _timeToSeconds(String t) {
    final parts = t.split(':');
    if (parts.length < 2) return 0;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    final s = parts.length > 2 ? (int.tryParse(parts[2]) ?? 0) : 0;
    return h * 3600 + m * 60 + s;
  }

  static int _unixToSeconds(dynamic v) {
    if (v == null) return 0;
    final dt = DateTime.fromMillisecondsSinceEpoch((v as num).toInt() * 1000);
    return dt.hour * 3600 + dt.minute * 60 + dt.second;
  }

  static String? _hex(dynamic v) {
    if (v == null) return null;
    final s = v.toString().replaceFirst('#', '').trim();
    return s.length == 6 ? s : null;
  }
}
