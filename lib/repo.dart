import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'areas.dart';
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

  /// Mensagens do bairro, da mais nova para a mais antiga.
  Future<List<Mensagem>> mensagens(int bairroId);
  Future<void> enviarMensagem(int bairroId, String texto);
  Future<void> apagarMensagem(String id);
  Future<void> denunciar(String id);

  /// Devolve a função que encerra a escuta.
  Future<void> Function() ouvirBairro(int bairroId, void Function() aoMudar);

  Future<bool> souAdmin();
  Future<List<AreaRisco>> areas();

  // Só o administrador consegue; o banco recusa os demais.
  Future<void> criarArea(String nome, TipoArea tipo, List<LatLng> pontos);
  Future<void> apagarArea(String id);
  Future<void> apagarAviso(String id);

  /// Últimas mensagens de todos os bairros, para o administrador.
  Future<List<Mensagem>> moderacao();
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
  Future<List<Mensagem>> mensagens(int bairroId) async {
    final desde = DateTime.now().toUtc().subtract(const Duration(days: 7));
    final linhas = await client
        .from('mensagens')
        .select('id, usuario_id, texto, criado_em, '
            'usuarios!mensagens_usuario_id_fkey(nome)')
        .eq('bairro_id', bairroId)
        .gte('criado_em', desde.toIso8601String())
        .order('criado_em', ascending: false)
        .limit(50)
        .timeout(const Duration(seconds: 10));
    return [
      for (final m in linhas)
        Mensagem(
          m['id'] as String,
          m['usuario_id'] as String,
          (m['usuarios'] as Map?)?['nome'] as String? ?? 'Ciclista',
          m['texto'] as String,
          DateTime.parse(m['criado_em'] as String).toLocal(),
        )
    ];
  }

  @override
  Future<void> enviarMensagem(int bairroId, String texto) => client
      .from('mensagens')
      .insert({'bairro_id': bairroId, 'usuario_id': usuarioId, 'texto': texto})
      .timeout(const Duration(seconds: 10));

  @override
  Future<void> apagarMensagem(String id) => client
      .from('mensagens')
      .delete()
      .eq('id', id)
      .timeout(const Duration(seconds: 10));

  @override
  Future<void> denunciar(String id) async {
    try {
      await client
          .from('denuncias')
          .insert({'mensagem_id': id, 'usuario_id': usuarioId}).timeout(
              const Duration(seconds: 10));
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow; // já tinha denunciado
    }
  }

  @override
  Future<void> Function() ouvirBairro(int bairroId, void Function() aoMudar) {
    final canal = client.channel('bairro_$bairroId').onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'mensagens',
          filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'bairro_id',
              value: bairroId),
          callback: (_) => aoMudar(),
        )..subscribe();
    return () async => client.removeChannel(canal);
  }

  @override
  Future<bool> souAdmin() async =>
      await client.rpc<bool>('sou_admin').timeout(const Duration(seconds: 10));

  @override
  Future<List<AreaRisco>> areas() async {
    final linhas = await client
        .from('areas_risco')
        .select('id, nome, tipo, pontos')
        .order('criado_em')
        .timeout(const Duration(seconds: 10));
    return linhas.map(AreaRisco.deMapa).toList();
  }

  @override
  Future<void> criarArea(String nome, TipoArea tipo, List<LatLng> pontos) =>
      client.from('areas_risco').insert({
        'nome': nome,
        'tipo': tipo.name,
        'pontos': [
          for (final p in pontos) [p.latitude, p.longitude]
        ],
      }).timeout(const Duration(seconds: 10));

  // Sem permissão o banco não apaga nada e não dá erro: confere o retorno.
  Future<void> _apagar(String tabela, String id) async {
    final apagadas = await client
        .from(tabela)
        .delete()
        .eq('id', id)
        .select('id')
        .timeout(const Duration(seconds: 10));
    if (apagadas.isEmpty) throw Exception('nada apagado');
  }

  @override
  Future<void> apagarArea(String id) => _apagar('areas_risco', id);

  @override
  Future<void> apagarAviso(String id) => _apagar('avisos', id);

  @override
  Future<List<Mensagem>> moderacao() async {
    final linhas = await client
        .from('mensagens')
        .select('id, usuario_id, texto, criado_em, oculta, '
            'usuarios!mensagens_usuario_id_fkey(nome)')
        .order('criado_em', ascending: false)
        .limit(50)
        .timeout(const Duration(seconds: 10));
    return [
      for (final m in linhas)
        Mensagem(
          m['id'] as String,
          m['usuario_id'] as String,
          (m['usuarios'] as Map?)?['nome'] as String? ?? 'Ciclista',
          m['texto'] as String,
          DateTime.parse(m['criado_em'] as String).toLocal(),
          m['oculta'] as bool,
        )
    ];
  }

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

  final _conversas = <int, List<Mensagem>>{};

  @override
  Future<List<Mensagem>> mensagens(int bairroId) async =>
      List.of(_conversas[bairroId] ?? const []);

  @override
  Future<void> enviarMensagem(int bairroId, String texto) async =>
      (_conversas[bairroId] ??= []).insert(
          0,
          Mensagem('${DateTime.now().microsecondsSinceEpoch}', usuarioId,
              _nome, texto, DateTime.now()));

  @override
  Future<void> apagarMensagem(String id) async {
    for (final lista in _conversas.values) {
      lista.removeWhere((m) => m.id == id);
    }
  }

  @override
  Future<void> denunciar(String id) async {}

  @override
  Future<void> Function() ouvirBairro(int bairroId, void Function() aoMudar) =>
      () async {};

  final _areas = <AreaRisco>[];

  @override
  Future<bool> souAdmin() async => false;
  @override
  Future<List<AreaRisco>> areas() async => List.of(_areas);
  @override
  Future<void> criarArea(
          String nome, TipoArea tipo, List<LatLng> pontos) async =>
      _areas.add(AreaRisco(
          '${DateTime.now().microsecondsSinceEpoch}', nome, tipo, pontos));
  @override
  Future<void> apagarArea(String id) async =>
      _areas.removeWhere((a) => a.id == id);
  @override
  Future<void> apagarAviso(String id) async =>
      _lista.removeWhere((a) => a.id == id);
  @override
  Future<List<Mensagem>> moderacao() async =>
      [for (final l in _conversas.values) ...l];
}
