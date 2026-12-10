:- use_module(library(main)).
:- use_module(library(option)).
:- use_module(kb).
:- use_module(api).

:- initialization(main, main).

main(Argv) :-
    argv_options(Argv, _Positional, Options),
    option(host(Host), Options, localhost),
    option(port(Port), Options, 8080),
    option(kb(KB), Options, 'data/toy/toy_kb.pl'),
    kb_load(KB),
    start_server(Host, Port),
    format(user_error, "dx-prolog listening on ~w:~w (kb: ~w)~n",
           [Host, Port, KB]),
    thread_get_message(_). % block forever