(* Driver glue between the frontend, XIR lowering and the C23 backend. *)

let parse_source (src : string) : Ast.program = Parser.parse_program src

let lower_source (src : string) : Xir.program =
  let prog = parse_source src in
  let prog = Stdlib_loader.load_imports prog in
  Interface_check.check_program prog;
  Lower.lower_program prog

let compile_to_c (src : string) : string =
  Codegen.emit_program (lower_source src)
