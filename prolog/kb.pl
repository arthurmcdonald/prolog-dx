% The Knowledge Base
% Keeps the dynamic facts
% Loads the data (from a file) for the Knowledge Base

:- module(kb,
          [ disease/2,
            symptom/2,
            presents/2,
            kb_meta/2,
            disease_count/1,
            symptom_df/2,
            kb_load/1,
            kb_clear/0,
            disease_symptoms/2,
            resolve_symptom/2,
            search_symptoms/3
          ]).

:- use_module(library(apply)).
:- use_module(library(lists)).
:- use_module(library(aggregate)).

:- dynamic disease/2, symptom/2, presents/2, kb_meta/2,
           disease_count/1, symptom_df/2.
% Safety limits for data files (dynamic only so the tests can lower them).
:- dynamic max_kb_bytes/1.
max_kb_bytes(20_000_000). % refuse files bigger than this
max_name_length(200). % characters in any atom of a fact

kb_load(File) :-
    check_size(File),
    kb_clear,
    setup_call_cleanup(
        open(File, read, In, [encoding(utf8)]),
        read_facts(In, File),
        close(In)),
    kb_index.

% clear the knowledge base
kb_clear :-
    retractall(disease(_, _)),
    retractall(symptom(_, _)),
    retractall(presents(_, _)),
    retractall(kb_meta(_, _)),
    retractall(disease_count(_)),
    retractall(symptom_df(_, _)).

% Replace the current knowledge base with the facts in File.
kb_load(File) :-
    kb_clear,
    setup_call_cleanup(
        open(File, read, In, [encoding(utf8)]),
        read_facts(In, File),
        close(In)),
    kb_index.

read_facts(In, File) :-
    read_term(In, Term, []),
    (   Term == end_of_file
    ->  true
    ;   store(Term, File),
        read_facts(In, File)
    ).

store(Term, _) :-
    clean_fact(Term),
    !,
    assert_fact(Term).
store(Other, File) :-
    print_message(warning, format("~w: ignoring ~q", [File, Other])).

assert_fact(presents(D, S)) :-
    !,
    (   presents(D, S) -> true ; assertz(presents(D, S)) ).
assert_fact(Fact) :-
    assertz(Fact).

% Only these four shapes are accepted, every argument must be a short atom
% without control characters. Anything else (directives, rules, variables,
% compound terms, huge atoms) is skipped with a warning.
clean_fact(disease(I, N))  :- clean_atoms([I, N]).
clean_fact(symptom(I, N))  :- clean_atoms([I, N]).
clean_fact(presents(D, S)) :- clean_atoms([D, S]).
clean_fact(kb_meta(K, V))  :- clean_atoms([K, V]).

clean_atoms(Atoms) :-
    maplist(clean_atom, Atoms).

clean_atom(A) :-
    atom(A),
    max_name_length(Max),
    atom_length(A, Len),
    Len =< Max,
    atom_codes(A, Codes),
    \+ ( member(C, Codes), ( C < 32 ; C >= 127, C =< 159 ) ).

check_size(File) :-
    size_file(File, Size),
    max_kb_bytes(Max),
    (   Size =< Max
    ->  true
    ;   throw(error(resource_error(kb_file_size(Size, Max)), context(kb_load/1, File)))
    ).

% (Re)compute disease_count/1 and symptom_df/2.
kb_index :-
    retractall(disease_count(_)),
    retractall(symptom_df(_, _)),
    aggregate_all(count, disease(_, _), N),
    assertz(disease_count(N)),
    forall(symptom(S, _),
           (   aggregate_all(count, presents(_, S), DF),
               assertz(symptom_df(S, DF))
           )).

disease_symptoms(D, Ss) :-
    findall(S, presents(D, S), Ss).

% Text may be an id or a (case-insensitive) name; string or atom.
resolve_symptom(Text, Id) :-
    text_to_string(Text, Str),
    atom_string(Atom, Str),
    (   symptom(Atom, _)
    ->  Id = Atom
    ;   downcase_atom(Atom, Lower),
        symptom(Id, Lower)
    ->  true
    ).

% Matches is a list of Id-Name whose name contains Query (case-insens.).
search_symptoms(Query, Limit, Matches) :-
    text_to_string(Query, QS),
    string_lower(QS, Lower),
    findall(Name-Id,
            (   symptom(Id, Name),
                sub_atom(Name, _, _, _, Lower)
            ),
            Pairs0),
    msort(Pairs0, Pairs),
    length(Pairs, Len),
    (   Len =< Limit
    ->  Taken = Pairs
    ;   length(Taken, Limit), append(Taken, _, Pairs)
    ),
    findall(Id-Name, member(Name-Id, Taken), Matches).
