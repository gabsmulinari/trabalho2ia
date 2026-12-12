"""
Bateria de testes do agente (sem interface grafica).

Roda o agente em cada mapa com varias sementes aleatorias (o dano dos
inimigos e o destino dos teletransportes sao sorteados) e grava:
  - resultados_testes.csv
  - resultados_testes.md  (tabela pronta para o relatorio / video)

Uso:  python roda_testes.py            (3 mapas x 5 sementes)
      python roda_testes.py 10         (3 mapas x 10 sementes)
Requer o executavel 'swipl' no PATH (SWI-Prolog).
"""
import subprocess, sys, os, csv

MAPAS = ['mapa_facil.pl', 'mapa_medio.pl', 'mapa_dificil.pl']
N_SEMENTES = int(sys.argv[1]) if len(sys.argv) > 1 else 5
PASTA = os.path.dirname(os.path.abspath(__file__))
CAMPOS = ['mapa', 'semente', 'pontuacao', 'ouro', 'sobreviveu', 'acoes',
          'energia', 'itens', 'casas_visitadas', 'teletransportes', 'encerramento']


def roda(mapa, semente):
    objetivo = ("nb_setval(arquivo_mapa,'%s'), consult('main.pl'), "
                "consult('simulacao.pl'), partida_csv(%d), halt." % (mapa, semente))
    r = subprocess.run(['swipl', '-q', '-g', objetivo], cwd=PASTA,
                       capture_output=True, text=True, timeout=600)
    for linha in r.stdout.splitlines():
        if linha.startswith('RESULT;'):
            v = linha.split(';')[1:]
            return dict(zip(CAMPOS, [mapa, semente] + v))
    raise RuntimeError('sem resultado para %s/%d:\n%s\n%s' % (mapa, semente, r.stdout, r.stderr))


def main():
    linhas = []
    for mapa in MAPAS:
        for s in range(1, N_SEMENTES + 1):
            res = roda(mapa, s)
            print(res)
            linhas.append(res)

    with open(os.path.join(PASTA, 'resultados_testes.csv'), 'w', newline='') as f:
        w = csv.DictWriter(f, fieldnames=CAMPOS)
        w.writeheader()
        w.writerows(linhas)

    with open(os.path.join(PASTA, 'resultados_testes.md'), 'w') as f:
        f.write('| ' + ' | '.join(CAMPOS) + ' |\n')
        f.write('|' + '---|' * len(CAMPOS) + '\n')
        for l in linhas:
            f.write('| ' + ' | '.join(str(l[c]) for c in CAMPOS) + ' |\n')
        f.write('\n**Medias por mapa**\n\n| mapa | pontuacao media | ouro medio | sobrevivencia | acoes medias |\n|---|---|---|---|---|\n')
        for mapa in MAPAS:
            ls = [l for l in linhas if l['mapa'] == mapa]
            n = len(ls)
            f.write('| %s | %.1f | %.2f | %d/%d | %.1f |\n' % (
                mapa,
                sum(int(l['pontuacao']) for l in ls) / n,
                sum(int(l['ouro']) for l in ls) / n,
                sum(1 for l in ls if l['sobreviveu'] == 'sim'), n,
                sum(int(l['acoes']) for l in ls) / n))
    print('\nResultados gravados em resultados_testes.csv e resultados_testes.md')


if __name__ == '__main__':
    main()
