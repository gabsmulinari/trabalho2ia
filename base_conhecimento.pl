:- dynamic visitada/1.            % visitada(Pos)
:- dynamic percepcao/2.           % percepcao(Pos, Tipo)   (so em salas visitadas)
:- dynamic livre_fato/2.          % livre_fato(Pos, Perigo)      observado
:- dynamic confirmado_fato/2.     % confirmado_fato(Pos, Perigo) observado
:- dynamic ouro_coletado/1.
:- dynamic item_coletado/1.
:- dynamic morte_registrada/2.
:- dynamic exclusividade_ligada/0.

exclusividade_ligada.

tamanho_mapa(12).
origem([1,1]).

perigo(poco).
perigo(inimigo).
perigo(teleporte).

sensor_de(poco,      brisa).
sensor_de(inimigo,   passos).
sensor_de(teleporte, palmas).

percepcao_conhecida(brisa).
percepcao_conhecida(passos).
percepcao_conhecida(palmas).
percepcao_conhecida(brilho).
percepcao_conhecida(reflexo).

prior(poco,      0.0556).   % 8 pocos
prior(inimigo,   0.0278).   % 4 inimigos
prior(teleporte, 0.0278).   % 4 teletransportadores

posicao_valida([X,Y]) :-
    integer(X), integer(Y), tamanho_mapa(N),
    X >= 1, X =< N, Y >= 1, Y =< N.

posicao(P) :- ground(P), !, posicao_valida(P).
posicao([X,Y]) :- tamanho_mapa(N), between(1,N,X), between(1,N,Y).

vizinha([X,Y], [X2,Y]) :- X2 is X+1, posicao_valida([X2,Y]).
vizinha([X,Y], [X2,Y]) :- X2 is X-1, posicao_valida([X2,Y]).
vizinha([X,Y], [X,Y2]) :- Y2 is Y+1, posicao_valida([X,Y2]).
vizinha([X,Y], [X,Y2]) :- Y2 is Y-1, posicao_valida([X,Y2]).

inicializa_kb :-
    retractall(visitada(_)),
    retractall(percepcao(_,_)),
    retractall(livre_fato(_,_)),
    retractall(confirmado_fato(_,_)),
    retractall(ouro_coletado(_)),
    retractall(item_coletado(_)),
    retractall(morte_registrada(_,_)).

configura_exclusividade(on)  :- !, ( exclusividade_ligada -> true ; assertz(exclusividade_ligada) ).
configura_exclusividade(off) :- retractall(exclusividade_ligada).

normaliza_percepcoes(Entrada, Saida) :-
    is_list(Entrada),
    findall(S, (member(S, Entrada), percepcao_conhecida(S)), L0),
    sort(L0, Saida).

garante_livre(P, H) :- ( livre_fato(P,H) -> true ; assertz(livre_fato(P,H)) ).
garante_confirmado(P, H) :- ( confirmado_fato(P,H) -> true ; assertz(confirmado_fato(P,H)) ).

registra_percepcoes(Pos, Perc0) :-
    posicao_valida(Pos),
    normaliza_percepcoes(Perc0, Perc),
    ( visitada(Pos) -> true ; assertz(visitada(Pos)) ),
    garante_livre(Pos, poco),
    retractall(percepcao(Pos, _)),
    forall(member(S, Perc), assertz(percepcao(Pos, S))).

registra_chegada(Pos, Perc) :-
    registra_percepcoes(Pos, Perc),
    garante_livre(Pos, inimigo),
    garante_livre(Pos, teleporte).

registra_dano(Pos, Perc) :-
    registra_percepcoes(Pos, Perc),
    garante_livre(Pos, teleporte),
    garante_confirmado(Pos, inimigo).

registra_teletransporte(Origem, Destino, Perc) :-
    posicao_valida(Origem),
    garante_confirmado(Origem, teleporte),
    registra_percepcoes(Destino, Perc).

marca_perigo(Pos, Tipo) :-
    posicao_valida(Pos), perigo(Tipo),
    garante_confirmado(Pos, Tipo).

registra_morte(Pos, Causa) :-
    posicao_valida(Pos), perigo(Causa),
    garante_confirmado(Pos, Causa),
    ( morte_registrada(Pos, Causa) -> true ; assertz(morte_registrada(Pos, Causa)) ).

registra_coleta(Pos, ouro) :-
    retractall(percepcao(Pos, brilho)),
    ( ouro_coletado(Pos) -> true ; assertz(ouro_coletado(Pos)) ).
registra_coleta(Pos, item) :-
    retractall(percepcao(Pos, reflexo)),
    ( item_coletado(Pos) -> true ; assertz(item_coletado(Pos)) ).

livre_de(P, H) :- livre_fato(P, H).
livre_de(P, H) :-                                  % sala vizinha visitada sem o sensor
    sensor_de(H, S), vizinha(P, V), visitada(V), \+ percepcao(V, S).
livre_de(P, H) :-                                  % exclusividade (fato observado)
    exclusividade_ligada, confirmado_fato(P, H2), H2 \== H.

outra_candidata(V, P, H) :- vizinha(V, O), O \== P, \+ livre_de(O, H).

confirmado_base(P, H) :- confirmado_fato(P, H).
confirmado_base(P, H) :-
    posicao(P), sensor_de(H, S),
    vizinha(P, V), percepcao(V, S),              % V visitada percebeu S
    \+ livre_de(P, H),
    \+ outra_candidata(V, P, H).                   % P e a unica candidata

livre_ext(P, H) :- livre_de(P, H).
livre_ext(P, H) :-
    exclusividade_ligada, perigo(H2), H2 \== H, confirmado_base(P, H2).

outra_candidata_ext(V, P, H) :- vizinha(V, O), O \== P, \+ livre_ext(O, H).

confirmado_ext(P, H) :-
    exclusividade_ligada,
    sensor_de(H, S), vizinha(P, V), percepcao(V, S),
    \+ livre_ext(P, H),
    \+ outra_candidata_ext(V, P, H).

confirmado(P, H) :-
    posicao(P), perigo(H),
    (   confirmado_base(P, H) -> true
    ;   confirmado_ext(P, H)
    ).

suspeita_de(P, H) :-
    sensor_de(H, S), vizinha(P, V), percepcao(V, S), \+ livre_de(P, H).

seguro(P) :-                       % sem poco, sem inimigo e sem teletransportador
    posicao(P), \+ ( perigo(H), \+ livre_ext(P, H) ).

seguro_sem_morte(P) :-             % pode ter inimigo/teleporte, mas nao poco
    posicao(P), livre_ext(P, poco).

perigoso(P) :- posicao(P), perigo(H), confirmado(P, H), !.

estado_celula(P, E) :-
    posicao_valida(P),
    (   confirmado(P, poco)      -> E = perigo_poco
    ;   confirmado(P, inimigo)   -> E = perigo_inimigo
    ;   confirmado(P, teleporte) -> E = perigo_teleporte
    ;   visitada(P)              -> E = visitada
    ;   seguro(P)                -> E = segura
    ;   perigo(H), suspeita_de(P, H) -> E = suspeita
    ;   E = desconhecida
    ).

prob_perigo(P, H, Pr) :-
    posicao_valida(P), perigo(H),
    (   livre_ext(P, H) -> Pr = 0.0
    ;   confirmado(P, H) -> Pr = 1.0
    ;   findall(Q, ( sensor_de(H, S), vizinha(P, V), percepcao(V, S),
                     n_candidatas(V, H, N), Q is 1.0 / N ), Qs),
        Qs \== [] -> max_list(Qs, Pr)
    ;   prior(H, Pr)
    ).

n_candidatas(V, H, N) :-
    findall(O, (vizinha(V, O), \+ livre_de(O, H)), L), length(L, N).

ha_ouro(P) :- percepcao(P, brilho),  \+ ouro_coletado(P).
ha_item(P) :- percepcao(P, reflexo), \+ item_coletado(P).

posicoes_visitadas(L)  :- findall(P, visitada(P), L0), sort(L0, L).
posicoes_seguras(L)    :- findall(P, seguro(P), L0), sort(L0, L).
posicoes_seguras_nao_visitadas(L) :-
    findall(P, (seguro(P), \+ visitada(P)), L0), sort(L0, L).
posicoes_sem_risco_de_morte_nao_visitadas(L) :-
    findall(P, (posicao(P), \+ visitada(P), livre_ext(P, poco)), L0), sort(L0, L).
posicoes_perigosas(L) :-                       % lista de [X,Y,Tipo]
    findall([X,Y,H], (posicao([X,Y]), perigo(H), confirmado([X,Y], H)), L0), sort(L0, L).
posicoes_suspeitas(H, L) :-                    % possiveis (nao confirmadas) para H
    findall(P, (posicao(P), suspeita_de(P, H), \+ confirmado(P, H)), L0), sort(L0, L).
posicoes_desconhecidas(L) :-
    findall(P, (posicao(P), estado_celula(P, desconhecida)), L0), sort(L0, L).
posicoes_ouro_conhecidas(L) :- findall(P, ha_ouro(P), L0), sort(L0, L).
posicoes_item_conhecidas(L) :- findall(P, ha_item(P), L0), sort(L0, L).
quantidade_ouro_coletado(N) :- aggregate_all(count, ouro_coletado(_), N).
quantidade_itens_coletados(N) :- aggregate_all(count, item_coletado(_), N).

estado_mapa(L) :-
    findall([X,Y,E], (posicao([X,Y]), estado_celula([X,Y], E)), L).

por_que_livre(P, H, fato_observado)         :- livre_fato(P, H), !.
por_que_livre(P, H, sem_sensor(V, S))       :-
    sensor_de(H, S), vizinha(P, V), visitada(V), \+ percepcao(V, S), !.
por_que_livre(P, H, exclusividade(H2))      :-
    exclusividade_ligada, confirmado_fato(P, H2), H2 \== H, !.
por_que_livre(P, H, exclusividade_deduzida(H2)) :-
    exclusividade_ligada, perigo(H2), H2 \== H, confirmado_base(P, H2), !.

por_que_confirmado(P, H, fato_observado) :- confirmado_fato(P, H), !.
por_que_confirmado(P, H, unica_candidata(V, S)) :-
    sensor_de(H, S), vizinha(P, V), percepcao(V, S),
    \+ livre_de(P, H), \+ outra_candidata(V, P, H), !.
por_que_confirmado(P, H, unica_candidata_por_exclusividade(V, S)) :-
    confirmado_ext(P, H), sensor_de(H, S), vizinha(P, V), percepcao(V, S),
    \+ outra_candidata_ext(V, P, H), !.

simbolo_estado(visitada,         'V').
simbolo_estado(segura,           'S').
simbolo_estado(perigo_poco,      'P').
simbolo_estado(perigo_inimigo,   'E').
simbolo_estado(perigo_teleporte, 'T').
simbolo_estado(suspeita,         '?').
simbolo_estado(desconhecida,     '.').

mostra_conhecimento :-
    tamanho_mapa(N),
    write('    '),
    forall(between(1, N, X), ( X < 10 -> format(' ~w ', [X]) ; format('~w ', [X]) )),
    nl,
    forall(between(1, N, Y),
           (  ( Y < 10 -> format(' ~w  ', [Y]) ; format('~w  ', [Y]) ),
              forall(between(1, N, X),
                     ( estado_celula([X,Y], E), simbolo_estado(E, S),
                       format(' ~w ', [S]) )),
              nl )).