import 'package:flutter/material.dart';

import '../models.dart';
import '../rota.dart';

IconData iconeManobra(Passo? p) {
  if (p == null) return Icons.straight;
  if (p.tipo == 'arrive') return Icons.flag;
  if (p.tipo.contains('roundabout') || p.tipo == 'rotary') {
    return Icons.roundabout_right;
  }
  return switch (p.lado) {
    'left' => Icons.turn_left,
    'right' => Icons.turn_right,
    'slight left' => Icons.turn_slight_left,
    'slight right' => Icons.turn_slight_right,
    'sharp left' => Icons.turn_sharp_left,
    'sharp right' => Icons.turn_sharp_right,
    'uturn' => Icons.u_turn_left,
    _ => Icons.straight,
  };
}

/// Parte superior da navegação: próxima conversão.
class Manobra extends StatelessWidget {
  const Manobra(this.p, {super.key, required this.chegou});
  final Progresso p;
  final bool chegou;

  @override
  Widget build(BuildContext context) {
    final passo = p.proximo;
    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFF1565C0),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Icon(chegou ? Icons.flag : iconeManobra(passo),
              size: 48, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    chegou
                        ? 'Você chegou'
                        : textoMetros(passo == null ? p.restante : p.ateProximo),
                    style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: Colors.white)),
                if (!chegou)
                  Text(
                      [
                        passo?.instrucao ?? 'Siga em frente',
                        if (passo != null && passo.rua.isNotEmpty) passo.rua,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(fontSize: 16, color: Colors.white)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// Parte inferior: prévia da rota ou dados da navegação em andamento.
class BarraRota extends StatelessWidget {
  const BarraRota({
    super.key,
    required this.titulo,
    required this.destino,
    required this.navegando,
    required this.alertas,
    required this.aoIniciar,
    required this.aoEncerrar,
    this.aoRecalcular,
    this.opcoes = const [],
    this.escolhida = 0,
    this.aoEscolher,
  });

  final List<Opcao> opcoes;
  final int escolhida;
  final ValueChanged<int>? aoEscolher;

  final String titulo;
  final String destino;
  final bool navegando;
  final int alertas;
  final VoidCallback? aoIniciar;
  final VoidCallback aoEncerrar;
  final VoidCallback? aoRecalcular;

  Widget _opcao(BuildContext context, int i) {
    final o = opcoes[i];
    final marcada = i == escolhida;
    final cores = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: marcada ? cores.primaryContainer : cores.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => aoEscolher?.call(i),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(children: [
              Icon(o.avaliacao.limpa ? Icons.verified_user : Icons.warning,
                  size: 20,
                  color: o.avaliacao.limpa
                      ? const Color(0xFF66BB6A)
                      : const Color(0xFFEF5350)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Rota ${i + 1} · ${textoMetros(o.rota.metros)} · '
                        '${(o.rota.segundos / 60).ceil()} min',
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(o.avaliacao.resumo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                  child: Text(titulo,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                if (aoRecalcular != null)
                  IconButton(
                      tooltip: 'Recalcular rota',
                      icon: const Icon(Icons.refresh),
                      onPressed: aoRecalcular),
              ]),
              Text(destino, maxLines: 1, overflow: TextOverflow.ellipsis),
              if (!navegando && opcoes.length > 1)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 160),
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(top: 4),
                    children: [
                      for (var i = 0; i < opcoes.length; i++)
                        _opcao(context, i),
                    ],
                  ),
                )
              else if (opcoes.isNotEmpty)
                Text(opcoes[escolhida].avaliacao.resumo,
                    style: TextStyle(
                        color: opcoes[escolhida].avaliacao.limpa
                            ? const Color(0xFF66BB6A)
                            : const Color(0xFFEF5350))),
              if (alertas > 0)
                Text('⚠ $alertas alerta(s) no percurso',
                    style: const TextStyle(color: Color(0xFFFFB300))),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF5350),
                        minimumSize: const Size(64, 48)),
                    onPressed: aoEncerrar,
                    child: Text(navegando ? 'Encerrar' : 'Cancelar'),
                  ),
                ),
                if (!navegando) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                        onPressed: aoIniciar, child: const Text('Iniciar')),
                  ),
                ],
              ]),
            ],
          ),
        ),
      );
}
