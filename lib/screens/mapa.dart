
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../ajustes.dart';
import '../areas.dart';
import '../bairros.dart';
import '../controller.dart';
import '../models.dart';
import '../repo.dart';
import '../rota.dart';
import 'admin.dart';
import 'balao.dart';
import 'busca.dart';
import 'chat.dart';
import 'config.dart';
import 'estatisticas.dart';
import 'folhas.dart';
import 'navegacao.dart';
import 'painel.dart';
import 'perfil.dart';

/// Chave gratuita do CARTO (estilo com menos detalhes). Vazia: usa o mapa
/// padrão do OpenStreetMap.
const cartoKey = String.fromEnvironment('CARTO_KEY', defaultValue: '');

String urlDoMapa(bool escuro) => cartoKey.isEmpty
    ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'
    : 'https://basemaps.cartocdn.com/rastertiles/'
        '${escuro ? 'dark_all' : 'light_all'}/{z}/{x}/{y}.png?key=$cartoKey';

/// Testes de tela desligam o download do mapa.
bool mapaSemBlocos = false;

/// Testes de tela informam os bairros sem acessar a internet.
List<Bairro>? bairrosDeTeste;

class TelaMapa extends StatefulWidget {
  const TelaMapa(this.c, {super.key, required this.aoSair});
  final AppController c;
  final VoidCallback aoSair;

  @override
  State<TelaMapa> createState() => _TelaMapaState();
}

class _TelaMapaState extends State<TelaMapa> {
  final _mapa = MapController();
  bool _pronto = false;
  bool _centrado = false;
  bool _seguir = true;
  bool _girar = false; // mapa acompanha a direção da bicicleta
  bool _navegando = false;

  LatLng? _destino;
  String _nomeDestino = '';
  List<Opcao> _opcoes = const [];
  int _escolhida = 0;
  Rota? get _rota => _opcoes.isEmpty ? null : _opcoes[_escolhida].rota;
  DateTime _inicio = DateTime.now();
  List<LatLng>? _desenho; // pontos da área que o administrador está marcando
  bool _calculando = false;
  String? _erroRota;
  DateTime _ultimoCalculo = DateTime(2000);
  int _pedido = 0; // descarta respostas de pedidos cancelados

  LatLng? _ultimaPosicao;
  double _percorrido = 0;
  final _alertados = <String>{};
  String? _aberto; // alerta com o balão de votos aberto

  List<Bairro> _bairros = bairrosDeTeste ?? [];
  LatLng? _bairrosDe;
  DateTime _bairrosTentativa = DateTime(2000);
  bool _buscandoBairros = false;
  bool _falhaBairros = false;

  Future<void> _carregarBairros(LatLng p) async {
    if (_buscandoBairros || !ajustes.verBairros || mapaSemBlocos) return;
    final de = _bairrosDe;
    if (de != null && const Distance()(de, p) < 3000) return;
    if (DateTime.now().difference(_bairrosTentativa).inSeconds < 60) return;
    _buscandoBairros = true;
    _bairrosTentativa = DateTime.now();
    try {
      final lista = await carregarBairros(p);
      if (mounted) {
        setState(() {
          _bairros = lista;
          _bairrosDe = p;
          _falhaBairros = false;
        });
      }
    } catch (_) {
      // sem internet ou serviço ocupado: tenta de novo depois de 1 minuto
      if (mounted) setState(() => _falhaBairros = true);
    }
    _buscandoBairros = false;
  }

  AppController get c => widget.c;

  @override
  void initState() {
    super.initState();
    c.addListener(_aoAtualizar);
    pedidoDestino.addListener(_atenderPedido);
    WidgetsBinding.instance.addPostFrameCallback((_) => _atenderPedido());
  }

  @override
  void dispose() {
    c.removeListener(_aoAtualizar);
    pedidoDestino.removeListener(_atenderPedido);
    if (_navegando) _telaLigada(false);
    _mapa.dispose();
    super.dispose();
  }

  Future<void> _telaLigada(bool ligada) async {
    try {
      await WakelockPlus.toggle(enable: ligada);
    } catch (_) {
      // aparelho sem suporte: a navegação continua
    }
  }

  void _aoAtualizar() {
    _atenderPedido();
    final p = c.posicao;
    if (p == null || !mounted) return;
    _alertarProximos(p);
    _carregarBairros(p);
    if (!_pronto) return;
    if (!_centrado) {
      _centrado = true;
      _mapa.move(p, 16);
    }
    if (p == _ultimaPosicao) return;
    final anterior = _ultimaPosicao;
    _ultimaPosicao = p;
    if (_navegando && anterior != null) {
      final d = const Distance().as(LengthUnit.Meter, anterior, p);
      // ignora saltos do GPS
      if (d < 200) _percorrido += d;
    }
    if (_seguir && (_navegando || _girar)) _mapa.move(p, _mapa.camera.zoom);
    if (_girar && c.direcao != null) _mapa.rotate(-c.direcao!);
    final r = _rota;
    if (_navegando &&
        r != null &&
        !_calculando &&
        metrosAteRota(p, r.pontos) > 60 &&
        DateTime.now().difference(_ultimoCalculo).inSeconds >= 20) {
      _tracar();
    }
  }

  void _alertarProximos(LatLng p) {
    if (!ajustes.vibrarAlertas || c.demo) return;
    for (final a in c.avisos) {
      if (!a.ativo || a.usuarioId == c.repo.usuarioId) continue;
      if (const Distance().as(LengthUnit.Meter, p, a.ponto) > 150) continue;
      if (!_alertados.add(a.id)) continue;
      HapticFeedback.vibrate();
      avisar(ScaffoldMessenger.of(context),
          '${a.categoria.rotulo} ${textoDistancia(p, a.ponto)}');
    }
  }

  Future<void> _buscar() async {
    final destino = await Navigator.push<Destino>(
        context,
        MaterialPageRoute(
            builder: (_) => TelaBusca(c.posicao ?? DemoRepo.centro)));
    if (destino != null) pedidoDestino.value = destino;
  }

  /// Atende o destino assim que houver posição do GPS.
  Future<void> _atenderPedido() async {
    final d = pedidoDestino.value;
    final aqui = c.posicao;
    if (d == null || aqui == null || !mounted) return;
    pedidoDestino.value = null;
    Navigator.of(context).popUntil((r) => r.isFirst);
    _encerrar();
    final meu = ++_pedido;
    setState(() {
      _destino = d.ponto;
      _nomeDestino = d.texto ?? 'Destino recebido';
      _calculando = true;
    });
    try {
      if (d.ponto == null) {
        final achados = await buscarLugares(d.texto!, aqui);
        if (!mounted || meu != _pedido) return;
        if (achados.isEmpty) {
          setState(() {
            _calculando = false;
            _erroRota = 'Endereço não encontrado.';
          });
          return;
        }
        _destino = achados.first.$1;
        _nomeDestino = achados.first.$2;
      }
      await _tracar();
    } catch (_) {
      if (!mounted || meu != _pedido) return;
      setState(() {
        _calculando = false;
        _erroRota = 'Não foi possível buscar. Verifique a internet.';
      });
    }
  }

  Future<void> _tracar() async {
    final de = c.posicao, para = _destino;
    if (de == null || para == null) return;
    final meu = _pedido;
    _ultimoCalculo = DateTime.now();
    setState(() => _calculando = true);
    try {
      final opcoes = await calcularRotas(de, para, c.zonas);
      if (!mounted || meu != _pedido) return;
      final r = opcoes.first.rota;
      setState(() {
        _opcoes = opcoes;
        _escolhida = 0;
        _erroRota = null;
        _calculando = false;
      });
      if (_pronto && !_navegando) {
        _mapa.fitCamera(CameraFit.coordinates(
            coordinates: [de, ...r.pontos],
            padding: const EdgeInsets.fromLTRB(40, 120, 40, 220)));
      }
    } catch (_) {
      if (!mounted || meu != _pedido) return;
      setState(() {
        _calculando = false;
        _erroRota = 'Não foi possível calcular a rota.';
      });
    }
  }

  void _iniciar() {
    final p = c.posicao;
    if (p == null) return;
    setState(() {
      _navegando = true;
      _seguir = true;
      _girar = true;
      _percorrido = 0;
      _inicio = DateTime.now();
    });
    _telaLigada(true);
    _mapa.move(p, 17.5);
    if (c.direcao != null) _mapa.rotate(-c.direcao!);
  }

  void _encerrar() {
    if (_navegando) {
      if (_percorrido > 100) {
        c.registrarPedalada(_nomeDestino, _percorrido,
            DateTime.now().difference(_inicio).inSeconds);
      }
      _telaLigada(false);
      if (_pronto) _mapa.rotate(0);
    }
    _pedido++;
    setState(() {
      _navegando = false;
      _girar = false;
      _opcoes = const [];
      _escolhida = 0;
      _destino = null;
      _erroRota = null;
      _calculando = false;
    });
  }

  void _centralizar() {
    final p = c.posicao;
    setState(() => _seguir = true);
    if (p != null) {
      _mapa.move(p, _navegando ? 17.5 : 16);
    } else {
      c.iniciarGps();
    }
  }

  void _orientacao() {
    setState(() => _girar = !_girar);
    _mapa.rotate(_girar && c.direcao != null ? -c.direcao! : 0);
  }

  void _camadas() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListenableBuilder(
        listenable: ajustes,
        builder: (_, __) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (final (rotulo, chave, valor) in [
                  ('Ocorrências', 'ver_ocorrencias', ajustes.verOcorrencias),
                  ('Áreas de risco', 'ver_areas', ajustes.verAreas),
                  (
                    'Entregadores',
                    'ver_entregadores',
                    ajustes.verEntregadores
                  ),
                  ('Chats de bairro', 'ver_bairros', ajustes.verBairros),
                  ('Mapa escuro', 'mapa_escuro', ajustes.mapaEscuro),
                ])
                  SwitchListTile(
                    title: Text(rotulo),
                    value: valor,
                    onChanged: (v) => ajustes.definir(chave, v),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _comunidade() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => ListenableBuilder(
        listenable: c,
        builder: (context, _) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              SwitchListTile(
                title: const Text('Compartilhar minha localização'),
                value: c.compartilhando,
                onChanged: (v) => c.definirCompartilhamento(v),
              ),
              if (entregadoresProximos(c).isEmpty)
                const ListTile(
                    title: Text('Nenhum entregador compartilhando por perto.')),
              for (final o in entregadoresProximos(c))
                ListTile(
                  leading: const Icon(Icons.directions_bike),
                  title: Text(o.nome),
                  subtitle: Text(textoDistancia(c.posicao, o.ponto)),
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _seguir = false);
                    _mapa.move(o.ponto, 17);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _verKm() => Navigator.push(context,
      MaterialPageRoute<void>(builder: (_) => TelaEstatisticas(c)));

  Future<void> _administrar() async {
    final acao = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => TelaAdmin(c)));
    if (acao == 'desenhar' && mounted) {
      _encerrar();
      setState(() {
        _desenho = [];
        _seguir = false;
        _aberto = null;
      });
    }
  }

  Future<void> _salvarArea() async {
    final pontos = List.of(_desenho!);
    final mensageiro = ScaffoldMessenger.of(context);
    final dados = await pedirDadosDaArea(context);
    if (dados == null) return;
    if (await c.criarArea(dados.$1, dados.$2, pontos)) {
      if (mounted) setState(() => _desenho = null);
      avisar(mensageiro, 'Área salva. As rotas vão evitá-la.');
    } else {
      avisar(mensageiro, 'Não foi possível salvar. Verifique a internet.');
    }
  }

  Widget _barraDesenho() => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Toque nos cantos da região (${_desenho!.length} pontos)'),
            const SizedBox(height: 8),
            Row(children: [
              TextButton(
                  onPressed: () => setState(() => _desenho = null),
                  child: const Text('Cancelar')),
              IconButton(
                  tooltip: 'Desfazer ponto',
                  icon: const Icon(Icons.undo),
                  onPressed: _desenho!.isEmpty
                      ? null
                      : () => setState(() => _desenho!.removeLast())),
              Expanded(
                child: FilledButton(
                    onPressed: _desenho!.length < 3 ? null : _salvarArea,
                    child: const Text('Salvar área')),
              ),
            ]),
          ]),
        ),
      );

  Widget _redondo(String dica, IconData icone, VoidCallback aoTocar,
          {bool ativo = false}) =>
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: FloatingActionButton.small(
          heroTag: dica,
          tooltip: dica,
          shape: const CircleBorder(),
          backgroundColor: ativo ? const Color(0xFF2979FF) : null,
          onPressed: aoTocar,
          child: Icon(icone),
        ),
      );

  Widget _cabecalho() {
    final gpsOk = c.posicao != null && c.erroGps == null;
    return Card(
      margin: EdgeInsets.zero,
      shape: const StadiumBorder(),
      child: Row(children: [
        IconButton(
          tooltip: 'Perfil',
          icon: const Icon(Icons.account_circle, size: 30),
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => TelaPerfil(c, aoSair: widget.aoSair))),
        ),
        Expanded(
          child: InkWell(
            onTap: _buscar,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('Para onde?',
                  maxLines: 1, style: TextStyle(fontSize: 17)),
            ),
          ),
        ),
        Tooltip(
          message: gpsOk ? 'GPS conectado' : 'Sem sinal de GPS',
          triggerMode: TooltipTriggerMode.tap,
          child: Icon(gpsOk ? Icons.gps_fixed : Icons.gps_off,
              color:
                  gpsOk ? const Color(0xFF66BB6A) : const Color(0xFFEF5350)),
        ),
        IconButton(
          tooltip: 'Configurações',
          icon: const Icon(Icons.tune),
          onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                  builder: (_) => TelaConfig(c, aoSair: widget.aoSair))),
        ),
      ]),
    );
  }

  Widget _faixa(Color cor, String texto, [VoidCallback? aoTocar]) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Material(
          color: cor,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: aoTocar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(texto,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white)),
            ),
          ),
        ),
      );

  Marker _bicicleta(LatLng p) => Marker(
        point: p,
        width: 52,
        height: 52,
        child: Builder(builder: (context) {
          final direcao = c.direcao;
          return Stack(alignment: Alignment.center, children: [
            if (direcao != null)
              Transform.rotate(
                angle: (direcao + MapCamera.of(context).rotation) * pi / 180,
                child: const Align(
                  alignment: Alignment.topCenter,
                  child: Icon(Icons.navigation,
                      size: 20, color: Color(0xFF0D47A1)),
                ),
              ),
            const CircleAvatar(
              radius: 16,
              backgroundColor: Color(0xFF2979FF),
              child: Icon(Icons.pedal_bike, size: 20, color: Colors.white),
            ),
          ]);
        }),
      );

  /// Nome do bairro com o balão de chat ao lado. Roxo: pode entrar.
  Widget _rotuloBairro(BuildContext context, Bairro b, bool comNome) {
    final p = c.posicao;
    final aqui = p != null && b.contem(p);
    return Center(
      child: GestureDetector(
        onTap: () => abrirChat(context, c, b),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          // afastado, mostra só os balões (e o nome de onde você está)
          if (comNome || aqui) ...[
            Flexible(
              child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(b.nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.black)),
              ),
            ),
            const SizedBox(width: 4),
          ],
          CircleAvatar(
            radius: comNome || aqui ? 16 : 12,
            backgroundColor: aqui ? const Color(0xFF6A1B9A) : Colors.grey,
            child: Icon(Icons.chat_bubble,
                size: comNome || aqui ? 16 : 12, color: Colors.white),
          ),
        ]),
      ),
    );
  }

  Widget _camadaMapa() {
    final posicao = c.posicao;
    final escuro = ajustes.mapaEscuro;
    return FlutterMap(
      mapController: _mapa,
      options: MapOptions(
        initialCenter: posicao ?? DemoRepo.centro,
        initialZoom: 15,
        maxZoom: 19,
        interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
        onTap: (_, ponto) => setState(() {
          _aberto = null;
          if (_desenho != null && _desenho!.length < 500) _desenho!.add(ponto);
        }),
        onPositionChanged: (_, comGesto) {
          if (comGesto && _seguir) setState(() => _seguir = false);
        },
        onMapReady: () {
          _pronto = true;
          _aoAtualizar();
        },
      ),
      children: [
        if (!mapaSemBlocos)
          TileLayer(
            key: ValueKey(escuro),
            urlTemplate: urlDoMapa(escuro),
            userAgentPackageName: 'br.com.bikewaze.bike_waze',
            tileBuilder:
                escuro && cartoKey.isEmpty ? darkModeTileBuilder : null,
          ),
        if (ajustes.verAreas && c.areas.isNotEmpty)
          PolygonLayer(polygons: [
            for (final a in c.areas)
              Polygon(
                points: a.pontos,
                color: (a.tipo == TipoArea.risco ? Colors.red : Colors.orange)
                    .withValues(alpha: 0.25),
                borderColor:
                    a.tipo == TipoArea.risco ? Colors.red : Colors.orange,
                borderStrokeWidth: 2,
              ),
          ]),
        if (_desenho != null && _desenho!.length >= 2)
          PolylineLayer(polylines: [
            Polyline(
                points: [..._desenho!, _desenho!.first],
                strokeWidth: 3,
                color: const Color(0xFFAB47BC)),
          ]),
        if (_rota != null)
          PolylineLayer(polylines: [
            if (!_navegando)
              for (var i = 0; i < _opcoes.length; i++)
                if (i != _escolhida)
                  Polyline(
                      points: _opcoes[i].rota.pontos,
                      strokeWidth: 6,
                      color: Colors.blueGrey),
            Polyline(
                points: _rota!.pontos,
                strokeWidth: 8,
                borderStrokeWidth: 2,
                borderColor: Colors.white,
                color: const Color(0xFF2979FF)),
          ]),
        if (ajustes.verBairros && !_navegando && _desenho == null)
          Builder(builder: (context) {
            // só desenha os ícones visíveis e com o mapa aproximado
            final camera = MapCamera.of(context);
            if (camera.zoom < 12.5) return const SizedBox.shrink();
            return MarkerLayer(rotate: true, markers: [
              for (final b in _bairros)
                if (camera.visibleBounds.contains(b.centro))
                  Marker(
                    point: b.centro,
                    width: 180,
                    height: 44,
                    child: _rotuloBairro(context, b, camera.zoom >= 14),
                  ),
            ]);
          }),
        // ao marcar uma área, nenhum ícone pode engolir o toque
        if (_desenho != null)
          CircleLayer(circles: [
            for (final p in _desenho!)
              CircleMarker(
                  point: p, radius: 6, color: const Color(0xFFAB47BC)),
          ])
        else
        MarkerLayer(
          rotate: true,
          markers: [
            if (_destino != null)
              Marker(
                point: _destino!,
                width: 48,
                height: 48,
                alignment: Alignment.topCenter,
                child: const Icon(Icons.location_on,
                    size: 48, color: Color(0xFFD32F2F)),
              ),
            if (ajustes.verOcorrencias)
              for (final a in c.avisos.where((a) => a.ativo))
                Marker(
                  point: a.ponto,
                  width: 48,
                  height: 48,
                  child: GestureDetector(
                    onTap: () => setState(
                        () => _aberto = _aberto == a.id ? null : a.id),
                    child: Opacity(
                      opacity: a.pendente ? 0.5 : 1,
                      child: CircleAvatar(
                        backgroundColor: Colors.black87,
                        child: Icon(a.categoria.icone, color: a.categoria.cor),
                      ),
                    ),
                  ),
                ),
            if (ajustes.verEntregadores)
              for (final o in c.ciclistas)
                Marker(
                  point: o.ponto,
                  width: 40,
                  height: 40,
                  child: Tooltip(
                    message: o.nome,
                    triggerMode: TooltipTriggerMode.tap,
                    child: const CircleAvatar(
                      backgroundColor: Colors.white,
                      child: Icon(Icons.directions_bike, color: Colors.black),
                    ),
                  ),
                ),
            if (posicao != null) _bicicleta(posicao),
            // por último, para ficar acima dos outros ícones
            if (ajustes.verOcorrencias)
              for (final a
                  in c.avisos.where((a) => a.id == _aberto && a.ativo))
                Marker(
                  point: a.ponto,
                  width: 220,
                  height: 116,
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Balao(c, a),
                    ),
                  ),
                ),
          ],
        ),
      ],
    );
  }

  Widget? _barraRota(Progresso? prog) {
    if (_destino == null && _erroRota == null && !_calculando) return null;
    final r = _rota;
    var titulo = _calculando ? 'Calculando rota…' : _erroRota ?? '';
    if (r != null) {
      final metros = _navegando && prog != null ? prog.restante : r.metros;
      final minutos =
          r.metros == 0 ? 0 : (r.segundos * metros / r.metros / 60).ceil();
      titulo = '${textoMetros(metros)} · ~$minutos min';
    }
    final alertas = r == null
        ? 0
        : c.avisos
            .where((a) => a.ativo && metrosAteRota(a.ponto, r.pontos) < 40)
            .length;
    return BarraRota(
      titulo: titulo,
      destino: _nomeDestino,
      navegando: _navegando,
      alertas: alertas,
      aoIniciar: r == null || _calculando ? null : _iniciar,
      aoEncerrar: _encerrar,
      aoRecalcular: r != null && !_calculando ? _tracar : null,
      opcoes: _opcoes,
      escolhida: _escolhida,
      aoEscolher: (i) => setState(() => _escolhida = i),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([c, ajustes]),
        builder: (context, _) {
          final r = _rota, p = c.posicao;
          final prog = r != null && p != null ? progresso(p, r) : null;
          final barra = _barraRota(prog);
          return Stack(
            children: [
              _camadaMapa(),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_navegando && prog != null)
                        Manobra(prog, chegou: prog.restante < 25)
                      else
                        _cabecalho(),
                      if (c.demo)
                        _faixa(Colors.deepPurple,
                            'DEMONSTRAÇÃO: dados fictícios'),
                      if (!c.online)
                        _faixa(
                            const Color(0xFFB71C1C),
                            'Sem conexão. ${c.pendentes.length} aviso(s) '
                            'aguardando envio.'),
                      if (c.erroGps != null)
                        _faixa(const Color(0xFF5D4037),
                            '${c.erroGps} Toque para tentar.', c.iniciarGps),
                      if (_falhaBairros && ajustes.verBairros)
                        _faixa(const Color(0xFF5D4037),
                            'Não carregou os bairros. Tentando de novo.'),
                      if (c.mensagem != null)
                        _faixa(const Color(0xFF5D4037), c.mensagem!),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            // encolhe em telas baixas em vez de sobrepor
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.bottomRight,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  _redondo('Minha localização',
                                      Icons.my_location, _centralizar),
                                  if (!_navegando)
                                    _redondo(
                                        'Camadas', Icons.layers, _camadas),
                                  _redondo(
                                      'Orientação', Icons.explore, _orientacao,
                                      ativo: _girar),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: 64,
                                    height: 64,
                                    child: FloatingActionButton(
                                      heroTag: 'comunicar',
                                      tooltip: 'Comunicar ocorrência',
                                      backgroundColor: const Color(0xFFFFB300),
                                      foregroundColor: Colors.black,
                                      shape: const CircleBorder(),
                                      onPressed: () =>
                                          abrirComunicar(context, c),
                                      child: const Icon(Icons.add_alert,
                                          size: 32),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: ColoredBox(
                          color: Colors.white70,
                          child: Text(
                              cartoKey == ''
                                  ? '© OpenStreetMap contributors'
                                  : '© OpenStreetMap contributors, © CARTO',
                              style: TextStyle(
                                  fontSize: 10, color: Colors.black)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (_desenho != null)
                        _barraDesenho()
                      else
                        barra ??
                            Painel(c,
                                aoVerKm: _verKm,
                                aoVerComunidade: _comunidade,
                                aoAdministrar:
                                    c.admin ? _administrar : null),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      );
}
