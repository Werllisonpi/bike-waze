import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferências guardadas no celular.
class Ajustes extends ChangeNotifier {
  final _valores = <String, bool>{
    'tema_claro': false,
    'mapa_escuro': false,
    'vibrar_alertas': true,
    'ver_ocorrencias': true,
    'ver_entregadores': true,
    'ver_bairros': true,
    'ver_areas': true,
  };

  bool get temaClaro => _valores['tema_claro']!;
  bool get mapaEscuro => _valores['mapa_escuro']!;
  bool get vibrarAlertas => _valores['vibrar_alertas']!;
  bool get verOcorrencias => _valores['ver_ocorrencias']!;
  bool get verEntregadores => _valores['ver_entregadores']!;

  bool get verBairros => _valores['ver_bairros']!;
  bool get verAreas => _valores['ver_areas']!;

  Future<void> carregar() async {
    final p = await SharedPreferences.getInstance();
    for (final chave in _valores.keys.toList()) {
      _valores[chave] = p.getBool(chave) ?? _valores[chave]!;
    }
    notifyListeners();
  }

  Future<void> definir(String chave, bool valor) async {
    _valores[chave] = valor;
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setBool(chave, valor);
  }
}

final ajustes = Ajustes();
