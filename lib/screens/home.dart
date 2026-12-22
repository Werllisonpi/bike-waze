import 'package:flutter/material.dart';

import '../controller.dart';
import 'mapa.dart';

class Home extends StatefulWidget {
  const Home({super.key, required this.controller, required this.aoSair});

  final AppController controller;
  final VoidCallback aoSair;

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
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
  Widget build(BuildContext context) => Scaffold(
        resizeToAvoidBottomInset: false,
        body: TelaMapa(widget.controller, aoSair: widget.aoSair),
      );
}
