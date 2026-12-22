import 'package:bike_waze/controller.dart';
import 'package:bike_waze/models.dart';
import 'package:bike_waze/repo.dart';
import 'package:bike_waze/screens/home.dart';
import 'package:bike_waze/screens/mapa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abre a tela principal numa tela pequena; estouro de layout reprova o teste.
void main() {
  testWidgets('tela principal, menus, perfil e configurações', (t) async {
    SharedPreferences.setMockInitialValues({});
    mapaSemBlocos = true;
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final c = AppController(DemoRepo(), demo: true);
    await c.iniciar();
    await t.pumpWidget(MaterialApp(
        theme: ThemeData.dark(), home: Home(controller: c, aoSair: () {})));
    await t.pumpAndSettle();
    expect(find.text('Para onde?'), findsOneWidget);
    for (final dica in [
      'Minha localização',
      'Camadas',
      'Orientação',
    ]) {
      expect(find.byTooltip(dica), findsOneWidget);
    }

    Future<void> fechar() async {
      await t.tapAt(const Offset(10, 10));
      await t.pumpAndSettle();
    }

    await t.tap(find.byTooltip('Comunicar ocorrência'));
    await t.pumpAndSettle();
    for (final cat in Categoria.values) {
      expect(find.text(cat.rotulo), findsOneWidget);
    }
    await t.tap(find.text('Obra'));
    await t.pumpAndSettle();
    expect(find.text('Publicar neste local'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();

    await t.tap(find.byTooltip('Camadas'));
    await t.pumpAndSettle();
    await fechar();
    await t.tap(find.text('comunidade'));
    await t.pumpAndSettle();
    await fechar();
    await t.tap(find.text('ocorrências'));
    await t.pumpAndSettle();
    expect(find.text('Informações da região'), findsOneWidget);
    await fechar();

    await t.tap(find.byTooltip('Perfil'));
    await t.pumpAndSettle();
    await t.tap(find.text('Quilômetros e rotas'));
    await t.pumpAndSettle();
    expect(find.text('Rotas percorridas'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Configurações'));
    await t.pumpAndSettle();
    expect(find.text('Editar perfil'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
