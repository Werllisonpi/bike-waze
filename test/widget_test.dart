import 'package:bike_waze/bairros.dart';
import 'package:bike_waze/controller.dart';
import 'package:bike_waze/models.dart';
import 'package:bike_waze/repo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Repositório de teste que simula queda de internet.
class RepoInstavel extends DemoRepo {
  bool offline = true;
  final enviados = <Aviso>[];

  @override
  Future<void> publicar(Aviso aviso) async {
    if (offline) throw Exception('sem rede');
    enviados.add(aviso);
  }

  @override
  Future<List<Aviso>> avisos({bool somenteMeus = false}) async {
    if (offline) throw Exception('sem rede');
    return List.of(enviados);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('aviso sem internet fica salvo e é enviado depois, uma vez', () async {
    final repo = RepoInstavel();
    final c = AppController(repo)..posicao = DemoRepo.centro;

    expect(await c.publicar(Categoria.buraco, '  fundo '), isFalse);
    expect(c.pendentes.single.comentario, 'fundo');
    expect(c.online, isFalse);

    // simula fechar e abrir o app
    final reaberto = AppController(repo);
    await reaberto.carregarLocal();
    expect(reaberto.pendentes, hasLength(1));

    repo.offline = false;
    await reaberto.atualizar();
    await reaberto.atualizar();
    expect(repo.enviados, hasLength(1));
    expect(reaberto.pendentes, isEmpty);
    expect(reaberto.online, isTrue);
  });

  test('sem GPS não publica', () async {
    final c = AppController(RepoInstavel());
    expect(await c.publicar(Categoria.outro, ''), isFalse);
    expect(c.pendentes, isEmpty);
  });

  test('regra de resolvido', () {
    Aviso novo() => Aviso(
        id: '1',
        usuarioId: 'a',
        autor: 'A',
        categoria: Categoria.outro,
        ponto: DemoRepo.centro,
        criadoEm: DateTime.now());
    final x = novo()..votar('b', resolvido);
    expect(x.ativo, isTrue);
    x.votar('c', resolvido);
    expect(x.ativo, isFalse);
    expect((novo()..votar('a', resolvido)).ativo, isFalse);
  });

  test('aviso mantém os dados ao salvar no celular', () async {
    final a = (await DemoRepo().avisos()).first;
    final b = Aviso.deLocal(a.paraLocal());
    expect(b.id, a.id);
    expect(b.categoria, a.categoria);
    expect(b.ponto, a.ponto);
    expect(b.comentario, a.comentario);
  });

  test('texto de distância', () {
    const p = LatLng(0, 0);
    expect(textoDistancia(null, p), 'distância indisponível');
    expect(textoDistancia(p, p), 'a ~0 m');
    expect(textoDistancia(p, const LatLng(0.02, 0)), contains('km'));
  });

  test('três votos de falso removem o alerta, se forem maioria', () {
    Aviso novo() => Aviso(
        id: '1',
        usuarioId: 'a',
        autor: 'A',
        categoria: Categoria.acidente,
        ponto: DemoRepo.centro,
        criadoEm: DateTime.now());
    final x = novo()
      ..votar('b', falso)
      ..votar('c', falso);
    expect(x.visivel, isTrue);
    x.votar('d', falso);
    expect(x.visivel, isFalse);
    final y = novo();
    for (final u in ['b', 'c', 'd']) {
      y.votar(u, confirmado);
    }
    for (final u in ['e', 'f', 'g']) {
      y.votar(u, falso);
    }
    expect(y.ativo, isTrue);
  });

  test('os bairros do Rio vêm dentro do app', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final lista = await carregarBairros(const LatLng(-22.8236, -43.3435));
    for (final nome in ['Acari', 'Rocha Miranda']) {
      final b = lista.singleWhere((b) => b.nome == nome);
      // o nome fica dentro do próprio bairro e de nenhum outro
      expect(lista.where((o) => o.contem(b.centro)).map((o) => o.nome), [nome]);
    }
  });

  test('lê o limite do bairro e sabe quem está dentro', () {
    Map<String, num> g(num lat, num lon) => {'lat': lat, 'lon': lon};
    final bairros = lerBairros({
      'elements': [
        {
          'type': 'relation',
          'id': 5,
          'bounds': {'minlat': -23, 'maxlat': -22, 'minlon': -44, 'maxlon': -43},
          'tags': {'name': 'Acari'},
          // contorno quadrado dividido em dois trechos, como no mapa real
          'members': [
            {
              'type': 'way',
              'geometry': [g(-23, -44), g(-23, -43), g(-22, -43)]
            },
            {
              'type': 'way',
              'geometry': [g(-22, -43), g(-22, -44), g(-23, -44)]
            },
          ],
        },
      ]
    });
    final b = bairros.single;
    expect(b.nome, 'Acari');
    expect(b.id, 22);
    expect(b.centro, const LatLng(-22.5, -43.5));
    expect(b.contem(const LatLng(-22.5, -43.5)), isTrue);
    expect(b.contem(const LatLng(-22.5, -42.9)), isFalse);
    expect(b.contem(const LatLng(-21.9, -43.5)), isFalse);
  });

}
