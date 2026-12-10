:- module(api, [start_server/2, stop_server/1]).

:- use_module(library(http/thread_httpd)).
:- use_module(library(http/http_dispatch)).
:- use_module(library(http/http_json)).
:- use_module(library(http/http_parameters)).
:- use_module(library(lists)).
:- use_module(library(aggregate)).
:- use_module(kb).
:- use_module(dx).

:- http_handler(root(api/health), get_health, []).
:- http_handler(root(api/symptoms), get_symptoms, []).
:- http_handler(root(api/disease), get_disease, []).
:- http_handler(root(api/diagnose), post_diagnose, [method(post)]).

% Request limits. Anything bigger is rejected before it is processed.
max_body(65536).      % bytes in a POST body
max_symptoms(50).     % entries in "present" and in "absent" (each)
max_results(50).      % upper bound for any "limit"
max_text(100).        % characters in one symptom name or search query

% Host is 'localhost' (loopback only, the safe default), an address such
% as '0.0.0.0', or the atom 'all' (every interface; use inside a container).
start_server(Host, Port) :-
    (   Host == all
    ->  Bind = Port
    ;   Bind = Host:Port
    ),
    http_server(http_dispatch,
                [ port(Bind),
                  workers(8),
                  timeout(30)
                ]).

stop_server(Port) :-
    http_stop_server(Port, []).

% request mapings

get_health(_Request) :-
    disease_count(Diseases),
    aggregate_all(count, symptom(_, _), Symptoms),
    findall(K-V, kb_meta(K, V), Meta0),
    dict_pairs(Meta, meta, Meta0),
    reply_json_dict(_{ status: ok,
                       diseases: Diseases,
                       symptoms: Symptoms,
                       source: Meta }).

get_symptoms(Request) :-
    http_parameters(Request,
                    [ q(Q,         [default('')]),
                      limit(Limit, [integer, default(20)])
                    ]),
    max_text(MaxText),
    max_results(MaxResults),
    atom_length(Q, QLen),
    QLen =< MaxText,
    !,
    Limit1 is max(1, min(Limit, MaxResults)),
    search_symptoms(Q, Limit1, Matches),
    findall(_{id: Id, name: Name}, member(Id-Name, Matches), Dicts),
    reply_json_dict(_{ symptoms: Dicts }).

get_symptoms(_) :-
    reply_json_dict(_{ error: "query too long" }, [status(400)]).

get_disease(Request) :-
    http_parameters(Request, [id(Id, [atom])]),
    (   kb:disease(Id, Name)
    ->  disease_symptoms(Id, Ids),
        findall(_{id: S, name: SN}, ( member(S, Ids), kb:symptom(S, SN) ), Ss),
        reply_json_dict(_{ id: Id, name: Name, symptoms: Ss })
    ;   reply_json_dict(_{ error: "unknown disease id" }, [status(404)])
    ).

post_diagnose(Request) :-
    max_body(MaxBody),
    (   \+ memberchk(content_length(_), Request)
    ->  reply_error(411, "Content-Length header required")
    ;   memberchk(content_length(Len), Request),
        Len > MaxBody
    ->  reply_error(413, "request body too large")
    ;   read_body(Request, In)
    ->  diagnose_request(In)
    ;   true                        % read_body/2 already sent the error
    ).

read_body(Request, In) :-
    catch(http_read_json_dict(Request, In), _,
          ( reply_error(400, "request body must be valid JSON"),
            fail )),
    (   is_dict(In)
    ->  true
    ;   reply_error(400, "request body must be a JSON object"),
        fail
    ).

diagnose_request(In) :-
    max_symptoms(MaxSymptoms),
    max_results(MaxResults),
    get_list(present, In, PText),
    get_list(absent,  In, AText),
    (   (   length(PText, NP), NP > MaxSymptoms
        ;   length(AText, NA), NA > MaxSymptoms
        )
    ->  reply_error(400, "too many symptoms")
    ;   \+ ( append(PText, AText, All), maplist(short_text, All) )
    ->  reply_error(400, "symptoms must be short strings")
    ;   (   get_dict(limit, In, Limit0), integer(Limit0), Limit0 > 0
        ->  Limit is min(Limit0, MaxResults)
        ;   Limit = 5
        ),
        resolve_evidence(PText, Present, UnknownP),
        resolve_evidence(AText, Absent,  UnknownA),
        append(UnknownP, UnknownA, Unknown),
        (   Present == []
        ->  reply_json_dict(_{ error: "provide at least one known symptom in \"present\"",
                               unknown_symptoms: Unknown },
                            [status(400)])
        ;   run_diagnosis(evidence(Present, Absent), Limit, Unknown)
        )
    ).

% Only the diagnosis itself is wrapped, so a real bug becomes a generic 500
% (details go to the server log) instead of leaking internals to the client.
run_diagnosis(Evidence, Limit, Unknown) :-
    catch(diagnose(Evidence, Limit, Report0), E,
          ( print_message(error, E), fail )),
    !,
    Report = Report0.put(unknown_symptoms, Unknown),
    reply_json_dict(Report).
run_diagnosis(_, _, _) :-
    reply_error(500, "internal error").

reply_error(Status, Message) :-
    reply_json_dict(_{ error: Message }, [status(Status)]).

short_text(T) :-
    ( string(T) ; atom(T) ),
    max_text(Max),
    atom_length(T, Len),
    Len =< Max.

get_list(Key, Dict, List) :-
    (   get_dict(Key, Dict, L), is_list(L)
    ->  List = L
    ;   List = []
    ).
