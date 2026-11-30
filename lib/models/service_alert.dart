/// Aviso de serviço da Carris Metropolitana (GTFS-RT Service Alerts em JSON).
library;

class ServiceAlert {
  const ServiceAlert({
    required this.id,
    required this.title,
    required this.description,
    required this.effect,
    required this.cause,
    required this.lineIds,
    this.start,
    this.end,
  });

  final String id;
  final String title;
  final String description;
  final String effect;
  final String cause;
  final List<String> lineIds;
  final DateTime? start;
  final DateTime? end;

  bool get isActive {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (start != null && now < start!.millisecondsSinceEpoch ~/ 1000) return false;
    if (end != null && now > end!.millisecondsSinceEpoch ~/ 1000) return false;
    return true;
  }

  /// Cor de destaque consoante o efeito no serviço.
  int get colorValue {
    switch (effect) {
      case 'NO_SERVICE':
        return 0xFFC62828;
      case 'DETOUR':
      case 'SIGNIFICANT_DELAYS':
        return 0xFFEF6C00;
      case 'ADDITIONAL_SERVICE':
        return 0xFF0B7A4E;
      default:
        return 0xFF1565C0;
    }
  }

  String get effectLabel {
    switch (effect) {
      case 'NO_SERVICE':
        return 'Sem serviço';
      case 'DETOUR':
        return 'Desvio';
      case 'SIGNIFICANT_DELAYS':
        return 'Atrasos';
      case 'ADDITIONAL_SERVICE':
        return 'Reforço';
      case 'REDUCED_SERVICE':
        return 'Serviço reduzido';
      default:
        return 'Aviso';
    }
  }
}
