import 'models.dart';

String chaveDia(DateTime d) =>
    '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

/// Conta como pedalada: GPS preciso, velocidade de bicicleta e sem saltos.
bool trechoValido(double metros, double velocidade, double precisao) =>
    velocidade >= 1 && velocidade <= 12 && precisao <= 30 && metros < 200;

/// Metros dos últimos [n] dias, do mais antigo para hoje.
List<double> ultimosDias(Map<String, double> dias, int n, DateTime hoje) => [
      for (var i = n - 1; i >= 0; i--)
        dias[chaveDia(DateTime(hoje.year, hoje.month, hoje.day - i))] ?? 0
    ];

class ResumoRotas {
  ResumoRotas(List<Pedalada> l) : quantidade = l.length {
    var total = 0.0, comTempo = 0.0, segundos = 0;
    final vezes = <String, int>{};
    for (final p in l) {
      total += p.metros;
      if (p.metros > maior) maior = p.metros;
      if (p.segundos > 0) {
        comTempo += p.metros;
        segundos += p.segundos;
      }
      vezes[p.destino] = (vezes[p.destino] ?? 0) + 1;
    }
    media = l.isEmpty ? 0 : total / l.length;
    velocidade = segundos == 0 ? 0 : comTempo / segundos * 3.6;
    frequentes = (vezes.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .take(3)
        .map((e) => (e.key, e.value))
        .toList();
  }

  final int quantidade;
  double maior = 0;
  late final double media;

  /// km/h nas rotas com tempo registrado.
  late final double velocidade;
  late final List<(String, int)> frequentes;
}
