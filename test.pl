:- use_module(library(plunit)).
:- consult('base_conhecimento.pl').

:- begin_tests(geometria).

test(vizinhos_do_canto, [set(Q == [[1,2],[2,1]])]) :-
    vizinha([1,1], Q).
test(vizinhos_do_centro, [set(Q == [[5,6],[6,5],[6,7],[7,6]])]) :-
    vizinha([6,6], Q).
test(vizinhos_canto_oposto, [set(Q == [[11,12],[12,11]])]) :-
    vizinha([12,12], Q).
test(fora_do_mapa, [fail]) :- posicao_valida([0,3]).
test(fora_do_mapa2, [fail]) :- posicao_valida([13,1]).
test(cento_e_quarenta_e_quatro_posicoes, [true(N == 144)]) :- aggregate_all(count, posicao(_), N).

:- end_tests(geometria).

:- begin_tests(percepcao).

test(registra_visitada_e_percepcao, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [brisa, passos]),
    visitada([1,1]),
    percepcao([1,1], brisa),
    percepcao([1,1], passos),
    \+ percepcao([1,1], palmas).

test(ignora_atomos_desconhecidos, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [nada, brisa, xyz]),
    findall(S, percepcao([1,1], S), L),
    L == [brisa].

test(idempotente, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [brisa]),
    registra_chegada([1,1], [brisa]),
    aggregate_all(count, visitada([1,1]), 1),
    aggregate_all(count, percepcao([1,1], brisa), 1),
    aggregate_all(count, livre_fato([1,1], poco), 1).

test(posicao_invalida, [setup(inicializa_kb), fail]) :-
    registra_chegada([0,5], []).

test(inicializa_limpa, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [brisa]),
    inicializa_kb,
    \+ visitada(_), \+ percepcao(_,_), \+ livre_fato(_,_).

:- end_tests(percepcao).

:- begin_tests(inferencia_poco).

% Slide "Mundo de Wumpus" - passo 1: nada em [1,1] => [1,2] e [2,1] seguros
test(passo1_vizinhos_seguros, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    seguro([1,2]), seguro([2,1]),
    \+ seguro([3,1]),
    posicoes_seguras_nao_visitadas(L),
    L == [[1,2],[2,1]].

% passo 2: brisa em [2,1] => poco em [2,2] ou [3,1] (e nao em [1,1]/[1,2])
test(passo2_brisa_gera_suspeitas, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa]),
    suspeita_de([3,1], poco),
    suspeita_de([2,2], poco),
    \+ seguro([3,1]), \+ seguro([2,2]),
    \+ confirmado([3,1], poco),
    \+ confirmado([2,2], poco),
    seguro([1,2]),
    estado_celula([3,1], suspeita).

% passo 3: [1,2] visitada sem brisa => [2,2] sem poco => poco CONFIRMADO em [3,1]
test(passo3_eliminacao, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa]),
    registra_chegada([1,2], []),
    livre_de([2,2], poco),
    confirmado([3,1], poco),
    estado_celula([3,1], perigo_poco),
    seguro([2,2]),
    por_que_confirmado([3,1], poco, unica_candidata([2,1], brisa)).

test(eliminacao_reduz_possibilidades, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa]),
    posicoes_suspeitas(poco, L1),
    registra_chegada([1,2], []),
    posicoes_suspeitas(poco, L2),
    length(L1, N1), length(L2, N2),
    N2 < N1.

test(canto_brisa_duas_candidatas, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [brisa]),
    \+ seguro([1,2]), \+ seguro([2,1]),
    \+ confirmado([1,2], poco), \+ confirmado([2,1], poco),
    posicoes_suspeitas(poco, L),
    L == [[1,2],[2,1]].

test(parede_conta_como_descarte, [setup(inicializa_kb), nondet]) :-
    % brisa em [1,1]; [1,2] sem brisa libera [2,1]? NAO: so descarta vizinhas de [1,2]
    registra_chegada([1,1], [brisa]),
    registra_chegada([1,2], []),     % ([1,2] viva => nao e poco)
    confirmado([2,1], poco).         % unica candidata restante

test(sala_visitada_nunca_e_poco, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [brisa]),
    registra_chegada([2,1], [brisa]),
    \+ confirmado([2,1], poco),
    livre_de([2,1], poco).

:- end_tests(inferencia_poco).

:- begin_tests(inferencia_inimigo_teleporte).

test(passos_nao_gera_suspeita_de_poco, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [passos]),
    livre_de([1,2], poco), livre_de([2,1], poco),
    \+ livre_de([1,2], inimigo),
    seguro_sem_morte([1,2]),
    \+ seguro([1,2]).

test(inimigo_confirmado_por_eliminacao, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [passos]),
    registra_chegada([1,2], []),
    confirmado([3,1], inimigo),
    estado_celula([3,1], perigo_inimigo).

test(palmas_teleporte_por_eliminacao, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [palmas]),
    registra_chegada([1,2], []),
    confirmado([3,1], teleporte),
    estado_celula([3,1], perigo_teleporte).

test(sensores_independentes, [setup(inicializa_kb), nondet]) :-
    % brisa em [2,1] nao diz nada sobre inimigos nem teleporte nas vizinhas
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa]),
    livre_de([3,1], inimigo),
    livre_de([3,1], teleporte),
    livre_de([2,2], inimigo).

test(dano_confirma_inimigo, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [passos]),
    registra_dano([2,1], [passos]),
    confirmado([2,1], inimigo),
    visitada([2,1]),
    \+ seguro([2,1]),
    livre_de([2,1], teleporte),
    livre_de([2,1], poco).

test(teletransporte_origem_e_destino, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [palmas]),
    registra_teletransporte([2,1], [7,7], [brisa]),
    confirmado([2,1], teleporte),
    visitada([7,7]),
    percepcao([7,7], brisa),
    livre_de([7,7], poco),
    \+ seguro([2,1]),
    \+ visitada([2,1]).

test(morte_no_poco_registrada, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [brisa]),
    registra_morte([2,1], poco),
    confirmado([2,1], poco),
    morte_registrada([2,1], poco).

:- end_tests(inferencia_inimigo_teleporte).

:- begin_tests(exclusividade).

% [2,1] sente brisa e passos; [1,2] sente so brisa. Inimigo fica unico em [3,1].
% Com exclusividade (sala tem 1 perigo so), o poco so pode estar em [2,2].
test(inimigo_deduzido_exclui_poco, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa, passos]),
    registra_chegada([1,2], [brisa]),
    confirmado([3,1], inimigo),
    confirmado([2,2], poco),
    por_que_confirmado([2,2], poco, unica_candidata_por_exclusividade(_, brisa)).

test(sem_exclusividade_nao_deduz_poco, [setup(inicializa_kb), nondet, cleanup(configura_exclusividade(on))]) :-
    configura_exclusividade(off),
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa, passos]),
    registra_chegada([1,2], [brisa]),
    confirmado([3,1], inimigo),
    \+ confirmado([2,2], poco).

test(fato_inimigo_exclui_poco, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], [passos]),
    registra_dano([2,1], []),
    livre_de([2,1], poco).

:- end_tests(exclusividade).

:- begin_tests(ouro_e_itens).

test(brilho_gera_ouro, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([1,2], [brilho]),
    ha_ouro([1,2]),
    posicoes_ouro_conhecidas(L), L == [[1,2]].

test(coleta_remove_ouro, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,2], [brilho]),
    registra_coleta([1,2], ouro),
    \+ ha_ouro([1,2]),
    quantidade_ouro_coletado(1).

test(reflexo_gera_item, [setup(inicializa_kb), nondet]) :-
    registra_chegada([3,3], [reflexo]),
    ha_item([3,3]),
    registra_coleta([3,3], item),
    \+ ha_item([3,3]),
    quantidade_itens_coletados(1).

test(revisita_depois_de_coletar, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,2], [brilho]),
    registra_coleta([1,2], ouro),
    registra_chegada([1,2], []),
    \+ ha_ouro([1,2]).

test(revisita_com_brilho_apos_coleta_nao_reativa, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,2], [brilho]),
    registra_coleta([1,2], ouro),
    registra_chegada([1,2], [brilho]),
    \+ ha_ouro([1,2]).

:- end_tests(ouro_e_itens).

:- begin_tests(consultas).

test(estado_mapa_tem_144, [setup(inicializa_kb), nondet]) :-
    estado_mapa(L), length(L, 144).

test(mapa_vazio_tudo_desconhecido, [setup(inicializa_kb), nondet]) :-
    posicoes_desconhecidas(L), length(L, 144).

test(estados_apos_passos, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    estado_celula([1,1], visitada),
    estado_celula([1,2], segura),
    estado_celula([5,5], desconhecida).

test(prob_perigo_ordenada, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa]),
    prob_perigo([1,2], poco, P0),
    prob_perigo([3,1], poco, P1),
    prob_perigo([9,9], poco, P2),
    P0 =:= 0.0, P1 > P2.

test(mostra_conhecimento_roda, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    with_output_to(string(S), mostra_conhecimento),
    sub_string(S, _, _, _, "V").

:- end_tests(consultas).

:- begin_tests(formato_python).
test(perigosas_em_lista, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    registra_chegada([2,1], [brisa]),
    registra_chegada([1,2], []),
    posicoes_perigosas(L),
    L == [[3,1,poco]].
test(estado_mapa_em_listas, [setup(inicializa_kb), nondet]) :-
    registra_chegada([1,1], []),
    estado_mapa(L), memberchk([1,1,visitada], L), memberchk([1,2,segura], L).
:- end_tests(formato_python).