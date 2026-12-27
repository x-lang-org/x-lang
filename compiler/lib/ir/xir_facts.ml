(* JSON facts report for the stage0 pipeline: per-function IR sizes, pass
   gate decisions, before/after hashes, feature sets and coarse effect facts
   (may_throw / allocates / syscall). *)

let str = Xcli_json.string_json
let bool = Xcli_json.bool_json
let int = Xcli_json.int_json

let array_of_strings xs =
  "[" ^ String.concat ", " (List.map str xs) ^ "]"

let pass_json (p : Xir_pipeline.pass_record) =
  let reason =
    match p.reason with Some r -> str r | None -> "null"
  in
  Printf.sprintf
    "{\"name\":%s,\"status\":%s,\"reason\":%s,\"changed\":%s,\"required_change\":%s,\"verified\":%s,\"gates\":%s,\"active_gates\":%s,\"before_sha256\":%s,\"after_sha256\":%s,\"instructions_before\":%d,\"instructions_after\":%d}"
    (str p.name) (str (Xir_pipeline.string_of_status p.status)) reason
    (bool p.changed) (bool p.required_change) (bool p.verified)
    (array_of_strings p.gates) (array_of_strings p.active_gates)
    (str p.before_hash) (str p.after_hash)
    p.before_instructions p.after_instructions

let function_json ~source ~effects (r : Xir_pipeline.function_result) =
  let f = r.input_func in
  let eff =
    match Hashtbl.find_opt effects f.xname with
    | Some e -> e
    | None -> { Xir_analysis.may_throw = true; allocates = true; syscall = true }
  in
  let passes = String.concat ",\n        " (List.map pass_json r.passes) in
  let before_bytes = String.length (Xir.dump_function f) in
  let after_bytes = String.length (Xir.dump_function r.output_func) in
  Printf.sprintf
    "    {\n      \"name\": %s,\n      \"at\": %s,\n      \"line\": %d,\n      \"column\": %d,\n      \"params\": %d,\n      \"slots\": %d,\n      \"features_before\": %s,\n      \"features_after\": %s,\n      \"ir_before\": %d,\n      \"ir_after\": %d,\n      \"ir_instructions_before\": %d,\n      \"ir_instructions_after\": %d,\n      \"ir_bytes_before\": %d,\n      \"ir_bytes_after\": %d,\n      \"code_bytes\": null,\n      \"may_throw\": %s,\n      \"allocates\": %s,\n      \"syscall\": %s,\n      \"passes\": [\n        %s\n      ]\n    }"
    (str f.xname) (str (Printf.sprintf "%s:%d" source f.xpos.Ast.line))
    f.xpos.Ast.line f.xpos.Ast.col (List.length f.xparams) f.xnslots
    (array_of_strings r.features_before)
    (array_of_strings r.features_after)
    (List.length f.xbody) (List.length r.output_func.xbody)
    (List.length r.input_func.xbody) (List.length r.output_func.xbody)
    before_bytes after_bytes
    (bool eff.may_throw) (bool eff.allocates) (bool eff.syscall)
    passes

let render ~source ~version ~build_id (result : Xir_pipeline.program_result) =
  let effects = Xir_analysis.program_effects result.output_program in
  let init_eff =
    Xir_analysis.effects_of_body
      ~lookup:(fun name -> Hashtbl.find_opt effects name)
      result.output_program.init_body
  in
  let funcs =
    String.concat ",\n"
      (List.map (function_json ~source ~effects) result.function_results)
  in
  let order_names =
    let funcs = result.input_program.functions in
    List.filter_map
      (fun idx ->
         match List.nth_opt funcs idx with
         | Some f -> Some f.xname
         | None -> None)
      result.schedule.largest_first_order
  in
  let before_total =
    List.fold_left
      (fun a (f : Xir.func) -> a + List.length f.xbody)
      (List.length result.input_program.init_body)
      result.input_program.functions
  in
  let after_total =
    List.fold_left
      (fun a (f : Xir.func) -> a + List.length f.xbody)
      (List.length result.output_program.init_body)
      result.output_program.functions
  in
  let init_before = List.length result.input_program.init_body in
  let init_after = List.length result.output_program.init_body in
  Printf.sprintf
    "{\n  \"x_stage0_facts\": 1,\n  \"schema\": \"x-stage0-facts-v1\",\n  \"compiler\": {\"name\": \"x\", \"version\": %s, \"stage\": 0, \"build_id\": %s},\n  \"source\": %s,\n  \"pipeline\": {\"name\": %s, \"passes\": %s},\n  \"scheduler\": {\n    \"workers\": %d,\n    \"total_work\": %d,\n    \"parallel\": %s,\n    \"parallel_quantum\": %d,\n    \"thread_cutoff\": %d,\n    \"small_program_work\": %d,\n    \"largest_first_order\": %s\n  },\n  \"program\": {\n    \"functions\": %d,\n    \"instructions_before\": %d,\n    \"instructions_after\": %d,\n    \"global_init_instructions_before\": %d,\n    \"global_init_instructions_after\": %d\n  },\n  \"functions\": [\n%s\n  ],\n  \"global_init\": {\n    \"ir_instructions_before\": %d,\n    \"ir_instructions_after\": %d,\n    \"may_throw\": %s,\n    \"allocates\": %s,\n    \"syscall\": %s,\n    \"passes\": []\n  }\n}\n"
    (str version) (str build_id) (str source)
    (str result.pipeline_name)
    (array_of_strings result.pass_names)
    result.schedule.workers result.schedule.total_work
    (bool result.schedule.parallel)
    result.schedule.parallel_quantum result.schedule.thread_cutoff
    result.schedule.small_program_work
    (array_of_strings order_names)
    (List.length result.input_program.functions)
    before_total after_total init_before init_after
    funcs init_before init_after
    (bool init_eff.may_throw) (bool init_eff.allocates) (bool init_eff.syscall)
