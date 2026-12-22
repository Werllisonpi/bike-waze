import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Endereço recebido de outro app (ex.: iFood), aguardando o mapa.
final pedidoDestino = ValueNotifier<Destino?>(null);

class Destino {
  const Destino({this.ponto, this.texto});
  final LatLng? ponto;
  final String? texto;
}

class Rota {
  const Rota(this.pontos, this.metros, this.segundos);
  final List<LatLng> pontos;
  final double metros;
  final double segundos;
}

final _coordenadas =
    RegExp(r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)');

LatLng? _ponto(String s) {
  final m = _coordenadas.firstMatch(s);
  if (m == null) return null;
  final lat = double.parse(m[1]!), lng = double.parse(m[2]!);
  if (lat.abs() > 90 || lng.abs() > 180 || (lat == 0 && lng == 0)) return null;
  return LatLng(lat, lng);
}

String _decodificar(String s) {
  try {
    return Uri.decodeComponent(s.replaceAll('+', ' '));
  } catch (_) {
    return s;
  }
}

/// Entende links "geo:" e "google.navigation:".
Destino? lerDestino(String link) {
  final doisPontos = link.indexOf(':');
  if (doisPontos < 0) return null;
  final esquema = link.substring(0, doisPontos).toLowerCase();
  if (esquema != 'geo' && esquema != 'google.navigation') return null;
  final resto = link.substring(doisPontos + 1);

  final q = RegExp(r'(?:^|[?&])q=([^&]*)').firstMatch(resto);
  if (q != null) {
    final valor = _decodificar(q[1]!).trim();
    final p = _ponto(valor);
    if (p != null) return Destino(ponto: p);
    if (valor.isNotEmpty) return Destino(texto: valor);
  }
  final p = _ponto(_decodificar(resto));
  return p == null ? null : Destino(ponto: p);
}

const _cabecalho = {'User-Agent': 'BikeWaze/0.2 (br.com.bikewaze.bike_waze)'};

Future<dynamic> _json(Uri url) async {
  final r = await http
      .get(url, headers: _cabecalho)
      .timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes));
}

/// Busca no Nominatim (OpenStreetMap). Devolve o resultado mais próximo.
Future<(LatLng, String)?> buscarEndereco(String texto, LatLng perto) async {
  final lista = await _json(Uri.https('nominatim.openstreetmap.org', '/search', {
    'q': texto,
    'format': 'jsonv2',
    'limit': '8',
    'countrycodes': 'br',
    'accept-language': 'pt-BR',
    'viewbox': '${perto.longitude - 0.3},${perto.latitude + 0.3},'
        '${perto.longitude + 0.3},${perto.latitude - 0.3}',
  })) as List;
  final achados = [
    for (final m in lista)
      (
        LatLng(double.parse(m['lat'] as String),
            double.parse(m['lon'] as String)),
        m['display_name'] as String,
      )
  ];
  if (achados.isEmpty) return null;
  const d = Distance();
  achados.sort((a, b) => d(perto, a.$1).compareTo(d(perto, b.$1)));
  return achados.first;
}

/// Rota de bicicleta no servidor público da FOSSGIS (uso leve).
Future<Rota> calcularRota(LatLng de, LatLng para) async {
  final j = await _json(Uri.parse(
      'https://routing.openstreetmap.de/routed-bike/route/v1/driving/'
      '${de.longitude},${de.latitude};${para.longitude},${para.latitude}'
      '?overview=full&geometries=geojson'));
  final r = (j['routes'] as List).first;
  return Rota(
    [
      for (final c in r['geometry']['coordinates'] as List)
        LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())
    ],
    (r['distance'] as num).toDouble(),
    (r['duration'] as num).toDouble(),
  );
}

/// Distância aproximada, em metros, de um ponto até o traçado.
double metrosAteRota(LatLng p, List<LatLng> rota) {
  const grau = 111320.0;
  final escala = cos(p.latitude * pi / 180);
  var menor = double.infinity;
  for (var i = 0; i + 1 < rota.length; i++) {
    final ax = (rota[i].longitude - p.longitude) * grau * escala;
    final ay = (rota[i].latitude - p.latitude) * grau;
    final dx = (rota[i + 1].longitude - p.longitude) * grau * escala - ax;
    final dy = (rota[i + 1].latitude - p.latitude) * grau - ay;
    final comprimento = dx * dx + dy * dy;
    final t = comprimento == 0
        ? 0.0
        : (-(ax * dx + ay * dy) / comprimento).clamp(0.0, 1.0);
    menor = min(menor, sqrt(pow(ax + t * dx, 2) + pow(ay + t * dy, 2)));
  }
  return menor;
}
