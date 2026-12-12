%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% simulacao.pl - executa uma partida sem interface grafica.
%% Reproduz exatamente o ciclo do gmap.py:
%%     decisao (executa_acao) -> executa a acao -> atualiza_obs, verifica_player
%%
%% Uso (um processo por partida, para trocar de mapa):
%%   swipl -q -g "nb_setval(arquivo_mapa,'mapa_facil.pl'), consult('main.pl'), \
%%                consult('simulacao.pl'), partida(42), halt."
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

% partida(+Semente): roda com log e imprime o relatorio
partida(Semente) :-
    set_random(seed(Semente)),
    ambiente_atualiza,
    laco(0),
    mostra_conhecimento,
    mostra_relatorio.

% partida_csv(+Semente): sem log; imprime uma linha CSV
partida_csv(Semente) :-
    parametro(verbose, nao),
    set_random(seed(Semente)),
    ambiente_atualiza,
    laco(0),
    relatorio_agente(P, E, O, I, V, A, M, NV, T),
    format("RESULT;~w;~w;~w;~w;~w;~w;~w;~w;~w~n", [P, O, V, A, E, I, NV, T, M]).

laco(N) :-
    (   posicao(_, _, morto) -> true
    ;   N >= 3000 -> true
    ;   executa_acao(A),
        (   A == fim -> true
        ;   ( call(A) -> true ; true ),
            ambiente_atualiza,
            N1 is N + 1,
            laco(N1)
        )
    ).

% atualiza_obs (memoria do codigo-base) pode falhar em alguns casos; o
% verifica_player (dano, poco, teletransporte) precisa rodar mesmo assim.
ambiente_atualiza :-
    ( catch(atualiza_obs, _, fail) -> true ; true ),
    verifica_player.
