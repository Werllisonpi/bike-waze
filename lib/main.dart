import 'package:app_links/app_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ajustes.dart';
import 'controller.dart';
import 'repo.dart';
import 'rota.dart';
import 'screens/auth.dart';
import 'screens/home.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL',
    defaultValue: 'https://vexpdaupxagseykkckgd.supabase.co');
const supabaseKey = String.fromEnvironment('SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_N6vBOqyVQzSepNhpt1Rheg_vvf-u_J9'); // chave pública
const configurado = supabaseUrl != '' && supabaseKey != '';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  if (configurado) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  }
  await ajustes.carregar();
  // Recebe endereços abertos por outros apps (link inicial e seguintes)
  AppLinks().uriLinkStream.listen((uri) {
    final destino = lerDestino(uri.toString());
    if (destino != null) pedidoDestino.value = destino;
  });
  runApp(const BikeWaze());
}

class BikeWaze extends StatelessWidget {
  const BikeWaze({super.key});

  ThemeData _tema(Brightness b) => ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF2979FF),
            brightness: b,
            surface:
                b == Brightness.dark ? const Color(0xFF16181C) : null),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 52)),
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ajustes,
        builder: (context, _) => MaterialApp(
          title: 'Bike Waze',
          debugShowCheckedModeBanner: false,
          theme: _tema(Brightness.light),
          darkTheme: _tema(Brightness.dark),
          themeMode: ajustes.temaClaro ? ThemeMode.light : ThemeMode.dark,
          home: const Entrada(),
        ),
      );
}

class Entrada extends StatefulWidget {
  const Entrada({super.key});

  @override
  State<Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<Entrada> {
  AppController? _controller;

  @override
  void initState() {
    super.initState();
    if (configurado && Supabase.instance.client.auth.currentUser != null) {
      _controller = AppController(SupabaseRepo(Supabase.instance.client))
        ..iniciar();
    }
  }

  void _abrir(AppController c) {
    c.iniciar();
    setState(() => _controller = c);
  }

  Future<void> _sair() async {
    final c = _controller!;
    if (!c.demo) {
      if (c.compartilhando) await c.definirCompartilhamento(false);
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {
        // sem internet: a sessão local é removida mesmo assim
      }
    }
    if (!mounted) return;
    setState(() => _controller = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => c.dispose());
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (c != null) return Home(controller: c, aoSair: _sair);
    return AuthScreen(
      configurado: configurado,
      aoEntrar: () => _abrir(
          AppController(SupabaseRepo(Supabase.instance.client))),
      aoDemonstrar: () => _abrir(AppController(DemoRepo(), demo: true)),
    );
  }
}
