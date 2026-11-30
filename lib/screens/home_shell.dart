import 'package:flutter/material.dart';

import 'alerts_screen.dart';
import 'map_screen.dart';
import 'routes_screen.dart';
import 'settings_screen.dart';
import 'stops_screen.dart';

/// Estrutura principal com navegação por abas.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _screens = <Widget>[
    MapScreen(),
    StopsScreen(),
    RoutesScreen(),
    AlertsScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Constrói apenas o ecrã visível. Com IndexedStack, os quatro ecrãs
      // reconstruíam a cada atualização de posições (10 s), incluindo a lista
      // de ~12 800 paragens da Carris — isso deixava a app travada.
      body: _screens[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Mapa',
          ),
          NavigationDestination(
            icon: Icon(Icons.signpost_outlined),
            selectedIcon: Icon(Icons.signpost),
            label: 'Paragens',
          ),
          NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'Carreiras',
          ),
          NavigationDestination(
            icon: Icon(Icons.campaign_outlined),
            selectedIcon: Icon(Icons.campaign),
            label: 'Avisos',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Definições',
          ),
        ],
      ),
    );
  }
}
