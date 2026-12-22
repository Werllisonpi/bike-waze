import 'package:flutter/material.dart';

import '../controller.dart';
import '../models.dart';
import 'avisos.dart';
import 'config.dart';
import 'estatisticas.dart';

class TelaPerfil extends StatelessWidget {
  const TelaPerfil(this.c, {super.key, required this.aoSair});
  final AppController c;
  final VoidCallback aoSair;

  Widget _numero(BuildContext context, int valor, String rotulo) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(children: [
              Text('$valor',
                  style: Theme.of(context).textTheme.headlineSmall),
              Text(rotulo,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Perfil')),
        body: ListenableBuilder(
          listenable: c,
          builder: (context, _) {
            final eu = c.repo.usuarioId;
            final avaliados =
                c.avisos.where((a) => a.votos.containsKey(eu)).length;
            final nome = c.nome.isEmpty ? 'Ciclista' : c.nome;
            return ListView(
              padding: const EdgeInsets.all(8),
              children: [
                if (c.demo)
                  const ListTile(
                      leading: Icon(Icons.science),
                      title: Text('Perfil de demonstração: dados fictícios')),
                Center(
                  child: CircleAvatar(
                    radius: 40,
                    child: Text(nome.characters.first.toUpperCase(),
                        style: const TextStyle(fontSize: 32)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(nome,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge),
                ),
                Row(children: [
                  _numero(context, c.meus.length + avaliados, 'contribuições'),
                  _numero(context, c.meus.length, 'ocorrências'),
                  _numero(context, c.confirmacoesRecebidas,
                      'confirmações recebidas'),
                ]),
                ListTile(
                  leading: const Icon(Icons.settings),
                  title: const Text('Configurações da conta'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => TelaConfig(c, aoSair: aoSair))),
                ),
                ListTile(
                  leading: const Icon(Icons.bar_chart),
                  title: const Text('Quilômetros e rotas'),
                  subtitle: Text('${textoKm(c.metrosTotais)} percorridos'),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                          builder: (_) => TelaEstatisticas(c))),
                ),
                if (c.admin)
                  const ListTile(
                      leading: Icon(Icons.shield),
                      title: Text('Conta de administrador')),
                const Divider(),
                const ListTile(title: Text('Minhas ocorrências')),
                for (final a in c.meus) itemAviso(context, c, a),
              ],
            );
          },
        ),
      );
}
