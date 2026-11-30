import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/gtfs_models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'route_detail_screen.dart';

/// Lista de carreiras das duas redes — uma entrada por número de carreira.
class RoutesScreen extends StatelessWidget {
  const RoutesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final entries = _buildEntries(app);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Carreiras'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(32),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                for (final n in TransitNetwork.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 16),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Color(n.colorValue),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          n.shortLabel,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: entries.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView.separated(
              itemCount: entries.length,
              separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
              itemBuilder: (context, i) {
                final e = entries[i];
                final running = app.vehiclesForRouteNumber(e.network, e.number).length;
                return ListTile(
                  leading: LineBadge(
                    label: e.number,
                    colorValue: e.representative.colorValue,
                  ),
                  title: Text('Carreira ${e.number}'),
                  subtitle: Text(
                    e.variants.length == 1
                        ? (e.representative.longName.isNotEmpty
                            ? e.representative.longName
                            : '1 destino')
                        : '${e.variants.length} destinos · ${e.network.shortLabel}',
                  ),
                  trailing: running > 0
                      ? Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.directions_bus, size: 16),
                          label: Text('$running'),
                        )
                      : const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => RouteDetailScreen(
                        shortName: e.number,
                        network: e.network,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  static List<_RouteEntry> _buildEntries(AppState app) {
    final out = <_RouteEntry>[];
    for (final n in TransitNetwork.values) {
      final feed = app.feedFor(n);
      if (feed == null) continue;
      final byNumber = <String, List<GtfsRoute>>{};
      for (final r in feed.routes.values) {
        final key = r.shortName.trim().isEmpty ? r.id : r.shortName.trim();
        (byNumber[key] ??= []).add(r);
      }
      for (final entry in byNumber.entries) {
        out.add(_RouteEntry(
          network: n,
          number: entry.key,
          variants: entry.value,
        ));
      }
    }
    out.sort((a, b) {
      final nc = a.network.index.compareTo(b.network.index);
      if (nc != 0) return nc;
      return _numCompare(a.number, b.number);
    });
    return out;
  }

  static int _numCompare(String a, String b) {
    // Remove prefixos como "TCB " para comparar números corretamente.
    final na = int.tryParse(a.replaceAll(RegExp(r'[^0-9]'), ''));
    final nb = int.tryParse(b.replaceAll(RegExp(r'[^0-9]'), ''));
    if (na != null && nb != null && na != nb) return na.compareTo(nb);
    return a.compareTo(b);
  }
}

class _RouteEntry {
  const _RouteEntry({
    required this.network,
    required this.number,
    required this.variants,
  });

  final TransitNetwork network;
  final String number;
  final List<GtfsRoute> variants;

  GtfsRoute get representative => variants.first;
}
