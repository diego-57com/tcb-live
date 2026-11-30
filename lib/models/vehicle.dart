import 'package:latlong2/latlong.dart';

/// Um veículo (autocarro) em posição de tempo real.
class LiveVehicle {
  const LiveVehicle({
    required this.id,
    required this.lat,
    required this.lon,
    this.routeId,
    this.routeName,
    this.headsign,
    this.routeColor,
    this.bearing,
    this.speedKmh,
    this.tripId,
    this.directionId,
    this.updatedAt,
  });

  final String id;
  final double lat;
  final double lon;
  final String? routeId;

  /// Número curto da carreira (ex.: "3", "15").
  final String? routeName;

  /// Destino da viagem (ex.: "Terminal").
  final String? headsign;

  /// Cor da carreira em ARGB (opcional).
  final int? routeColor;

  /// Rumo em graus (0=N, 90=E); usado para rodar o ícone.
  final double? bearing;

  /// Velocidade em km/h (pode ser null).
  final double? speedKmh;
  final String? tripId;

  /// Sentido da viagem (0/1 na Carris Metropolitana).
  final int? directionId;
  final DateTime? updatedAt;

  LatLng get point => LatLng(lat, lon);

  LiveVehicle copyWith({
    String? id,
    double? lat,
    double? lon,
    String? routeId,
    String? routeName,
    String? headsign,
    int? routeColor,
    double? bearing,
    double? speedKmh,
    String? tripId,
    int? directionId,
    DateTime? updatedAt,
  }) {
    return LiveVehicle(
      id: id ?? this.id,
      lat: lat ?? this.lat,
      lon: lon ?? this.lon,
      routeId: routeId ?? this.routeId,
      routeName: routeName ?? this.routeName,
      headsign: headsign ?? this.headsign,
      routeColor: routeColor ?? this.routeColor,
      bearing: bearing ?? this.bearing,
      speedKmh: speedKmh ?? this.speedKmh,
      tripId: tripId ?? this.tripId,
      directionId: directionId ?? this.directionId,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
