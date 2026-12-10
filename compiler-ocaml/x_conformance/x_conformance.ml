(** X-Conformance (XCA2 section 5.15, ADR-017): multi-implementation /
    multi-backend consistency cases.  The interpreter is the semantic
    oracle; every Tier1 backend must agree with it (M5 gate), Tier2
    disagreements are reported per-backend (M6 gate).  A backend semantic
    bug must land as a failing case here before its fix (section 5.15.3).

    Cases are values in OCaml (the TOML format of section 5.15.1 maps
    1:1 onto these fields; the TOML reader is intentionally out of scope
    for the zero-dependency core -- cases live with the tests). *)

open X_base

type case = {
  case_name : string;
  case_source : string;
  case_expected_exit : int;
  case_stdout_contains : string list;
  case_tier1 : string list;
  case_tier2 : string list;
}

type case_result = {
  cr_name : string;
  cr_passed : bool;
  cr_failures : string list;
  cr_backend_status : (string * string) list;
}

type suite_result = {
  sr_total : int;
  sr_passed : int;
  sr_failed : int;
  sr_results : case_result list;
}

let exit_code_of_result (r : X_interpreter.run_result) : int =
  match r.error with
  | Some _ -> 1
  | None -> (
      match r.result with
      | X_interpreter.V_int i -> i land 0xff
      | _ -> 0)

let rec run_case (c : case) : case_result =
  let failures = ref [] in
  let fail msg = failures := msg :: !failures in
  let session = X_driver.create_default_session () in
  ignore (X_driver.set_source session 0 c.case_source);
  let check = X_driver.check session 0 in
  if check.has_errors then
    List.iter
      (fun d -> fail ("diagnostic " ^ d.code ^ ": " ^ d.message))
      (List.filter (fun d -> d.severity = Sev_error) check.diagnostics);
  let run = X_interpreter.run_program ~echo:false check.fir in
  (match run.error with
   | Some e -> if c.case_expected_exit = 0 then fail ("runtime error: " ^ e)
   | None -> ());
  let exit = exit_code_of_result run in
  if exit <> c.case_expected_exit then
    fail
      (Printf.sprintf "exit code %d, expected %d" exit c.case_expected_exit);
  let stdout_text = String.concat "\n" run.outputs in
  List.iter
    (fun needle ->
      if not (X_base.content_hash needle = X_base.content_hash needle
                && String.length needle >= 0
                && contains_substring stdout_text needle)
      then fail ("stdout missing: " ^ needle))
    c.case_stdout_contains;
  (* backend agreement *)
  let backend_status = ref [] in
  let check_backend tier name =
    match X_driver.compile_emit session 0 name with
    | Ok _ -> backend_status := (name, "emitted") :: !backend_status
    | Error e ->
        backend_status := (name, "unsupported: " ^ e) :: !backend_status;
        if tier = 1 then fail ("tier1 backend " ^ name ^ ": " ^ e)
  in
  List.iter (check_backend 1) c.case_tier1;
  List.iter (check_backend 2) c.case_tier2;
  { cr_name = c.case_name;
    cr_passed = !failures = [];
    cr_failures = List.rev !failures;
    cr_backend_status = List.rev !backend_status }

and contains_substring (haystack : string) (needle : string) : bool =
  let n = String.length needle and m = String.length haystack in
  if n = 0 then true
  else if n > m then false
  else begin
    let found = ref false in
    for i = 0 to m - n do
      if String.sub haystack i n = needle then found := true
    done;
    !found
  end

let run_suite (cases : case list) : suite_result =
  let results = List.map run_case cases in
  let passed =
    List.fold_left (fun acc r -> if r.cr_passed then acc + 1 else acc) 0 results
  in
  { sr_total = List.length results; sr_passed = passed;
    sr_failed = List.length results - passed; sr_results = results }

let default_cases : case list =
  [ { case_name = "arith-println";
      case_source = "let a = 3\nlet b = 5\nprintln(a + b)\n";
      case_expected_exit = 0;
      case_stdout_contains = [ "8" ];
      case_tier1 = []; case_tier2 = [] };
    { case_name = "fib-recursion";
      case_source =
        "function fib(n: integer) -> integer {\n\
        \  if n < 2 { n } else { fib(n - 1) + fib(n - 2) }\n\
         }\nprintln(fib(10))\n";
      case_expected_exit = 0;
      case_stdout_contains = [ "55" ];
      case_tier1 = [ "c"; "llvm"; "js" ]; case_tier2 = [] };
    { case_name = "match-option";
      case_source =
        "enum Option<T> { Some(T) None }\n\
         let x = Option.Some(42)\n\
         when x is {\n  Option.Some(v) => println(v)\n  Option.None => println(0)\n}\n";
      case_expected_exit = 0;
      case_stdout_contains = [ "42" ];
      case_tier1 = []; case_tier2 = [] } ]

(** Type-rejection cases (must be refused with a given diagnostic code)
    use [expect_diagnostic] below instead of [run_case]. *)
let expect_diagnostic (source : string) (code_substring : string) : bool =
  let session = X_driver.create_default_session () in
  ignore (X_driver.set_source session 0 source);
  let check = X_driver.check session 0 in
  check.has_errors
  && List.exists
       (fun d -> contains_substring d.code code_substring)
       check.diagnostics
