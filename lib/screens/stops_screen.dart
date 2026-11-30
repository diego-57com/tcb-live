import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../models/gtfs_models.dart';
import '../services/location_service.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';
import 'stop_detail_screen.dart';

enum _Filter { all, favorites, nearby }

/// Lista e pesquisa de paragens das duas redes.
class StopsScreen extends StatefulWidget {
  const StopsScreen({super.key});

  @override
  State<StopsScreen> createState() => _StopsScreenState();
}

class _StopsScreenState extends State<StopsScreen> {
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;
  TransitNetwork? _network;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Selecionamos apenas o que a lista usa: os feeds, favoritos e localização.
    // Assim, as atualizações de veículos (a cada 10 s) não reconstruem nem
    // reprocessam as ~12 800 paragens da Carris.
    final tcbFeed = context.select<AppState, GtfsFeed?>((a) => a.feedFor(TransitNetwork.tcb));
    final carrisFeed = context.select<AppState, GtfsFeed?>((a) => a.feedFor(TransitNetwork.carris));
    final favorites = context.select<AppState, Set<String>>((a) => a.favorites);
    final location = context.select<AppState, LatLng?>((a) => a.currentLocation);

    return Scaffold(
      appBar: AppBar(title: const Text('Paragens')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SearchField(
              controller: _search,
              hint: 'Pesquisar paragem (nome ou nº)…',
              onChanged: (_) => setState(() {}),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip('Todas as redes', null, Icons.apps, selected: _network == null),
                for (final n in TransitNetwork.values)
                  _chip(n.shortLabel, n, n == TransitNetwork.tcb
                      ? Icons.directions_bus
                      : Icons.location_city, selected: _network == n),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip(_Filter.all, 'Todas', Icons.all_inclusive),
                _chip(_Filter.favorites, 'Favoritas', Icons.star),
                _chip(_Filter.nearby, 'Próximas', Icons.near_me),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _buildList(context, tcbFeed, carrisFeed, favorites, location),
          ),
        ],
      ),
    );
  }

  Widget _chip(dynamic value, dynamic id, IconData icon, {bool? selected}) {
    final scheme = Theme.of(context).colorScheme;
    final isSelected = selected ?? (value is _Filter ? _filter == value : false);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        selected: isSelected,
        avatar: Icon(
          icon,
          size: 18,
          color: isSelected ? scheme.onSecondaryContainer : scheme.outline,
        ),
        label: Text(id is String ? id : value.toString()),
        onSelected: (_) => setState(() {
          if (value is _Filter) {
            _filter = value;
          } else if (id == null || id is TransitNetwork) {
            _network = id;
          }
        }),
      ),
    );
  }

  Widget _buildList(
    BuildContext context,
    GtfsFeed? tcbFeed,
    GtfsFeed? carrisFeed,
    Set<String> favorites,
    LatLng? location,
  ) {
    final query = _normalize(_search.text.trim());
    final networks = _network == null
        ? TransitNetwork.values
        : <TransitNetwork>[_network!];

    final entries = <_StopEntry>[];
    for (final n in networks) {
      final feed = n == TransitNetwork.tcb ? tcbFeed : carrisFeed;
      if (feed == null) continue;
      for (final s in feed.stops.values) {
        if (query.isNotEmpty) {
          final name = _normalize(s.name);
          final code = _normalize(s.code ?? '');
          if (!name.contains(query) && !code.contains(query)) continue;
        }
        if (_filter == _Filter.favorites && !_isFav(favorites, n, s.id)) continue;
        entries.add(_StopEntry(network: n, stop: s));
      }
    }

    if (_filter == _Filter.nearby) {
      final origin = location ?? kDefaultCenter;
      entries.sort((a, b) => LocationService.distanceMeters(origin, a.stop.point)
          .compareTo(LocationService.distanceMeters(origin, b.stop.point)));
    } else {
      entries.sort((a, b) => _numCompare(a.stop.name, b.stop.name));
    }

    if (entries.isEmpty) {
      return EmptyState(
        icon: _filter == _Filter.favorites ? Icons.star_border : Icons.search_off,
        title: _filter == _Filter.favorites
            ? 'Sem paragens favoritas'
            : 'Nenhuma paragem encontrada',
        subtitle: _filter == _Filter.favorites
            ? 'Toca na estrela numa paragem para a guardar.'
            : 'Tenta outro termo de pesquisa.',
      );
    }

    return ListView.separated(
        itemCount: entries.length,
        separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
        itemBuilder: (context, i) {
          final e = entries[i];
          final stop = e.stop;
          final fav = _isFav(favorites, e.network, stop.id);
          return ListTile(
            leading: _StopBadge(stop: stop, network: e.network),
            title: Text(stop.name),
            subtitle: Text(
              stop.code != null && stop.code!.isNotEmpty
                  ? '${e.network.shortLabel} · Paragem ${stop.code}'
                  : '${e.network.shortLabel} · Paragem ${stop.id}',
            ),
            trailing: IconButton(
              icon: Icon(
                fav ? Icons.star : Icons.star_border,
                color: fav ? Colors.amber : null,
              ),
              onPressed: () =>
                  context.read<AppState>().toggleFavorite(e.network, stop.id),
            ),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => StopDetailScreen(stop: stop, network: e.network),
              ),
            ),
          );
        },
      );
  }

  static bool _isFav(Set<String> favorites, TransitNetwork n, String id) =>
      favorites.contains(AppState.favoriteKey(n, id)) ||
      (n == TransitNetwork.tcb && favorites.contains(id));

  static int _numCompare(String a, String b) {
    final na = int.tryParse(a.replaceAll(RegExp(r'[^0-9]'), ''));
    final nb = int.tryParse(b.replaceAll(RegExp(r'[^0-9]'), ''));
    if (na != null && nb != null && na != nb) return na.compareTo(nb);
    return a.compareTo(b);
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
}

class _StopEntry {
  const _StopEntry({required this.network, required this.stop});
  final TransitNetwork network;
  final Stop stop;
}

class _StopBadge extends StatelessWidget {
  const _StopBadge({required this.stop, required this.network});

  final Stop stop;
  final TransitNetwork network;

  @override
  Widget build(BuildContext context) {
    final label = stop.code != null && stop.code!.isNotEmpty
        ? stop.code!
        : stop.id;
    return CircleAvatar(
      radius: 20,
      backgroundColor: Color(network.colorValue).withAlpha(48),
      child: Text(
        label,
        style: TextStyle(
          color: Color(network.colorValue),
          fontWeight: FontWeight.w700,
          fontSize: label.length > 3 ? 11 : 13,
        ),
      ),
    );
  }
}
