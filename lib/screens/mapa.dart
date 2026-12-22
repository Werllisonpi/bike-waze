import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controller.dart';
import '../repo.dart';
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
    _carregarTema();
  }

  @override
  void dispose() {
    c.removeListener(_primeiraPosicao);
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
            MarkerLayer(
              markers: [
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
