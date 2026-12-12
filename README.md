# INF1771 – Trabalho 2 – Agente Lógico (Pitfall)

Agente lógico autônomo em SWI-Prolog + Python. Ele explora um labirinto 12x12 sem conhecer o mapa: constrói uma base de conhecimento a partir das percepções, infere quais casas são seguras ou perigosas e decide suas ações para coletar ouro, preservar energia e maximizar a pontuação.

Mapa Fácil
![Mapa Fácil](mapa-facil.png)

Mapa Médio
![Mapa Médio](mapa-medio.png)

Mapa Difícil
![Mapa Difícil](mapa-dificil.png)

## Arquivos

| Arquivo | O que faz |
|---|---|
| `base_conhecimento.pl` | Base de conhecimento: percepções, memória de visitas e inferência (seguro, confirmado, suspeito, probabilidade) |
| `test.pl` | Testes plunit da base de conhecimento |
| `agente.pl` | Ciclo perceber → decidir → lembrar: estratégia, planejamento de caminho, risco e energia |
| `main.pl` | Ambiente do jogo (ações, pontuação, energia, sensores); carrega o mapa e o agente |
| `gmap.py` | Interface gráfica (pygame + pyswip) |
| `simulacao.pl` | Roda uma partida sem interface, com o mesmo ciclo do `gmap.py` |
| `roda_testes.py` | Bateria de testes nos 3 mapas; gera `resultados_testes.csv` e `resultados_testes.md` |
| `mapa_facil.pl`, `mapa_medio.pl`, `mapa_dificil.pl` | Mapas de teste (`mapa.pl` é o padrão, igual ao médio) |

## Como executar

Requisitos: SWI-Prolog (com `swipl` no PATH) e `pip install pyswip pygame`.
Rode os comandos sempre de dentro da pasta do projeto.

```
python gmap.py                    # mapa.pl (padrão)
python gmap.py mapa_facil.pl
python gmap.py mapa_medio.pl
python gmap.py mapa_dificil.pl
```

O agente joga sozinho, com uma ação a cada 0,5 s (`auto_play_tempo` no `gmap.py`). O console mostra cada decisão e o motivo dela, por exemplo:
`[agente] #12 (3,5,leste) E=100 P=-11 -> pegar (pegar_ouro)`.
No fim da partida, o console mostra o relatório: pontuação, ouro, sobrevivência, ações, casas visitadas e teletransportes.

| Tecla | Ação |
|---|---|
| `P` | pausa ou continua o agente |
| `A` | executa um passo do agente (com o agente pausado) |
| `M` | alterna entre o mapa real (só depuração) e o conhecimento do agente |
| setas / espaço | controle manual. Use só com o agente pausado, porque mexer à mão confunde a memória do agente. |

Na tela do conhecimento, os perigos coloridos estão **confirmados** e os cinzas são **suspeitos**. O chão claro marca as casas visitadas.

### Testes

```
swipl test.pl                 # depois digite: run_tests.
python roda_testes.py         # 3 mapas x 5 sementes -> resultados_testes.csv / .md
swipl -q -g "nb_setval(arquivo_mapa,'mapa_dificil.pl'), consult('main.pl'), consult('simulacao.pl'), partida(1), halt."
```

`partida(Semente)` mostra o log completo, o mapa de conhecimento e o relatório.

## Base de conhecimento (`base_conhecimento.pl`)

### Representação
- `visitada(Pos)`: casas visitadas.
- `percepcao(Pos, Tipo)`: o que foi percebido em cada casa visitada (`brisa`, `passos`, `palmas`, `brilho`, `reflexo`).
- `livre_fato(Pos, Perigo)` e `confirmado_fato(Pos, Perigo)`: fatos observados diretamente.
- `ouro_coletado(Pos)` e `item_coletado(Pos)`: coletas feitas.
- Perigos e seus sensores: `poco` → `brisa`, `inimigo` → `passos`, `teleporte` → `palmas`.

### Atualização
- `registra_chegada(Pos, Perc)`: chegou a uma casa sem incidentes. A casa fica livre de todos os perigos.
- `registra_dano(Pos, Perc)`: sofreu dano. Confirma um inimigo na casa.
- `registra_teletransporte(Origem, Destino, Perc)`: confirma um teletransportador na origem.
- `registra_coleta(Pos, ouro|item)` e `registra_morte(Pos, Causa)`.

### Inferência
- **Livre**: uma casa está livre de um perigo se alguma vizinha visitada **não** percebeu o sensor correspondente.
- **Confirmado**: se uma casa visitada percebeu o sensor e só resta **uma** vizinha candidata, o perigo está nela.
- **Exclusividade**: cada casa tem no máximo um perigo. Um perigo confirmado elimina os outros naquela casa, o que permite novas deduções.
- `seguro(P)`: casa sem poço, sem inimigo e sem teletransportador.
- `estado_celula/2`: classifica cada casa (visitada, segura, perigo, suspeita ou desconhecida).
- `prob_perigo/3`: estimativa de probabilidade (1/N candidatas, ou a priori).
- `por_que_livre/3` e `por_que_confirmado/3` explicam cada conclusão.

## Agente (`agente.pl`)

### Ciclo de cada chamada de `executa_acao(A)`
1. **Perceber**: lê os sensores e o resultado da ação anterior, e atualiza a base de conhecimento.
2. **Decidir**: escolhe a ação pela política de prioridades.
3. **Lembrar**: guarda a ação e o resultado esperado, para interpretar o que aconteceu na próxima chamada.

### Separação entre ambiente e agente
O único ponto que toca o mapa real é `ag_sensores/1`. Ele simula os sensores reaproveitando `observacoes/1` e `observacao_loc/2` do `main.pl`.
Todas as decisões usam apenas:
- a base de conhecimento;
- o estado do próprio agente (posição, direção, energia e pontuação);
- a memória do agente.

Dano e teletransporte são **deduzidos** comparando o resultado da ação com o esperado:

| Observação depois de `andar` | Conclusão registrada |
|---|---|
| chegou na casa esperada, energia igual | `registra_chegada` (casa livre de tudo) |
| chegou na casa esperada, energia caiu | `registra_dano` (inimigo confirmado) e guarda o dano sofrido |
| apareceu em outra posição | `registra_teletransporte(CasaEsperada, Destino, Perc)` |
| morreu, pontuação caiu 1000 | `registra_morte(Casa, poco)` |
| brilho ou reflexo sumiu depois de `pegar` | `registra_coleta(Casa, ouro/item)` |

### Política de decisão (`ag_decide/2`, em ordem de prioridade)
1. **Ouro aqui** → `pegar` (+500).
2. **Item aqui e energia ≤ 50** → `pegar`. Abaixo de 50, a cura de 50 não passa do máximo de 100 e nada se perde.
3. **3 ouros coletados** → encerra. A volta para [1,1] é opcional (`retorna_origem`).
4. **Energia ≤ 50 e item conhecido** → vai até o item por caminho seguro.
5. **Explorar o seguro**: vai à casa *comprovadamente segura* ainda não visitada mais próxima.
6. Quando não há mais nada seguro:
   - com energia ≤ 80, recupera energia num item conhecido antes de arriscar;
   - atravessa um **inimigo já conhecido** se a energia for maior que o dano máximo dele. Isso serve para chegar a uma região segura isolada.
7. **Risco calculado** (só se ainda falta ouro). Para cada casa da fronteira, o agente estima P(poço), P(inimigo) e P(teleporte) e aceita a casa se:
   - P(poço) ≤ `risco_max_poco` (0,15);
   - houver chance de inimigo ou teleporte, só com energia > 80. Como o dano máximo é 80, o agente sobrevive com certeza.

   Ele escolhe a casa de menor custo esperado (`1000·Pp + 60·Pt + 40·Pi`) e, em caso de empate, a mais próxima.
8. **Teletransporte voluntário** (no máximo 2) para tentar outra região.
9. Se nada vale o risco, **encerra** (`fim`) e preserva a pontuação.

### Planejamento de caminho
É uma busca em largura no espaço (X, Y, direção). `andar` e `virar` custam 1 ponto cada, então o plano encontrado é o de **menos ações**, ou seja, o de menor custo na pontuação.
O caminho só atravessa casas provadas seguras (`seguro/1`). A casa de destino pode ser arriscada quando é uma escolha de risco.
Em casas de inimigo o plano **nunca vira**, porque cada ação dentro da casa causa dano de novo. O agente atravessa em linha reta.

### Avaliação de risco
`ag_prob/3` refina o `prob_perigo/3`. Se a brisa (ou os passos/palmas) de uma vizinha já é **explicada** por um perigo confirmado em outra casa, ela não aumenta o risco desta casa, que fica só com a probabilidade a priori (8/144 para poço).
Sem esse refinamento, no mapa médio o agente ficava preso perto da origem: todas as saídas tinham risco 1/3 ou 1/2.

### Gerenciamento de energia
- O agente só entra numa casa com chance de inimigo quando tem energia > 80.
- Ele guarda o dano sofrido em cada inimigo. Um dano abaixo de 50 só pode vir de um inimigo pequeno (`d`, dano máximo de 50); caso contrário, ele assume um grande (dano máximo de 80). Isso permite atravessar um `d` conhecido com 51 de energia.
- Itens de recuperação são coletados só quando são úteis: energia ≤ 50, ou energia ≤ 80 antes de arriscar.

### Parâmetros (`agente.pl`)

```prolog
ag_param(energia_pegar_item, 50).
ag_param(energia_minima_risco, 80).
ag_param(max_teletransportes, 2).
ag_param(risco_max_poco, 0.15).   % 0.0 = nunca arrisca morte
ag_param(retorna_origem, nao).    % sim = volta para [1,1] antes de encerrar
ag_param(verbose, sim).
```
Para mudar um parâmetro em tempo de execução: `parametro(risco_max_poco, 0.0)`.

## Alterações no projeto-base
- `main.pl`: o `executa_acao/1` aleatório foi comentado e entrou `:- consult('agente.pl')`. O `consult('mapa.pl')` passou a aceitar `nb_setval(arquivo_mapa, ...)`, e o padrão continua `mapa.pl`.
- `gmap.py`:
  - o mapa é escolhido pela linha de comando;
  - a tela desenha o conhecimento inferido;
  - o relatório final aparece no console, e as teclas `P` e `A` foram adicionadas;
  - o `verifica_player` agora roda mesmo quando o `atualiza_obs` antigo falha. No código original, essa falha fazia dano, poço e teletransporte deixarem de ser aplicados.

## Resultados
Veja `resultados_testes.md` (regerado com `python roda_testes.py`).

## Limitações
- **Mapas fechados**: se todas as saídas têm risco de poço alto (por exemplo, brisa com 2 ou 3 candidatas), o agente prefere parar a arriscar -1000. Pode terminar sem todo o ouro.
- A probabilidade é uma estimativa local (1/N candidatas ou a priori), não a inferência probabilística completa sobre todas as configurações.
- Depois de pegar o último ouro alcançável, o agente ainda gasta ações explorando casas seguras sem saber que não há mais ouro ali.
- O teletransporte é aleatório. Mesmo com energia > 80, ele pode cair num poço (~5%).
- Ao virar dentro da casa de um inimigo (por exemplo, quando chega nela por teletransporte), o agente leva dano de novo. O código-base aplica `verifica_player` a cada ação.
