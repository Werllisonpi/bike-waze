import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _distancia = Distance();

class Bairro {
  const Bairro(this.id, this.nome, this.centro, this.limites);

  /// Identificador do OpenStreetMap: igual em todos os celulares.
  final int id;
  final String nome;
  final LatLng centro;

  /// Trechos do contorno do bairro.
  final List<List<LatLng>> limites;

  /// Conta quantas vezes uma linha que sai do ponto cruza o contorno:
  /// número ímpar significa que o ponto está dentro.
  bool contem(LatLng p) {
    var dentro = false;
    for (final trecho in limites) {
      for (var i = 1; i < trecho.length; i++) {
        final a = trecho[i - 1], b = trecho[i];
        if ((a.latitude > p.latitude) == (b.latitude > p.latitude)) continue;
        final lng = a.longitude +
            (p.latitude - a.latitude) /
                (b.latitude - a.latitude) *
                (b.longitude - a.longitude);
        if (p.longitude < lng) dentro = !dentro;
      }
    }
    return dentro;
  }
}

LatLng _ponto(Map m) =>
    LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble());

/// Lê a resposta do Overpass (limites de bairro com geometria).
List<Bairro> lerBairros(Map<String, dynamic> resposta) {
  final bairros = <Bairro>[];
  for (final e in resposta['elements'] as List) {
    final nome = (e['tags'] as Map?)?['name'] as String?;
    if (e['type'] != 'relation' || nome == null) continue;
    final limites = <List<LatLng>>[];
    LatLng? rotulo;
    for (final m in e['members'] as List) {
      if (m['type'] == 'way' && m['geometry'] != null) {
        limites.add([for (final g in m['geometry'] as List) _ponto(g as Map)]);
      } else if (m['type'] == 'node' && m['lat'] != null) {
        rotulo = _ponto(m as Map);
      }
    }
    if (limites.isEmpty) continue;
    final b = e['bounds'] as Map;
    final meio = LatLng(
        ((b['minlat'] as num) + (b['maxlat'] as num)) / 2,
        ((b['minlon'] as num) + (b['maxlon'] as num)) / 2);
    // mesma numeração da versão anterior (2 = relação)
    bairros.add(
        Bairro((e['id'] as int) * 4 + 2, nome, rotulo ?? meio, limites));
  }
  return bairros;
}

List<Bairro>? _doRio;
List<double> _areaDoRio = const [];

/// Na região do Rio os bairros já vêm dentro do app. Fora dela, são baixados
/// (raio de 6 km) e guardados no celular por até 30 dias.
Future<List<Bairro>> carregarBairros(LatLng perto) async {
  if (_doRio == null) {
    final dados = jsonDecode(
            await rootBundle.loadString('assets/bairros_rio.json'))
        as Map<String, dynamic>;
    _areaDoRio = [for (final v in dados['area'] as List) (v as num).toDouble()];
    _doRio = lerBairros(dados);
  }
  final [sul, oeste, norte, leste] = _areaDoRio;
  if (perto.latitude > sul &&
      perto.latitude < norte &&
      perto.longitude > oeste &&
      perto.longitude < leste) {
    return _doRio!;
  }
  final p = await SharedPreferences.getInstance();
  Map<String, dynamic>? salvo;
  try {
    salvo = jsonDecode(p.getString('limites') ?? 'null')
        as Map<String, dynamic>?;
  } catch (_) {
    salvo = null;
  }
  if (salvo != null) {
    final centro = LatLng(salvo['lat'] as double, salvo['lng'] as double);
    final idade = DateTime.now()
        .difference(DateTime.parse(salvo['data'] as String))
        .inDays;
    if (idade < 30 && _distancia(centro, perto) < 3000) {
      return lerBairros(salvo['resposta'] as Map<String, dynamic>);
    }
  }
  final consulta = '[out:json][timeout:60];'
      'relation["boundary"="administrative"]["admin_level"="10"]["name"]'
      '(around:6000,${perto.latitude},${perto.longitude});'
      'out geom;';
  final r = await http.get(
    Uri.https('overpass-api.de', '/api/interpreter', {'data': consulta}),
    headers: const {
      'User-Agent': 'BikeWaze/0.5 (br.com.bikewaze.bike_waze)'
    },
  ).timeout(const Duration(seconds: 90));
  if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
  final resposta =
      jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  await p.setString(
      'limites',
      jsonEncode({
        'lat': perto.latitude,
        'lng': perto.longitude,
        'data': DateTime.now().toIso8601String(),
        'resposta': resposta,
      }));
  return lerBairros(resposta);
}
