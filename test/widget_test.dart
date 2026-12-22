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

  test('lê os bairros sem repetir', () {
    final b = lerBairros({
      'elements': [
        {
          'type': 'way',
          'id': 7,
          'center': {'lat': -23.001, 'lon': -46.0},
          'tags': {'name': 'Centro'}
        },
        {
          'type': 'node',
          'id': 5,
          'lat': -23.0,
          'lon': -46.0,
          'tags': {'name': 'Centro'}
        },
      ]
    });
    expect(b.single.id, 20);
    expect(b.single.nome, 'Centro');
  });
}
