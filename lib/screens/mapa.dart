import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controller.dart';
import '../repo.dart';
import '../rota.dart';
import 'folhas.dart';

/// Chave gratuita do CARTO (estilo com menos detalhes). Vazia: usa o mapa
/// padrão do OpenStreetMap.
const cartoKey = String.fromEnvironment('CARTO_KEY', defaultValue: '');

String urlDoMapa(bool escuro) => cartoKey.isEmpty
    ? 'https://tile.openstreetmap.org/{z}/{x}/{y}.png'
    : 'https://basemaps.cartocdn.com/rastertiles/'
        '${escuro ? 'dark_all' : 'light_all'}/{z}/{x}/{y}.png?key=$cartoKey';

class TelaMapa extends StatefulWidget {
  const TelaMapa(this.c, {super.key});
  final AppController c;

  @override
  State<TelaMapa> createState() => _TelaMapaState();
}

class _TelaMapaState extends State<TelaMapa> {
  final _mapa = MapController();
  bool _pronto = false;
  bool _centrado = false;
  bool _escuro = true;

  Future<void> _carregarTema() async {
    final p = await SharedPreferences.getInstance();
    if (mounted) setState(() => _escuro = p.getBool('mapa_escuro') ?? true);
  }

  Future<void> _trocarTema() async {
    setState(() => _escuro = !_escuro);
    final p = await SharedPreferences.getInstance();
    await p.setBool('mapa_escuro', _escuro);
  }

  AppController get c => widget.c;

  LatLng? _destino;
  String _nomeDestino = '';
  Rota? _rota;
  bool _calculando = false;
  String? _erroRota;
  DateTime _ultimoCalculo = DateTime(2000);
  int _pedido = 0; // descarta respostas de pedidos cancelados

  Future<void> _digitarDestino() async {
    var texto = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Para onde?'),
        content: TextField(
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Rua, número, cidade'),
          onChanged: (v) => texto = v,
          onSubmitted: (_) => Navigator.pop(ctx, true),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ir')),
        ],
      ),
    );
    if (ok == true && texto.trim().isNotEmpty) {
      pedidoDestino.value = Destino(texto: texto.trim());
    }
  }

  /// Atende o destino assim que houver posição do GPS.
  Future<void> _atenderPedido() async {
    final d = pedidoDestino.value;
    final aqui = c.posicao;
    if (d == null || aqui == null || !mounted) return;
    pedidoDestino.value = null;
    final meu = ++_pedido;
    setState(() {
      _rota = null;
      _destino = d.ponto;
      _nomeDestino = d.texto ?? 'Destino recebido';
      _erroRota = null;
      _calculando = true;
    });
    try {
      if (d.ponto == null) {
        final achado = await buscarEndereco(d.texto!, aqui);
        if (!mounted || meu != _pedido) return;
        if (achado == null) {
          setState(() {
            _calculando = false;
            _erroRota = 'Endereço não encontrado.';
          });
          return;
        }
        _destino = achado.$1;
        _nomeDestino = achado.$2;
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
      final r = await calcularRota(de, para);
      if (!mounted || meu != _pedido) return;
      setState(() {
        _rota = r;
        _erroRota = null;
        _calculando = false;
      });
      if (_pronto) _mapa.move(c.posicao ?? de, 17);
    } catch (_) {
      if (!mounted || meu != _pedido) return;
      setState(() {
        _calculando = false;
        _erroRota = 'Não foi possível calcular a rota.';
      });
    }
  }

  /// Segue o ciclista e refaz a rota se ele sair do caminho.
  void _acompanhar() {
    final p = c.posicao, r = _rota;
    if (p == null || r == null || !_pronto) return;
    if (p != _ultimaPosicao) {
      _ultimaPosicao = p;
      _mapa.move(p, _mapa.camera.zoom);
      if (!_calculando &&
          metrosAteRota(p, r.pontos) > 60 &&
          DateTime.now().difference(_ultimoCalculo).inSeconds >= 20) {
        _tracar();
      }
    }
  }

  LatLng? _ultimaPosicao;

  void _encerrarRota() {
    _pedido++;
    setState(() {
      _rota = null;
      _destino = null;
      _erroRota = null;
      _calculando = false;
    });
  }

  Widget _cartaoRota() {
    final r = _rota;
    final resumo = r == null
        ? (_calculando ? 'Calculando rota…' : _erroRota ?? '')
        : '${(r.metros / 1000).toStringAsFixed(1).replaceAll('.', ',')} km · '
            '~${(r.segundos / 60).ceil()} min de bicicleta';
    return Card(
      child: ListTile(
        title: Text(resumo),
        subtitle: Text(_nomeDestino,
            maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: IconButton(
            tooltip: 'Encerrar rota',
            icon: const Icon(Icons.close),
            onPressed: _encerrarRota),
      ),
    );
  }

  void _centralizar() {
    final p = c.posicao;
    if (p != null) {
      _mapa.move(p, 16);
    } else {
      c.iniciarGps();
    }
  }

  /// Centraliza sozinho apenas no primeiro sinal de GPS.
  void _primeiraPosicao() {
    if (_pronto && !_centrado && c.posicao != null) {
      _centrado = true;
      _mapa.move(c.posicao!, 16);
    }
  }

  @override
  void initState() {
    super.initState();
    c.addListener(_primeiraPosicao);
    c.addListener(_atenderPedido);
    c.addListener(_acompanhar);
    pedidoDestino.addListener(_atenderPedido);
    WidgetsBinding.instance.addPostFrameCallback((_) => _atenderPedido());
    _carregarTema();
  }

  @override
  void dispose() {
    c.removeListener(_primeiraPosicao);
    c.removeListener(_atenderPedido);
    c.removeListener(_acompanhar);
    pedidoDestino.removeListener(_atenderPedido);
    _mapa.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posicao = c.posicao;
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapa,
          options: MapOptions(
            initialCenter: posicao ?? DemoRepo.centro,
            initialZoom: 15,
            maxZoom: 19,
            interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            onMapReady: () {
              _pronto = true;
              _primeiraPosicao();
            },
          ),
          children: [
            TileLayer(
              key: ValueKey(_escuro),
              urlTemplate: urlDoMapa(_escuro),
              userAgentPackageName: 'br.com.bikewaze.bike_waze',
              tileBuilder:
                  _escuro && cartoKey.isEmpty ? darkModeTileBuilder : null,
            ),
            if (_rota != null)
              PolylineLayer(polylines: [
                Polyline(
                    points: _rota!.pontos,
                    strokeWidth: 7,
                    color: const Color(0xFF2979FF)),
              ]),
            MarkerLayer(
              markers: [
                if (_destino != null)
                  Marker(
                    point: _destino!,
                    width: 48,
                    height: 48,
                    alignment: Alignment.topCenter,
                    child: const Icon(Icons.location_on,
                        size: 48, color: Colors.redAccent),
                  ),
                for (final a in c.avisos.where((a) => a.ativo))
                  Marker(
                    point: a.ponto,
                    width: 48,
                    height: 48,
                    child: GestureDetector(
                      onTap: () => abrirDetalhe(context, c, a.id),
                      child: Opacity(
                        opacity: a.pendente ? 0.5 : 1,
                        child: CircleAvatar(
                          backgroundColor: a.categoria.cor,
                          child: Icon(a.categoria.icone, color: Colors.black),
                        ),
                      ),
                    ),
                  ),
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
                        child:
                            Icon(Icons.directions_bike, color: Colors.black),
                      ),
                    ),
                  ),
                if (posicao != null)
                  Marker(
                    point: posicao,
                    width: 44,
                    height: 44,
                    child: const CircleAvatar(
                      backgroundColor: Color(0xFF00E676),
                      child: Icon(Icons.pedal_bike, color: Colors.black),
                    ),
                  ),
              ],
            ),
            const SimpleAttributionWidget(
              source: Text(cartoKey == ''
                  ? 'OpenStreetMap contributors'
                  : 'OpenStreetMap contributors, CARTO'),
              alignment: Alignment.topRight,
            ),
          ],
        ),
        Positioned(
          left: 8,
          top: 8,
          child: Chip(
            avatar: Icon(c.online ? Icons.cloud_done : Icons.cloud_off,
                size: 18, color: c.online ? Colors.green : Colors.red),
            label: Text(c.demo
                ? 'Demonstração'
                : c.online
                    ? 'Conectado'
                    : 'Desconectado'),
          ),
        ),
        if (_calculando || _rota != null || _erroRota != null)
          Positioned(left: 8, right: 8, top: 56, child: _cartaoRota()),
        Positioned(
          right: 16,
          bottom: 232,
          child: FloatingActionButton(
            heroTag: 'destino',
            tooltip: 'Para onde?',
            onPressed: _digitarDestino,
            child: const Icon(Icons.directions),
          ),
        ),
        if (c.erroGps != null)
          Positioned(
            left: 8,
            right: 8,
            top: 60,
            child: Card(
              child: ListTile(
                title: Text(c.erroGps!),
                trailing: TextButton(
                    onPressed: c.iniciarGps, child: const Text('Tentar')),
              ),
            ),
          ),
        Positioned(
          right: 16,
          bottom: 164,
          child: FloatingActionButton(
            heroTag: 'tema',
            tooltip: _escuro ? 'Mapa claro' : 'Mapa escuro',
            onPressed: _trocarTema,
            child: Icon(_escuro ? Icons.light_mode : Icons.dark_mode),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 96,
          child: FloatingActionButton(
            heroTag: 'centralizar',
            tooltip: 'Centralizar em mim',
            onPressed: _centralizar,
            child: const Icon(Icons.my_location),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 64)),
            onPressed: () => abrirComunicar(context, c),
            icon: const Icon(Icons.campaign, size: 30),
            label: const Text('COMUNICAR', style: TextStyle(fontSize: 20)),
          ),
        ),
      ],
    );
  }
}
