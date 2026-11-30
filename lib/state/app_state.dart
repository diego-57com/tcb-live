import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models/carris_models.dart';
import '../models/gtfs_models.dart';
import '../models/vehicle.dart';
import '../services/carris_api.dart';
import '../services/departure_engine.dart';
import '../services/gtfs_repository.dart';
import '../services/location_service.dart';
import '../services/realtime_source.dart';
import '../services/settings_store.dart';

/// Centro por omissão: Barreiro.
const LatLng kDefaultCenter = LatLng(38.6526, -9.0748);

/// Rede de transportes ativa.
enum TransitNetwork { tcb, carris }

extension TransitNetworkLabel on TransitNetwork {
  String get label => this == TransitNetwork.tcb
      ? 'TCB — Barreiro'
      : 'Carris Metropolitana';
}

/// Estado global da app (provider).
class AppState extends ChangeNotifier {
  AppState();

  final GtfsRepository _repository = GtfsRepository();
  final LocationService _location = LocationService();
  final CarrisApi _carris = const CarrisApi();

  GtfsFeed? feed;
  bool loading = true;

  /// Rede atual (TCB ou Carris Metropolitana).
  TransitNetwork network = TransitNetwork.tcb;

  /// Cache de padrões e shapes da Carris, carregados sob procura.
  final Map<String, CarrisPattern> _carrisPatterns = {};
  final Map<String, List<LatLng>> _carrisShapes = {};
  List<Map<String, dynamic>>? _carrisLines;
  String? error;

  List<LiveVehicle> vehicles = const [];
  bool vehiclesLoading = false;
  String? realtimeError;

  SettingsStore? _settings;
  Set<String> _favorites = const {};

  // Configuração do tempo real (o utilizador preenche na app).
  String realtimeUrl = '';
  bool realtimeEnabled = false;
  List<String> realtimeArrayPath = const [];
  String latField = 'lat';
  String lonField = 'lon';
  String bearingField = 'bearing';
  String headsignField = 'headsign';
  String colorField = '';

  /// Intervalo de atualização do tempo real (segundos).
  int refreshSeconds = 10;

  LatLng? currentLocation;

  Timer? _pollTimer;
  StreamSubscription<Position>? _locationSub;

  /// Se a localização do dispositivo deve ser atualizada continuamente no mapa.
  bool locationTracking = false;

  Set<String> get favorites => _favorites;

  List<Stop> get favoriteStops {
    final f = feed;
    if (f == null) return const [];
    return _favorites.map((id) => f.stops[id]).whereType<Stop>().toList();
  }

  Future<void> init() async {
    _settings = await SettingsStore.load();
    _favorites = _settings!.favoriteStopIds;
    realtimeUrl = _settings!.realtimeUrl ?? '';
    realtimeEnabled = _settings!.realtimeEnabled;
    realtimeArrayPath = _settings!.arrayPath;
    latField = _settings!.latField;
    lonField = _settings!.lonField;
    bearingField = _settings!.bearingField;
    headsignField = _settings!.headsignField;
    colorField = _settings!.colorField;
    refreshSeconds = _settings!.refreshSeconds;
    locationTracking = _settings!.locationTracking;
    network = _settings!.activeNetwork == 'carris'
        ? TransitNetwork.carris
        : TransitNetwork.tcb;

    await loadGtfs();
    if (realtimeEnabled && realtimeUrl.isNotEmpty) {
      startRealtimePolling();
    }
    if (locationTracking) {
      startLocationTracking();
    }
  }

  Future<void> loadGtfs() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      feed = network == TransitNetwork.tcb
          ? await _repository.load()
          : await _loadCarrisFeed();
    } catch (e) {
      error = 'Não foi possível carregar os dados da ${network.label}.\n$e';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Constrói um [GtfsFeed] leve a partir das APIs JSON da Carris.
  /// O GTFS oficial (~1 GB) é impraticável num telemóvel.
  Future<GtfsFeed> _loadCarrisFeed() async {
    final results = await Future.wait([
      _carris.fetchStops(),
      _carris.fetchRoutes(),
    ]);
    final stopsList = results[0] as List<Stop>;
    final routesList = results[1] as List<GtfsRoute>;

    _carrisPatterns.clear();
    _carrisShapes.clear();

    return GtfsFeed(
      stops: {for (final s in stopsList) s.id: s},
      routes: {for (final r in routesList) r.id: r},
      trips: const {},
      stopTimesByStop: const {},
      stopTimesByTrip: const {},
      tripsByStop: const {},
      calendar: const {},
      calendarDates: const {},
      shapes: const {},
    );
  }

  /// Troca a rede ativa e recarrega dados e posições.
  Future<void> setNetwork(TransitNetwork n) async {
    if (n == network) return;
    network = n;
    await _settings?.setActiveNetwork(n == TransitNetwork.tcb ? 'tcb' : 'carris');

    stopRealtimePolling();
    vehicles = const [];
    realtimeError = null;
    realtimeEnabled = n == TransitNetwork.carris;
    if (n == TransitNetwork.carris) {
      realtimeUrl = '$kCarrisBaseUrl/vehicles';
      latField = 'lat';
      lonField = 'lon';
      bearingField = 'bearing';
      headsignField = 'headsign';
      colorField = '';
    }

    notifyListeners();
    await loadGtfs();
    if (n == TransitNetwork.carris) {
      startRealtimePolling();
      await refreshVehicles();
    }
  }

  bool isFavorite(String stopId) => _favorites.contains(stopId);

  Future<void> toggleFavorite(String stopId) async {
    final fav = !_favorites.contains(stopId);
    fav ? _favorites.add(stopId) : _favorites.remove(stopId);
    notifyListeners();
    await _settings?.setFavorite(stopId, fav);
  }

  Future<void> setRealtimeConfig({
    required String url,
    required bool enabled,
    List<String>? arrayPath,
    String? latField,
    String? lonField,
    String? bearingField,
    String? headsignField,
    String? colorField,
  }) async {
    realtimeUrl = url;
    realtimeEnabled = enabled;
    if (arrayPath != null) realtimeArrayPath = arrayPath;
    if (latField != null) this.latField = latField;
    if (lonField != null) this.lonField = lonField;
    if (bearingField != null) this.bearingField = bearingField;
    if (headsignField != null) this.headsignField = headsignField;
    if (colorField != null) this.colorField = colorField;

    await _settings?.setRealtimeUrl(url);
    await _settings?.setRealtimeEnabled(enabled);
    await _settings?.setArrayPath(realtimeArrayPath);
    await _settings?.setLatField(this.latField);
    await _settings?.setLonField(this.lonField);
    await _settings?.setBearingField(this.bearingField);
    await _settings?.setHeadsignField(this.headsignField);
    await _settings?.setColorField(this.colorField);

    if (enabled && url.isNotEmpty) {
      startRealtimePolling();
      await refreshVehicles();
    } else {
      stopRealtimePolling();
      vehicles = const [];
      realtimeError = null;
      notifyListeners();
    }
  }

  Future<void> setRefreshSeconds(int seconds) async {
    refreshSeconds = seconds.clamp(3, 120);
    await _settings?.setRefreshSeconds(refreshSeconds);
    if (realtimeEnabled) startRealtimePolling();
    notifyListeners();
  }

  void startRealtimePolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(Duration(seconds: refreshSeconds), (_) {
      refreshVehicles();
    });
  }

  void stopRealtimePolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> refreshVehicles() async {
    if (network == TransitNetwork.carris) {
      if (vehiclesLoading) return;
      vehiclesLoading = true;
      notifyListeners();
      try {
        vehicles = await _carris.fetchVehicles();
        realtimeError = null;
      } catch (e) {
        realtimeError = 'Tempo real indisponível: $e';
      } finally {
        vehiclesLoading = false;
        notifyListeners();
      }
      return;
    }
    if (realtimeUrl.isEmpty) return;
    if (vehiclesLoading) return;
    vehiclesLoading = true;
    notifyListeners();
    try {
      final source = JsonVehiclesSource(JsonVehiclesConfig(
        url: realtimeUrl,
        arrayPath: realtimeArrayPath,
        latField: latField,
        lonField: lonField,
        bearingField: bearingField,
        headsignField: headsignField,
        routeColorField: colorField.isEmpty ? null : colorField,
      ));
      vehicles = await source.fetch();
      realtimeError = null;
    } catch (e) {
      realtimeError = 'Tempo real indisponível: $e';
    } finally {
      vehiclesLoading = false;
      notifyListeners();
    }
  }

  /// Veículos cujo `routeName` (nº da carreira) corresponde ao número dado.
  List<LiveVehicle> vehiclesForRouteNumber(String number) {
    return vehicles
        .where((v) => (v.routeName ?? '').trim() == number.trim())
        .toList();
  }

  // ---- Carris Metropolitana ------------------------------------------------

  /// Obtém (com cache) um padrão/variante da Carris.
  Future<CarrisPattern?> carrisPattern(String id) async {
    final cached = _carrisPatterns[id];
    if (cached != null) return cached;
    try {
      final p = await _carris.fetchPattern(id);
      _carrisPatterns[id] = p;
      return p;
    } catch (_) {
      return null;
    }
  }

  /// Obtém (com cache) os pontos de um shape da Carris.
  Future<List<LatLng>> carrisShape(String id) async {
    final cached = _carrisShapes[id];
    if (cached != null) return cached;
    try {
      final s = await _carris.fetchShape(id);
      _carrisShapes[id] = s;
      return s;
    } catch (_) {
      return const [];
    }
  }

  /// Padrões (variantes) de uma linha da Carris.
  Future<List<CarrisPattern>> carrisPatternsForLine(String lineId) async {
    _carrisLines ??= await _carris.fetchLines();
    final line = _carrisLines!.firstWhere(
      (l) => l['id'].toString() == lineId,
      orElse: () => <String, dynamic>{},
    );
    final ids = (line['pattern_ids'] as List?) ?? const [];
    final out = <CarrisPattern>[];
    for (final id in ids) {
      final p = await carrisPattern(id.toString());
      if (p != null) out.add(p);
    }
    return out;
  }

  /// Carrega os padrões de uma linha para dentro do [feed], para que os ecrãs
  /// de carreira reutilizem a lógica existente (trips, shapes e paragens).
  Future<void> ensureCarrisPatternsInFeed(String lineId) async {
    final f = feed;
    if (f == null || network != TransitNetwork.carris) return;
    final patterns = await carrisPatternsForLine(lineId);
    for (final p in patterns) {
      f.trips[p.id] = p.toTrip();
      final times = p.toStopTimes();
      f.stopTimesByTrip[p.id] = times;
      for (final st in times) {
        (f.stopTimesByStop[st.stopId] ??= <StopTime>[]).add(st);
        (f.tripsByStop[st.stopId] ??= <String>{}).add(p.id);
      }
      if (p.shapeId != null) {
        final shape = await carrisShape(p.shapeId!);
        if (shape.isNotEmpty) f.shapes[p.shapeId!] = shape;
      }
    }
    notifyListeners();
  }

  /// Próximas chegadas de uma paragem da Carris, com estimativas em tempo real.
  Future<List<Departure>> carrisDepartures(String stopId) async {
    try {
      final arrivals = await _carris.fetchArrivals(stopId);
      final f = feed;
      final now = DateTime.now();
      final nowSec = now.hour * 3600 + now.minute * 60 + now.second;
      final out = <Departure>[];

      for (final a in arrivals) {
        final sec = a.departureSeconds;
        if (sec < 0) continue;
        if (sec < nowSec - 60) continue;
        if (sec - nowSec > 7200) continue;

        GtfsRoute? route;
        if (f != null) {
          for (final r in f.routes.values) {
            if (r.shortName == a.lineId) {
              route = r;
              break;
            }
          }
        }
        route ??= GtfsRoute(
          id: a.lineId,
          shortName: a.lineId,
          longName: a.headsign,
        );

        out.add(Departure(
          trip: Trip(
            id: a.tripId,
            routeId: a.routeId ?? a.lineId,
            serviceId: 'carris',
            headsign: a.headsign,
          ),
          route: route,
          departureSeconds: sec,
        ));
      }
      out.sort((x, y) => x.departureSeconds.compareTo(y.departureSeconds));
      return out.take(20).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> locateMe() async {
    final p = await _location.currentPosition();
    if (p != null) {
      currentLocation = p;
      notifyListeners();
      return true;
    }
    return false;
  }

  List<Stop> nearestStops(LatLng origin, {int limit = 15}) {
    final f = feed;
    if (f == null) return const [];
    return _location.nearestStops(f, origin, limit: limit);
  }

  /// Ativa/desativa o acompanhamento contínuo da localização no mapa.
  Future<void> setLocationTracking(bool v) async {
    locationTracking = v;
    await _settings?.setLocationTracking(v);
    if (v) {
      startLocationTracking();
    } else {
      stopLocationTracking();
    }
    notifyListeners();
  }

  void startLocationTracking() {
    stopLocationTracking();
    final ok = _location.requestTrackingPermission();
    ok.then((granted) {
      if (!granted) return;
      _location.startTracking((p) {
        currentLocation = p;
        notifyListeners();
      });
    });
  }

  void stopLocationTracking() {
    _location.stopTracking();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    stopLocationTracking();
    super.dispose();
  }
}
