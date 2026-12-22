import 'package:flutter/material.dart';

import '../ajustes.dart';
import '../controller.dart';
import 'folhas.dart';

class TelaConfig extends StatelessWidget {
  const TelaConfig(this.c, {super.key, required this.aoSair});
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

  void _texto(BuildContext context, String titulo, String texto) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: SingleChildScrollView(child: Text(texto)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar')),
        ],
      ),
    );
  }

  Widget _chave(String titulo, String chave, bool valor, [String? detalhe]) =>
      SwitchListTile(
        title: Text(titulo),
        subtitle: detalhe == null ? null : Text(detalhe),
        value: valor,
        onChanged: (v) => ajustes.definir(chave, v),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Configurações')),
        body: ListenableBuilder(
          listenable: Listenable.merge([c, ajustes]),
          builder: (context, _) => ListView(
            children: [
              ListTile(
                leading: const Icon(Icons.edit),
                title: const Text('Editar perfil'),
                subtitle: Text(c.nome),
                onTap: () => _editar(context),
              ),
              SwitchListTile(
                title: const Text('Compartilhar minha localização'),
                subtitle: Text(c.compartilhando
                    ? 'Ligado: outros veem sua posição com o app aberto.'
                    : 'Desligado: ninguém vê sua posição.'),
                value: c.compartilhando,
                onChanged: (v) async {
                  final mensageiro = ScaffoldMessenger.of(context);
                  if (!await c.definirCompartilhamento(v)) {
                    avisar(mensageiro, 'Verifique o GPS e a internet.');
                  }
                },
              ),
              const Divider(),
              const SwitchListTile(
                title: Text('Notificações'),
                subtitle: Text('Ainda não disponível nesta versão.'),
                value: false,
                onChanged: null,
              ),
              _chave('Vibrar perto de ocorrências', 'vibrar_alertas',
                  ajustes.vibrarAlertas, 'Com o app aberto, a menos de 150 m.'),
              _chave('Tema claro do aplicativo', 'tema_claro',
                  ajustes.temaClaro),
              _chave('Mapa escuro', 'mapa_escuro', ajustes.mapaEscuro),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.lock),
                title: const Text('Privacidade'),
                onTap: () => _texto(
                    context,
                    'Privacidade',
                    'Sua posição só é enviada se você ligar o '
                        'compartilhamento, e some para os outros após 2 minutos '
                        'sem atualização. Avisos publicados mostram seu apelido '
                        'e o local. Mensagens do chat de bairro são públicas. Buscas e rotas são enviadas a serviços do '
                        'OpenStreetMap. O histórico de pedaladas fica só neste '
                        'celular. Os administradores podem apagar avisos e mensagens.'),
              ),
              ListTile(
                leading: const Icon(Icons.info),
                title: const Text('Sobre o aplicativo'),
                onTap: () => _texto(
                    context,
                    'Bike Waze 0.6',
                    'Versão de testes para entregadores de bicicleta. Mapa, '
                        'busca e rotas: OpenStreetMap, Nominatim e FOSSGIS.'),
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title:
                    Text(c.demo ? 'Sair da demonstração' : 'Sair da conta'),
                onTap: () {
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  aoSair();
                },
              ),
            ],
          ),
        ),
      );
}
