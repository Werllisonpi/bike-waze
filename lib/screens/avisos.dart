import 'package:flutter/material.dart';

import '../controller.dart';
import '../models.dart';
import 'folhas.dart';

class TelaAvisos extends StatelessWidget {
  const TelaAvisos(this.c, {super.key});
  final AppController c;

  @override
  Widget build(BuildContext context) {
    final lista = c.avisos;
    return RefreshIndicator(
      onRefresh: c.atualizar,
      child: lista.isEmpty
          ? ListView(children: const [
              Padding(
                padding: EdgeInsets.all(32),
                child: Text('Nenhum aviso recente.',
                    textAlign: TextAlign.center),
              )
            ])
          : ListView.separated(
              itemCount: lista.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) => itemAviso(context, c, lista[i]),
            ),
    );
  }
}

Widget itemAviso(BuildContext context, AppController c, Aviso a) {
  final situacao = a.pendente
      ? ' · AGUARDANDO ENVIO'
      : a.ativo
          ? ''
          : ' · RESOLVIDO';
  return ListTile(
    leading: Icon(a.categoria.icone, color: a.categoria.cor, size: 32),
    title: Text('${a.categoria.rotulo}$situacao'),
    subtitle: Text([
      '${textoData(a.criadoEm)} · ${textoDistancia(c.posicao, a.ponto)}',
      if (a.comentario != null) a.comentario!,
    ].join('\n')),
    onTap: () => abrirDetalhe(context, c, a.id),
  );
}
