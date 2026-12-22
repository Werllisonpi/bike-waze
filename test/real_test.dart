import 'package:bike_waze/areas.dart';
import 'package:bike_waze/rota.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('rotas reais', () async {
    const de = LatLng(-22.8236, -43.3435), para = LatLng(-22.8450, -43.3450);
    void mostra(String n, List<Opcao> l) {
      for (final o in l) {
        // ignore: avoid_print
        print('REAL $n ${o.rota.metros.round()} m, risco '
            '${o.avaliacao.metrosDeRisco.round()} m, passos '
            '${o.rota.passos.length}: ${o.avaliacao.resumo}');
      }
    }

    final sem = await calcularRotas(de, para);
    mostra('sem', sem);
    final p = sem.first.rota.pontos;
    final m = p[p.length ~/ 2];
    const d = 0.0015;
    final zona = Zona('Teste', [
      LatLng(m.latitude - d, m.longitude - d),
      LatLng(m.latitude - d, m.longitude + d),
      LatLng(m.latitude + d, m.longitude + d),
      LatLng(m.latitude + d, m.longitude - d),
    ], 0);
    await Future<void>.delayed(const Duration(seconds: 3));
    final com = await calcularRotas(de, para, [zona]);
    mostra('com', com);
    expect(com.first.avaliacao.limpa, isTrue);
  });
}
