import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:provider/provider.dart';

import '../models/gtfs_models.dart';
import '../models/vehicle.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/markers.dart';
import 'route_detail_screen.dart';
import 'stop_detail_screen.dart';

/// Mapa principal com as duas redes e controlo de camadas.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _controller = MapController();
  final _search = TextEditingController();
  bool _searchOpen = false;
  bool _layersOpen = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    if (app.loading) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('A preparar as redes…'),
            ],
          ),
        ),
      );
    }

    final markers = <Marker>[];

    for (final n in TransitNetwork.values) {
      final feed = app.feedFor(n);
      final showStops =
          n == TransitNetwork.tcb ? app.showStopsTcb : app.showStopsCarris;
      final showVehicles =
          n == TransitNetwork.tcb ? app.showVehiclesTcb : app.showVehiclesCarris;

      if (showStops && feed != null) {
        final stops = feed.stops.values;
        final visible =
            n == TransitNetwork.carris ? stops.take(app.maxMapStops) : stops;
        for (final stop in visible) {
          markers.add(Marker(
            point: stop.point,
            width: 30,
            height: 30,
            alignment: Alignment.center,
            child: GestureDetector(
              onTap: () => _openStop(stop, n),
              child: Center(
                child: StopMarkerWidget(
                  selected: false,
                  color: Color(n.colorValue),
                ),
              ),
            ),
          ));
        }
      }

      if (showVehicles) {
        for (final v in app.vehiclesFor(n)) {
          markers.add(Marker(
            point: v.point,
            width: 48,
            height: 60,
            alignment: Alignment.center,
            child: GestureDetector(
              onTap: () => _openVehicle(v, n),
              child: BusMarkerWidget(
                color: _vehicleColor(context, app, n, v),
                bearing: v.bearing,
                label: v.routeName,
              ),
            ),
          ));
        }
      }
    }

    if (app.currentLocation != null) {
      markers.add(Marker(
        point: app.currentLocation!,
        width: 30,
        height: 30,
        alignment: Alignment.center,
        child: const UserMarkerWidget(),
      ));
    }

    final results = _searchOpen ? app.search(_search.text) : const <SearchResult>[];

    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: app.currentLocation ?? kDefaultCenter,
              initialZoom: 13,
              minZoom: 10,
              maxZoom: 18,
              onTap: (_, __) {
                FocusManager.instance.primaryFocus?.unfocus();
                if (_layersOpen) setState(() => _layersOpen = false);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.example.tcb_live',
                maxZoom: 19,
              ),
              MarkerLayer(markers: markers),
            ],
          ),

          // Barra de pesquisa global.
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Column(
              children: [
                Material(
                  elevation: 2,
                  borderRadius: BorderRadius.circular(16),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() => _searchOpen = true),
                    decoration: InputDecoration(
                      hintText: 'Pesquisar paragens ou carreiras…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _search.text.isEmpty
                          ? IconButton(
                              icon: const Icon(Icons.layers),
                              tooltip: 'Camadas do mapa',
                              onPressed: () =>
                                  setState(() => _layersOpen = !_layersOpen),
                            )
                          : IconButton(
                              icon: const Icon(Icons.close),
                              onPressed: () => setState(() {
                                _search.clear();
                                _searchOpen = false;
                              }),
                            ),
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                if (_layersOpen) _LayersPanel(app: app),
                if (_searchOpen && _search.text.isNotEmpty)
                  _SearchResults(results: results, app: app, onPick: _pickResult),
                const SizedBox(height: 6),
                Row(
                  children: [
                    for (final n in TransitNetwork.values)
                      _NetworkChip(network: n, app: app),
                  ],
                ),
              ],
            ),
          ),

          // Atualizar + localização.
          Positioned(
            right: 12,
            bottom: 12,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'refresh',
                  tooltip: 'Atualizar posições',
                  onPressed: () => app.refreshVehicles(),
                  child: const Icon(Icons.sync),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'locate',
                  tooltip: 'A minha localização',
                  onPressed: () => _locate(app),
                  child: const Icon(Icons.my_location),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _locate(AppState app) async {
    final ok = await app.locateMe();
    if (!mounted) return;
    if (ok && app.currentLocation != null) {
      _controller.move(app.currentLocation!, 15);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sem acesso à localização (permissão ou GPS).'),
        ),
      );
    }
  }

  Color _vehicleColor(BuildContext context, AppState app, TransitNetwork n, LiveVehicle v) {
    if (v.routeColor != null) return Color(v.routeColor!);
    final feed = app.feedFor(n);
    if (feed != null && v.routeName != null) {
      final route = feed.routeByShortName(v.routeName!);
      if (route != null) return Color(route.colorValue);
    }
    return Color(n.colorValue);
  }

  void _pickResult(SearchResult r) {
    setState(() {
      _searchOpen = false;
      _search.clear();
    });
    if (r.isStop) {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => StopDetailScreen(stop: r.stop!, network: r.network),
      ));
    } else {
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => RouteDetailScreen(
          shortName: r.route!.shortName.isEmpty ? r.route!.id : r.route!.shortName,
          network: r.network,
        ),
      ));
    }
  }

  void _openStop(Stop stop, TransitNetwork n) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => StopDetailScreen(stop: stop, network: n),
    ));
  }

  void _openVehicle(LiveVehicle v, TransitNetwork n) {
    final number = (v.routeName ?? '').trim();
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final app = context.read<AppState>();
        final color = _vehicleColor(context, app, n, v);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LineBadge(
                      label: number.isEmpty ? '?' : number,
                      colorValue: color.toARGB32(),
                      size: 44,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        v.headsign ?? 'Autocarro $number',
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                    Chip(
                      label: Text(n.shortLabel),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  children: [
                    if (v.directionId != null)
                      Text('Sentido: ${v.directionId}'),
                    if (v.bearing != null)
                      Text('Rumo: ${v.bearing!.round()}°'),
                    if (v.speedKmh != null)
                      Text('Velocidade: ${v.speedKmh!.round()} km/h'),
                  ],
                ),
                if (v.updatedAt != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Posição: ${_clock(v.updatedAt!)}',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 16),
                if (number.isNotEmpty)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.route),
                      label: Text('Ver carreira $number no mapa'),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => RouteDetailScreen(
                            shortName: number,
                            network: n,
                            initialHeadsign: v.headsign,
                          ),
                        ));
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

class _LayersPanel extends StatelessWidget {
  const _LayersPanel({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(top: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Camadas do mapa', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final n in TransitNetwork.values)
              Row(
                children: [
                  Icon(Icons.circle, size: 10, color: Color(n.colorValue)),
                  const SizedBox(width: 8),
                  Text(n.shortLabel),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.signpost_outlined, size: 18),
                    tooltip: 'Paragens ${n.shortLabel}',
                    color: (n == TransitNetwork.tcb
                            ? app.showStopsTcb
                            : app.showStopsCarris)
                        ? Color(n.colorValue)
                        : scheme.outline,
                    onPressed: () => app.setMapLayer(
                      tcbStops: n == TransitNetwork.tcb
                          ? !app.showStopsTcb
                          : null,
                      carrisStops: n == TransitNetwork.carris
                          ? !app.showStopsCarris
                          : null,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.directions_bus_outlined, size: 18),
                    tooltip: 'Autocarros ${n.shortLabel}',
                    color: (n == TransitNetwork.tcb
                            ? app.showVehiclesTcb
                            : app.showVehiclesCarris)
                        ? Color(n.colorValue)
                        : scheme.outline,
                    onPressed: () => app.setMapLayer(
                      tcbVehicles: n == TransitNetwork.tcb
                          ? !app.showVehiclesTcb
                          : null,
                      carrisVehicles: n == TransitNetwork.carris
                          ? !app.showVehiclesCarris
                          : null,
                    ),
                  ),
                ],
              ),
            const Divider(height: 8),
            Row(
              children: [
                Text('Máx. paragens Carris: ${app.maxMapStops}',
                    style: Theme.of(context).textTheme.bodySmall),
                const Spacer(),
                for (final v in const [200, 800, 2000])
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: ChoiceChip(
                      label: Text('$v'),
                      selected: app.maxMapStops == v,
                      onSelected: (_) => app.setMapLayer(maxStops: v),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchResults extends StatelessWidget {
  const _SearchResults({
    required this.results,
    required this.app,
    required this.onPick,
  });

  final List<SearchResult> results;
  final AppState app;
  final void Function(SearchResult) onPick;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(top: 6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: results.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Sem resultados.'),
              )
            : ListView.builder(
                shrinkWrap: true,
                itemCount: results.length,
                itemBuilder: (context, i) {
                  final r = results[i];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      r.isStop ? Icons.signpost : Icons.route,
                      color: Color(r.network.colorValue),
                      size: 18,
                    ),
                    title: Text(r.title, maxLines: 1),
                    subtitle: Text(r.subtitle, maxLines: 1),
                    onTap: () => onPick(r),
                  );
                },
              ),
      ),
    );
  }
}

class _NetworkChip extends StatelessWidget {
  const _NetworkChip({required this.network, required this.app});

  final TransitNetwork network;
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final state = app.stateFor(network);
    final count = state.vehicles.length;
    final label = state.realtimeError != null
        ? '${network.shortLabel}: indisponível'
        : state.vehiclesLoading && count == 0
            ? '${network.shortLabel}: a atualizar…'
            : '$count ${network.shortLabel}';

    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: Color(network.colorValue).withAlpha(48),
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 4,
                backgroundColor: Color(network.colorValue),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurface),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
