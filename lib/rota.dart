import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'areas.dart';

/// Endereço recebido de outro app (ex.: iFood), aguardando o mapa.
final pedidoDestino = ValueNotifier<Destino?>(null);

class Destino {
  const Destino({this.ponto, this.texto});
  final LatLng? ponto;
  final String? texto;
}

class Rota {
  Rota(this.pontos, this.metros, this.segundos, [this.passos = const []]);
  final List<LatLng> pontos;
  final double metros;
  final double segundos;
  final List<Passo> passos;
}

/// Uma manobra da rota; [indice] é o ponto do traçado onde ela acontece.
class Passo {
  const Passo(this.tipo, this.lado, this.rua, this.indice);
  final String tipo;
  final String lado;
  final String rua;
  final int indice;

  String get instrucao {
    if (tipo == 'arrive') return 'Chegada ao destino';
    if (tipo.contains('roundabout') || tipo == 'rotary') {
      return 'Entre na rotatória';
    }
    return switch (lado) {
      'left' => 'Vire à esquerda',
      'right' => 'Vire à direita',
      'slight left' => 'Mantenha-se à esquerda',
      'slight right' => 'Mantenha-se à direita',
      'sharp left' => 'Curva fechada à esquerda',
      'sharp right' => 'Curva fechada à direita',
      'uturn' => 'Faça o retorno',
      _ => 'Siga em frente',
    };
  }
}

class Progresso {
  const Progresso(this.restante, this.proximo, this.ateProximo);
  final double restante;
  final Passo? proximo;
  final double ateProximo;
}

const _metro = Distance();

/// Quanto falta e qual é a próxima manobra a partir da posição [p].
Progresso progresso(LatLng p, Rota r) {
  if (r.pontos.length < 2) return const Progresso(0, null, 0);
  var seg = 0;
  var menor = double.infinity;
  for (var i = 0; i + 1 < r.pontos.length; i++) {
    final d = metrosAteRota(p, [r.pontos[i], r.pontos[i + 1]]);
    if (d < menor) {
      menor = d;
      seg = i;
    }
  }
  // distância ao longo do traçado, da posição até o ponto [fim]
  double ate(int fim) {
    var total = _metro.as(LengthUnit.Meter, p, r.pontos[seg + 1]).toDouble();
    for (var i = seg + 1; i < fim; i++) {
      total += _metro.as(LengthUnit.Meter, r.pontos[i], r.pontos[i + 1]);
    }
    return total;
  }

  final proximo = r.passos.where((x) => x.indice > seg).firstOrNull;
  return Progresso(ate(r.pontos.length - 1), proximo,
      proximo == null ? 0 : ate(proximo.indice));
}

int _indiceMaisProximo(List<LatLng> pontos, LatLng p, int inicio) {
  var melhor = inicio;
  var menor = double.infinity;
  for (var i = inicio; i < pontos.length; i++) {
    final d = _metro.as(LengthUnit.Meter, p, pontos[i]).toDouble();
    if (d < menor) {
      menor = d;
      melhor = i;
    }
  }
  return melhor;
}

/// Converte a resposta do servidor de rotas.
Rota lerRota(Map<String, dynamic> r) {
  LatLng ponto(dynamic c) =>
      LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble());
  final pontos = [
    for (final c in r['geometry']['coordinates'] as List) ponto(c)
  ];
  final passos = <Passo>[];
  var indice = 0;
  for (final perna in (r['legs'] as List? ?? const [])) {
    for (final s in perna['steps'] as List) {
      final m = s['maneuver'] as Map;
      if (m['type'] == 'depart') continue;
      indice = _indiceMaisProximo(pontos, ponto(m['location']), indice);
      passos.add(Passo(m['type'] as String, m['modifier'] as String? ?? '',
          s['name'] as String? ?? '', indice));
    }
  }
  return Rota(pontos, (r['distance'] as num).toDouble(),
      (r['duration'] as num).toDouble(), passos);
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

const _cabecalho = {'User-Agent': 'BikeWaze/0.6 (br.com.bikewaze.bike_waze)'};

Future<dynamic> _json(Uri url) async {
  final r = await http
      .get(url, headers: _cabecalho)
      .timeout(const Duration(seconds: 15));
  if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
  return jsonDecode(utf8.decode(r.bodyBytes));
}

// O Nominatim permite no máximo 1 pedido por segundo.
Future<void> _fila = Future.value();

Future<dynamic> _nominatim(String caminho, Map<String, String> consulta) async {
  final vez = _fila;
  _fila = vez.then((_) => Future.delayed(const Duration(milliseconds: 1100)));
  await vez;
  return _json(Uri.https('nominatim.openstreetmap.org', caminho,
      {...consulta, 'format': 'jsonv2', 'accept-language': 'pt-BR'}));
}

/// Ruas, bairros, endereços e estabelecimentos, do mais perto ao mais longe.
Future<List<(LatLng, String)>> buscarLugares(String texto, LatLng perto) async {
  final lista = await _nominatim('/search', {
    'q': texto,
    'limit': '10',
    'countrycodes': 'br',
    'viewbox': '${perto.longitude - 0.3},${perto.latitude + 0.3},'
        '${perto.longitude + 0.3},${perto.latitude - 0.3}',
  }) as List;
  final achados = [
    for (final m in lista)
      (
        LatLng(double.parse(m['lat'] as String),
            double.parse(m['lon'] as String)),
        m['display_name'] as String,
      )
  ];
  achados.sort((a, b) => _metro(perto, a.$1).compareTo(_metro(perto, b.$1)));
  return achados;
}

final _enderecos = <String, Future<String>>{};

/// Endereço aproximado (rua e bairro) de um ponto.
Future<String> enderecoAproximado(LatLng p) {
  final chave = '${p.latitude.toStringAsFixed(4)},'
      '${p.longitude.toStringAsFixed(4)}';
  return _enderecos[chave] ??= () async {
    try {
      final j = await _nominatim('/reverse',
          {'lat': '${p.latitude}', 'lon': '${p.longitude}', 'zoom': '17'});
      final e = j['address'] as Map? ?? const {};
      final partes = [
        e['road'],
        e['suburb'] ?? e['neighbourhood'],
        e['city'] ?? e['town'] ?? e['village'],
      ].whereType<String>();
      return partes.isEmpty ? 'Endereço não identificado' : partes.join(', ');
    } catch (_) {
      _enderecos.remove(chave);
      return 'Endereço indisponível';
    }
  }();
}

/// Uma opção de caminho e o que ela atravessa.
class Opcao {
  const Opcao(this.rota, this.avaliacao);
  final Rota rota;
  final Avaliacao avaliacao;
}

/// Limite do servidor para a soma dos contornos a evitar (é de 10 km).
const limiteContornos = 9500.0;

List<Rota> _lerRotas(dynamic j) => [
      for (final r in j['routes'] as List)
        lerRota(r as Map<String, dynamic>)
    ];

// Os servidores públicos aceitam cerca de 1 pedido por segundo.
Future<List<Rota>> _valhalla(LatLng de, LatLng para, List<Zona> evitar) async {
  final r = await http
      .post(
        Uri.https('valhalla1.openstreetmap.de', '/route'),
        headers: {..._cabecalho, 'Content-Type': 'application/json'},
        body: jsonEncode({
          'locations': [
            {'lat': de.latitude, 'lon': de.longitude},
            {'lat': para.latitude, 'lon': para.longitude},
          ],
          'costing': 'bicycle',
          'costing_options': {
            // foge de subidas e de avenidas movimentadas quando dá
            'bicycle': {'use_hills': 0.2, 'use_roads': 0.4}
          },
          'format': 'osrm',
          'shape_format': 'geojson',
          'language': 'pt-BR',
          'alternates': 2,
          if (evitar.isNotEmpty)
            'exclude_polygons': [
              for (final z in evitar)
                [
                  for (final p in [...z.contorno, z.contorno.first])
                    [p.longitude, p.latitude]
                ]
            ],
        }),
      )
      .timeout(const Duration(seconds: 20));
  if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
  return _lerRotas(jsonDecode(utf8.decode(r.bodyBytes)));
}

/// Servidor reserva: dá alternativas, mas não sabe desviar de áreas.
Future<List<Rota>> _osrm(LatLng de, LatLng para) async =>
    _lerRotas(await _json(Uri.parse(
        'https://routing.openstreetmap.de/routed-bike/route/v1/driving/'
        '${de.longitude},${de.latitude};${para.longitude},${para.latitude}'
        '?overview=full&geometries=geojson&steps=true&alternatives=3')));

/// Zonas que vale a pena pedir para o servidor evitar: não dá para evitar
/// a área onde se está ou aonde se quer chegar.
List<Zona> escolherEvitadas(
    Iterable<Zona> atravessadas, LatLng de, LatLng para) {
  final ordem = atravessadas
      .where((z) => !z.contem(de) && !z.contem(para))
      .toList()
    ..sort((a, b) => a.prioridade.compareTo(b.prioridade));
  var total = 0.0;
  return [
    for (final z in ordem)
      if (total + perimetro(z.contorno) <= limiteContornos &&
          (total += perimetro(z.contorno)) > 0)
        z
  ];
}

/// Ordena da mais segura para a menos segura e tira as repetidas.
/// No máximo 3, sempre incluindo a mais curta.
List<Opcao> ordenarOpcoes(List<Rota> rotas, List<Zona> zonas) {
  final unicas = <Rota>[];
  for (final r in rotas) {
    final repetida = unicas.any((u) =>
        (u.metros - r.metros).abs() < 30 &&
        r.pontos.every((p) => metrosAteRota(p, u.pontos) < 30));
    if (!repetida) unicas.add(r);
  }
  final opcoes = [for (final r in unicas) Opcao(r, avaliar(r.pontos, zonas))]
    ..sort((a, b) {
      var c = a.avaliacao.metrosDeRisco.compareTo(b.avaliacao.metrosDeRisco);
      if (c != 0) return c;
      c = a.avaliacao.ladeiras.length.compareTo(b.avaliacao.ladeiras.length);
      return c != 0 ? c : a.rota.metros.compareTo(b.rota.metros);
    });
  if (opcoes.length <= 3) return opcoes;
  final curta =
      opcoes.reduce((a, b) => a.rota.metros <= b.rota.metros ? a : b);
  final tres = opcoes.take(3).toList();
  if (!tres.contains(curta)) tres[2] = curta;
  return tres;
}

/// Opções de rota de bicicleta, desviando do que foi marcado quando possível.
Future<List<Opcao>> calcularRotas(LatLng de, LatLng para,
    [List<Zona> zonas = const []]) async {
  Future<void> espera() => Future.delayed(const Duration(milliseconds: 1100));
  final rotas = <Rota>[];
  try {
    rotas.addAll(await _valhalla(de, para, const []));
    final atravessadas = <Zona>{};
    // um desvio pode cair em outra área: tenta de novo até duas vezes
    for (var i = 0; i < 2; i++) {
      final antes = atravessadas.length;
      for (final r in rotas) {
        final a = avaliar(r.pontos, zonas);
        atravessadas.addAll([...a.riscos, ...a.ladeiras]);
      }
      final evitar = escolherEvitadas(atravessadas, de, para);
      if (atravessadas.length == antes || evitar.isEmpty) break;
      await espera();
      try {
        rotas.addAll(await _valhalla(de, para, evitar));
      } catch (_) {
        break; // sem caminho que desvie: ficam as rotas já achadas, com aviso
      }
    }
  } catch (_) {
    rotas.addAll(await _osrm(de, para));
  }
  if (rotas.isEmpty) throw Exception('sem rota');
  return ordenarOpcoes(rotas, zonas);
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
