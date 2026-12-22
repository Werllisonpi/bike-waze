import 'package:latlong2/latlong.dart';

final _marca = RegExp(r'<Placemark[\s>].*?</Placemark>', dotAll: true);
final _nome = RegExp(r'<name>(.*?)</name>', dotAll: true);
final _anel = RegExp(
    r'<outerBoundaryIs>.*?<coordinates>(.*?)</coordinates>',
    dotAll: true);

String _limpar(String s) => s
    .replaceAll('<![CDATA[', '')
    .replaceAll(']]>', '')
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&apos;', "'")
    .replaceAll('&quot;', '"')
    .replaceAll('&amp;', '&')
    .trim();

/// Regiões (polígonos) de um arquivo KML, como o do Google My Maps.
List<(String, List<LatLng>)> lerKml(String kml) {
  final areas = <(String, List<LatLng>)>[];
  for (final marca in _marca.allMatches(kml)) {
    final bloco = marca[0]!;
    var nome = _limpar(_nome.firstMatch(bloco)?[1] ?? '');
    if (nome.isEmpty) nome = 'Área importada';
    if (nome.length > 60) nome = nome.substring(0, 60);
    for (final anel in _anel.allMatches(bloco)) {
      var pontos = <LatLng>[];
      for (final par in anel[1]!.trim().split(RegExp(r'\s+'))) {
        final v = par.split(',');
        if (v.length < 2) continue;
        final lng = double.tryParse(v[0]), lat = double.tryParse(v[1]);
        if (lat != null && lng != null) pontos.add(LatLng(lat, lng));
      }
      if (pontos.length > 1 && pontos.first == pontos.last) {
        pontos.removeLast();
      }
      // o banco aceita até 500 pontos por área
      if (pontos.length > 500) {
        final passo = pontos.length / 500;
        pontos = [for (var i = 0; i < 500; i++) pontos[(i * passo).floor()]];
      }
      if (pontos.length >= 3) areas.add((nome, pontos));
    }
  }
  return areas;
}

/// Endereço do KML a partir do link de um mapa do Google My Maps.
Uri? linkDoKml(String link) {
  final uri = Uri.tryParse(link.trim());
  final mid = uri?.queryParameters['mid'];
  if (uri == null || mid == null || !uri.host.endsWith('google.com')) {
    return null;
  }
  return Uri.https(
      'www.google.com', '/maps/d/kml', {'mid': mid, 'forcekml': '1'});
}
