import 'package:flutter/material.dart';

import '../controller.dart';
import '../models.dart';
import 'folhas.dart';

Widget itemAviso(BuildContext context, AppController c, Aviso a) {
  final situacao = a.pendente
      ? ' · AGUARDANDO ENVIO'
      : a.ativo
          ? ''
          : a.status == falso
              ? ' · REMOVIDO COMO FALSO'
              : ' · RESOLVIDO';
  return ListTile(
    leading: Icon(a.categoria.icone, color: a.categoria.cor, size: 32),
    title: Text('${a.categoria.rotulo}$situacao'),
    subtitle: Text([
      '${textoData(a.criadoEm)} · ${textoDistancia(c.posicao, a.ponto)}',
      if (a.comentario != null) '${a.autor}: ${a.comentario}',
    ].join('\n')),
    onTap: () => abrirDetalhe(context, c, a.id),
  );
}
