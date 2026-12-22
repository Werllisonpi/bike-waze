import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

// Vermelho: perigo. Amarelo/laranja: atenção. Azul: água. Cinza: neutro.
enum Categoria {
  buraco('Buraco na rua', Icons.warning_amber_rounded, Color(0xFFFFB300)),
  ladeira('Ladeira íngreme', Icons.terrain, Color(0xFFFFD54F)),
  risco('Área de risco', Icons.gpp_maybe, Color(0xFFEF5350)),
  acidente('Acidente', Icons.car_crash, Color(0xFFFF5252)),
  interditada('Rua interditada', Icons.do_not_disturb_on, Color(0xFFE53935)),
  obra('Obra', Icons.construction, Color(0xFFFF9800)),
  pavimento('Pavimento ruim', Icons.texture, Color(0xFFFFCA28)),
  assalto('Assalto ou perigo', Icons.report, Color(0xFFFF1744)),
  alagamento('Alagamento', Icons.water, Color(0xFF42A5F5)),
  transito('Trânsito intenso', Icons.traffic, Color(0xFFFF7043)),
  outro('Outros problemas', Icons.info, Color(0xFFB0BEC5));

  const Categoria(this.rotulo, this.icone, this.cor);
  final String rotulo;
  final IconData icone;
  final Color cor;

  static Categoria deNome(String? nome) =>
      values.firstWhere((c) => c.name == nome, orElse: () => outro);
}

const confirmado = 'confirmado';
const resolvido = 'resolvido';
const falso = 'falso';

/// Mesmos limites do banco de dados.
const votosParaRemover = 3;
const confirmacoesParaManter = 3;

class Aviso {
  Aviso({
    required this.id,
    required this.usuarioId,
    required this.autor,
    required this.categoria,
    required this.ponto,
    required this.criadoEm,
    this.comentario,
    this.status = 'ativo',
    Map<String, String>? votos,
    this.pendente = false,
  }) : votos = votos ?? {};

  final String id;
  final String usuarioId;
  final String autor;
  final Categoria categoria;
  final LatLng ponto;
  final DateTime criadoEm;
  final String? comentario;
  String status;

  /// usuário -> tipo de voto
  final Map<String, String> votos;

  /// Ainda não enviado ao servidor.
  final bool pendente;

  bool get ativo => status == 'ativo';
  int contar(String tipo) => votos.values.where((v) => v == tipo).length;

  /// Mesma regra do banco: o autor, ou duas outras pessoas, encerram o aviso;
  /// três votos de "falso", em maioria, removem o alerta.
  void votar(String usuario, String tipo) {
    votos[usuario] = tipo;
    if (!ativo) return;
    if (votos[usuarioId] == resolvido || contar(resolvido) >= 2) {
      status = resolvido;
    } else if (contar(falso) >= votosParaRemover &&
        contar(falso) > contar(confirmado)) {
      status = falso;
    }
  }

  /// Alertas falsos somem. Depois de 7 dias só continuam os ainda ativos e
  /// bem confirmados.
  bool get visivel =>
      status != falso &&
      (DateTime.now().difference(criadoEm).inDays < 7 ||
          (ativo && contar(confirmado) >= confirmacoesParaManter));

  factory Aviso.deServidor(Map<String, dynamic> m) => Aviso(
        id: m['id'] as String,
        usuarioId: m['usuario_id'] as String,
        autor: (m['usuarios'] as Map?)?['nome'] as String? ?? 'Ciclista',
        categoria: Categoria.deNome(m['categoria'] as String?),
        ponto: LatLng((m['latitude'] as num).toDouble(),
            (m['longitude'] as num).toDouble()),
        criadoEm: DateTime.parse(m['criado_em'] as String).toLocal(),
        comentario: m['comentario'] as String?,
        status: m['status'] as String? ?? 'ativo',
        votos: {
          for (final c in (m['confirmacoes'] as List? ?? const []))
            (c as Map)['usuario_id'] as String: c['tipo'] as String,
        },
      );

  /// Formato salvo no celular (fila de envio e cópia para uso sem internet).
  Map<String, dynamic> paraLocal() => {
        'id': id,
        'usuario_id': usuarioId,
        'usuarios': {'nome': autor},
        'categoria': categoria.name,
        'latitude': ponto.latitude,
        'longitude': ponto.longitude,
        'criado_em': criadoEm.toUtc().toIso8601String(),
        'comentario': comentario,
        'status': status,
        'confirmacoes': [
          for (final v in votos.entries) {'usuario_id': v.key, 'tipo': v.value}
        ],
        'pendente': pendente,
      };

  factory Aviso.deLocal(Map<String, dynamic> m) {
    final a = Aviso.deServidor(m);
    return Aviso(
      id: a.id,
      usuarioId: a.usuarioId,
      autor: a.autor,
      categoria: a.categoria,
      ponto: a.ponto,
      criadoEm: a.criadoEm,
      comentario: a.comentario,
      status: a.status,
      votos: a.votos,
      pendente: m['pendente'] == true,
    );
  }
}

class Ciclista {
  const Ciclista(this.id, this.nome, this.ponto);
  final String id;
  final String nome;
  final LatLng ponto;
}

String textoDistancia(LatLng? de, LatLng para) {
  if (de == null) return 'distância indisponível';
  final m = const Distance().as(LengthUnit.Meter, de, para);
  if (m < 1000) return 'a ~${m.round()} m';
  return 'a ~${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

String textoData(DateTime d) {
  String z(int n) => n.toString().padLeft(2, '0');
  return '${z(d.day)}/${z(d.month)}/${d.year} ${z(d.hour)}:${z(d.minute)}';
}

class Pedalada {
  const Pedalada(this.destino, this.metros, this.data, [this.segundos = 0]);
  final int segundos;
  final String destino;
  final double metros;
  final DateTime data;

  Map<String, dynamic> paraMapa() => {
        'destino': destino,
        'metros': metros,
        'data': data.toIso8601String(),
        'segundos': segundos,
      };

  factory Pedalada.deMapa(Map<String, dynamic> m) => Pedalada(
      m['destino'] as String,
      (m['metros'] as num).toDouble(),
      DateTime.parse(m['data'] as String),
      (m['segundos'] as num?)?.toInt() ?? 0);
}

String textoMetros(double m) => m < 1000
    ? '${(m / 10).round() * 10} m'
    : '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

class Mensagem {
  const Mensagem(
      this.id, this.usuarioId, this.autor, this.texto, this.criadoEm,
      [this.oculta = false]);
  final bool oculta;
  final String id;
  final String usuarioId;
  final String autor;
  final String texto;
  final DateTime criadoEm;
}
