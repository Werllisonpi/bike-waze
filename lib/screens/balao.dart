import 'package:flutter/material.dart';

import '../controller.dart';
import '../models.dart';
import 'folhas.dart';

/// Balão de votação que aparece em cima do ícone do alerta.
class Balao extends StatelessWidget {
  const Balao(this.c, this.a, {super.key});
  final AppController c;
  final Aviso a;

  Future<void> _votar(BuildContext context, String tipo) async {
    final mensageiro = ScaffoldMessenger.of(context);
    if (!await c.votar(a, tipo)) {
      avisar(mensageiro, 'Não foi possível votar. Tente com internet.');
    }
  }

  Widget _voto(BuildContext context, String tipo, IconData icone, Color cor,
      String dica) {
    final eu = c.repo.usuarioId;
    final meu = a.usuarioId == eu;
    final marcado = a.votos[eu] == tipo;
    return TextButton.icon(
      style: TextButton.styleFrom(
        backgroundColor: marcado ? cor.withValues(alpha: 0.25) : null,
        minimumSize: const Size(64, 44),
      ),
      // o autor vê a contagem, mas não vota no próprio alerta
      onPressed: meu || marcado || a.pendente
          ? null
          : () => _votar(context, tipo),
      icon: Icon(icone, color: cor, semanticLabel: dica),
      label: Text('${a.contar(tipo)}'),
    );
  }

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(a.categoria.rotulo,
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  _voto(context, confirmado, Icons.thumb_up,
                      const Color(0xFF66BB6A), 'Confirmar'),
                  _voto(context, falso, Icons.thumb_down,
                      const Color(0xFFEF5350), 'Alerta falso'),
                  IconButton(
                    tooltip: 'Detalhes',
                    icon: const Icon(Icons.info_outline),
                    onPressed: () => abrirDetalhe(context, c, a.id),
                  ),
                ]),
              ],
            ),
          ),
        ),
      );
}
