import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models.dart';

/// O servidor recusou o aviso de forma definitiva (não adianta reenviar).
class EnvioRecusado implements Exception {}

abstract class Repo {
  String get usuarioId;
  Future<List<Aviso>> avisos({bool somenteMeus = false});
  Future<void> publicar(Aviso aviso);
  Future<void> votar(String avisoId, String tipo);
  Future<List<Ciclista>> ciclistas();

  /// null desliga o compartilhamento.
  Future<void> compartilhar(LatLng? ponto);
  Future<String> nome();
  Future<void> salvarNome(String nome);
  void ouvir(void Function() aoMudar);
  Future<void> fechar();
}

class SupabaseRepo implements Repo {
  SupabaseRepo(this.client) : usuarioId = client.auth.currentUser!.id;

  final SupabaseClient client;
  RealtimeChannel? _canal;

  @override
  final String usuarioId;

  static const _colunas =
      '*, usuarios!avisos_usuario_id_fkey(nome), confirmacoes(usuario_id, tipo)';

  @override
  Future<List<Aviso>> avisos({bool somenteMeus = false}) async {
    var q = client.from('avisos').select(_colunas);
    if (somenteMeus) {
      q = q.eq('usuario_id', usuarioId);
    } else {
      final desde = DateTime.now().toUtc().subtract(const Duration(days: 7));
      // os antigos ainda ativos entram para o app decidir se continuam
      q = q.or('status.eq.ativo,criado_em.gte.${desde.toIso8601String()}');
    }
    final linhas = await q
        .order('criado_em', ascending: false)
        .limit(200)
        .timeout(const Duration(seconds: 10));
    return linhas.map(Aviso.deServidor).toList();
  }

  @override
  Future<void> publicar(Aviso a) async {
    try {
      await client.from('avisos').insert({
        'id': a.id,
        'usuario_id': usuarioId,
        'categoria': a.categoria.name,
        'latitude': a.ponto.latitude,
        'longitude': a.ponto.longitude,
        'comentario': a.comentario,
        'criado_em': a.criadoEm.toUtc().toIso8601String(),
      }).timeout(const Duration(seconds: 10));
    } on PostgrestException catch (e) {
      if (e.code == '23505') return; // já tinha chegado numa tentativa anterior
      if (e.code?.startsWith('23') ?? false) throw EnvioRecusado();
      rethrow;
    }
  }

  @override
  Future<void> votar(String avisoId, String tipo) => client
      .from('confirmacoes')
      .upsert({'aviso_id': avisoId, 'usuario_id': usuarioId, 'tipo': tipo},
          onConflict: 'aviso_id,usuario_id')
      .timeout(const Duration(seconds: 10));

  @override
  Future<List<Ciclista>> ciclistas() async {
    final linhas = await client
        .from('localizacoes')
        .select('usuario_id, latitude, longitude, '
            'usuarios!localizacoes_usuario_id_fkey(nome)')
        .eq('compartilhando', true)
        .neq('usuario_id', usuarioId)
        .timeout(const Duration(seconds: 10));
    return [
      for (final m in linhas)
        Ciclista(
          m['usuario_id'] as String,
          (m['usuarios'] as Map?)?['nome'] as String? ?? 'Ciclista',
          LatLng((m['latitude'] as num).toDouble(),
              (m['longitude'] as num).toDouble()),
        )
    ];
  }

  @override
  Future<void> compartilhar(LatLng? ponto) => client
      .from('localizacoes')
      .upsert({
        'usuario_id': usuarioId,
        'latitude': ponto?.latitude,
        'longitude': ponto?.longitude,
        'compartilhando': ponto != null,
      })
      .timeout(const Duration(seconds: 10));

  @override
  Future<String> nome() async {
    final m = await client
        .from('usuarios')
        .select('nome')
        .eq('id', usuarioId)
        .single()
        .timeout(const Duration(seconds: 10));
    return m['nome'] as String;
  }

  @override
  Future<void> salvarNome(String nome) => client
      .from('usuarios')
      .update({'nome': nome})
      .eq('id', usuarioId)
      .timeout(const Duration(seconds: 10));

  @override
  void ouvir(void Function() aoMudar) {
    var canal = client.channel('mudancas');
    for (final tabela in ['avisos', 'confirmacoes']) {
      canal = canal.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: tabela,
        callback: (_) => aoMudar(),
      );
    }
    _canal = canal..subscribe();
  }

  @override
  Future<void> fechar() async {
    if (_canal != null) await client.removeChannel(_canal!);
  }
}

/// Dados fictícios, só na memória. Nunca toca no servidor.
class DemoRepo implements Repo {
  static const centro = LatLng(-23.5614, -46.6559); // Av. Paulista

  @override
  final String usuarioId = 'demo-voce';
  String _nome = 'Você (demo)';

  late final List<Aviso> _lista = [
    _ficticio('1', Categoria.buraco, 0.0012, 0.0008, 12, 'Exemplo: buraco na faixa da direita'),
    _ficticio('2', Categoria.alagamento, -0.0018, 0.0015, 35, 'Exemplo: água cobrindo a ciclofaixa'),
    _ficticio('3', Categoria.ladeira, 0.0021, -0.0019, 90, null),
    _ficticio('4', Categoria.interditada, -0.0009, -0.0023, 160, 'Exemplo: obra na pista'),
  ];

  Aviso _ficticio(String id, Categoria c, double dLat, double dLng, int min,
          String? texto) =>
      Aviso(
        id: 'demo-$id',
        usuarioId: 'demo-outro',
        autor: 'Ciclista fictício',
        categoria: c,
        ponto: LatLng(centro.latitude + dLat, centro.longitude + dLng),
        criadoEm: DateTime.now().subtract(Duration(minutes: min)),
        comentario: texto,
      );

  @override
  Future<List<Aviso>> avisos({bool somenteMeus = false}) async {
    final l = _lista
        .where((a) => !somenteMeus || a.usuarioId == usuarioId)
        .toList()
      ..sort((a, b) => b.criadoEm.compareTo(a.criadoEm));
    return l;
  }

  @override
  Future<void> publicar(Aviso aviso) async => _lista.add(Aviso(
        id: aviso.id,
        usuarioId: usuarioId,
        autor: _nome,
        categoria: aviso.categoria,
        ponto: aviso.ponto,
        criadoEm: aviso.criadoEm,
        comentario: aviso.comentario,
      ));

  @override
  Future<void> votar(String avisoId, String tipo) async =>
      _lista.firstWhere((a) => a.id == avisoId).votar(usuarioId, tipo);

  @override
  Future<List<Ciclista>> ciclistas() async => [
        Ciclista('demo-outro', 'Ciclista fictício',
            LatLng(centro.latitude + 0.0006, centro.longitude - 0.0012)),
      ];

  @override
  Future<void> compartilhar(LatLng? ponto) async {}
  @override
  Future<String> nome() async => _nome;
  @override
  Future<void> salvarNome(String nome) async => _nome = nome;
  @override
  void ouvir(void Function() aoMudar) {}
  @override
  Future<void> fechar() async {}
}
