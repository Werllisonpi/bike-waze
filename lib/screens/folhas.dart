import 'package:flutter/material.dart';

import '../controller.dart';
import '../models.dart';
import '../rota.dart';
import 'admin.dart';

void avisar(ScaffoldMessengerState m, String texto) =>
    m.showSnackBar(SnackBar(content: Text(texto)));

Future<void> abrirComunicar(BuildContext context, AppController c) async {
  final categoria = await showModalBottomSheet<Categoria>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: LayoutBuilder(
          builder: (_, limites) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final cat in Categoria.values)
                SizedBox(
                  width: (limites.maxWidth - 8) / 2,
                  child: Material(
                    color: cat.cor.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => Navigator.pop(ctx, cat),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 12, horizontal: 6),
                        child: Column(children: [
                          Icon(cat.icone, color: cat.cor, size: 36),
                          const SizedBox(height: 4),
                          Text(cat.rotulo, textAlign: TextAlign.center),
                        ]),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  if (categoria == null || !context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _Publicar(c, categoria),
  );
}

class _Publicar extends StatefulWidget {
  const _Publicar(this.c, this.categoria);
  final AppController c;
  final Categoria categoria;

  @override
  State<_Publicar> createState() => _PublicarState();
}

class _PublicarState extends State<_Publicar> {
  final _texto = TextEditingController();
  bool _enviando = false;

  Future<void> _publicar() async {
    setState(() => _enviando = true);
    final mensageiro = ScaffoldMessenger.of(context);
    final navegador = Navigator.of(context);
    final enviado = await widget.c.publicar(widget.categoria, _texto.text);
    if (mounted) navegador.pop();
    avisar(
        mensageiro,
        enviado
            ? 'Aviso publicado.'
            : 'Aviso salvo no celular. Será enviado quando houver conexão.');
  }

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.c,
        builder: (context, _) {
          final p = widget.c.posicao;
          return Padding(
            padding: EdgeInsets.fromLTRB(
                16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(widget.categoria.rotulo,
                      style: Theme.of(context).textTheme.titleLarge),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.gps_fixed),
                    title: Text(p == null
                        ? 'Aguardando GPS…'
                        : '${p.latitude.toStringAsFixed(5)}, '
                            '${p.longitude.toStringAsFixed(5)}'),
                    subtitle: Text(p == null
                        ? (widget.c.erroGps ?? '')
                        : 'Precisão de ~${widget.c.precisao?.round() ?? '?'} m'),
                  ),
                  TextField(
                    controller: _texto,
                    maxLength: 140,
                    decoration: const InputDecoration(
                        labelText: 'Comentário (opcional)'),
                  ),
                  FilledButton(
                    onPressed: p == null || _enviando ? null : _publicar,
                    child: Text(
                        _enviando ? 'Publicando…' : 'Publicar neste local'),
                  ),
                  TextButton(
                    onPressed:
                        _enviando ? null : () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
            ),
          );
        },
      );
}

void abrirDetalhe(BuildContext context, AppController c, String id) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final a = c.avisos.where((a) => a.id == id).firstOrNull;
        if (a == null) {
          return const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Este aviso não está mais disponível.'));
        }
        return _Detalhe(c, a);
      },
    ),
  );
}

class _Detalhe extends StatelessWidget {
  const _Detalhe(this.c, this.a);
  final AppController c;
  final Aviso a;

  Future<void> _votar(BuildContext context, String tipo) async {
    final mensageiro = ScaffoldMessenger.of(context);
    final navegador = Navigator.of(context);
    final ok = await c.votar(a, tipo);
    if (context.mounted) navegador.pop();
    avisar(mensageiro,
        ok ? 'Obrigado pela informação.' : 'Não foi possível enviar. Tente com internet.');
  }

  @override
  Widget build(BuildContext context) {
    final meu = a.usuarioId == c.repo.usuarioId;
    final voto = a.votos[c.repo.usuarioId];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(a.categoria.icone, color: a.categoria.cor, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Text(a.categoria.rotulo,
                    style: Theme.of(context).textTheme.titleLarge),
              ),
            ]),
            const SizedBox(height: 8),
            Text('${textoData(a.criadoEm)} · '
                '${textoDistancia(c.posicao, a.ponto)}'),
            FutureBuilder<String>(
              future: enderecoAproximado(a.ponto),
              builder: (_, s) => Text(s.data ?? 'Buscando endereço…'),
            ),
            Text('Por ${a.autor}'),
            if (a.comentario != null) ...[
              const SizedBox(height: 8),
              Text(a.comentario!, style: const TextStyle(fontSize: 18)),
            ],
            const SizedBox(height: 8),
            Text('${a.contar(confirmado)} confirmação(ões) · '
                '${a.contar(falso)} disseram que é falso · '
                '${a.contar(resolvido)} informaram resolvido'),
            const SizedBox(height: 16),
            if (c.admin && !a.pendente)
              TextButton.icon(
                onPressed: () async {
                  final mensageiro = ScaffoldMessenger.of(context);
                  if (!await confirmar(context, 'Apagar este aviso?')) return;
                  final ok = await c.apagarAviso(a.id);
                  avisar(mensageiro,
                      ok ? 'Aviso apagado.' : 'Não foi possível apagar.');
                },
                icon: const Icon(Icons.delete),
                label: const Text('Apagar aviso (ADM)'),
              ),
            if (a.pendente)
              const Text('Aguardando envio.')
            else if (!a.ativo)
              const Text('Aviso resolvido.')
            else ...[
              if (!meu) ...[
                FilledButton.icon(
                  onPressed: voto == confirmado
                      ? null
                      : () => _votar(context, confirmado),
                  icon: const Icon(Icons.thumb_up),
                  label: const Text('Ainda existe'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 52)),
                  onPressed:
                      voto == falso ? null : () => _votar(context, falso),
                  icon: const Icon(Icons.thumb_down),
                  label: const Text('Alerta falso'),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton.icon(
                style:
                    OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
                onPressed: voto == resolvido
                    ? null
                    : () => _votar(context, resolvido),
                icon: const Icon(Icons.check_circle),
                label: const Text('Foi resolvido'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
