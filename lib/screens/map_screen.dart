import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/gtfs_models.dart';
import '../models/vehicle.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import '../widgets/markers.dart';
import 'route_detail_screen.dart';
import 'stop_detail_screen.dart';

/// Mapa principal: paragens e posições em direto das duas redes.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _controller = MapController();
  final Map<TransitNetwork, bool> _showStops = {
    TransitNetwork.tcb: true,
    TransitNetwork.carris: false,
  };
  final Map<TransitNetwork, bool> _showVehicles = {
    TransitNetwork.tcb: true,
    TransitNetwork.carris: true,
  };

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    if (app.loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('A carregar dados das redes…'),
          ],
        ),
      );
    }

    final markers = <Marker>[];

    for (final n in TransitNetwork.values) {
      final feed = app.feedFor(n);

      // Paragens: limite na Carris (~12 700 paragens) para não travar o mapa.
      if (_showStops[n]! && feed != null) {
        final stops = feed.stops.values;
        final visible = n == TransitNetwork.carris ? stops.take(800) : stops;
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

      if (_showVehicles[n]!) {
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

    return Stack(
      children: [
        FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: app.currentLocation ?? kDefaultCenter,
            initialZoom: 13,
            minZoom: 10,
            maxZoom: 18,
            onTap: (_, __) => FocusManager.instance.primaryFocus?.unfocus(),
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

        // Estado do tempo real por rede.
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final n in TransitNetwork.values)
                _NetworkChip(network: n, app: app),
            ],
          ),
        ),

        // Controlos de camadas + localização.
        Positioned(
          right: 12,
          bottom: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final n in TransitNetwork.values) ...[
                FloatingActionButton.small(
                  heroTag: 'stops-${n.name}',
                  tooltip: '${_showStops[n]! ? 'Ocultar' : 'Mostrar'} paragens ${n.shortLabel}',
                  backgroundColor: _showStops[n]!
                      ? Color(n.colorValue).withAlpha(220)
                      : Theme.of(context).colorScheme.surfaceContainerHigh,
                  onPressed: () =>
                      setState(() => _showStops[n] = !_showStops[n]!),
                  child: Icon(
                    Icons.signpost,
                    color: _showStops[n]!
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'vehicles-${n.name}',
                  tooltip: '${_showVehicles[n]! ? 'Ocultar' : 'Mostrar'} autocarros ${n.shortLabel}',
                  backgroundColor: _showVehicles[n]!
                      ? Color(n.colorValue).withAlpha(220)
                      : Theme.of(context).colorScheme.surfaceContainerHigh,
                  onPressed: () =>
                      setState(() => _showVehicles[n] = !_showVehicles[n]!),
                  child: Icon(
                    Icons.directions_bus,
                    color: _showVehicles[n]!
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              FloatingActionButton.small(
                heroTag: 'locate',
                tooltip: 'A minha localização',
                onPressed: () async {
                  final ok = await app.locateMe();
                  if (ok && app.currentLocation != null) {
                    _controller.move(app.currentLocation!, 15);
                  } else if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Sem acesso à localização (permissão ou GPS).'),
                      ),
                    );
                  }
                },
                child: const Icon(Icons.my_location),
              ),
            ],
          ),
        ),
      ],
    );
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

  void _openStop(Stop stop, TransitNetwork n) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StopDetailScreen(stop: stop, network: n),
      ),
    );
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
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    LineBadge(
                      label: number.isEmpty ? '?' : number,
                      colorValue: color.toARGB32(),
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
                const SizedBox(height: 8),
                Text('Rede: ${n.label}'),
                if (v.directionId != null) ...[
                  const SizedBox(height: 4),
                  Text('Sentido: ${v.directionId}'),
                ],
                if (v.bearing != null) ...[
                  const SizedBox(height: 4),
                  Text('Rumo: ${v.bearing!.round()}°'),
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
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => RouteDetailScreen(
                              shortName: number,
                              network: n,
                              initialHeadsign: v.headsign,
                            ),
                          ),
                        );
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
}

class _NetworkChip extends StatelessWidget {
  const _NetworkChip({required this.network, required this.app});

  final TransitNetwork network;
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final state = app.stateFor(network);

    String text;
    Color bg;
    IconData icon;

    if (state.realtimeError != null) {
      icon = Icons.error_outline;
      text = '${network.shortLabel}: ${state.realtimeError}';
      bg = scheme.errorContainer;
    } else if (state.vehiclesLoading) {
      icon = Icons.sync;
      text = '${network.shortLabel}: a atualizar…';
      bg = scheme.surfaceContainerHigh;
    } else {
      icon = Icons.wifi_tethering;
      text = '${network.shortLabel}: ${state.vehicles.length} em direto';
      bg = Color(network.colorValue).withAlpha(48);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: scheme.onSurface),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    text,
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
      ),
    );
  }
}
