import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'areas.dart';
import 'estatisticas.dart';
import 'models.dart';
import 'repo.dart';

class AppController extends ChangeNotifier {
  AppController(this.repo, {this.demo = false});

  final Repo repo;
  final bool demo;

  LatLng? posicao;
  double? precisao;
  double? direcao; // graus a partir do norte, quando em movimento
  List<Pedalada> pedaladas = [];
  String? erroGps;
  String nome = '';
  bool online = true;
  bool compartilhando = false;
  String? mensagem;
  bool admin = false;
  List<AreaRisco> areas = [];

  /// Metros pedalados por dia, guardados só neste celular.
  Map<String, double> dias = {};
  LatLng? _anterior;
  double _semSalvar = 0;
  DateTime _areasEm = DateTime(2000);

  double get metrosTotais => dias.values.fold(0, (a, b) => a + b);
  List<Zona> get zonas => zonasAEvitar(areas, avisos);
  String get _chaveDias => 'dias_${repo.usuarioId}';
  String get _chaveAreas => 'areas_${repo.usuarioId}';

  List<Aviso> _remotos = [];
  List<Aviso> pendentes = [];
  List<Aviso> meus = [];
  List<Ciclista> ciclistas = [];

  StreamSubscription<Position>? _gps;
  StreamSubscription<List<ConnectivityResult>>? _rede;
  Timer? _timer;
  Timer? _agrupar;
  bool _enviando = false;
  bool _fechado = false;

  String get _chaveFila => 'fila_${repo.usuarioId}';
  String get _chaveCopia => 'copia_${repo.usuarioId}';

  String get _chavePedaladas => 'pedaladas_${repo.usuarioId}';

  /// Confirmações que outras pessoas deram aos seus avisos.
  int get confirmacoesRecebidas =>
      meus.fold(0, (total, a) => total + a.contar(confirmado));

  /// Guarda o histórico somente neste celular.
  Future<void> registrarPedalada(String destino, double metros,
      [int segundos = 0]) async {
    pedaladas = [
      Pedalada(destino, metros, DateTime.now(), segundos),
      ...pedaladas
    ].take(500).toList();
    _notificar();
    if (demo) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(_chavePedaladas,
        jsonEncode([for (final x in pedaladas) x.paraMapa()]));
  }

  /// Soma o trecho desde a última posição, se foi mesmo pedalando.
  void contarTrecho(LatLng p, double velocidade, double precisao) {
    final de = _anterior;
    if (de == null || precisao > 30) {
      if (precisao <= 30) _anterior = p;
      return;
    }
    final m = const Distance().as(LengthUnit.Meter, de, p).toDouble();
    _anterior = p;
    if (!trechoValido(m, velocidade, precisao)) return;
    final hoje = chaveDia(DateTime.now());
    dias[hoje] = (dias[hoje] ?? 0) + m;
    _semSalvar += m;
    if (_semSalvar >= 200) salvarDias();
  }

  Future<void> salvarDias() async {
    _semSalvar = 0;
    if (demo) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(_chaveDias, jsonEncode(dias));
  }

  /// Áreas de risco e permissão de administrador (a cada 5 minutos).
  Future<void> carregarAreas({bool agora = false}) async {
    if (!agora && DateTime.now().difference(_areasEm).inMinutes < 5) return;
    try {
      final novas = await repo.areas();
      admin = await repo.souAdmin();
      areas = novas;
      _areasEm = DateTime.now();
      if (!demo) {
        final p = await SharedPreferences.getInstance();
        await p.setString(_chaveAreas,
            jsonEncode([for (final a in areas) a.paraMapa()]));
      }
    } catch (e) {
      debugPrint('Falha ao carregar áreas: $e');
    }
    _notificar();
  }

  Future<bool> _comoAdmin(Future<void> Function() acao) async {
    try {
      await acao();
    } catch (_) {
      return false;
    }
    await carregarAreas(agora: true);
    await atualizar();
    return true;
  }

  Future<bool> criarArea(String nome, TipoArea tipo, List<LatLng> pontos) =>
      _comoAdmin(() => repo.criarArea(nome, tipo, pontos));
  Future<bool> apagarArea(String id) => _comoAdmin(() => repo.apagarArea(id));
  Future<bool> apagarAviso(String id) =>
      _comoAdmin(() => repo.apagarAviso(id));

  /// Pendentes primeiro, depois os do servidor.
  List<Aviso> get avisos {
    final ids = _remotos.map((a) => a.id).toSet();
    return [
      ...pendentes.where((p) => !ids.contains(p.id)),
      ..._remotos.where((a) => a.visivel),
    ];
  }

  void _notificar() {
    if (!_fechado) notifyListeners();
  }

  Future<void> iniciar() async {
    if (demo) {
      posicao = DemoRepo.centro;
      precisao = 5;
    }
    await carregarLocal();
    // várias mudanças seguidas viram uma única atualização
    repo.ouvir(() {
      _agrupar?.cancel();
      _agrupar = Timer(const Duration(seconds: 1), atualizar);
    });
    if (!demo) {
      _rede = Connectivity().onConnectivityChanged.listen((r) {
        if (r.contains(ConnectivityResult.none)) {
          online = false;
          _notificar();
        } else {
          atualizar();
        }
      });
      await iniciarGps();
    }
    await atualizar();
    retomar();
  }

  Future<void> carregarLocal() async {
    if (demo) return;
    final p = await SharedPreferences.getInstance();
    List<Aviso> ler(String chave) {
      try {
        return (jsonDecode(p.getString(chave) ?? '[]') as List)
            .map((m) => Aviso.deLocal(m as Map<String, dynamic>))
            .toList();
      } catch (_) {
        return [];
      }
    }

    pendentes = ler(_chaveFila);
    try {
      pedaladas = (jsonDecode(p.getString(_chavePedaladas) ?? '[]') as List)
          .map((m) => Pedalada.deMapa(m as Map<String, dynamic>))
          .toList();
    } catch (_) {
      pedaladas = [];
    }
    _remotos = ler(_chaveCopia);
    try {
      areas = [
        for (final m in jsonDecode(p.getString(_chaveAreas) ?? '[]') as List)
          AreaRisco.deMapa(m as Map<String, dynamic>)
      ];
    } catch (_) {
      areas = [];
    }
    try {
      final salvo = p.getString(_chaveDias);
      if (salvo != null) {
        dias = {
          for (final e in (jsonDecode(salvo) as Map).entries)
            e.key as String: (e.value as num).toDouble()
        };
      } else {
        // versão anterior: aproveita o que já estava no histórico
        for (final x in pedaladas) {
          final dia = chaveDia(x.data);
          dias[dia] = (dias[dia] ?? 0) + x.metros;
        }
      }
    } catch (_) {
      dias = {};
    }
    _notificar();
  }

  Future<void> _salvar(String chave, List<Aviso> lista) async {
    if (demo) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(
        chave, jsonEncode([for (final a in lista) a.paraLocal()]));
  }

  Future<void> iniciarGps() async {
    await _gps?.cancel();
    _gps = null;
    erroGps = null;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        erroGps = 'Ative a localização (GPS) do celular.';
      } else {
        var p = await Geolocator.checkPermission();
        if (p == LocationPermission.denied) {
          p = await Geolocator.requestPermission();
        }
        if (p == LocationPermission.denied ||
            p == LocationPermission.deniedForever) {
          erroGps = 'Permita o acesso à localização nas configurações do app.';
        } else {
          _gps = Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high, distanceFilter: 5),
          ).listen((pos) {
            posicao = LatLng(pos.latitude, pos.longitude);
            precisao = pos.accuracy;
            if (pos.speed > 1) direcao = pos.heading;
            contarTrecho(posicao!, pos.speed, pos.accuracy);
            erroGps = null;
            _notificar();
          }, onError: (_) {
            erroGps = 'Sinal de GPS indisponível.';
            posicao = null;
            _notificar();
          });
        }
      }
    } catch (_) {
      erroGps = 'Não foi possível acessar o GPS.';
    }
    _notificar();
  }

  /// Atualização periódica, apenas com o app aberto na tela.
  void retomar() {
    _timer?.cancel();
    if (_fechado) return;
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => atualizar());
  }

  void pausar() {
    _timer?.cancel();
    if (_semSalvar > 0) salvarDias();
  }

  Future<void> atualizar() async {
    await enviarPendentes();
    await carregarAreas();
    try {
      if (compartilhando && posicao != null) {
        await repo.compartilhar(posicao);
      }
      // pedidos em paralelo: menos espera na internet móvel
      final (avisosNovos, meusNovos, perto) = await (
        repo.avisos(),
        repo.avisos(somenteMeus: true),
        repo.ciclistas(),
      ).wait;
      _remotos = avisosNovos;
      meus = meusNovos;
      ciclistas = perto;
      if (nome.isEmpty) nome = await repo.nome();
      online = true;
      await _salvar(_chaveCopia, _remotos);
    } catch (e) {
      debugPrint('Falha ao atualizar: $e');
      online = false;
      ciclistas = [];
    }
    _notificar();
  }

  /// O aviso é gravado no celular antes de qualquer tentativa de envio.
  Future<bool> publicar(Categoria categoria, String comentario) async {
    final ponto = posicao;
    if (ponto == null) return false;
    final texto = comentario.trim();
    final aviso = Aviso(
      id: const Uuid().v4(),
      usuarioId: repo.usuarioId,
      autor: nome.isEmpty ? 'Você' : nome,
      categoria: categoria,
      ponto: ponto,
      criadoEm: DateTime.now(),
      comentario: texto.isEmpty ? null : texto,
      pendente: true,
    );
    pendentes = [aviso, ...pendentes];
    await _salvar(_chaveFila, pendentes);
    _notificar();
    await atualizar();
    return !pendentes.any((p) => p.id == aviso.id);
  }

  Future<void> enviarPendentes() async {
    if (_enviando) return;
    _enviando = true;
    try {
      for (final a in pendentes.reversed.toList()) {
        try {
          await repo.publicar(a);
        } on EnvioRecusado {
          mensagem = 'Um aviso foi recusado pelo servidor e descartado.';
        } catch (_) {
          break; // sem conexão: continua na fila
        }
        pendentes = pendentes.where((p) => p.id != a.id).toList();
        await _salvar(_chaveFila, pendentes);
      }
    } finally {
      _enviando = false;
    }
  }

  Future<bool> votar(Aviso a, String tipo) async {
    try {
      await repo.votar(a.id, tipo);
    } catch (_) {
      return false;
    }
    await atualizar();
    return true;
  }

  Future<bool> definirCompartilhamento(bool ligar) async {
    if (ligar && posicao == null) return false;
    compartilhando = ligar;
    _notificar();
    try {
      await repo.compartilhar(ligar ? posicao : null);
      return true;
    } catch (_) {
      // Sem conexão: a posição antiga deixa de aparecer em até 2 minutos.
      return false;
    }
  }

  Future<bool> salvarNome(String novo) async {
    final n = novo.trim();
    if (n.isEmpty) return false;
    try {
      await repo.salvarNome(n);
    } catch (_) {
      return false;
    }
    nome = n;
    await atualizar();
    return true;
  }

  @override
  void dispose() {
    _fechado = true;
    _timer?.cancel();
    _agrupar?.cancel();
    _gps?.cancel();
    _rede?.cancel();
    repo.fechar();
    super.dispose();
  }
}
