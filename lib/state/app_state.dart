import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models/carris_models.dart';
import '../models/gtfs_models.dart';
import '../models/service_alert.dart';
import '../models/vehicle.dart';
import '../services/carris_api.dart';
import '../services/departure_engine.dart';
import '../services/gtfs_repository.dart';
import '../services/location_service.dart';
import '../services/realtime_source.dart';
import '../services/settings_store.dart';

/// Centro por omissão: Barreiro.
const LatLng kDefaultCenter = LatLng(38.6526, -9.0748);

/// Rede de transportes suportada.
enum TransitNetwork { tcb, carris }

/// Resultado de uma pesquisa global (paragem ou carreira).
class SearchResult {
  const SearchResult({required this.network, this.stop, this.route});

  final TransitNetwork network;
  final Stop? stop;
  final GtfsRoute? route;

  bool get isStop => stop != null;

  String get title => stop?.name ?? route?.displayName ?? '';

  String get subtitle {
    if (stop != null) {
      final code = stop!.code ?? stop!.id;
      return '${network.shortLabel} · Paragem $code';
    }
    return '${network.shortLabel} · ${route!.longName}';
  }
}

extension TransitNetworkUi on TransitNetwork {
  String get label => this == TransitNetwork.tcb
      ? 'TCB — Barreiro'
      : 'Carris Metropolitana';

  String get shortLabel => this == TransitNetwork.tcb ? 'TCB' : 'Carris';

  /// Cor de destaque da rede (verde TCB / azul Carris).
  int get colorValue => this == TransitNetwork.tcb ? 0xFF0B7A4E : 0xFF1565C0;
}

/// Estado de uma rede: dados estáticos e posições em tempo real.
class NetworkState {
  NetworkState(this.network);

  final TransitNetwork network;

  GtfsFeed? feed;
  bool loading = false;
  String? error;

  List<LiveVehicle> vehicles = const [];
  bool vehiclesLoading = false;
  String? realtimeError;
}

/// Estado global da app (provider). Mantém AMBAS as redes carregadas em simultâneo.
class AppState extends ChangeNotifier {
  AppState();

  final GtfsRepository _repository = GtfsRepository();
  final LocationService _location = LocationService();
  final CarrisApi _carris = const CarrisApi();

  final Map<TransitNetwork, NetworkState> _networks = {
    TransitNetwork.tcb: NetworkState(TransitNetwork.tcb),
    TransitNetwork.carris: NetworkState(TransitNetwork.carris),
  };

  NetworkState stateFor(TransitNetwork n) => _networks[n]!;
  GtfsFeed? feedFor(TransitNetwork n) => _networks[n]!.feed;
  List<LiveVehicle> vehiclesFor(TransitNetwork n) => List.unmodifiable(_networks[n]!.vehicles);

  /// Todas as posições de todas as redes.
  List<LiveVehicle> get vehicles => [
        ..._networks[TransitNetwork.tcb]!.vehicles,
        ..._networks[TransitNetwork.carris]!.vehicles,
      ];

  bool get loading => _networks.values.any((s) => s.loading);

  /// Primeiro erro encontrado, para o ecrã de carregamento.
  String? get error {
    for (final s in _networks.values) {
      if (s.error != null) return s.error;
    }
    return null;
  }

  bool get vehiclesLoading => _networks.values.any((s) => s.vehiclesLoading);

  String? get realtimeError {
    for (final s in _networks.values) {
      if (s.realtimeError != null) return s.realtimeError;
    }
    return null;
  }

  /// Cache de padrões e shapes da Carris, carregados sob procura.
  final Map<String, CarrisPattern> _carrisPatterns = {};
  final Map<String, List<LatLng>> _carrisShapes = {};
  List<Map<String, dynamic>>? _carrisLines;

  SettingsStore? _settings;
  Set<String> _favorites = const {};

  // Configuração do tempo real da TCB (a Carris usa a API pública).
  String realtimeUrl = '';
  bool realtimeEnabled = false;
  List<String> realtimeArrayPath = const [];
  String latField = 'lat';
  String lonField = 'lon';
  String bearingField = 'bearing';
  String headsignField = 'headsign';
  String colorField = '';

  int refreshSeconds = 10;

  LatLng? currentLocation;

  Timer? _pollTimer;
  bool _disposed = false;
  bool locationTracking = false;

  /// Preferências de aparência e mapa.
  ThemeMode themeMode = ThemeMode.system;
  bool showStopsTcb = true;
  bool showStopsCarris = false;
  bool showVehiclesTcb = true;
  bool showVehiclesCarris = true;
  int maxMapStops = 800;
  bool autoCenter = false;
  bool showAlerts = true;

  /// Avisos de serviço e momento da última atualização das posições.
  List<ServiceAlert> alerts = const [];
  bool alertsLoading = false;
  String? alertsError;
  DateTime? lastVehicleUpdate;

  Set<String> get favorites => _favorites;

  static String favoriteKey(TransitNetwork n, String id) => '${n.name}:$id';

  bool isFavorite(TransitNetwork n, String id) =>
      _favorites.contains(favoriteKey(n, id)) ||
      (n == TransitNetwork.tcb && _favorites.contains(id));

  List<Stop> get favoriteStops {
    final out = <Stop>[];
    for (final n in TransitNetwork.values) {
      final f = feedFor(n);
      if (f == null) continue;
      for (final s in f.stops.values) {
        if (isFavorite(n, s.id)) out.add(s);
      }
    }
    return out;
  }

  /// Todas as paragens das duas redes.
  List<Stop> allStops() => [
        ...(_networks[TransitNetwork.tcb]!.feed?.stops.values ?? const <Stop>[]),
        ...(_networks[TransitNetwork.carris]!.feed?.stops.values ?? const <Stop>[]),
      ];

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
    themeMode = _themeModeFromString(_settings!.themeMode);
    showStopsTcb = _settings!.showStopsTcb;
    showStopsCarris = _settings!.showStopsCarris;
    showVehiclesTcb = _settings!.showVehiclesTcb;
    showVehiclesCarris = _settings!.showVehiclesCarris;
    maxMapStops = _settings!.maxMapStops;
    autoCenter = _settings!.autoCenter;
    showAlerts = _settings!.showAlerts;

    // Ambas as redes são carregadas ao mesmo tempo.
    await Future.wait([
      loadNetwork(TransitNetwork.tcb),
      loadNetwork(TransitNetwork.carris),
    ]);

    startRealtimePolling();
    if (locationTracking) startLocationTracking();
    if (showAlerts) loadAlerts();
  }

  static ThemeMode _themeModeFromString(String v) => switch (v) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  /// Aplica e persiste o tema escolhido pelo utilizador.
  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    await _settings?.setThemeMode(mode.name);
    notifyListeners();
  }

  /// Atualiza e persiste uma camada do mapa.
  Future<void> setMapLayer({
    bool? tcbStops,
    bool? carrisStops,
    bool? tcbVehicles,
    bool? carrisVehicles,
    int? maxStops,
    bool? centerOnLocation,
    bool? alertsVisible,
  }) async {
    if (tcbStops != null) {
      showStopsTcb = tcbStops;
      await _settings?.setShowStopsTcb(tcbStops);
    }
    if (carrisStops != null) {
      showStopsCarris = carrisStops;
      await _settings?.setShowStopsCarris(carrisStops);
    }
    if (tcbVehicles != null) {
      showVehiclesTcb = tcbVehicles;
      await _settings?.setShowVehiclesTcb(tcbVehicles);
    }
    if (carrisVehicles != null) {
      showVehiclesCarris = carrisVehicles;
      await _settings?.setShowVehiclesCarris(carrisVehicles);
    }
    if (maxStops != null) {
      maxMapStops = maxStops.clamp(100, 3000);
      await _settings?.setMaxMapStops(maxMapStops);
    }
    if (centerOnLocation != null) {
      autoCenter = centerOnLocation;
      await _settings?.setAutoCenter(centerOnLocation);
    }
    if (alertsVisible != null) {
      showAlerts = alertsVisible;
      await _settings?.setShowAlerts(alertsVisible);
      if (alertsVisible) loadAlerts();
    }
    notifyListeners();
  }

  /// Carrega os avisos de serviço da Carris.
  Future<void> loadAlerts() async {
    alertsLoading = true;
    alertsError = null;
    notifyListeners();
    try {
      final all = await _carris.fetchAlerts();
      alerts = all.where((a) => a.isActive).toList();
    } catch (e) {
      alertsError = 'Não foi possível carregar os avisos: $e';
      alerts = const [];
    } finally {
      alertsLoading = false;
      notifyListeners();
    }
  }

  /// Pesquisa global em paragens e carreiras das duas redes.
  List<SearchResult> search(String raw) {
    final q = _normalize(raw.trim());
    if (q.isEmpty) return const [];
    final out = <SearchResult>[];
    for (final n in TransitNetwork.values) {
      final f = feedFor(n);
      if (f == null) continue;
      for (final s in f.stops.values) {
        if (_normalize(s.name).contains(q) ||
            (s.code ?? '').toLowerCase().contains(q)) {
          out.add(SearchResult(network: n, stop: s));
          if (out.length >= 40) return out;
        }
      }
      for (final r in f.routes.values) {
        if (_normalize(r.displayName).contains(q) ||
            _normalize(r.longName).contains(q)) {
          out.add(SearchResult(network: n, route: r));
          if (out.length >= 40) return out;
        }
      }
    }
    return out;
  }

  static String _normalize(String s) {
    const map = {
      'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
      'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
      'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c',
    };
    var out = s.toLowerCase();
    map.forEach((k, v) => out = out.replaceAll(k, v));
    return out;
  }

  Future<void> loadNetwork(TransitNetwork n) async {
    final state = stateFor(n);
    state.loading = true;
    state.error = null;
    notifyListeners();
    try {
      state.feed = n == TransitNetwork.tcb
          ? await _repository.load()
          : await _loadCarrisFeed();
    } catch (e) {
      state.error = 'Não foi possível carregar ${n.label}.\n$e';
    } finally {
      state.loading = false;
      notifyListeners();
    }
  }

  /// Recarrega uma rede (usado pelo botão "Recarregar dados").
  Future<void> reloadNetwork(TransitNetwork n) => loadNetwork(n);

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
    _carrisLines = null;

    // Os mapas tem de ser mutaveis: ensureCarrisPatternsInFeed adiciona
    // trips, stop_times e shapes quando o utilizador abre uma carreira.
    return GtfsFeed(
      stops: {for (final s in stopsList) s.id: s},
      routes: {for (final r in routesList) r.id: r},
      trips: <String, Trip>{},
      stopTimesByStop: <String, List<StopTime>>{},
      stopTimesByTrip: <String, List<StopTime>>{},
      tripsByStop: <String, Set<String>>{},
      calendar: <String, ServiceCalendar>{},
      calendarDates: <String, List<CalendarDateException>>{},
      shapes: <String, List<LatLng>>{},
    );
  }

  bool isFavoriteStop(TransitNetwork n, String id) => isFavorite(n, id);

  Future<void> toggleFavorite(TransitNetwork n, String id) async {
    final key = favoriteKey(n, id);
    final fav = !_favorites.contains(key) &&
        !(n == TransitNetwork.tcb && _favorites.contains(id));
    if (fav) {
      _favorites.add(key);
    } else {
      _favorites.remove(key);
      _favorites.remove(id);
    }
    notifyListeners();
    await _settings?.setFavorite(key, fav);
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

    if (!enabled || url.isEmpty) {
      final s = stateFor(TransitNetwork.tcb);
      s.vehicles = const [];
      s.realtimeError = null;
    }
    notifyListeners();
    await refreshVehiclesFor(TransitNetwork.tcb);
  }

  Future<void> setRefreshSeconds(int seconds) async {
    refreshSeconds = seconds.clamp(3, 120);
    await _settings?.setRefreshSeconds(refreshSeconds);
    startRealtimePolling();
    notifyListeners();
  }

  void startRealtimePolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      Duration(seconds: refreshSeconds),
      (_) => _refreshAllVehicles(),
    );
    _refreshAllVehicles();
  }

  void stopRealtimePolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// Atualiza as duas redes e notifica uma única vez por ciclo.
  /// Notificar a cada rede/a cada fase causava reconstruções em cascata.
  Future<void> _refreshAllVehicles() async {
    await Future.wait([
      _fetchVehiclesFor(TransitNetwork.tcb),
      _fetchVehiclesFor(TransitNetwork.carris),
    ]);
    if (!_disposed) notifyListeners();
  }

  Future<void> _fetchVehiclesFor(TransitNetwork n) async {
    final state = stateFor(n);
    if (state.vehiclesLoading) return;
    if (n == TransitNetwork.tcb && (!realtimeEnabled || realtimeUrl.isEmpty)) {
      return;
    }
    state.vehiclesLoading = true;
    try {
      if (n == TransitNetwork.carris) {
        state.vehicles = await _carris.fetchVehicles();
      } else {
        final source = JsonVehiclesSource(JsonVehiclesConfig(
          url: realtimeUrl,
          arrayPath: realtimeArrayPath,
          latField: latField,
          lonField: lonField,
          bearingField: bearingField,
          headsignField: headsignField,
          routeColorField: colorField.isEmpty ? null : colorField,
        ));
        state.vehicles = await source.fetch();
      }
      state.realtimeError = null;
      lastVehicleUpdate = DateTime.now();
    } catch (e) {
      state.realtimeError = 'Tempo real indisponível: $e';
    } finally {
      state.vehiclesLoading = false;
    }
  }

  Future<void> refreshVehiclesFor(TransitNetwork n) async {
    await _fetchVehiclesFor(n);
    if (!_disposed) notifyListeners();
  }

  Future<void> refreshVehicles() => _refreshAllVehicles();

  /// Veículos de uma rede cujo número de carreira corresponde a [number].
  List<LiveVehicle> vehiclesForRouteNumber(TransitNetwork n, String number) {
    return vehiclesFor(n)
        .where((v) => (v.routeName ?? '').trim() == number.trim())
        .toList();
  }

  // ---- Carris Metropolitana ------------------------------------------------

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

  /// Carrega os padrões de uma linha para o feed da Carris.
  Future<void> ensureCarrisPatternsInFeed(String lineId) async {
    final f = feedFor(TransitNetwork.carris);
    if (f == null) return;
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
      final f = feedFor(TransitNetwork.carris);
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

  List<Stop> nearestStops(LatLng origin, {int limit = 15, TransitNetwork? network}) {
    final f = network == null ? null : feedFor(network);
    if (f != null) return _location.nearestStops(f, origin, limit: limit);
    final all = allStops();
    return LocationService.sortByDistance(all, origin).take(limit).toList();
  }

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
    _location.requestTrackingPermission().then((granted) {
      if (!granted || !locationTracking) return;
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
    _disposed = true;
    _pollTimer?.cancel();
    stopLocationTracking();
    super.dispose();
  }
}
