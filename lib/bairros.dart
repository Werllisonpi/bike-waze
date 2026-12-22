import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Bairro {
  const Bairro(this.id, this.nome, this.centro);

  /// Identificador do OpenStreetMap: igual em todos os celulares.
  final int id;
  final String nome;
  final LatLng centro;
}

const _distancia = Distance();

/// Lê a resposta do Overpass, sem repetir o mesmo bairro.
List<Bairro> lerBairros(Map<String, dynamic> resposta) {
  const ordem = {'node': 0, 'way': 1, 'relation': 2};
  final itens = [...resposta['elements'] as List]..sort((a, b) {
      final t = ordem[a['type']]!.compareTo(ordem[b['type']]!);
      return t != 0 ? t : (a['id'] as int).compareTo(b['id'] as int);
    });
  final bairros = <Bairro>[];
  for (final e in itens) {
    final nome = (e['tags'] as Map?)?['name'] as String?;
    final c = e['center'] ?? e;
    if (nome == null || c['lat'] == null) continue;
    final centro = LatLng(
        (c['lat'] as num).toDouble(), (c['lon'] as num).toDouble());
    if (bairros.any(
        (b) => b.nome == nome && _distancia(b.centro, centro) < 2000)) {
      continue;
    }
    // separa os tipos, que têm numerações independentes no OpenStreetMap
    final id = (e['id'] as int) * 4 + ordem[e['type']]!;
    bairros.add(Bairro(id, nome, centro));
  }
  return bairros;
}

/// Bairros num raio de 6 km, guardados no celular por até 30 dias.
Future<List<Bairro>> carregarBairros(LatLng perto) async {
  final p = await SharedPreferences.getInstance();
  Map<String, dynamic>? salvo;
  try {
    salvo = jsonDecode(p.getString('bairros') ?? 'null')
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
  final consulta = '[out:json][timeout:25];'
      'nwr["place"~"^(suburb|neighbourhood|quarter)\$"]["name"]'
      '(around:6000,${perto.latitude},${perto.longitude});'
      'out center 200;';
  final r = await http.get(
    Uri.https('overpass-api.de', '/api/interpreter', {'data': consulta}),
    headers: const {
      'User-Agent': 'BikeWaze/0.5 (br.com.bikewaze.bike_waze)'
    },
  ).timeout(const Duration(seconds: 30));
  if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
  final resposta =
      jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  await p.setString(
      'bairros',
      jsonEncode({
        'lat': perto.latitude,
        'lng': perto.longitude,
        'data': DateTime.now().toIso8601String(),
        'resposta': resposta,
      }));
  return lerBairros(resposta);
}
