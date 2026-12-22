import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../controller.dart';
import '../estatisticas.dart';
import '../models.dart';
import '../rota.dart';
import 'avisos.dart';
import 'estatisticas.dart';

const _raio = 2000; // metros considerados "próximo"

bool _perto(AppController c, LatLng p) =>
    c.posicao != null &&
    const Distance().as(LengthUnit.Meter, c.posicao!, p) <= _raio;

List<Aviso> ocorrenciasProximas(AppController c) =>
    c.avisos.where((a) => a.ativo && _perto(c, a.ponto)).toList();

List<Ciclista> entregadoresProximos(AppController c) =>
    c.ciclistas.where((o) => _perto(c, o.ponto)).toList();

/// Barra inferior: quilômetros do dia e os atalhos principais.
class Painel extends StatelessWidget {
  const Painel(this.c,
      {super.key,
      required this.aoVerKm,
      required this.aoVerComunidade,
      this.aoAdministrar});
  final AppController c;
  final VoidCallback aoVerKm;
  final VoidCallback aoVerComunidade;
  final VoidCallback? aoAdministrar;

  Widget _atalho(IconData icone, Color cor, String valor, String rotulo,
          VoidCallback aoTocar) =>
      Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: aoTocar,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icone, color: cor, size: 22),
              FittedBox(
                child: Text(valor,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.bold)),
              ),
              Text(rotulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hoje = c.dias[chaveDia(DateTime.now())] ?? 0;
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          _atalho(Icons.pedal_bike, const Color(0xFF66BB6A), textoKm(hoje),
              'hoje', aoVerKm),
          _atalho(
              Icons.warning_amber_rounded,
              const Color(0xFFFFB300),
              '${ocorrenciasProximas(c).length}',
              'ocorrências',
              () => abrirPainel(context, c)),
          _atalho(
              Icons.groups,
              const Color(0xFF42A5F5),
              '${entregadoresProximos(c).length}',
              'comunidade',
              aoVerComunidade),
          if (aoAdministrar != null)
            _atalho(Icons.shield, const Color(0xFFAB47BC), 'ADM', 'painel',
                aoAdministrar!),
        ]),
      ),
    );
  }
}

void abrirPainel(BuildContext context, AppController c) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, rolagem) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          final proximas = ocorrenciasProximas(c);
          const graves = {
            Categoria.risco,
            Categoria.assalto,
            Categoria.acidente,
            Categoria.alagamento,
          };
          final alertas =
              proximas.where((a) => graves.contains(a.categoria)).toList();
          Widget titulo(String t) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(t, style: Theme.of(context).textTheme.titleMedium),
              );
          return ListView(
            controller: rolagem,
            children: [
              titulo('Informações da região'),
              if (c.posicao != null)
                FutureBuilder<String>(
                  future: enderecoAproximado(c.posicao!),
                  builder: (_, s) => ListTile(
                    leading: const Icon(Icons.place),
                    title: Text(s.data ?? 'Identificando a região…'),
                    subtitle: Text(
                        '${proximas.length} ocorrência(s) e '
                        '${entregadoresProximos(c).length} entregador(es) '
                        'em até 2 km'),
                  ),
                )
              else
                const ListTile(title: Text('Aguardando GPS…')),
              if (alertas.isNotEmpty) titulo('Alertas importantes'),
              for (final a in alertas) itemAviso(context, c, a),
              titulo('Ocorrências recentes e comentários'),
              if (c.avisos.isEmpty)
                const ListTile(title: Text('Nenhuma ocorrência registrada.')),
              for (final a in c.avisos) itemAviso(context, c, a),
            ],
          );
        },
      ),
    ),
  );
}
