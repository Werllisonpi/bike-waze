import 'dart:math';

import 'package:latlong2/latlong.dart';

import 'models.dart';

enum TipoArea {
  risco('Área de risco (favela)'),
  roubo('Muito roubo');

  const TipoArea(this.rotulo);
  final String rotulo;
}

/// Região marcada pelo administrador.
class AreaRisco {
  const AreaRisco(this.id, this.nome, this.tipo, this.pontos);
  final String id;
  final String nome;
  final TipoArea tipo;
  final List<LatLng> pontos;

  factory AreaRisco.deMapa(Map<String, dynamic> m) => AreaRisco(
        m['id'] as String,
        m['nome'] as String,
        TipoArea.values.firstWhere((t) => t.name == m['tipo'],
            orElse: () => TipoArea.risco),
        [
          for (final p in m['pontos'] as List)
            LatLng(((p as List)[0] as num).toDouble(), (p[1] as num).toDouble())
        ],
      );

  Map<String, dynamic> paraMapa() => {
        'id': id,
        'nome': nome,
        'tipo': tipo.name,
        'pontos': [
          for (final p in pontos) [p.latitude, p.longitude]
        ],
      };
}

const _metro = Distance();

bool dentroDoContorno(LatLng p, List<LatLng> c) {
  var dentro = false;
  for (var i = 0, j = c.length - 1; i < c.length; j = i++) {
    final a = c[i], b = c[j];
    if ((a.latitude > p.latitude) == (b.latitude > p.latitude)) continue;
    final lng = a.longitude +
        (p.latitude - a.latitude) /
            (b.latitude - a.latitude) *
            (b.longitude - a.longitude);
    if (p.longitude < lng) dentro = !dentro;
  }
  return dentro;
}

double perimetro(List<LatLng> c) {
  var total = 0.0;
  for (var i = 0, j = c.length - 1; i < c.length; j = i++) {
    total += _metro.as(LengthUnit.Meter, c[j], c[i]);
  }
  return total;
}

/// Algo que a rota deve evitar. Quanto menor a [prioridade], mais importante.
class Zona {
  Zona(this.nome, this.contorno, this.prioridade);
  final String nome;
  final List<LatLng> contorno;
  final int prioridade;

  bool get ladeira => prioridade == 3;
  bool contem(LatLng p) => dentroDoContorno(p, contorno);
}

List<LatLng> _quadrado(LatLng c, double metros) {
  final dLat = metros / 111320;
  final dLng = dLat / cos(c.latitude * pi / 180);
  return [
    LatLng(c.latitude - dLat, c.longitude - dLng),
    LatLng(c.latitude - dLat, c.longitude + dLng),
    LatLng(c.latitude + dLat, c.longitude + dLng),
    LatLng(c.latitude + dLat, c.longitude - dLng),
  ];
}

/// Áreas do administrador, mais os avisos ativos de risco, assalto e ladeira.
List<Zona> zonasAEvitar(List<AreaRisco> areas, List<Aviso> avisos) => [
      for (final a in areas)
        Zona(a.nome, a.pontos, a.tipo == TipoArea.risco ? 0 : 1),
      for (final a in avisos.where((a) => a.ativo))
        if (a.categoria == Categoria.risco || a.categoria == Categoria.assalto)
          Zona(a.categoria.rotulo, _quadrado(a.ponto, 60), 2)
        else if (a.categoria == Categoria.ladeira)
          Zona(a.categoria.rotulo, _quadrado(a.ponto, 30), 3),
    ];

/// O que um traçado atravessa.
class Avaliacao {
  const Avaliacao(this.metrosDeRisco, this.riscos, this.ladeiras);
  final double metrosDeRisco;
  final List<Zona> riscos;
  final List<Zona> ladeiras;

  bool get limpa => riscos.isEmpty && ladeiras.isEmpty;

  String get resumo {
    if (limpa) return 'Sem áreas marcadas no caminho';
    final nomes = {for (final z in riscos) z.nome}.toList();
    return [
      if (nomes.isNotEmpty)
        'Passa por: ${nomes.take(2).join(', ')}'
            '${nomes.length > 2 ? ' e outras' : ''}',
      if (ladeiras.isNotEmpty) '${ladeiras.length} ladeira(s)',
    ].join(' · ');
  }
}

Avaliacao avaliar(List<LatLng> rota, List<Zona> zonas) {
  if (zonas.isEmpty || rota.isEmpty) return const Avaliacao(0, [], []);
  final atravessadas = <Zona>{};
  var metros = 0.0;
  for (var i = 0; i + 1 < rota.length; i++) {
    final a = rota[i], b = rota[i + 1];
    final d = _metro.as(LengthUnit.Meter, a, b);
    // amostra a cada ~10 m, para não pular uma área entre dois pontos
    final n = max(1, (d / 10).ceil());
    for (var k = 0; k < n; k++) {
      final t = (k + 0.5) / n;
      final p = LatLng(a.latitude + (b.latitude - a.latitude) * t,
          a.longitude + (b.longitude - a.longitude) * t);
      var emRisco = false;
      for (final z in zonas) {
        if (!z.contem(p)) continue;
        atravessadas.add(z);
        if (!z.ladeira) emRisco = true;
      }
      if (emRisco) metros += d / n;
    }
  }
  return Avaliacao(
      metros,
      atravessadas.where((z) => !z.ladeira).toList(),
      atravessadas.where((z) => z.ladeira).toList());
}
