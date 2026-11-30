import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/service_alert.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

/// Avisos de serviço da Carris Metropolitana.
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  String? _lineFilter;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AppState>().loadAlerts();
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();

    final lines = <String>{};
    for (final a in app.alerts) {
      for (final id in a.lineIds) {
        lines.add(_shortLine(id));
      }
    }
    final sorted = lines.toList()..sort();

    final filtered = _lineFilter == null
        ? app.alerts
        : app.alerts
            .where((a) => a.lineIds.any((id) => _shortLine(id) == _lineFilter))
            .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Avisos de serviço'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Atualizar avisos',
            onPressed: () => app.loadAlerts(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (sorted.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: _lineFilter == null,
                      label: const Text('Todas as linhas'),
                      onSelected: (_) => setState(() => _lineFilter = null),
                    ),
                  ),
                  for (final l in sorted)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: _lineFilter == l,
                        label: Text(l),
                        onSelected: (_) => setState(() => _lineFilter = l),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => app.loadAlerts(),
              child: app.alertsLoading && app.alerts.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : app.alertsError != null && app.alerts.isEmpty
                      ? EmptyState(
                          icon: Icons.cloud_off,
                          title: 'Sem ligação aos avisos',
                          subtitle: app.alertsError,
                        )
                      : filtered.isEmpty
                          ? const EmptyState(
                              icon: Icons.check_circle_outline,
                              title: 'Sem avisos ativos',
                              subtitle: 'Não há perturbações de serviço neste momento.',
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, i) =>
                                  _AlertCard(alert: filtered[i]),
                            ),
            ),
          ),
        ],
      ),
    );
  }

  static String _shortLine(String id) =>
      id.replaceFirst(RegExp(r'^\[[^\]]+\]'), '').split('_').first;
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.alert});

  final ServiceAlert alert;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = Color(alert.colorValue);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 5, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withAlpha(40),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            alert.effectLabel,
                            style: TextStyle(
                              color: color,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            alert.title,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                    if (alert.description.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        alert.description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                    if (alert.lineIds.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        children: [
                          for (final id in alert.lineIds.take(6))
                            Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                id.replaceFirst(RegExp(r'^\[[^\]]+\]'), ''),
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
