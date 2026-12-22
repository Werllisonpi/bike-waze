import 'package:flutter/material.dart';

import '../controller.dart';
import '../models.dart';
import 'avisos.dart';
import 'folhas.dart';

class TelaPerfil extends StatelessWidget {
  const TelaPerfil(this.c, {super.key, required this.aoSair});
  final AppController c;
  final VoidCallback aoSair;

  Future<void> _editar(BuildContext context) async {
    final mensageiro = ScaffoldMessenger.of(context);
    var texto = c.nome;
    final novo = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Editar apelido'),
        content: TextFormField(
          initialValue: c.nome,
          maxLength: 40,
          autofocus: true,
          onChanged: (v) => texto = v,
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, texto),
              child: const Text('Salvar')),
        ],
      ),
    );
    if (novo != null && !await c.salvarNome(novo)) {
      avisar(mensageiro, 'Não foi possível salvar o apelido.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final votos = c.avisos
        .where((a) => a.votos.containsKey(c.repo.usuarioId))
        .length;
    return ListView(
      children: [
        ListTile(
          leading: const CircleAvatar(child: Icon(Icons.person)),
          title: Text(c.nome.isEmpty ? 'Ciclista' : c.nome),
          trailing: IconButton(
              tooltip: 'Editar apelido',
              icon: const Icon(Icons.edit),
              onPressed: () => _editar(context)),
        ),
        SwitchListTile(
          title: const Text('Compartilhar minha localização'),
          subtitle: Text(c.compartilhando
              ? 'Ligado: outros usuários veem sua posição enquanto o app '
                  'estiver aberto.'
              : 'Desligado: ninguém vê sua posição.'),
          value: c.compartilhando,
          onChanged: (v) async {
            final mensageiro = ScaffoldMessenger.of(context);
            if (!await c.definirCompartilhamento(v)) {
              avisar(mensageiro,
                  'Não foi possível atualizar agora. Verifique GPS e internet.');
            }
          },
        ),
        const Divider(),
        ListTile(
          title: Text('${c.meus.length} aviso(s) publicados por você'),
          subtitle: Text('$votos aviso(s) recentes avaliados por você'),
        ),
        for (final a in c.meus) itemAviso(context, c, a),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout),
          title: Text(c.demo ? 'Sair da demonstração' : 'Sair da conta'),
          onTap: aoSair,
        ),
      ],
    );
  }
}
