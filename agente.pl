%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% agente.pl  -  estrategia, planejamento e decisao do agente
%%
%% Este arquivo substitui o executa_acao/1 aleatorio do projeto-base.
%% Usa os predicados da base de conhecimento (base_conhecimento.pl):
%%   registra_chegada/2, registra_dano/2, registra_teletransporte/3,
%%   registra_coleta/2, registra_morte/2, seguro/1, livre_ext/2,
%%   confirmado/2, confirmado_fato/2, prob_perigo/3, ha_ouro/1, ha_item/1,
%%   visitada/1, vizinha/2, posicao_valida/1, quantidade_ouro_coletado/1 ...
%%
%% Ciclo executado a cada chamada de executa_acao(A):
%%   1. PERCEBER : le os sensores e o resultado da ultima acao
%%                 (dano, teletransporte, coleta) e atualiza a KB.
%%   2. DECIDIR  : escolhe a acao pela politica de prioridades abaixo.
%%   3. LEMBRAR  : guarda a acao escolhida e o resultado esperado, para
%%                 interpretar o que aconteceu na proxima chamada.
%%
%% Separacao ambiente x agente:
%%   - O UNICO ponto que olha o mapa real (tile/3) e ag_sensores/1, que
%%     simula os sensores (brisa, passos, palmas, brilho, reflexo) da mesma
%%     forma que o codigo-base. As decisoes usam apenas a base de conhecimento,
%%     a energia/pontuacao/posicao do proprio agente e sua memoria.
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%

:- consult('base_conhecimento.pl').

:- dynamic ag_inicializado/0.
:- dynamic ag_ultima/5.          % ag_ultima(Acao, PosAntes, EnergiaAntes, PontosAntes, PosEsperada)
:- dynamic ag_n_acoes/1.
:- dynamic ag_teletransportes/1.
:- dynamic ag_encerrado/1.       % ag_encerrado(Motivo)
:- dynamic ag_motivo/1.          % motivo da ultima decisao (exibicao / log)
:- dynamic ag_param/2.
:- dynamic ag_ja_avisou_fim/0.
:- dynamic ag_dano_inimigo/2.    % ag_dano_inimigo(Pos, MaiorDanoObservado)
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Parametros da estrategia (ajustaveis)
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
ag_param(total_ouro, 3).                % ouros existentes no mapa (enunciado)
ag_param(energia_pegar_item, 50).       % pega item de recuperacao se energia =< 50 (nao desperdica cura)
ag_param(energia_minima_risco, 80).     % so arrisca inimigo se energia > 80 (dano maximo = 80)
ag_param(max_teletransportes, 2).       % teletransportes aceitos como risco quando nao ha nada seguro
ag_param(risco_max_poco, 0.15).         % probabilidade maxima de poco aceita (0 = nunca arrisca morte)
ag_param(retorna_origem, nao).          % sim = volta para [1,1] antes de encerrar
ag_param(max_acoes, 1500).              % trava de seguranca
ag_param(verbose, sim).                 % imprime cada decisao no console

parametro(Nome, Valor) :-               % altera um parametro: parametro(verbose, nao)
    retractall(ag_param(Nome, _)), assertz(ag_param(Nome, Valor)).

reinicia_agente :-
    retractall(ag_inicializado),
    retractall(ag_ultima(_,_,_,_,_)),
    retractall(ag_n_acoes(_)),
    retractall(ag_teletransportes(_)),
    retractall(ag_encerrado(_)),
    retractall(ag_motivo(_)),
    retractall(ag_ja_avisou_fim),
    retractall(ag_dano_inimigo(_,_)),
    assertz(ag_n_acoes(0)),
    assertz(ag_teletransportes(0)),
    inicializa_kb.

:- reinicia_agente.

% acao "nao fazer nada" usada quando o agente decide encerrar a partida
fim.

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Ponto de entrada chamado pelo Python
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
executa_acao(Acao) :-
    catch(ag_ciclo(Acao), Erro,
          ( print_message(error, Erro), Acao = fim )), !.
executa_acao(fim).

ag_ciclo(Acao) :-
    ag_percebe,
    ag_decide(Acao, Motivo),
    ag_lembra(Acao, Motivo).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% 1. SENSORES (interface com o ambiente)
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Reaproveita observacoes/1 e observacao_loc/2 do main.pl (codigo-base).
ag_sensores(Perc) :-
    posicao(X, Y, _),
    observacoes(Adj),
    ( tile(X, Y, Z) -> true ; Z = '' ),
    findall(S, observacao_loc(S, [Z]), Loc),
    append(Adj, Loc, L0),
    sort(L0, Perc).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% 2. PERCEPCAO: interpreta o resultado da ultima acao e atualiza a KB
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
ag_percebe :-
    posicao(X, Y, Dir), Aqui = [X, Y],
    energia(E), pontuacao(Pts),
    ag_sensores(Perc),
    (   \+ ag_inicializado
    ->  assertz(ag_inicializado),
        ag_registra_local(Aqui, Perc, false)
    ;   ag_ultima(Acao, _Antes, EAntes, PtsAntes, Esperada)
    ->  ag_processa(Acao, Esperada, Aqui, Dir, Perc, EAntes, E, PtsAntes, Pts)
    ;   ag_registra_local(Aqui, Perc, false)
    ),
    retractall(ag_ultima(_,_,_,_,_)).

% Morreu: registra a causa (poco tira 1000 pontos; inimigo so tira energia)
ag_processa(Acao, Esperada, Aqui, morto, _Perc, _EA, _E, PA, P) :- !,
    (   Acao == andar, Aqui \== Esperada
    ->  marca_perigo(Esperada, teleporte), ag_conta_teletransporte
    ;   true ),
    (   P =< PA - 1000 -> Causa = poco ; Causa = inimigo ),
    registra_morte(Aqui, Causa).
% Andou mas nao chegou onde esperava: a casa esperada e um teletransportador
ag_processa(andar, Esperada, Aqui, _Dir, Perc, EA, E, _, _) :-
    Aqui \== Esperada, !,
    registra_teletransporte(Esperada, Aqui, Perc),
    ag_conta_teletransporte,
    ag_houve_dano(EA, E, Dano),
    ag_registra_local(Aqui, Perc, Dano).
% Caso normal (andou, virou, pegou ou ficou parado)
ag_processa(_Acao, _Esperada, Aqui, _Dir, Perc, EA, E, _, _) :-
    ag_atualiza_coletas(Aqui, Perc),
    ag_houve_dano(EA, E, Dano),
    ag_registra_local(Aqui, Perc, Dano).

ag_houve_dano(EAntes, E, dano(D)) :- E < EAntes, !, D is EAntes - E.
ag_houve_dano(_, _, false).

% Guarda o maior dano sofrido em cada casa de inimigo:
%   dano < 50  => so pode ser inimigo pequeno (d: 25..50)
%   dano >= 50 => pode ser inimigo grande  (D: 50..80)
ag_memoriza_dano(P, D) :-
    (   ag_dano_inimigo(P, D0) -> true ; D0 = 0 ),
    D1 is max(D0, D),
    retractall(ag_dano_inimigo(P, _)),
    assertz(ag_dano_inimigo(P, D1)).

% Dano maximo que um inimigo conhecido pode causar
ag_dano_maximo(P, 50) :- ag_dano_inimigo(P, D), D < 50, !.
ag_dano_maximo(_, 80).

% Sala com inimigo (dano agora ou ja confirmado) x sala normal
ag_registra_local(P, Perc, Dano) :-
    (   Dano = dano(D) -> ag_memoriza_dano(P, D) ; true ),
    (   ( Dano = dano(_) ; confirmado_fato(P, inimigo) )
    ->  registra_dano(P, Perc)
    ;   registra_chegada(P, Perc)
    ).

% O brilho/reflexo sumiu depois de "pegar": item recolhido
ag_atualiza_coletas(P, Perc) :-
    (   ha_ouro(P), \+ memberchk(brilho, Perc)  -> registra_coleta(P, ouro) ; true ),
    (   ha_item(P), \+ memberchk(reflexo, Perc) -> registra_coleta(P, item) ; true ).

ag_conta_teletransporte :-
    retract(ag_teletransportes(N)), N1 is N + 1, assertz(ag_teletransportes(N1)).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% 3. DECISAO: politica por prioridades
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
ag_aqui([X, Y]) :- posicao(X, Y, _).

ag_ouro_restante(N) :-
    quantidade_ouro_coletado(C), ag_param(total_ouro, T), N is T - C.

% (0) partida ja encerrada / morto / limite de acoes
ag_decide(fim, M) :- ag_encerrado(M), !.
ag_decide(fim, morto) :- posicao(_, _, morto), !.
ag_decide(fim, limite_de_acoes) :-
    ag_n_acoes(N), ag_param(max_acoes, Max), N >= Max, !.

% (1) ouro na posicao atual: pegar (+500)
ag_decide(pegar, pegar_ouro) :- ag_aqui(P), ha_ouro(P), !.

% (2) item de recuperacao aqui e energia baixa: pegar (+50 energia)
ag_decide(pegar, pegar_item) :-
    ag_aqui(P), ha_item(P),
    energia(E), ag_param(energia_pegar_item, L), E =< L, !.

% (3) todo o ouro coletado: encerrar (voltando a origem se configurado)
ag_decide(A, M) :- ag_ouro_restante(0), !, ag_finaliza(todo_ouro_coletado, A, M).

% (4) energia baixa e item conhecido: buscar o item por caminho seguro
ag_decide(A, buscar_item) :-
    energia(E), ag_param(energia_pegar_item, L), E =< L,
    posicoes_item_conhecidas(Itens),
    ag_caminho_para(Itens, A), !.

% (5) explorar a casa segura nao visitada mais proxima (em numero de acoes)
ag_decide(A, explorar_seguro) :-
    posicoes_seguras_nao_visitadas(Alvos),
    ag_caminho_para(Alvos, A), !.

% --- daqui para baixo nao existe mais nada 100% seguro para explorar ---

% (6) antes de arriscar, recuperar energia se houver item conhecido
ag_decide(pegar, pegar_item_antes_de_arriscar) :-
    energia(E), ag_param(energia_minima_risco, L), E =< L,
    ag_aqui(P), ha_item(P), !.
ag_decide(A, buscar_item_antes_de_arriscar) :-
    energia(E), ag_param(energia_minima_risco, L), E =< L,
    posicoes_item_conhecidas(Itens),
    (   ag_caminho_para(Itens, A) -> true
    ;   ag_caminho_via_inimigos(Itens, A) ), !.

% (6b) atravessar um inimigo JA CONHECIDO para alcancar casas seguras ainda
%      nao visitadas (ex.: regiao isolada por um inimigo). So se a energia
%      for maior que o dano maximo possivel daquele inimigo => nao morre.
ag_decide(A, atravessar_inimigo_conhecido) :-
    ag_ouro_restante(R), R > 0,
    posicoes_seguras_nao_visitadas(Alvos),
    ag_caminho_via_inimigos(Alvos, A), !.

% (7) risco calculado: so quando ainda falta ouro e nao ha nada seguro.
%     Para cada casa da fronteira estima P(poco), P(inimigo), P(teleporte)
%     (ag_prob/3) e aceita a casa se:
%       - P(poco) =< risco_max_poco          (morte = -1000)
%       - P(inimigo) > 0  => energia > 80    (sobrevive ao dano maximo)
%       - P(teleporte) > 0 => energia > 80 e ainda ha teletransportes "permitidos"
%     Custo esperado = 1000*P(poco) + 60*P(teleporte) + 40*P(inimigo);
%     escolhe o menor custo e, empatado, a casa mais proxima.
ag_decide(A, risco_calculado) :-
    ag_ouro_restante(R), R > 0,
    ag_candidatas_risco(Pares),
    ag_tenta_por_risco(Pares, A), !.

% (8) teletransporte voluntario: entrar num teletransportador conhecido para
%     tentar alcancar outra regiao do mapa (risco ~ pocos/144 de cair num poco)
ag_decide(A, teletransporte_voluntario) :-
    ag_ouro_restante(R), R > 0,
    energia(E), ag_param(energia_minima_risco, L), E > L,
    ag_param(max_teletransportes, MaxT), ag_teletransportes(NT), NT < MaxT,
    findall(C, ( posicao(C), confirmado(C, teleporte) ), Tels), Tels \== [],
    ag_caminho_para(Tels, A), !.

% (9) nada mais vale o risco: encerrar
ag_decide(A, M) :- ag_finaliza(sem_opcoes_seguras, A, M).

% Encerramento (opcionalmente voltando a [1,1])
ag_finaliza(_Motivo, A, Motivo2) :-
    ag_param(retorna_origem, sim),
    \+ ag_aqui([1,1]),
    ag_caminho_para([[1,1]], A0), !,
    A = A0, Motivo2 = voltar_para_origem.
ag_finaliza(Motivo, fim, Motivo).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% Avaliacao de risco das casas da fronteira
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
% Casa da fronteira: nao visitada, vizinha de uma casa transitavel (ou da atual)
ag_fronteira(C, Trans) :-
    posicao(C), \+ visitada(C),
    ag_aqui(Aqui),
    once(( vizinha(C, V), ( get_assoc(V, Trans, _) ; V == Aqui ) )).

ag_candidatas_risco(Pares) :-
    energia(E), ag_param(energia_minima_risco, L),
    ag_param(risco_max_poco, MaxP),
    ag_teletransportes(NT), ag_param(max_teletransportes, MaxT),
    ag_transitaveis(Trans),
    findall(Custo-C,
            ( ag_fronteira(C, Trans),
              \+ seguro(C),
              \+ ( perigo(H), confirmado(C, H) ),
              ag_prob(C, poco, Pp),      Pp =< MaxP,
              ag_prob(C, inimigo, Pi),   ( Pi =:= 0 -> true ; E > L ),
              ag_prob(C, teleporte, Pt), ( Pt =:= 0 -> true ; E > L, NT < MaxT ),
              Custo is 1000*Pp + 60*Pt + 40*Pi ),
            Pares).

% Estimativa de probabilidade usada no planejamento.
% Refina o prob_perigo/3 da base de conhecimento: se a percepcao de uma vizinha ja e
% EXPLICADA por um perigo confirmado em outra casa, ela nao aumenta o risco
% desta casa (fica so a probabilidade a priori).
ag_prob(C, H, 0.0) :- livre_ext(C, H), !.
ag_prob(C, H, 1.0) :- confirmado(C, H), !.
ag_prob(C, H, P) :-
    prior(H, Pr),
    findall(Q, ( sensor_de(H, S), vizinha(C, V), percepcao(V, S),
                 ag_contribuicao(V, C, H, Pr, Q) ), Qs),
    ( Qs == [] -> P = Pr ; max_list(Qs, P) ).

ag_contribuicao(V, C, H, Pr, Pr) :-
    vizinha(V, O), O \== C, confirmado(O, H), !.
ag_contribuicao(V, _, H, _, Q) :-
    n_candidatas(V, H, N), N > 0, Q is 1.0 / N.

% Tenta os niveis de risco do menor para o maior; dentro do nivel, o mais perto
ag_tenta_por_risco(Pares, Acao) :-
    keysort(Pares, Ord),
    ag_tenta_niveis(Ord, Acao).

ag_tenta_niveis([R-C|T], Acao) :-
    ag_mesmo_risco(R, T, Mesmo, Resto),
    (   ag_caminho_para([C|Mesmo], Acao) -> true
    ;   ag_caminho_via_inimigos([C|Mesmo], Acao) -> true
    ;   ag_tenta_niveis(Resto, Acao) ).

ag_mesmo_risco(R, [R2-C|T], [C|M], Resto) :-
    R2 =< R + 1.0e-9, !,
    ag_mesmo_risco(R, T, M, Resto).
ag_mesmo_risco(_, Resto, [], Resto).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% 4. PLANEJAMENTO DE CAMINHO
%%    Busca em largura no espaco (X, Y, Direcao): andar e virar custam 1,
%%    entao a BFS devolve o plano com MENOS acoes (= menor custo de pontos).
%%    So atravessa casas provadas seguras (seguro/1 da base de conhecimento); a casa
%%    alvo pode ser arriscada (quando o alvo e uma casa de risco escolhida).
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
ag_caminho_para(Alvos, Acao) :-
    ag_plano_para(Alvos, [Acao|_]).

ag_plano_para(Alvos, Plano) :-
    ag_transitaveis(Trans),
    ag_plano_para(Alvos, Trans, Plano).

% Variante que tambem atravessa casas de inimigo conhecidas, desde que a
% energia atual seja MAIOR que o dano maximo possivel de cada uma.
ag_caminho_via_inimigos(Alvos, Acao) :-
    energia(E),
    findall(P, seguro(P), Seg),
    posicoes_perigosas(Perigosas),
    findall([X,Y], ( member([X,Y,inimigo], Perigosas),
                     ag_dano_maximo([X,Y], M), E > M ), Ini),
    Ini \== [],
    append(Seg, Ini, L),
    ag_lista_assoc(L, Trans),
    ag_plano_para(Alvos, Trans, [Acao|_]).

ag_plano_para(Alvos, Trans, Plano) :-
    Alvos \== [],
    posicao(X, Y, D), D \== morto,
    ag_lista_assoc(Alvos, AAlvos),
    S0 = s(X, Y, D),
    empty_assoc(V00), put_assoc(S0, V00, true, V0),
    ag_bfs([S0-[]], V0, AAlvos, Trans, Rev),
    reverse(Rev, Plano).

ag_bfs(Fronteira, _, Alvos, _, Rev) :-
    member(s(X, Y, _)-Rev, Fronteira),
    Rev \== [],
    get_assoc([X, Y], Alvos, _), !.
ag_bfs(Fronteira, Vis, Alvos, Trans, Rev) :-
    Fronteira \== [],
    findall(S2-[A|R],
            ( member(S-R, Fronteira),
              \+ ag_e_alvo(S, Alvos, R),
              ag_sucessor(S, R, A, S2, Alvos, Trans) ),
            Cands),
    ag_filtra_novos(Cands, Vis, Vis2, Nova),
    ag_bfs(Nova, Vis2, Alvos, Trans, Rev).

ag_e_alvo(s(X, Y, _), Alvos, R) :- R \== [], get_assoc([X, Y], Alvos, _).

ag_sucessor(s(X, Y, D), _, andar, s(X2, Y2, D), Alvos, Trans) :-
    ag_frente(X, Y, D, X2, Y2),
    posicao_valida([X2, Y2]),
    ( get_assoc([X2, Y2], Trans, _) -> true ; get_assoc([X2, Y2], Alvos, _) ).
ag_sucessor(s(X, Y, D), R, virar_direita,  s(X, Y, D2), _, _) :-
    ag_pode_virar(X, Y, R), ag_gira_direita(D, D2).
ag_sucessor(s(X, Y, D), R, virar_esquerda, s(X, Y, D2), _, _) :-
    ag_pode_virar(X, Y, R), ag_gira_direita(D2, D).

% Cada acao feita DENTRO da casa de um inimigo causa dano de novo, entao o
% plano nunca vira dentro dela (atravessa em linha reta). Excecao: a casa
% inicial do plano (o agente ja esta la e precisa sair).
ag_pode_virar(_, _, []) :- !.
ag_pode_virar(X, Y, _) :- \+ confirmado_fato([X, Y], inimigo).

ag_filtra_novos([], V, V, []).
ag_filtra_novos([S-R|T], V0, V, Out) :-
    (   get_assoc(S, V0, _)
    ->  ag_filtra_novos(T, V0, V, Out)
    ;   put_assoc(S, V0, true, V1),
        Out = [S-R|O2],
        ag_filtra_novos(T, V1, V, O2)
    ).

ag_frente(X, Y, norte, X, Y2) :- Y2 is Y + 1.
ag_frente(X, Y, sul,   X, Y2) :- Y2 is Y - 1.
ag_frente(X, Y, leste, X2, Y) :- X2 is X + 1.
ag_frente(X, Y, oeste, X2, Y) :- X2 is X - 1.

ag_gira_direita(norte, leste).
ag_gira_direita(leste, sul).
ag_gira_direita(sul,   oeste).
ag_gira_direita(oeste, norte).

% Casas que o agente pode atravessar: comprovadamente sem poco, inimigo e teleporte
ag_transitaveis(T) :-
    findall(P, seguro(P), L),
    ag_lista_assoc(L, T).

ag_lista_assoc(L, A) :-
    empty_assoc(E),
    foldl(ag_put_true, L, E, A).
ag_put_true(K, A0, A) :- put_assoc(K, A0, true, A).

%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% 5. MEMORIA DA ACAO ESCOLHIDA
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
ag_lembra(Acao, Motivo) :-
    posicao(X, Y, D), energia(E), pontuacao(P),
    (   Acao == andar, ag_frente(X, Y, D, X2, Y2)
    ->  Esperada = [X2, Y2]
    ;   Esperada = [X, Y] ),
    assertz(ag_ultima(Acao, [X, Y], E, P, Esperada)),
    retractall(ag_motivo(_)), assertz(ag_motivo(Motivo)),
    (   Acao == fim
    ->  ( ag_encerrado(_) -> true ; assertz(ag_encerrado(Motivo)) )
    ;   retract(ag_n_acoes(N)), N1 is N + 1, assertz(ag_n_acoes(N1)) ),
    (   ag_param(verbose, sim), \+ ( Acao == fim, ag_ja_avisou_fim )
    ->  ag_n_acoes(NA),
        format("[agente] #~w (~w,~w,~w) E=~w P=~w -> ~w  (~w)~n",
               [NA, X, Y, D, E, P, Acao, Motivo]),
        ( Acao == fim -> assertz(ag_ja_avisou_fim) ; true )
    ;   true ).


%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
%% 6. RELATORIO (usado pelo Python e pelos testes)
%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%%
relatorio_agente(Pontos, Energia, Ouro, Itens, Vivo, Acoes, Motivo, Visitadas, Teles) :-
    pontuacao(Pontos), energia(Energia),
    quantidade_ouro_coletado(Ouro),
    quantidade_itens_coletados(Itens),
    ( posicao(_, _, morto) -> Vivo = nao ; Vivo = sim ),
    ag_n_acoes(Acoes),
    ( ag_encerrado(M) -> Motivo = M
    ; posicao(_, _, morto) -> Motivo = morto
    ; Motivo = em_andamento ),
    posicoes_visitadas(V), length(V, Visitadas),
    ag_teletransportes(Teles).

mostra_relatorio :-
    relatorio_agente(P, E, O, I, V, A, M, NV, T),
    format("~n===== RELATORIO DO AGENTE =====~n"),
    format("Pontuacao      : ~w~n", [P]),
    format("Ouro coletado  : ~w~n", [O]),
    format("Itens usados   : ~w~n", [I]),
    format("Energia final  : ~w~n", [E]),
    format("Sobreviveu     : ~w~n", [V]),
    format("Acoes          : ~w~n", [A]),
    format("Casas visitadas: ~w~n", [NV]),
    format("Teletransportes: ~w~n", [T]),
    format("Encerramento   : ~w~n", [M]).
