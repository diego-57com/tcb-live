/// Modelos específicos da API da Carris Metropolitana (AML).
library;

import 'gtfs_models.dart';

/// Um padrão (variante) de uma linha da Carris.
/// Corresponde a `GET /patterns/:id`.
class CarrisPattern {
  const CarrisPattern({
    required this.id,
    required this.lineId,
    required this.routeId,
    required this.headsign,
    required this.directionId,
    required this.shapeId,
    required this.path,
    required this.tripIds,
  });

  final String id;
  final String lineId;
  final String routeId;
  final String headsign;
  final int? directionId;
  final String? shapeId;

  /// Sequência de paragens: (stopId, tempo em segundos desde a meia-noite).
  final List<CarrisPathStop> path;

  /// Identificadores das viagens que seguem este padrão.
  final List<String> tripIds;

  /// Converte para [Trip], para reutilizar os ecrãs existentes.
  Trip toTrip() => Trip(
        id: id,
        routeId: routeId,
        serviceId: 'carris',
        headsign: headsign,
        shapeId: shapeId,
        directionId: directionId,
      );

  /// Converte o percurso em stop_times para o DepartureEngine.
  List<StopTime> toStopTimes() => [
        for (var i = 0; i < path.length; i++)
          StopTime(
            tripId: id,
            stopId: path[i].stopId,
            arrival: path[i].seconds,
            departure: path[i].seconds,
            sequence: i + 1,
          ),
      ];
}

/// Uma paragem dentro do percurso de um padrão.
class CarrisPathStop {
  const CarrisPathStop({required this.stopId, required this.seconds});

  final String stopId;

  /// Segundos desde a meia-noite (primeira viagem do padrão).
  final int seconds;
}

/// Uma chegada prevista devolvida por `GET /arrivals/by_stop/:id`.
class CarrisArrival {
  const CarrisArrival({
    required this.lineId,
    required this.headsign,
    required this.scheduled,
    this.estimated,
    this.observed,
    required this.stopSequence,
    required this.tripId,
    this.routeId,
    this.shapeId,
    this.directionId,
    this.color,
  });

  final String lineId;
  final String headsign;
  final int scheduled;
  final int? estimated;
  final int? observed;
  final int stopSequence;
  final String tripId;
  final String? routeId;
  final String? shapeId;
  final int? directionId;
  final int? color;

  /// Segundos desde a meia-noite: preferimos a estimativa, depois o observado,
  /// e por fim o horário teórico.
  int get departureSeconds => estimated ?? observed ?? scheduled;
}
