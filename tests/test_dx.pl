/* Run with: swipl -g run_tests -t halt tests/test_dx.pl

  Expected numbers come from an independent Python re-implementation of
  the scoring formula (tests/scoring_replica.py) over the toy knowledge base.
*/
:- use_module(library(plunit)).
:- use_module('../prolog/kb').
:- use_module('../prolog/engine').
:- use_module('../prolog/interpreter').
:- use_module('../prolog/rules').
:- use_module('../prolog/dx').

:- dynamic test_dir/1.
:- prolog_load_context(directory, D), asserta(test_dir(D)).

load_toy :-
    test_dir(D),
    atomic_list_concat([D, '/../data/toy/toy_kb.pl'], File),
    kb_load(File).

near(A, B) :- abs(A - B) < 1.0e-5.

:- begin_tests(kb, [setup(load_toy)]).

test(counts) :-
    disease_count(7),
    symptom_df(fever, 4),
    symptom_df(body_aches, 1).

test(resolve_by_name_case_insensitive) :-
    resolve_symptom("Sore Throat", sore_throat).

test(resolve_by_id) :-
    resolve_symptom(fever, fever).

test(resolve_unknown, [fail]) :-
    resolve_symptom("not a symptom", _).

test(search) :-
    search_symptoms("throat", 10, [sore_throat-'sore throat']).

test(no_duplicate_presents_facts) :-
    findall(x, presents(influenza, fever), Hits),
    Hits == [x].

:- end_tests(kb).

:- begin_tests(engine, [setup(load_toy)]).

test(specificity_rare_symptom) :-
    specificity(body_aches, W),
    near(W, 0.9).

test(specificity_common_symptom) :-
    specificity(fever, W),
    near(W, 0.258827).

test(ranking_fever_cough_sore_throat) :-
    rank(evidence([fever, cough, sore_throat], []), 5, Ranked),
    findall(D-S, member(r(S, D, _), Ranked), Pairs),
    Pairs = [influenza-S1, common_cold-S2, strep_throat-S3,
             pneumonia-S4, meningitis-S5],
    near(S1, 0.518507),
    near(S2, 0.441135),
    near(S3, 0.411960),
    near(S4, 0.384496),
    near(S5, 0.155296).

test(denied_symptom_lowers_score) :-
    rank(evidence([fever, cough, sore_throat], []), 1, [r(_, D0, _)]),
    rank(evidence([fever, cough, sore_throat], [headache]), 1, [r(_, D1, _)]),
    D0 == influenza,
    D1 == common_cold.

test(denial_applies_penalty) :-
    score(evidence([fever, cough, sore_throat], [headache]), influenza, S, _),
    near(S, 0.362955).

test(unmatched_diseases_excluded) :-
    rank(evidence([sneezing], []), 10, Ranked),
    findall(D, member(r(_, D, _), Ranked), Ds),
    msort(Ds, [allergic_rhinitis, common_cold]).

test(duplicate_evidence_counts_once) :-
    score(evidence([fever, fever], []), strep_throat, S1, _),
    score(evidence([fever], []), strep_throat, S2, _),
    near(S1, S2).

test(meningitis_pattern) :-
    rank(evidence([fever, headache, stiff_neck], []), 1, [r(S, D, _)]),
    D == meningitis,
    near(S, 0.756053).

test(confidence_bands) :-
    confidence_band(0.75, high),
    confidence_band(0.40, medium),
    confidence_band(0.10, low).

test(next_question_is_new_and_discriminating) :-
    Ev = evidence([fever, cough, sore_throat], []),
    next_question(Ev, S, split(Have, Of)),
    \+ memberchk(S, [fever, cough, sore_throat]),
    memberchk(S, [runny_nose, nausea]),
    Have == 2,
    Of == 5.

test(no_question_for_single_candidate, [fail]) :-
    next_question(evidence([stiff_neck], []), _, _).

:- end_tests(engine).


:- begin_tests(rules, [setup(load_toy)]).

test(red_flag_stiff_neck) :-
    findall(L, prove(rules:advice(evidence([stiff_neck], []), L, _), _), Ls),
    memberchk(urgent, Ls).

test(no_red_flag_gets_reassurance_only) :-
    findall(L, prove(rules:advice(evidence([cough, sore_throat], []), L, _), _), Ls),
    Ls == [info].

test(combination_rule) :-
    findall(M, prove(rules:advice(evidence([fever, headache, stiff_neck], []),
                                  urgent, M), _), Ms),
    length(Ms, 2).   % the single red flag + the combination rule

test(proof_mentions_base_fact, [nondet]) :-
    prove(rules:advice(evidence([chest_pain], []), urgent, _), Proof),
    proof_leaves(Proof, Leaves),
    memberchk(symptom(chest_pain, 'chest pain'), Leaves).

test(proof_text_is_indented, [nondet]) :-
    prove(rules:advice(evidence([dyspnea], []), urgent, _), Proof),
    proof_text(Proof, Text),
    sub_string(Text, _, _, _, "\n  ").

:- end_tests(rules).

:- begin_tests(dx, [setup(load_toy)]).

test(report_shape) :-
    diagnose(evidence([fever, cough, sore_throat], []), 3, R),
    length(R.candidates, 3),
    R.candidates = [Top|_],
    Top.disease == influenza,
    Top.confidence == medium,
    is_list(Top.matched),
    is_list(Top.not_reported),
    is_dict(R.next_question),
    string(R.disclaimer).

test(duplicate_symptoms_do_not_duplicate_advice) :-
    diagnose(evidence([stiff_neck, stiff_neck], []), 3, R),
    Advice = R.advice,
    findall(M, ( member(D, Advice), get_dict(message, D, M) ), Ms),
    length(Ms, 1).

test(resolve_evidence_splits_unknowns) :-
    resolve_evidence(["Fever", "bogus", sore_throat], Ids, Unknown),
    Ids == [fever, sore_throat],
    Unknown == ["bogus"].

:- end_tests(dx).

% loader safety: data files are untrusted

write_tmp(Text, File) :-
    tmp_file_stream(File, Stream, [extension(pl), encoding(utf8)]),
    write(Stream, Text),
    close(Stream).

:- begin_tests(loader_safety, [cleanup(load_toy)]).

test(directives_are_not_run) :-
    write_tmp(":- assertz(pwned).\ndisease(a, 'A').\nsymptom(s, 'S').\npresents(a, s).\n", F),
    retractall(user:pwned),
    kb_load(F),
    \+ catch(user:pwned, _, fail),
    disease_count(1).

test(rules_and_other_shapes_are_ignored) :-
    write_tmp("disease(a, 'A') :- true.\nfoo(bar).\ndisease(b, 'B').\n", F),
    kb_load(F),
    disease_count(1),
    \+ disease(a, _).

test(non_atom_arguments_are_ignored) :-
    write_tmp("disease(X, 'A').\ndisease(f(x), 'B').\ndisease(1, 'C').\ndisease(ok, 'D').\n", F),
    kb_load(F),
    disease_count(1),
    disease(ok, 'D').

test(control_characters_are_ignored) :-
    write_tmp("disease(a, 'bad\\nname').\ndisease(b, 'fine').\n", F),
    kb_load(F),
    disease_count(1),
    disease(b, 'fine').

test(overlong_atoms_are_ignored) :-
    length(Cs, 500), maplist(=(0'x), Cs), atom_codes(Long, Cs),
    format(string(T), "disease(a, '~w').\ndisease(b, 'ok').\n", [Long]),
    write_tmp(T, F),
    kb_load(F),
    disease_count(1).

test(oversized_file_is_refused, [throws(error(resource_error(_), _))]) :-
    write_tmp("disease(a, 'A').\n", F),
    setup_call_cleanup(
        ( retractall(kb:max_kb_bytes(_)), assertz(kb:max_kb_bytes(5)) ),
        kb_load(F),
        ( retractall(kb:max_kb_bytes(_)), assertz(kb:max_kb_bytes(20_000_000)) )).

test(duplicate_presents_are_stored_once) :-
    write_tmp("disease(a, 'A').\nsymptom(s, 'S').\npresents(a, s).\npresents(a, s).\n", F),
    kb_load(F),
    aggregate_all(count, presents(a, s), 1).

:- end_tests(loader_safety).
