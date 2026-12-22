"""Gera assets/bairros_rio.json com os limites de bairro da região do Rio
(dados © OpenStreetMap contributors, licença ODbL)."""
import json, math, sys, time, urllib.parse, urllib.request

SUL, OESTE, NORTE, LESTE = -23.10, -43.80, -22.65, -42.95
CONSULTA = ('[out:json][timeout:180];relation["boundary"="administrative"]'
            f'["admin_level"="10"]["name"]({SUL},{OESTE},{NORTE},{LESTE});out geom;')


def baixar():
    for tentativa in range(8):
        try:
            pedido = urllib.request.Request(
                'https://overpass-api.de/api/interpreter?'
                + urllib.parse.urlencode({'data': CONSULTA}),
                headers={'User-Agent': 'BikeWaze/0.5 (br.com.bikewaze.bike_waze)'})
            with urllib.request.urlopen(pedido, timeout=240) as r:
                return json.load(r)
        except Exception as e:
            print('tentativa falhou:', e, file=sys.stderr)
            time.sleep(20 * (tentativa + 1))
    sys.exit('sem resposta do Overpass')


def simplificar(p, tol=0.00006):  # cerca de 6 metros
    """Douglas-Peucker, mantendo as pontas de cada trecho."""
    if len(p) < 3:
        return p
    (ax, ay), (bx, by) = p[0], p[-1]
    dx, dy = bx - ax, by - ay
    n = math.hypot(dx, dy)
    def dist(q):
        if n == 0:
            return math.hypot(q[0] - ax, q[1] - ay)
        return abs(dy * (q[0] - ax) - dx * (q[1] - ay)) / n
    i = max(range(1, len(p) - 1), key=lambda k: dist(p[k]))
    if dist(p[i]) <= tol:
        return [p[0], p[-1]]
    return simplificar(p[:i + 1], tol)[:-1] + simplificar(p[i:], tol)


def ponto(lat, lon):
    return {'lat': round(lat, 5), 'lon': round(lon, 5)}


sys.setrecursionlimit(20000)
saida = []
for e in baixar()['elements']:
    membros = []
    for m in e['members']:
        if m['type'] == 'way' and m.get('geometry'):
            linha = simplificar([(g['lat'], g['lon']) for g in m['geometry']])
            membros.append({'type': 'way', 'geometry': [ponto(*q) for q in linha]})
        elif m['type'] == 'node' and m.get('role') in ('label', 'admin_centre') and 'lat' in m:
            membros.append({'type': 'node', **ponto(m['lat'], m['lon'])})
    saida.append({'type': 'relation', 'id': e['id'], 'bounds': e['bounds'],
                  'tags': {'name': e['tags']['name']}, 'members': membros})
json.dump({'area': [SUL, OESTE, NORTE, LESTE], 'elements': saida},
          sys.stdout, ensure_ascii=False, separators=(',', ':'))
