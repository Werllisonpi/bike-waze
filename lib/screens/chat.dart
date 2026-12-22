import 'dart:async';

import 'package:flutter/material.dart';

import '../bairros.dart';
import '../controller.dart';
import '../models.dart';
import 'folhas.dart';

bool _estaNo(AppController c, Bairro bairro) {
  final p = c.posicao;
  return p != null && bairro.contem(p);
}

void abrirChat(BuildContext context, AppController c, Bairro bairro) {
  if (!_estaNo(c, bairro)) {
    avisar(ScaffoldMessenger.of(context),
        'Você precisa estar em ${bairro.nome} para entrar no chat.');
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.55,
        child: _Chat(c, bairro),
      ),
    ),
  );
}

class _Chat extends StatefulWidget {
  const _Chat(this.c, this.bairro);
  final AppController c;
  final Bairro bairro;

  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  final _texto = TextEditingController();
  List<Mensagem>? _mensagens;
  bool _enviando = false;
  bool _falhou = false;
  Timer? _timer;
  late final Future<void> Function() _cancelar;

  Future<void> _carregar() async {
    try {
      final lista = await widget.c.repo.mensagens(widget.bairro.id);
      if (!mounted) return;
      setState(() {
        _mensagens = lista;
        _falhou = false;
      });
    } catch (_) {
      if (mounted) setState(() => _falhou = true);
    }
  }

  /// Fecha o chat assim que o GPS mostra a pessoa fora do bairro.
  void _conferirLugar() {
    if (!mounted || _estaNo(widget.c, widget.bairro)) return;
    widget.c.removeListener(_conferirLugar);
    final rota = ModalRoute.of(context);
    if (rota == null) return;
    avisar(ScaffoldMessenger.of(context),
        'Você saiu de ${widget.bairro.nome}. O chat foi fechado.');
    Navigator.of(context).removeRoute(rota);
  }

  @override
  void initState() {
    super.initState();
    widget.c.addListener(_conferirLugar);
    // tempo real só enquanto a conversa está aberta
    _cancelar = widget.c.repo.ouvirBairro(widget.bairro.id, _carregar);
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _carregar());
    _carregar();
  }

  @override
  void dispose() {
    widget.c.removeListener(_conferirLugar);
    _timer?.cancel();
    _cancelar();
    _texto.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final texto = _texto.text.trim();
    if (texto.isEmpty || _enviando) return;
    if (!_estaNo(widget.c, widget.bairro)) return _conferirLugar();
    setState(() => _enviando = true);
    final mensageiro = ScaffoldMessenger.of(context);
    try {
      await widget.c.repo.enviarMensagem(widget.bairro.id, texto);
      _texto.clear();
      await _carregar();
    } catch (_) {
      avisar(mensageiro, 'Não enviou. Aguarde um instante e tente de novo.');
    }
    if (mounted) setState(() => _enviando = false);
  }

  Future<void> _opcoes(Mensagem m) async {
    final minha =
        m.usuarioId == widget.c.repo.usuarioId || widget.c.admin;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(minha ? 'Apagar mensagem?' : 'Denunciar mensagem?'),
        content: Text(m.texto),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(minha ? 'Apagar' : 'Denunciar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final mensageiro = ScaffoldMessenger.of(context);
    try {
      if (minha) {
        await widget.c.repo.apagarMensagem(m.id);
      } else {
        await widget.c.repo.denunciar(m.id);
        avisar(mensageiro, 'Denúncia enviada.');
      }
      await _carregar();
    } catch (_) {
      avisar(mensageiro, 'Não foi possível. Verifique a internet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final lista = _mensagens;
    final cores = Theme.of(context).colorScheme;
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.forum),
          title: Text(widget.bairro.nome,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
              widget.c.demo
                  ? 'Demonstração: ninguém mais vê'
                  : 'Chat público. Segure uma mensagem para denunciar.',
              maxLines: 2),
        ),
        if (_falhou) const Text('Sem conexão com o chat.'),
        Expanded(
          child: lista == null
              ? Center(
                  child: _falhou
                      ? const Icon(Icons.cloud_off)
                      : const CircularProgressIndicator())
              : lista.isEmpty
                  ? const Center(child: Text('Seja o primeiro a escrever.'))
                  : ListView.builder(
                      reverse: true, // a mais nova fica embaixo
                      itemCount: lista.length,
                      itemBuilder: (_, i) {
                        final m = lista[i];
                        final minha = m.usuarioId == widget.c.repo.usuarioId;
                        return Align(
                          alignment: minha
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: GestureDetector(
                            onLongPress: () => _opcoes(m),
                            child: Container(
                              constraints:
                                  const BoxConstraints(maxWidth: 280),
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 3),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: minha
                                    ? cores.primaryContainer
                                    : cores.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      '${m.autor} · '
                                      '${textoData(m.criadoEm)}',
                                      style: const TextStyle(fontSize: 11)),
                                  Text(m.texto),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _texto,
                  maxLength: 300,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _enviar(),
                  decoration: const InputDecoration(
                      hintText: 'Mensagem', counterText: ''),
                ),
              ),
              IconButton.filled(
                tooltip: 'Enviar',
                onPressed: _enviando ? null : _enviar,
                icon: const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}
