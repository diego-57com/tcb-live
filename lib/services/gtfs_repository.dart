import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/gtfs_models.dart';
import 'gtfs_parser.dart';

/// URL oficial do GTFS estático da TCB (licença CC BY 4.0).
const String kGtfsUrl = 'https://backend.tcbarreiro.pt/download-gtfs';

/// Descarrega e faz cache do GTFS da TCB.
class GtfsRepository {
  GtfsRepository({this.url = kGtfsUrl, this.maxAge = const Duration(days: 1)});

  final String url;
  final Duration maxAge;

  Future<GtfsFeed> load() async {
    List<int>? bytes;
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}tcb_gtfs.zip');
      bytes = await _readCacheIfFresh(file);
      if (bytes == null) {
        bytes = await _download();
        try {
          await file.parent.create(recursive: true);
          await file.writeAsBytes(bytes, flush: true);
        } catch (_) {
          // Cache é opcional; continuamos em memória.
        }
      }
    } catch (_) {
      // Sem path_provider (ex.: Flutter Web) ou falha de cache: descarregar diretamente.
      bytes ??= await _download();
    }
    // O parsing de ~63 000 stop_times corre num isolate separado para nao
    // bloquear a UI durante o arranque.
    return compute(_parseInBackground, bytes);
  }

  static GtfsFeed _parseInBackground(List<int> bytes) => GtfsParser.parse(bytes);

  Future<List<int>?> _readCacheIfFresh(File file) async {
    try {
      if (await file.exists()) {
        final stat = await file.stat();
        final age = DateTime.now().difference(stat.modified);
        if (age < maxAge) return await file.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  Future<List<int>> _download() async {
    final resp = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 30));
    if (resp.statusCode != 200) {
      throw Exception('Falha ao descarregar GTFS (HTTP ${resp.statusCode})');
    }
    return resp.bodyBytes;
  }
}
