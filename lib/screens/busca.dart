import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../rota.dart';

/// Busca por rua, bairro, endereço, estabelecimento ou ponto de interesse.
class TelaBusca extends StatefulWidget {
  const TelaBusca(this.perto, {super.key});
  final LatLng perto;

  @override
  State<TelaBusca> createState() => _TelaBuscaState();
}

class _TelaBuscaState extends State<TelaBusca> {
  List<(LatLng, String)>? _achados;
  bool _buscando = false;
  String? _erro;

  Future<void> _buscar(String texto) async {
    if (texto.trim().isEmpty || _buscando) return;
    setState(() {
      _buscando = true;
      _erro = null;
    });
    try {
      final r = await buscarLugares(texto.trim(), widget.perto);
      if (!mounted) return;
      setState(() => _achados = r);
    } catch (_) {
      if (!mounted) return;
      setState(() => _erro = 'Não foi possível buscar. Verifique a internet.');
    }
    if (mounted) setState(() => _buscando = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: TextField(
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: _buscar,
            decoration: const InputDecoration(
                hintText: 'Para onde?', border: InputBorder.none),
          ),
        ),
        body: Column(
          children: [
            if (_buscando) const LinearProgressIndicator(),
            if (_erro != null)
              Padding(padding: const EdgeInsets.all(16), child: Text(_erro!)),
            Expanded(
              child: _achados == null
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Digite uma rua, bairro, endereço ou local e '
                          'toque em buscar no teclado.'),
                    )
                  : _achados!.isEmpty
                      ? const Center(child: Text('Nada encontrado.'))
                      : ListView(
                          children: [
                            for (final (ponto, nome) in _achados!)
                              ListTile(
                                leading: const Icon(Icons.place),
                                title: Text(nome,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                    textoDistancia(widget.perto, ponto)),
                                onTap: () => Navigator.pop(context,
                                    Destino(ponto: ponto, texto: nome)),
                              ),
                          ],
                        ),
            ),
          ],
        ),
      );
}
