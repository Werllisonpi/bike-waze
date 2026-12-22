import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../areas.dart';
import '../controller.dart';
import '../kml.dart';
import '../models.dart';
import 'folhas.dart';

/// Nome e tipo de uma área; null se cancelar.
Future<(String, TipoArea)?> pedirDadosDaArea(BuildContext context) {
  var nome = '';
  var tipo = TipoArea.risco;
  return showDialog<(String, TipoArea)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, mudar) => AlertDialog(
        title: const Text('Nova área'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            autofocus: true,
            maxLength: 60,
            onChanged: (v) => nome = v,
            decoration: const InputDecoration(labelText: 'Nome da região'),
          ),
          Wrap(spacing: 8, children: [
            for (final t in TipoArea.values)
              ChoiceChip(
                label: Text(t.rotulo),
                selected: tipo == t,
                onSelected: (_) => mudar(() => tipo = t),
              ),
          ]),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx,
                  (nome.trim().isEmpty ? tipo.rotulo : nome.trim(), tipo)),
              child: const Text('Salvar')),
        ],
      ),
    ),
  );
}

Future<bool> confirmar(BuildContext context, String pergunta) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(pergunta),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Apagar')),
        ],
      ),
    ) ==
    true;

/// Painel do administrador. Devolve 'desenhar' para marcar no mapa.
class TelaAdmin extends StatefulWidget {
  const TelaAdmin(this.c, {super.key});
  final AppController c;

  @override
  State<TelaAdmin> createState() => _TelaAdminState();
}

class _TelaAdminState extends State<TelaAdmin> {
  late Future<List<Mensagem>> _mensagens = widget.c.repo.moderacao();
  bool _importando = false;

  Future<void> _importar() async {
    var texto = '';
    final entrada = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Importar do Google'),
        content: TextField(
          maxLines: 4,
          onChanged: (v) => texto = v,
          decoration: const InputDecoration(
              hintText: 'Cole o link do Google My Maps ou o conteúdo KML'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, texto),
              child: const Text('Ler')),
        ],
      ),
    );
    if (entrada == null || entrada.trim().isEmpty || !mounted) return;
    final mensageiro = ScaffoldMessenger.of(context);
    setState(() => _importando = true);
    try {
      var kml = entrada;
      if (!entrada.contains('<Placemark')) {
        final url = linkDoKml(entrada);
        if (url == null) {
          throw const FormatException('Esse link não é do Google My Maps.');
        }
        final r = await http.get(url).timeout(const Duration(seconds: 30));
        if (r.statusCode != 200) {
          throw const FormatException(
              'O Google não liberou o mapa. Deixe-o público.');
        }
        kml = utf8.decode(r.bodyBytes, allowMalformed: true);
      }
      final areas = lerKml(kml);
      if (areas.isEmpty) {
        throw const FormatException('Nenhuma região desenhada nesse mapa.');
      }
      if (!mounted) return;
      final tipo = await showDialog<TipoArea>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text('Importar ${areas.length} área(s) como:'),
          children: [
            for (final t in TipoArea.values)
              SimpleDialogOption(
                  onPressed: () => Navigator.pop(ctx, t),
                  child: Text(t.rotulo)),
          ],
        ),
      );
      if (tipo == null) return;
      var falhas = 0;
      for (final (nome, pontos) in areas) {
        if (!await widget.c.criarArea(nome, tipo, pontos)) falhas++;
      }
      avisar(mensageiro,
          '${areas.length - falhas} área(s) importada(s), $falhas falha(s).');
    } on FormatException catch (e) {
      avisar(mensageiro, e.message);
    } catch (_) {
      avisar(mensageiro, 'Não foi possível ler o mapa. Verifique a internet.');
    } finally {
      if (mounted) setState(() => _importando = false);
    }
  }

  Future<void> _apagarArea(AreaRisco a) async {
    final mensageiro = ScaffoldMessenger.of(context);
    if (!await confirmar(context, 'Apagar a área "${a.nome}"?')) return;
    if (!await widget.c.apagarArea(a.id)) {
      avisar(mensageiro, 'Não foi possível apagar.');
    }
  }

  Future<void> _apagarMensagem(Mensagem m) async {
    final mensageiro = ScaffoldMessenger.of(context);
    if (!await confirmar(context, 'Apagar "${m.texto}"?')) return;
    try {
      await widget.c.repo.apagarMensagem(m.id);
    } catch (_) {
      avisar(mensageiro, 'Não foi possível apagar.');
    }
    if (mounted) {
      setState(() {
        _mensagens = widget.c.repo.moderacao();
      });
    }
  }

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(t, style: Theme.of(context).textTheme.titleMedium),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Administrador')),
        body: ListenableBuilder(
          listenable: widget.c,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              ListTile(
                leading: const Icon(Icons.draw),
                title: const Text('Marcar área no mapa'),
                subtitle: const Text('Favela, área de risco ou muito roubo'),
                onTap: () => Navigator.pop(context, 'desenhar'),
              ),
              ListTile(
                leading: const Icon(Icons.upload),
                title: const Text('Importar do Google My Maps'),
                subtitle: _importando ? const LinearProgressIndicator() : null,
                onTap: _importando ? null : _importar,
              ),
              _titulo('Áreas marcadas (${widget.c.areas.length})'),
              for (final a in widget.c.areas)
                ListTile(
                  leading: Icon(Icons.square,
                      color: a.tipo == TipoArea.risco
                          ? Colors.red
                          : Colors.orange),
                  title: Text(a.nome),
                  subtitle: Text(a.tipo.rotulo),
                  trailing: IconButton(
                    tooltip: 'Apagar área',
                    icon: const Icon(Icons.delete),
                    onPressed: () => _apagarArea(a),
                  ),
                ),
              _titulo('Mensagens recentes dos chats'),
              FutureBuilder<List<Mensagem>>(
                future: _mensagens,
                builder: (_, s) {
                  if (s.hasError) {
                    return const ListTile(title: Text('Sem conexão.'));
                  }
                  final l = s.data;
                  if (l == null) return const LinearProgressIndicator();
                  if (l.isEmpty) {
                    return const ListTile(title: Text('Nenhuma mensagem.'));
                  }
                  return Column(children: [
                    for (final m in l)
                      ListTile(
                        title: Text(m.texto),
                        subtitle: Text('${m.autor} · ${textoData(m.criadoEm)}'
                            '${m.oculta ? ' · escondida por denúncias' : ''}'),
                        trailing: IconButton(
                          tooltip: 'Apagar mensagem',
                          icon: const Icon(Icons.delete),
                          onPressed: () => _apagarMensagem(m),
                        ),
                      ),
                  ]);
                },
              ),
            ],
          ),
        ),
      );
}
