(* Function-level XIR pass pipeline with feature gates and self-checks.

   Two invariants are checked after every pass, mirroring FTLC's pipeline
   self-check spirit:
     1. a gated-off pass must leave the function untouched;
     2. a pass which declares a required change (its gate guarantees work)
        must actually change the function when it runs.
   Every pass records its status, reason, before/after hashes and instruction
   counts into the facts model consumed by [Xir_facts]. *)

open Xir

type pass = {
  name : string;
  description : string;
  gates : string list;
  required_change : bool;
  run : func -> func;
}

exception Pipeline_error of string

let pass_nop =
  {
    name = "nop_elim";
    description = "remove Nop instructions";
    gates = [ "has_nop" ];
    required_change = true;
    run = Xir_opt.nop_elim;
  }

let pass_unreachable =
  {
    name = "unreachable_elim";
    description = "drop instructions after an unconditional terminator up to the next label";
    gates = [ "has_dead_after_terminator" ];
    required_change = true;
    run = Xir_opt.unreachable_elim;
  }

let pass_fallthrough =
  {
    name = "fallthrough_jump";
    description = "remove a jump to the immediately following label";
    gates = [ "has_fallthrough_jump" ];
    required_change = true;
    run = Xir_opt.fallthrough_jump;
  }

let pass_const_fold =
  {
    name = "local_const_fold";
    description = "fold safe local integer/boolean/character constants and constant moves within a basic block";
    gates = [ "has_scalar_const" ];
    required_change = false;
    run = Xir_opt.local_const_fold;
  }

let pass_branches =
  {
    name = "simplify_branches";
    description = "fold conditional jumps whose boolean condition is locally constant";
    gates = [ "has_cond_jump" ];
    required_change = false;
    run = Xir_opt.simplify_branches;
  }

let pass_dead_pure =
  {
    name = "dead_pure";
    description = "remove dead pure scalar definitions using whole-function CFG liveness";
    gates = [ "has_pure_defs" ];
    required_change = false;
    run = Xir_opt.dead_pure;
  }

let pass_copy_prop =
  {
    name = "copy_prop";
    description = "propagate scalar copies within a basic block and drop self-moves";
    gates = [ "has_copy_move" ];
    required_change = false;
    run = Xir_opt.copy_prop;
  }

let pass_cse =
  {
    name = "cse";
    description = "eliminate repeated pure scalar expressions within a basic block";
    gates = [ "has_cse_candidate" ];
    required_change = false;
    run = Xir_opt.cse;
  }

let pass_licm =
  {
    name = "licm";
    description = "hoist loop-invariant pure scalar computations and invariant lengths to the preheader";
    gates = [ "has_loop" ];
    required_change = false;
    run = Xir_opt.licm;
  }

let catalogue =
  [
    pass_nop;
    pass_unreachable;
    pass_fallthrough;
    pass_const_fold;
    pass_branches;
    pass_dead_pure;
    pass_copy_prop;
    pass_cse;
    pass_licm;
  ]

let catalogue_names = List.map (fun p -> p.name) catalogue

let resolve spec =
  let raw = String.trim spec in
  let s = String.lowercase_ascii raw in
  match s with
  | "" | "none" | "legacy" | "off" | "debug" -> Ok ("legacy", [])
  | "default" | "gated" | "xir-opt" | "xir" | "release" | "all" ->
      Ok ("xir-opt", catalogue)
  | _ ->
      let parts =
        String.split_on_char ',' s
        |> List.map String.trim
        |> List.filter (fun x -> x <> "")
      in
      if parts = [] then
        Error
          "empty pipeline name (accepted: legacy, none, xir-opt, default, gated, release, all, or a comma-separated pass list)"
      else
        let unknown =
          List.filter
            (fun name -> not (List.mem name catalogue_names))
            parts
        in
        if unknown <> [] then
          Error
            (Printf.sprintf "unknown pipeline pass `%s` (known: %s)"
               (List.hd unknown)
               (String.concat ", " catalogue_names))
        else
          let selected =
            List.filter (fun p -> List.mem p.name parts) catalogue
          in
          Ok ("custom:" ^ String.concat "," (List.map (fun p -> p.name) selected),
              selected)

let scalar_char = function
  | SKInt -> "i"
  | SKFloat -> "f"
  | SKBool -> "b"
  | SKChar -> "c"
  | SKUnknown -> "u"

let func_signature (f : func) =
  let kinds =
    let b = Buffer.create (Array.length f.xslot_kinds + 4) in
    Array.iter (fun k -> Buffer.add_string b (scalar_char k)) f.xslot_kinds;
    Buffer.add_char b '|';
    Buffer.add_string b (scalar_char f.xret_kind);
    Buffer.add_string b (Printf.sprintf "|cap=%d|naked=%b|params=%s|names=%s\n"
                           f.xcapture_count f.xnaked
                           (String.concat "," (List.map string_of_int f.xparams))
                           (String.concat "," f.xparam_names));
    Buffer.contents b
  in
  Xsha256.sha256_string (Xir.dump_function f ^ kinds)

let meta_equal (a : func) (b : func) =
  a.xname = b.xname
  && a.xparams = b.xparams
  && a.xnslots = b.xnslots
  && a.xpos = b.xpos
  && a.xslot_kinds = b.xslot_kinds
  && a.xret_kind = b.xret_kind
  && a.xcapture_count = b.xcapture_count
  && a.xparam_names = b.xparam_names
  && a.xnaked = b.xnaked

let func_equal (a : func) (b : func) = meta_equal a b && a.xbody = b.xbody

type pass_status =
  | Ran
  | Skipped

type pass_record = {
  name : string;
  status : pass_status;
  reason : string option;
  changed : bool;
  required_change : bool;
  verified : bool;
  gates : string list;
  active_gates : string list;
  before_hash : string;
  after_hash : string;
  before_instructions : int;
  after_instructions : int;
}

type function_result = {
  input_func : func;
  output_func : func;
  features_before : string list;
  features_after : string list;
  passes : pass_record list;
}

type program_result = {
  input_program : program;
  output_program : program;
  pipeline_name : string;
  pass_names : string list;
  function_results : function_result list;
  schedule : Xparallel.schedule;
}

let string_of_status = function Ran -> "ran" | Skipped -> "skipped"

let run_one_pass (p : pass) (current : func) : func * pass_record =
  let features = Xir_analysis.features_of_func current in
  let active_gates = List.filter (fun g -> List.mem g features) p.gates in
  let before_hash = func_signature current in
  let before_instructions = List.length current.xbody in
  if p.gates <> [] && active_gates = [] then begin
    (* Gated-off pass (FTLC-style verify_memos): actually run the pass on the
       function and require that it does nothing.  A gate that is too narrow
       would otherwise silently skip a transformation the function needs. *)
    let trial =
      try p.run current
      with exn ->
        raise
          (Pipeline_error
             (Printf.sprintf
                "pipeline self-check failed for %s: gated-off pass raised on %s: %s"
                p.name current.xname (Printexc.to_string exn)))
    in
    if not (meta_equal current trial) || not (func_equal current trial) then
      raise
        (Pipeline_error
           (Printf.sprintf
              "pipeline self-check failed for %s: gated-off pass would change function %s (gate: requires one of [%s])"
              p.name current.xname (String.concat ", " p.gates)));
    let after = current in
    let after_hash = func_signature after in
    if after_hash <> before_hash then
      raise
        (Pipeline_error
           (Printf.sprintf
              "pipeline self-check failed for %s: skipped pass hash mismatch on %s"
              p.name current.xname));
    let reason =
      Printf.sprintf "gated: requires one of [%s]" (String.concat ", " p.gates)
    in
    ( after,
      {
        name = p.name;
        status = Skipped;
        reason = Some reason;
        changed = false;
        required_change = p.required_change;
        verified = true;
        gates = p.gates;
        active_gates;
        before_hash;
        after_hash;
        before_instructions;
        after_instructions = List.length after.xbody;
      } )
  end
  else begin
    let after =
      try p.run current
      with exn ->
        raise
          (Pipeline_error
             (Printf.sprintf "pass %s raised on %s: %s" p.name current.xname
                (Printexc.to_string exn)))
    in
    if not (meta_equal current after) then
      raise
        (Pipeline_error
           (Printf.sprintf
              "pipeline self-check failed for %s: pass %s changed function metadata/slots"
              current.xname p.name));
    let changed = not (func_equal current after) in
    if p.required_change && not changed then
      raise
        (Pipeline_error
           (Printf.sprintf
              "pipeline self-check failed for %s: pass %s declared a required change but produced an identical function"
              current.xname p.name));
    let after_hash = func_signature after in
    let after_instructions = List.length after.xbody in
    ( after,
      {
        name = p.name;
        status = Ran;
        reason = None;
        changed;
        required_change = p.required_change;
        verified = true;
        gates = p.gates;
        active_gates;
        before_hash;
        after_hash;
        before_instructions;
        after_instructions;
      } )
  end

let optimize_function (passes : pass list) (input : func) : function_result =
  let features_before = Xir_analysis.features_of_func input in
  let rec loop acc current = function
    | [] -> (current, List.rev acc)
    | p :: rest ->
        let next, rec_ = run_one_pass p current in
        loop (rec_ :: acc) next rest
  in
  let output, pass_records = loop [] input passes in
  {
    input_func = input;
    output_func = output;
    features_before;
    features_after = Xir_analysis.features_of_func output;
    passes = pass_records;
  }

let run_program ?(policy = Xparallel.default_policy ()) ~pipeline_name
    ~(passes : pass list) (prog : program) : program_result =
  let work = List.map (fun (f : func) -> List.length f.xbody + 1) prog.functions in
  let results, schedule =
    Xparallel.map_ordered ~policy ~work (optimize_function passes) prog.functions
  in
  let output_functions = List.map (fun r -> r.output_func) results in
  let output_program = { prog with functions = output_functions } in
  {
    input_program = prog;
    output_program;
    pipeline_name;
    pass_names = List.map (fun (p : pass) -> p.name) passes;
    function_results = results;
    schedule;
  }
