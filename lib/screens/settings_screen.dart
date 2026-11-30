import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app.dart';
import '../state/app_state.dart';

/// Definições: configuração do tempo real (feita pelo utilizador) e dados.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _url = TextEditingController();
  final _arrayPath = TextEditingController();
  final _lat = TextEditingController();
  final _lon = TextEditingController();
  final _bearing = TextEditingController();
  final _headsign = TextEditingController();
  final _color = TextEditingController();
  bool _seeded = false;

  @override
  void dispose() {
    _url.dispose();
    _arrayPath.dispose();
    _lat.dispose();
    _lon.dispose();
    _bearing.dispose();
    _headsign.dispose();
    _color.dispose();
    super.dispose();
  }

  void _seed(AppState app) {
    if (_seeded) return;
    _url.text = app.realtimeUrl;
    _arrayPath.text = app.realtimeArrayPath.join(', ');
    _lat.text = app.latField;
    _lon.text = app.lonField;
    _bearing.text = app.bearingField;
    _headsign.text = app.headsignField;
    _color.text = app.colorField;
    _seeded = true;
  }

  Future<void> _save(AppState app) async {
    await app.setRealtimeConfig(
      url: _url.text.trim(),
      enabled: app.realtimeEnabled,
      arrayPath: _parseList(_arrayPath.text),
      latField: _lat.text.trim().isEmpty ? 'lat' : _lat.text.trim(),
      lonField: _lon.text.trim().isEmpty ? 'lon' : _lon.text.trim(),
      bearingField: _bearing.text.trim(),
      headsignField: _headsign.text.trim(),
      colorField: _color.text.trim(),
    );
    if (app.realtimeEnabled && app.realtimeUrl.isNotEmpty) {
      await app.refreshVehicles();
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configuração guardada.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    _seed(app);

    return Scaffold(
      appBar: AppBar(title: const Text('Definições')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _sectionTitle(context, 'Redes ativas'),
          Card(
            child: Column(
              children: [
                for (final n in TransitNetwork.values)
                  _networkTile(context, app, n),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Text(
                    'Ambas as redes são mostradas ao mesmo tempo no mapa, '
                    'nas paragens e nas carreiras. Podes ocultar cada camada '
                    'nos botões do mapa.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle(context, 'Aparência'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Tema',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final entry in {
                        ThemeMode.system: 'Sistema',
                        ThemeMode.light: 'Claro',
                        ThemeMode.dark: 'Escuro',
                      }.entries)
                        ChoiceChip(
                          avatar: Icon(
                            entry.key == ThemeMode.system
                                ? Icons.brightness_auto
                                : entry.key == ThemeMode.light
                                    ? Icons.light_mode
                                    : Icons.dark_mode,
                            size: 16,
                          ),
                          label: Text(entry.value),
                          selected: app.themeMode == entry.key,
                          onSelected: (_) => app.setThemeMode(entry.key),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle(context, 'Mapa'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.my_location),
                  title: const Text('Centrar na minha localização'),
                  subtitle: const Text(
                    'Segue a posição do dispositivo ao abrir o mapa.',
                  ),
                  value: app.autoCenter,
                  onChanged: (v) => app.setMapLayer(centerOnLocation: v),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.campaign_outlined),
                  title: const Text('Mostrar avisos de serviço'),
                  subtitle: const Text(
                    'Descarrega os avisos da Carris ao arrancar.',
                  ),
                  value: app.showAlerts,
                  onChanged: (v) => app.setMapLayer(alertsVisible: v),
                ),
                ListTile(
                  leading: const Icon(Icons.signpost_outlined),
                  title: const Text('Paragens no mapa'),
                  subtitle: Text(
                    'Máximo ${app.maxMapStops} paragens da Carris desenhadas.',
                  ),
                  trailing: SizedBox(
                    width: 110,
                    child: Wrap(
                      spacing: 2,
                      children: [
                        for (final v in const [200, 800, 2000])
                          ChoiceChip(
                            label: Text('$v', style: const TextStyle(fontSize: 11)),
                            selected: app.maxMapStops == v,
                            onSelected: (_) => app.setMapLayer(maxStops: v),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle(context, 'Tempo real'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mostrar posições em direto'),
                    subtitle: const Text(
                      'Lê um endpoint JSON que tu configurares abaixo.',
                    ),
                    value: app.realtimeEnabled,
                    onChanged: (v) async {
                      await app.setRealtimeConfig(
                        url: _url.text.trim(),
                        enabled: v,
                        arrayPath: _parseList(_arrayPath.text),
                        latField: _lat.text.trim().isEmpty
                            ? 'lat'
                            : _lat.text.trim(),
                        lonField: _lon.text.trim().isEmpty
                            ? 'lon'
                            : _lon.text.trim(),
                        bearingField: _bearing.text.trim(),
                        headsignField: _headsign.text.trim(),
                        colorField: _color.text.trim(),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  _field(_url, 'URL do endpoint (JSON)',
                      'https://exemplo.pt/api/realtime'),
                  _field(_arrayPath, 'Caminho até à lista (vírgulas)',
                      'ex.: results, vehicles  (vazio = a raiz é a lista)'),
                  const Divider(height: 32),
                  Text(
                    'Mapeamento dos campos (vazio = padrão)',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                  ),
                  const SizedBox(height: 12),
                  _field(_lat, 'Campo da latitude', 'padrão: lat'),
                  _field(_lon, 'Campo da longitude', 'padrão: lon'),
                  _field(_bearing, 'Campo do rumo (bearing)', 'padrão: bearing'),
                  _field(_headsign, 'Campo do destino', 'padrão: headsign'),
                  _field(_color, 'Campo da cor (hex)',
                      'opcional, ex.: route_color'),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    icon: const Icon(Icons.save),
                    label: const Text('Guardar e atualizar'),
                    onPressed: () => _save(app),
                  ),
                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.schedule, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Atualizar posições a cada ${app.refreshSeconds}s',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final s in const [3, 5, 10, 15, 30, 60])
                        ChoiceChip(
                          label: Text('${s}s'),
                          selected: app.refreshSeconds == s,
                          onSelected: (_) => app.setRefreshSeconds(s),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle(context, 'Localização'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Acompanhar minha localização no mapa'),
                    subtitle: const Text(
                      'Atualiza a tua posição continuamente enquanto a app está aberta.',
                    ),
                    value: app.locationTracking,
                    onChanged: (v) => app.setLocationTracking(v),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle(context, 'Dados'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.refresh),
              title: const Text('Recarregar dados de ambas as redes'),
              subtitle: const Text(
                'Descarrega de novo o GTFS da TCB e os dados da Carris.',
              ),
              onTap: () async {
                await Future.wait([
                  app.reloadNetwork(TransitNetwork.tcb),
                  app.reloadNetwork(TransitNetwork.carris),
                ]);
              },
            ),
          ),
          const SizedBox(height: 24),
          _sectionTitle(context, 'Atribuições'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Dados de horários e paragens: Transportes Colectivos do '
                'Barreiro (GTFS, licença CC BY 4.0).\n\n'
                'Mapa: © OpenStreetMap contributors.\n\n'
                'As posições em tempo real usam apenas o endpoint que '
                'configurares nesta aplicação. Esta app não é afiliada à TCB.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.outline,
                      height: 1.5,
                    ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              'TCB Live · $kAppVersion',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.outline,
                  ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _networkTile(BuildContext context, AppState app, TransitNetwork n) {
    final state = app.stateFor(n);
    final stops = state.feed?.stops.length ?? 0;
    final routes = state.feed?.routes.length ?? 0;
    final vehicles = state.vehicles.length;

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: Color(n.colorValue).withAlpha(48),
        child: Icon(
          n == TransitNetwork.tcb ? Icons.directions_bus : Icons.location_city,
          color: Color(n.colorValue),
        ),
      ),
      title: Text(n.label),
      subtitle: Text(
        state.error != null
            ? state.error!
            : state.loading
                ? 'A carregar…'
                : '$stops paragens · $routes carreiras · $vehicles em direto',
        maxLines: 2,
      ),
      trailing: IconButton(
        icon: const Icon(Icons.refresh),
        tooltip: 'Recarregar ${n.shortLabel}',
        onPressed: () => app.reloadNetwork(n),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, String hint) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }

  List<String> _parseList(String text) {
    return text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
}
