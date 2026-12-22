import 'package:bike_waze/bairros.dart';
import 'package:bike_waze/controller.dart';
import 'package:bike_waze/repo.dart';
import 'package:bike_waze/screens/home.dart';
import 'package:bike_waze/screens/mapa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Quadrado de cerca de 1 km em volta do ponto.
Bairro _quadrado(int id, String nome, LatLng c) {
  const m = 0.005;
  final a = LatLng(c.latitude - m, c.longitude - m);
  return Bairro(id, nome, c, [
    [
      a,
      LatLng(c.latitude - m, c.longitude + m),
      LatLng(c.latitude + m, c.longitude + m),
      LatLng(c.latitude + m, c.longitude - m),
      a,
    ]
  ]);
}

void main() {
  const aqui = DemoRepo.centro;
  final longe = LatLng(aqui.latitude + 0.02, aqui.longitude);

  Future<AppController> abrir(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({});
    mapaSemBlocos = true;
    bairrosDeTeste = [
      _quadrado(1, 'Acari', aqui),
      _quadrado(2, 'Rocha Miranda',
          LatLng(aqui.latitude - 0.012, aqui.longitude)),
    ];
    addTearDown(() => bairrosDeTeste = null);
    t.view.physicalSize = const Size(400, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = AppController(DemoRepo(), demo: true);
    await c.iniciar();
    await t.pumpWidget(MaterialApp(home: Home(controller: c, aoSair: () {})));
    await t.pumpAndSettle();
    return c;
  }

  testWidgets('dentro do bairro abre o chat, envia e fecha ao sair',
      (t) async {
    final c = await abrir(t);
    await t.tap(find.text('Acari'));
    await t.pumpAndSettle();
    expect(find.text('Seja o primeiro a escrever.'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'Bom dia, Acari');
    await t.tap(find.byTooltip('Enviar'));
    await t.pumpAndSettle();
    expect(find.text('Bom dia, Acari'), findsOneWidget);

    c.posicao = longe;
    await c.registrarPedalada('teste', 1); // avisa a tela da nova posição
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Você saiu de Acari'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets('fora do bairro o chat não abre', (t) async {
    final c = await abrir(t);
    await t.tap(find.text('Rocha Miranda'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Você precisa estar em Rocha Miranda'),
        findsOneWidget);

    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
