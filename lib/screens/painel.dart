import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../controller.dart';
import '../models.dart';
import '../rota.dart';
import 'avisos.dart';
import 'folhas.dart';

const _raio = 2000; // metros considerados "próximo"

bool _perto(AppController c, LatLng p) =>
    c.posicao != null &&
    const Distance().as(LengthUnit.Meter, c.posicao!, p) <= _raio;

List<Aviso> ocorrenciasProximas(AppController c) =>
    c.avisos.where((a) => a.ativo && _perto(c, a.ponto)).toList();

List<Ciclista> entregadoresProximos(AppController c) =>
    c.ciclistas.where((o) => _perto(c, o.ponto)).toList();

/// Barra inferior flutuante com o resumo da região.
class Painel extends StatelessWidget {
  const Painel(this.c, {super.key});
  final AppController c;

  Widget _dado(IconData icone, Color cor, String valor, String rotulo) =>
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icone, color: cor, size: 18),
              const SizedBox(width: 4),
              Text(valor,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ]),
            Text(rotulo,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => abrirPainel(context, c),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 4, 10),
            child: Row(children: [
              _dado(Icons.directions_bike, const Color(0xFF42A5F5),
                  '${entregadoresProximos(c).length}', 'entregadores'),
              _dado(Icons.warning_amber_rounded, const Color(0xFFFFB300),
                  '${ocorrenciasProximas(c).length}', 'ocorrências'),
              _dado(
                  c.online ? Icons.cloud_done : Icons.cloud_off,
                  c.online ? const Color(0xFF66BB6A) : const Color(0xFFEF5350),
                  c.demo ? 'Demo' : (c.online ? 'On' : 'Off'),
                  'conexão'),
              const Icon(Icons.expand_less, semanticLabel: 'Expandir painel'),
            ]),
          ),
        ),
      );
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
