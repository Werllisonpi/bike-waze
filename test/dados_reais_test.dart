// Teste temporário: consulta o OpenStreetMap de verdade. Não vai para a main.
import 'package:bike_waze/bairros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('bairros reais perto de Acari', () async {
    SharedPreferences.setMockInitialValues({});
    const aqui = LatLng(-22.8236, -43.3435);
    final lista = await carregarBairros(aqui);
    // ignore: avoid_print
    print('REAL: ${lista.length} bairros: ${lista.map((b) => b.nome).join(', ')}');
    for (final nome in ['Acari', 'Rocha Miranda']) {
      final b = lista.singleWhere((b) => b.nome == nome);
      final dentro = lista.where((o) => o.contem(b.centro)).map((o) => o.nome);
      // ignore: avoid_print
      print('REAL: $nome centro ${b.centro} dentro de: ${dentro.join(', ')}');
      expect(dentro, [nome]);
    }
  });
}
