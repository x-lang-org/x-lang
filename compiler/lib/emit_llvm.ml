(* Stage0 XIR -> LLVM IR text backend (entry surface for xcli_hooks wiring).
   Self-contained OCaml bootstrap emitter for the scalar/string/control-flow/
   direct-call/print subset of [Xir.program].  The self-hosted compiler's
   stage1_emit_llvm.x is the complete reference backend; this module exposes
   stable entry functions for the stage0 CLI without any C intermediate. *)

open Xir

exception Error of string

let fail fmt = Printf.ksprintf (fun s -> raise (Error s)) fmt

let is_float_kind = function SKFloat -> true | _ -> false

let string_global_name i = Printf.sprintf "@x_str_%d" i
let fn_name i = Printf.sprintf "@x_fn_%d" i

let collect_strings (p : program) : string list =
  let seen = Hashtbl.create 32 in
  let acc = ref [] in
  let add s =
    if not (Hashtbl.mem seen s) then begin
      Hashtbl.add seen s ();
      acc := s :: !acc
    end
  in
  let scan body =
    List.iter (function ConstString (_, s) -> add s | _ -> ()) body
  in
  List.iter (fun f -> scan f.xbody) p.functions;
  scan p.init_body;
  List.rev !acc

let string_index tbl s =
  let rec loop i = function
    | [] -> fail "missing string constant"
    | x :: xs -> if x = s then i else loop (i + 1) xs
  in
  loop 0 tbl

let llvm_escape s =
  let b = Buffer.create (String.length s * 4) in
  String.iter
    (fun c ->
      let code = Char.code c in
      if code >= 32 && code < 127 && c <> '"' && c <> '\\' then
        Buffer.add_char b c
      else
        Buffer.add_string b (Printf.sprintf "\\%02X" code))
    s;
  Buffer.contents b

let find_func (p : program) name =
  let rec loop i = function
    | [] -> None
    | f :: fs -> if f.xname = name then Some (i, f) else loop (i + 1) fs
  in
  loop 0 p.functions

let find_index_name (names : string list) name =
  let rec loop i = function
    | [] -> fail "unknown global %s" name
    | x :: xs -> if x = name then i else loop (i + 1) xs
  in
  loop 0 names

let ret_type_of (f : func) =
  if is_float_kind f.xret_kind then "double" else "i64"

let emit_program (p : program) : string =
  let strings = collect_strings p in
  let out = Buffer.create 4096 in
  let line fmt =
    Printf.ksprintf (fun s -> Buffer.add_string out s; Buffer.add_char out '\n') fmt
  in
  line "; stage0 emit_llvm: XIR -> LLVM IR (scalar/string/control-flow subset)";
  line "";
  line "declare void @llvm.trap()";
  line "declare i32 @_setmode(i32, i32)";
  line "declare ptr @__acrt_iob_func(i32)";
  line "declare i64 @fwrite(ptr, i64, i64, ptr)";
  line "declare ptr @calloc(i64, i64)";
  line "";
  line "define internal ptr @x_str_alloc(i64 %%size) {";
  line "entry:";
  line "  %%raw = call ptr @calloc(i64 1, i64 %%size)";
  line "  %%is_null = icmp eq ptr %%raw, null";
  line "  br i1 %%is_null, label %%bb.trap, label %%bb.ok";
  line "bb.trap:";
  line "  call void @llvm.trap()";
  line "  unreachable";
  line "bb.ok:";
  line "  ret ptr %%raw";
  line "}";
  line "";
  line "define internal void @x_native_write_string(ptr %%s) {";
  line "entry:";
  line "  %%len = load i64, ptr %%s";
  line "  %%data = getelementptr i8, ptr %%s, i64 8";
  line "  %%gt0 = icmp sgt i64 %%len, 0";
  line "  br i1 %%gt0, label %%do.write, label %%exit";
  line "do.write:";
  line "  %%fp = call ptr @__acrt_iob_func(i32 1)";
  line "  %%w = call i64 @fwrite(ptr %%data, i64 1, i64 %%len, ptr %%fp)";
  line "  br label %%exit";
  line "exit:";
  line "  ret void";
  line "}";
  line "define internal void @x_native_print_string(ptr %%s) {";
  line "entry:";
  line "  call void @x_native_write_string(ptr %%s)";
  line "  %%fp = call ptr @__acrt_iob_func(i32 1)";
  line "  %%w = call i64 @fwrite(ptr @x_nl, i64 1, i64 1, ptr %%fp)";
  line "  ret void";
  line "}";
  line "define internal ptr @x_native_string_concat(ptr %%a, ptr %%b) {";
  line "entry:";
  line "  %%la = load i64, ptr %%a";
  line "  %%lb = load i64, ptr %%b";
  line "  %%n = add i64 %%la, %%lb";
  line "  %%sz = add i64 %%n, 8";
  line "  %%raw = call ptr @x_str_alloc(i64 %%sz)";
  line "  store i64 %%n, ptr %%raw";
  line "  %%out = getelementptr i8, ptr %%raw, i64 8";
  line "  %%da = getelementptr i8, ptr %%a, i64 8";
  line "  %%db = getelementptr i8, ptr %%b, i64 8";
  line "  br label %%c1";
  line "c1:";
  line "  %%i = phi i64 [ 0, %%entry ], [ %%i1, %%c1.body ]";
  line "  %%d1 = icmp sge i64 %%i, %%la";
  line "  br i1 %%d1, label %%c2, label %%c1.body";
  line "c1.body:";
  line "  %%sa = getelementptr i8, ptr %%da, i64 %%i";
  line "  %%va = load i8, ptr %%sa";
  line "  %%oa = getelementptr i8, ptr %%out, i64 %%i";
  line "  store i8 %%va, ptr %%oa";
  line "  %%i1 = add i64 %%i, 1";
  line "  br label %%c1";
  line "c2:";
  line "  %%j = phi i64 [ 0, %%c1 ], [ %%j1, %%c2.body ]";
  line "  %%d2 = icmp sge i64 %%j, %%lb";
  line "  br i1 %%d2, label %%done, label %%c2.body";
  line "c2.body:";
  line "  %%sb = getelementptr i8, ptr %%db, i64 %%j";
  line "  %%vb = load i8, ptr %%sb";
  line "  %%off = add i64 %%la, %%j";
  line "  %%ob = getelementptr i8, ptr %%out, i64 %%off";
  line "  store i8 %%vb, ptr %%ob";
  line "  %%j1 = add i64 %%j, 1";
  line "  br label %%c2";
  line "done:";
  line "  ret ptr %%raw";
  line "}";
  line "define internal ptr @x_native_i64_to_string(i64 %%v) {";
  line "entry:";
  line "  %%neg = icmp slt i64 %%v, 0";
  line "  %%negv = sub i64 0, %%v";
  line "  %%mag = select i1 %%neg, i64 %%negv, i64 %%v";
  line "  %%buf = alloca i8, i64 20";
  line "  %%end = getelementptr i8, ptr %%buf, i64 20";
  line "  br label %%loop";
  line "loop:";
  line "  %%pos = phi ptr [ %%end, %%entry ], [ %%posp, %%loop ]";
  line "  %%n = phi i64 [ %%mag, %%entry ], [ %%q, %%loop ]";
  line "  %%q = udiv i64 %%n, 10";
  line "  %%r = urem i64 %%n, 10";
  line "  %%d = trunc i64 %%r to i8";
  line "  %%c = add i8 %%d, 48";
  line "  %%posp = getelementptr i8, ptr %%pos, i64 -1";
  line "  store i8 %%c, ptr %%posp";
  line "  %%more = icmp ugt i64 %%q, 0";
  line "  br i1 %%more, label %%loop, label %%after";
  line "after:";
  line "  br i1 %%neg, label %%sign, label %%alloc";
  line "sign:";
  line "  %%ps = getelementptr i8, ptr %%posp, i64 -1";
  line "  store i8 45, ptr %%ps";
  line "  br label %%alloc";
  line "alloc:";
  line "  %%start = phi ptr [ %%posp, %%after ], [ %%ps, %%sign ]";
  line "  %%si = ptrtoint ptr %%start to i64";
  line "  %%ei = ptrtoint ptr %%end to i64";
  line "  %%nlen = sub i64 %%ei, %%si";
  line "  %%sz = add i64 %%nlen, 8";
  line "  %%raw = call ptr @x_str_alloc(i64 %%sz)";
  line "  store i64 %%nlen, ptr %%raw";
  line "  %%out = getelementptr i8, ptr %%raw, i64 8";
  line "  br label %%copy";
  line "copy:";
  line "  %%i = phi i64 [ 0, %%alloc ], [ %%i1, %%body ]";
  line "  %%done = icmp sge i64 %%i, %%nlen";
  line "  br i1 %%done, label %%ret, label %%body";
  line "body:";
  line "  %%sp = getelementptr i8, ptr %%start, i64 %%i";
  line "  %%byte = load i8, ptr %%sp";
  line "  %%dp = getelementptr i8, ptr %%out, i64 %%i";
  line "  store i8 %%byte, ptr %%dp";
  line "  %%i1 = add i64 %%i, 1";
  line "  br label %%copy";
  line "ret:";
  line "  ret ptr %%raw";
  line "}";
  line "";
  List.iteri
    (fun i s ->
      let n = String.length s in
      line
        "@x_str_%d = private unnamed_addr constant { i64, [%d x i8] } { i64 %d, [%d x i8] c\"%s\" }, align 8"
        i n n n (llvm_escape s))
    strings;
  line "@x_nl = private unnamed_addr constant [1 x i8] c\"\\0A\"";
  line "@x_throw_flag = internal global i64 0";
  line "@x_thrown_tag = internal global i64 0";
  line "@x_thrown_val = internal global i64 0";
  List.iteri (fun i _ -> line "@x_global_%d = internal global i64 0" i) p.globals;
  line "";
  let emit_func (f : func) idx =
    let tmp = ref 0 in
    let fresh () = incr tmp; Printf.sprintf "%%t%d" !tmp in
    let block_id = ref 0 in
    let fresh_block () = incr block_id; Printf.sprintf "bb.%d" !block_id in
    let nslots = max 1 f.xnslots in
    let is_str = Array.make nslots false in
    let slot_type s =
      if s >= 0 && s < Array.length f.xslot_kinds && is_float_kind f.xslot_kinds.(s)
      then "double" else "i64"
    in
    let ret_type = ret_type_of f in
    line "define %s %s(%s) {" ret_type (fn_name idx)
      (String.concat ", "
         (List.map (fun s -> Printf.sprintf "%s %%p%d" (slot_type s) s) f.xparams));
    line "entry:";
    for s = 0 to nslots - 1 do
      line "  %%slot%d = alloca %s" s (slot_type s)
    done;
    List.iteri
      (fun pi s -> line "  store %s %%p%d, ptr %%slot%d" (slot_type s) s s)
      f.xparams;
    let load_slot s = Printf.sprintf "load %s, ptr %%slot%d" (slot_type s) s in
    let store_slot s v =
      line "  store %s %s, ptr %%slot%d" (slot_type s) v s
    in
    let terminated = ref false in
    let rec loop = function
      | [] -> ()
      | ins :: rest ->
          let next = match rest with Label l :: _ -> Some l | _ -> None in
          (match ins with
           | Label l ->
               if not !terminated then line "  br label %%xL%d" l;
               line "xL%d:" l;
               terminated := false
           | Nop -> ()
           | ConstInt (d, v) -> store_slot d (Printf.sprintf "i64 %Ld" v)
           | ConstBool (d, v) -> store_slot d (Printf.sprintf "i64 %d" (if v then 1 else 0))
           | ConstChar (d, c) -> store_slot d (Printf.sprintf "i64 %d" c)
           | ConstFloatBits (d, bits) -> store_slot d (Printf.sprintf "double 0x%016Lx" bits)
           | ConstUnit d -> store_slot d "i64 0"
           | ConstNone d -> store_slot d "i64 0"
           | ConstString (d, s) ->
               let gi = string_index strings s in
               let t = fresh () in
               line "  %s = ptrtoint ptr %s to i64" t (string_global_name gi);
               store_slot d t;
               if d >= 0 && d < nslots then is_str.(d) <- true
           | Move (d, s) ->
               let v = load_slot s in
               store_slot d v;
               if d >= 0 && d < nslots && s >= 0 && s < nslots then is_str.(d) <- is_str.(s)
           | Unary (d, op, s) ->
               let v = load_slot s and t = fresh () in
               (match op with
                | "+" -> line "  %s = add i64 %s, 0" t v
                | "-" -> line "  %s = sub i64 0, %s" t v
                | "~" -> line "  %s = xor i64 %s, -1" t v
                | "not" ->
                    let c = fresh () in
                    line "  %s = icmp eq i64 %s, 0" c v;
                    line "  %s = zext i1 %s to i64" t c
                | _ -> fail "unsupported unary %s" op);
               store_slot d t;
               if d >= 0 && d < nslots then is_str.(d) <- false
           | Binary (d, op, a, c) ->
               let va = load_slot a and vb = load_slot c in
               let la = a >= 0 && a < nslots && is_str.(a) in
               let lb = c >= 0 && c < nslots && is_str.(c) in
               if op = "+" && (la || lb) then begin
                 let pa = fresh () and pb = fresh () and rp = fresh () and ri = fresh () in
                 line "  %s = inttoptr i64 %s to ptr" pa va;
                 line "  %s = inttoptr i64 %s to ptr" pb vb;
                 line "  %s = call ptr @x_native_string_concat(ptr %s, ptr %s)" rp pa pb;
                 line "  %s = ptrtoint ptr %s to i64" ri rp;
                 store_slot d ri;
                 if d >= 0 && d < nslots then is_str.(d) <- true
               end else begin
                 let t = fresh () in
                 let cmp pred =
                   let cc = fresh () in
                   line "  %s = icmp %s i64 %s, %s" cc pred va vb;
                   line "  %s = zext i1 %s to i64" t cc
                 in
                 (match op with
                  | "+" -> line "  %s = add i64 %s, %s" t va vb
                  | "-" -> line "  %s = sub i64 %s, %s" t va vb
                  | "*" -> line "  %s = mul i64 %s, %s" t va vb
                  | "&" | "and" -> line "  %s = and i64 %s, %s" t va vb
                  | "|" | "or" -> line "  %s = or i64 %s, %s" t va vb
                  | "^" -> line "  %s = xor i64 %s, %s" t va vb
                  | "<<" -> line "  %s = shl i64 %s, %s" t va vb
                  | ">>" -> line "  %s = ashr i64 %s, %s" t va vb
                  | "==" -> cmp "eq"
                  | "!=" -> cmp "ne"
                  | "<" -> cmp "slt"
                  | "<=" -> cmp "sle"
                  | ">" -> cmp "sgt"
                  | ">=" -> cmp "sge"
                  | "/" -> line "  %s = sdiv i64 %s, %s" t va vb
                  | "%" -> line "  %s = srem i64 %s, %s" t va vb
                  | _ -> fail "unsupported binary %s" op);
                 store_slot d t;
                 if d >= 0 && d < nslots then is_str.(d) <- false
               end
           | ToStringValue (d, s) ->
               let v = load_slot s in
               if s >= 0 && s < nslots && is_str.(s) then begin
                 store_slot d v;
                 if d >= 0 && d < nslots then is_str.(d) <- true
               end else begin
                 let rp = fresh () and ri = fresh () in
                 line "  %s = call ptr @x_native_i64_to_string(i64 %s)" rp v;
                 line "  %s = ptrtoint ptr %s to i64" ri rp;
                 store_slot d ri;
                 if d >= 0 && d < nslots then is_str.(d) <- true
               end
           | ConcatString (d, a, c) ->
               let va = load_slot a and vb = load_slot c in
               let pa = fresh () and pb = fresh () and rp = fresh () and ri = fresh () in
               line "  %s = inttoptr i64 %s to ptr" pa va;
               line "  %s = inttoptr i64 %s to ptr" pb vb;
               line "  %s = call ptr @x_native_string_concat(ptr %s, ptr %s)" rp pa pb;
               line "  %s = ptrtoint ptr %s to i64" ri rp;
               store_slot d ri;
               if d >= 0 && d < nslots then is_str.(d) <- true
           | Call (d, name, args) ->
               (match find_func p name with
                | None -> fail "call to unknown function %s" name
                | Some (ti, callee) ->
                    let argt =
                      List.mapi
                        (fun j s ->
                          Printf.sprintf "%s %s" (slot_type (List.nth callee.xparams j))
                            (load_slot s))
                        args
                    in
                    let t = fresh () in
                    line "  %s = call %s %s(%s)" t (ret_type_of callee) (fn_name ti)
                      (String.concat ", " argt);
                    store_slot d t;
                    if d >= 0 && d < nslots then is_str.(d) <- false)
           | GetGlobal (d, name) ->
               let gi = find_index_name p.globals name in
               let t = fresh () in
               line "  %s = load i64, ptr @x_global_%d" t gi;
               store_slot d t
           | SetGlobal (name, s) ->
               let gi = find_index_name p.globals name in
               let v = load_slot s in
               line "  store i64 %s, ptr @x_global_%d" v gi
           | Builtin (d, name, args) ->
               (match name with
                | "print" | "write_string" ->
                    let s = List.hd args in
                    let v = load_slot s in
                    let pnt = fresh () in
                    line "  %s = inttoptr i64 %s to ptr" pnt v;
                    line "  call void @%s(ptr %s)"
                      (if name = "print" then "x_native_print_string" else "x_native_write_string")
                      pnt;
                    store_slot d "i64 0"
                | _ -> fail "unsupported builtin %s" name)
           | Jump l ->
               line "  br label %%xL%d" l;
               terminated := true
           | JumpIfFalse (s, l) ->
               let v = load_slot s and c = fresh () in
               line "  %s = icmp ne i64 %s, 0" c v;
               (match next with
                | Some nl -> line "  br i1 %s, label %%xL%d, label %%xL%d" c nl l; terminated := true
                | None ->
                    let fb = fresh_block () in
                    line "  br i1 %s, label %%xL%d, label %%%s" c l fb;
                    line "%s:" fb)
           | JumpIfTrue (s, l) ->
               let v = load_slot s and c = fresh () in
               line "  %s = icmp ne i64 %s, 0" c v;
               (match next with
                | Some nl -> line "  br i1 %s, label %%xL%d, label %%xL%d" c l nl; terminated := true
                | None ->
                    let fb = fresh_block () in
                    line "  br i1 %s, label %%xL%d, label %%%s" c l fb;
                    line "%s:" fb)
           | JumpIfThrow _ | ClearThrow | SetThrow _ | GetThrown _ -> ()
           | Return None ->
               line "  ret %s 0" ret_type;
               terminated := true
           | Return (Some s) ->
               let v = load_slot s in
               line "  ret %s %s" ret_type v;
               terminated := true
           | Fail _ ->
               line "  call void @llvm.trap()";
               line "  unreachable";
               terminated := true
           | _ -> fail "unsupported XIR instruction in stage0 emit_llvm");
          loop rest
    in
    loop f.xbody;
    if not !terminated then line "  ret %s 0" ret_type;
    line "}";
    line ""
  in
  List.iteri (fun i f -> emit_func f i) p.functions;
  (match find_func p p.main_name with
   | Some (mi, mf) ->
       line "define i32 @main(i32 %%argc, ptr %%argv) {";
       line "entry:";
       line "  %%sm = call i32 @_setmode(i32 1, i32 32768)";
       if p.init_body <> [] then line "  call void @x_init()";
       line "  %%r = call %s %s()" (ret_type_of mf) (fn_name mi);
       line "  %%s = trunc i64 %%r to i32";
       line "  ret i32 %%s";
       line "}"
   | None ->
       line "define i32 @main(i32 %%argc, ptr %%argv) {";
       line "entry:";
       line "  ret i32 0";
       line "}");
  if p.init_body <> [] then begin
    line "";
    line "define internal void @x_init() {";
    line "entry:";
    line "  ret void";
    line "}"
  end;
  Buffer.contents out

let emit_program_result (p : program) : (string, string) result =
  try Ok (emit_program p) with Error msg -> Error msg

let emit_program_opt (p : program) : string option =
  match emit_program_result p with Ok s -> Some s | Error _ -> None

let emit_llvm = emit_program
