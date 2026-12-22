import 'dart:math';

import 'package:flutter/material.dart';

import '../controller.dart';
import '../estatisticas.dart';
import '../models.dart';

String textoKm(double m) =>
    '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';

class TelaEstatisticas extends StatelessWidget {
  const TelaEstatisticas(this.c, {super.key});
  final AppController c;

  Widget _cartao(BuildContext context, String valor, String rotulo) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
            child: Column(children: [
              FittedBox(
                child: Text(valor,
                    style: Theme.of(context).textTheme.headlineSmall),
              ),
              Text(rotulo,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Minhas pedaladas')),
        body: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final hoje = DateTime.now();
            final semana = ultimosDias(c.dias, 7, hoje);
            final mes = ultimosDias(c.dias, 30, hoje);
            final maximo = max(1.0, semana.reduce(max));
            final r = ResumoRotas(c.pedaladas);
            const nomes = ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'];
            double soma(List<double> l) => l.fold(0, (a, b) => a + b);
            return ListView(
              padding: const EdgeInsets.all(8),
              children: [
                Row(children: [
                  _cartao(context, textoKm(semana.last), 'hoje'),
                  _cartao(context, textoKm(soma(semana)), '7 dias'),
                  _cartao(context, textoKm(soma(mes)), '30 dias'),
                  _cartao(context, textoKm(c.metrosTotais), 'total'),
                ]),
                const SizedBox(height: 12),
                SizedBox(
                  height: 140,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                height: 2 + 90 * semana[i] / maximo,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                  nomes[DateTime(hoje.year, hoje.month,
                                              hoje.day - 6 + i)
                                          .weekday -
                                      1],
                                  style: const TextStyle(fontSize: 11)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const ListTile(title: Text('Rotas percorridas')),
                Row(children: [
                  _cartao(context, '${r.quantidade}', 'rotas'),
                  _cartao(context, textoKm(r.media), 'média'),
                  _cartao(context, textoKm(r.maior), 'maior'),
                  _cartao(
                      context,
                      r.velocidade == 0
                          ? '–'
                          : '${r.velocidade.round()} km/h',
                      'velocidade'),
                ]),
                if (r.frequentes.isNotEmpty)
                  const ListTile(title: Text('Destinos mais frequentes')),
                for (final (destino, vezes) in r.frequentes)
                  ListTile(
                    leading: const Icon(Icons.star),
                    title: Text(destino,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Text('$vezes×'),
                  ),
                const ListTile(title: Text('Histórico de rotas')),
                if (c.pedaladas.isEmpty)
                  const ListTile(
                      subtitle: Text('Suas navegações encerradas aparecem '
                          'aqui.')),
                for (final p in c.pedaladas)
                  ListTile(
                    leading: const Icon(Icons.pedal_bike),
                    title: Text(p.destino,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text([
                      textoData(p.data),
                      textoMetros(p.metros),
                      if (p.segundos > 0) '${(p.segundos / 60).ceil()} min',
                    ].join(' · ')),
                  ),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                      'Os quilômetros contam com o app aberto na tela e ficam '
                      'só neste celular.',
                      style: TextStyle(fontSize: 12)),
                ),
              ],
            );
          },
        ),
      );
}
