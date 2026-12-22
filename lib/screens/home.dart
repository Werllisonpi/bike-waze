import 'package:flutter/material.dart';

import '../controller.dart';
import '../rota.dart';
import 'avisos.dart';
import 'mapa.dart';
import 'perfil.dart';

class Home extends StatefulWidget {
  const Home({super.key, required this.controller, required this.aoSair});

  final AppController controller;
  final VoidCallback aoSair;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  int _aba = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    pedidoDestino.addListener(_irAoMapa);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    pedidoDestino.removeListener(_irAoMapa);
    super.dispose();
  }

  void _irAoMapa() {
    if (pedidoDestino.value != null && mounted) setState(() => _aba = 0);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = widget.controller;
    if (state == AppLifecycleState.resumed) {
      // o usuário pode ter ligado o GPS ou dado a permissão fora do app
      if (!c.demo && c.erroGps != null) c.iniciarGps();
      c.atualizar();
      c.retomar();
    } else if (state == AppLifecycleState.paused) {
      c.pausar();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              if (c.demo)
                const Faixa(Colors.deepPurple,
                    'DEMONSTRAÇÃO: avisos e ciclistas fictícios'),
              if (!c.online)
                Faixa(
                    Colors.red.shade900,
                    'Sem conexão com o servidor. '
                    '${c.pendentes.length} aviso(s) aguardando envio.'),
              if (c.mensagem != null) Faixa(Colors.brown, c.mensagem!),
              Expanded(
                child: IndexedStack(
                  index: _aba,
                  children: [
                    TelaMapa(c),
                    TelaAvisos(c),
                    TelaPerfil(c, aoSair: widget.aoSair),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _aba,
          onDestinationSelected: (i) => setState(() => _aba = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.map), label: 'MAPA'),
            NavigationDestination(
                icon: Icon(Icons.notifications), label: 'AVISOS'),
            NavigationDestination(icon: Icon(Icons.person), label: 'PERFIL'),
          ],
        ),
      ),
    );
  }
}

class Faixa extends StatelessWidget {
  const Faixa(this.cor, this.texto, {super.key});
  final Color cor;
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: cor,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(texto, textAlign: TextAlign.center),
      );
}
