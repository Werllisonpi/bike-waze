import 'package:bike_waze/areas.dart';
import 'package:bike_waze/controller.dart';
import 'package:bike_waze/estatisticas.dart';
import 'package:bike_waze/kml.dart';
import 'package:bike_waze/models.dart';
import 'package:bike_waze/repo.dart';
import 'package:bike_waze/rota.dart';
import 'package:bike_waze/screens/home.dart';
import 'package:bike_waze/screens/mapa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RepoAdmin extends DemoRepo {
  @override
  Future<bool> souAdmin() async => true;
}

const _favela = [
  LatLng(-0.001, 0.004),
  LatLng(0.001, 0.004),
  LatLng(0.001, 0.006),
  LatLng(-0.001, 0.006),
];

Rota _rota(List<LatLng> p, double metros) => Rota(p, metros, metros / 4);

void main() {
  test('a rota sem área de risco vem primeiro', () {
    final zonas = zonasAEvitar(
        const [AreaRisco('1', 'Favela', TipoArea.risco, _favela)], const []);
    final direta = _rota(const [LatLng(0, 0), LatLng(0, 0.01)], 1110);
    final desvio = _rota(const [
      LatLng(0, 0),
      LatLng(0.003, 0.005),
      LatLng(0, 0.01),
    ], 1300);
    final o = ordenarOpcoes([direta, desvio, direta], zonas);
    expect(o.length, 2);
    expect(o.first.rota, desvio);
    expect(o.first.avaliacao.limpa, isTrue);
    expect(o.last.avaliacao.metrosDeRisco, closeTo(222, 20));
    expect(o.last.avaliacao.resumo, 'Passa por: Favela');
  });

  test('não tenta evitar a área onde está o destino nem passa do limite', () {
    final z = Zona('Favela', _favela, 0);
    expect(escolherEvitadas([z], const LatLng(0, 0), const LatLng(0, 0.005)),
        isEmpty);
    expect(escolherEvitadas([z], const LatLng(0, 0), const LatLng(0, 0.01)),
        [z]);
    final muitas = List.generate(20, (_) => Zona('x', _favela, 0));
    expect(
        escolherEvitadas(muitas, const LatLng(0, 0), const LatLng(0, 0.01))
            .length,
        lessThan(20));
  });

  test('conta só trechos pedalados', () async {
    final c = AppController(DemoRepo(), demo: true);
    const a = LatLng(0, 0), b = LatLng(0, 0.0002); // ~22 m
    c.contarTrecho(a, 4, 5);
    c.contarTrecho(b, 4, 5);
    c.contarTrecho(a, 25, 5); // de carro
    c.contarTrecho(b, 0, 5); // parado
    c.contarTrecho(a, 4, 80); // GPS ruim
    expect(c.metrosTotais, closeTo(22, 2));
    final r = ResumoRotas([
      Pedalada('Casa', 3000, DateTime(2026), 600),
      Pedalada('Casa', 1000, DateTime(2026)),
    ]);
    expect(r.media, 2000);
    expect(r.velocidade, closeTo(18, 0.1));
    expect(r.frequentes.single, ('Casa', 2));
    c.dispose();
  });

  test('lê regiões do KML do Google', () {
    final a = lerKml('<kml><Placemark><name><![CDATA[Morro]]></name><Polygon>'
        '<outerBoundaryIs><LinearRing><coordinates>\n'
        '-43.1,-22.1,0 -43.2,-22.1,0 -43.2,-22.2,0 -43.1,-22.1,0\n'
        '</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark>'
        '<Placemark><name>Ponto</name><Point><coordinates>-43,-22'
        '</coordinates></Point></Placemark></kml>');
    expect(a.single.$1, 'Morro');
    expect(a.single.$2.length, 3);
    expect(a.single.$2.first, const LatLng(-22.1, -43.1));
    expect(linkDoKml('https://www.google.com/maps/d/viewer?mid=ABC')!.query,
        contains('mid=ABC'));
    expect(linkDoKml('https://maps.app.goo.gl/xyz'), isNull);
  });

  testWidgets('administrador marca uma área no mapa; tela cabe no celular',
      (t) async {
    SharedPreferences.setMockInitialValues({});
    mapaSemBlocos = true;
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = AppController(RepoAdmin(), demo: true);
    await c.iniciar();
    await t.pumpWidget(MaterialApp(
        theme: ThemeData.dark(), home: Home(controller: c, aoSair: () {})));
    await t.pumpAndSettle();

    await t.tap(find.text('painel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Marcar área no mapa'));
    await t.pumpAndSettle();
    for (final p in const [
      Offset(100, 200),
      Offset(220, 200),
      Offset(160, 320),
    ]) {
      await t.tapAt(p);
      // o mapa espera para ver se é um toque duplo
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(find.textContaining('(3 pontos)'), findsOneWidget);
    await t.tap(find.text('Salvar área'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Teste');
    await t.tap(find.text('Salvar'));
    await t.pumpAndSettle();
    expect(c.areas.single.nome, 'Teste');
    expect(find.text('painel'), findsOneWidget);

    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
