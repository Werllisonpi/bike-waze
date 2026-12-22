import 'package:bike_waze/rota.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('lê coordenadas e endereços de outros apps', () {
    expect(lerDestino('geo:-23.5,-46.6')!.ponto, const LatLng(-23.5, -46.6));
    expect(lerDestino('geo:0,0?q=-23.5,-46.6(Cliente)')!.ponto,
        const LatLng(-23.5, -46.6));
    expect(lerDestino('google.navigation:q=-23.5,-46.6&mode=b')!.ponto,
        const LatLng(-23.5, -46.6));
    expect(lerDestino('geo:0,0?q=Rua%20Augusta%2C+100')!.texto,
        'Rua Augusta, 100');
    expect(lerDestino('geo:0,0'), isNull);
    expect(lerDestino('https://exemplo.com'), isNull);
  });

  test('distância até a rota', () {
    const rota = [LatLng(0, 0), LatLng(0, 0.01)];
    expect(metrosAteRota(const LatLng(0, 0.005), rota), lessThan(1));
    expect(metrosAteRota(const LatLng(0.001, 0.005), rota), closeTo(111, 2));
  });

  test('próxima manobra e distância restante', () {
    final rota = lerRota({
      'distance': 222,
      'duration': 60,
      'geometry': {
        'coordinates': [
          [0, 0],
          [0.001, 0],
          [0.001, 0.001]
        ]
      },
      'legs': [
        {
          'steps': [
            {
              'name': 'A',
              'maneuver': {
                'type': 'depart',
                'location': [0, 0]
              }
            },
            {
              'name': 'B',
              'maneuver': {
                'type': 'turn',
                'modifier': 'left',
                'location': [0.001, 0]
              }
            },
          ]
        }
      ],
    });
    final p = progresso(const LatLng(0, 0.0005), rota);
    expect(p.proximo!.instrucao, 'Vire à esquerda');
    expect(p.ateProximo, closeTo(56, 3));
    expect(p.restante, closeTo(167, 4));
  });
}
