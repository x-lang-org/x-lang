(** Test suite for the OCaml XCA2 implementation.  Each section maps to a
    chapter of COMPILER_ARCHITECTURE_2026 (5.1 base, 5.2 query, 5.3 syntax,
    5.4 semantic/FIR, 5.5 MIR/Perceus, 5.6 XIR, 5.8 ABI, 5.12 driver,
    5.13 interpreter oracle, 5.14 package, 5.15 conformance). *)

open X_base

let total = ref 0
let failures = ref 0

let check (name : string) (cond : bool) : unit =
  incr total;
  if cond then Printf.printf "PASS %s\n%!" name
  else begin
    incr failures;
    Printf.printf "FAIL %s\n%!" name
  end

let check_eq_str (name : string) (expected : string) (actual : string) : unit =
  incr total;
  if expected = actual then Printf.printf "PASS %s\n%!" name
  else begin
    incr failures;
    Printf.printf "FAIL %s\n  expected: %s\n  actual:   %s\n%!" name expected
      actual
  end

let contains (haystack : string) (needle : string) : bool =
  let n = String.length needle and m = String.length haystack in
  let found = ref (n = 0) in
  if n <= m then
    for i = 0 to m - n do
      if String.sub haystack i n = needle then found := true
    done;
  !found

let find_substring (haystack : string) (needle : string) : int =
  let n = String.length needle and m = String.length haystack in
  let result = ref (-1) in
  for i = 0 to m - n do
    if !result < 0 && String.sub haystack i n = needle then result := i
  done;
  !result

(** Run a source snippet through the driver + interpreter. *)
let interp (src : string) : X_interpreter.run_result * bool =
  let s = X_driver.create_default_session () in
  ignore (X_driver.set_source s 0 src);
  let result = X_driver.check s 0 in
  let run = X_interpreter.run_program ~echo:false result.fir in
  (run, result.has_errors)

let stdout_of (run : X_interpreter.run_result) : string =
  String.concat "\n" run.outputs

let session_of (src : string) : X_driver.session =
  let s = X_driver.create_default_session () in
  ignore (X_driver.set_source s 0 src);
  s

(** ---------- 5.1 X-Base ---------- *)

let test_base () =
  let m = create_source_map () in
  add_source m 0 "a\nbc\ndef";
  check "base.line1" (line_col m 0 0 = (1, 1));
  check "base.line2" (line_col m 0 3 = (2, 2));
  check "base.line3" (line_col m 0 5 = (3, 1));
  let t = create_interner () in
  check "base.intern-same" (intern t "foo" = intern t "foo");
  check "base.intern-diff" (intern t "foo" <> intern t "bar");
  check "base.intern-name" (symbol_name t (intern t "baz") = "baz");
  check "base.hash-stable" (fnv1a "x-lang" = fnv1a "x-lang");
  check "base.hash-diff" (fnv1a "x-lang" <> fnv1a "x-lanG");
  let d =
    error_diag ~code:"E9999" ~message:"boom"
      ~span:{ file = 0; start = 2; end_ = 3 } ()
  in
  check "base.diag-json" (contains (diagnostic_to_json m d) "E9999");
  check "base.diag-has-errors" (has_errors [ d ])

(** ---------- 5.2 X-Query ---------- *)

let test_query () =
  let db = X_query.create_db () in
  ignore (X_query.set_input db "a" 1);
  let cx : X_query.cx = { X_query.cx_db = db } in
  let compute_b () =
    X_query.cx_query cx "a" (fun () -> 0) + 1
  in
  let v1 : int = X_query.query db "b" compute_b in
  check_eq_str "query.value" "2" (string_of_int v1);
  let v2 : int = X_query.query db "b" compute_b in
  check_eq_str "query.cached-value" "2" (string_of_int v2);
  check "query.zero-recompute" (X_query.compute_count db "b" = 1);
  (* unrelated input change: backdating, still no recompute *)
  ignore (X_query.set_input db "other" 99);
  let _ : int = X_query.query db "b" compute_b in
  check "query.unrelated-backdate" (X_query.compute_count db "b" = 1);
  (* dependency change: exactly one recompute *)
  ignore (X_query.set_input db "a" 10);
  let v3 : int = X_query.query db "b" compute_b in
  check_eq_str "query.recomputed-value" "11" (string_of_int v3);
  check "query.recomputed-once" (X_query.compute_count db "b" = 2);
  (* cycle detection *)
  let cycle_caught =
    try
      ignore
        (X_query.query db "x" (fun () ->
             X_query.cx_query cx "y" (fun () ->
                 X_query.cx_query cx "x" (fun () -> 0))));
      false
    with X_query.Query_error (X_query.Cycle _) -> true
  in
  check "query.cycle-detected" cycle_caught;
  (* cancellation *)
  X_query.cancel db;
  let cancel_caught =
    try
      ignore (X_query.query db "never" (fun () -> 1));
      false
    with X_query.Query_error X_query.Cancelled -> true
  in
  check "query.cancelled" cancel_caught;
  X_query.clear_cancel db

(** ---------- 5.3 X-Syntax ---------- *)

let test_syntax () =
  let src = "println(\"Hello, World!\")\n" in
  let parsed = X_syntax.parse 0 src in
  check "syntax.lossless"
    (X_syntax.validate_cst parsed.cst src = Ok ());
  check_eq_str "syntax.cst-replay" src
    (X_syntax.cst_to_string parsed.cst);
  let token_text =
    String.concat "" (List.map (fun (t : X_syntax.token) -> t.text) parsed.tokens)
  in
  check_eq_str "syntax.tokens-cover-source" src token_text;
  (* error recovery: garbage in, tree + diagnostics out, no exception *)
  let bad_src = "let = = 3 +++ } function {\n" in
  let bad = X_syntax.parse 0 bad_src in
  check "syntax.recovery-diagnostics" (bad.diagnostics <> []);
  check "syntax.recovery-lossless"
    (X_syntax.validate_cst bad.cst bad_src = Ok ());
  (* incremental: common prefix is reused *)
  let (_again, reused) =
    X_syntax.incremental_parse 0 "let a = 1\nprintln(a)\n"
      "let a = 1\nprintln(a + 1)\n"
  in
  check "syntax.incremental-prefix" (reused > 0);
  (* formatter fixed point *)
  let prog =
    "function add(a: integer, b: integer) -> integer = a + b\n\
     let x = add(1, 2)\nprintln(x)\n"
  in
  let once = X_syntax.format_program (X_syntax.parse 0 prog).items in
  let twice =
    X_syntax.format_program (X_syntax.parse 0 once).items
  in
  check_eq_str "syntax.format-fixed-point" once twice

(** ---------- 5.4 Semantic / FIR / .xif ---------- *)

let fir_of (src : string) : X_semantic.fir_program =
  let items = (X_syntax.parse 0 src).items in
  X_semantic.infer_program items

let has_code (diags : diagnostic list) (code : string) : bool =
  List.exists (fun d -> d.code = code) diags

let test_semantic () =
  let s = session_of "function id(x) { x }\n" in
  let result = X_driver.check s 0 in
  check "semantic.identity-ok" (not result.has_errors);
  check "semantic.fir-verify-clean"
    (X_semantic.verify_fir result.fir = []);
  let mismatch = session_of "let x: integer = \"hello\"\n" in
  let result2 = X_driver.check mismatch 0 in
  check "semantic.type-mismatch-E0308"
    (has_code result2.diagnostics "E0308");
  let dyn =
    session_of "let x: dynamic = 1\nlet y: integer = x\n"
  in
  let result3 = X_driver.check dyn 0 in
  check "semantic.dynamic-not-wildcard"
    (has_code result3.diagnostics "E0308");
  let occurs_src = session_of "function f(x) { x(x) }\n" in
  let result4 = X_driver.check occurs_src 0 in
  check "semantic.occurs-check" (has_code result4.diagnostics "E1003");
  let unresolved = session_of "println(nope)\n" in
  let result5 = X_driver.check unresolved 0 in
  check "semantic.unresolved-E0201" (has_code result5.diagnostics "E0201");
  let immut = session_of "let x = 1\nx = 2\n" in
  let result6 = X_driver.check immut 0 in
  check "semantic.immutable-assign" (has_code result6.diagnostics "E0309");
  (* .xif round trip *)
  let prog = fir_of "function add(a: integer, b: integer) -> integer { a + b }\n" in
  let iface = X_semantic.iface_of_fir "demo" prog in
  check "semantic.xif-magic" (iface.iface_magic = "XIF1");
  let bytes = X_semantic.encode_iface iface in
  (match X_semantic.decode_iface bytes with
   | Ok back ->
       check "semantic.xif-roundtrip"
         (back.iface_content_hash = iface.iface_content_hash
          && List.map (fun (i : X_semantic.iface_item) -> i.iface_name) back.iface_items
             = [ "add" ]);
       check "semantic.xif-json"
         (contains (X_semantic.iface_to_json back) "XIF1")
   | Error e ->
       check ("semantic.xif-decode-failed: " ^ e) false)

(** ---------- 5.5 MIR / Perceus ---------- *)

let mir_of (src : string) : X_mir.mir_program =
  X_mir.lower_program (fir_of src)

let test_mir () =
  let fib_src =
    "function fib(n: integer) -> integer {\n\
     if n < 2 { n } else { fib(n - 1) + fib(n - 2) }\n}\n"
  in
  let mir = mir_of fib_src in
  check "mir.lower-no-errors" (mir.errors = []);
  (match mir.bodies with
   | [] -> check "mir.has-body" false
   | body :: _ ->
       check "mir.ssa-verify" (X_mir.verify_mir body = []);
       let is_diamond =
         List.exists
           (fun (blk : X_mir.basic_block) ->
             match !(blk.term) with Some (X_mir.Branch _) -> true | _ -> false)
           body.blocks
       in
       check "mir.if-diamond" is_diamond;
       let has_join_arg =
         List.exists (fun (blk : X_mir.basic_block) -> blk.bargs <> []) body.blocks
       in
       check "mir.phi-block-arg" has_join_arg;
       let body', _stats = X_mir.run_perceus body in
       check "mir.perceus-ssa-still-valid" (X_mir.verify_mir body' = []);
       check "mir.perceus-rc-balanced" (X_mir.verify_rc body' = []));
  (* const fold: 1 + 2 * 3 -> 7 *)
  let const_mir =
    mir_of "function f() -> integer { 1 + 2 * 3 }\n"
  in
  (match const_mir.bodies with
   | body :: _ -> (
       match X_mir.default_pipeline true body with
       | Ok opt ->
           check "mir.const-fold-7"
             (let text = X_mir.mir_body_to_string opt in
              contains text "= 7" || contains text "return 7");
           check "mir.const-fold-verified" (X_mir.verify_mir opt = [])
       | Error _ -> check "mir.const-fold" false)
   | [] -> check "mir.const-fold" false);
  (* heap temps: dup/drop inserted, RC balanced *)
  let heap_src =
    "function f() -> integer {\n\
     let s = \"hi\"\n  let a = s\n  let b = s\n  0\n}\n"
  in
  let heap_mir = mir_of heap_src in
  (match heap_mir.bodies with
   | body :: _ ->
       let body', _ = X_mir.run_perceus body in
       let text = X_mir.mir_body_to_string body' in
       check "mir.perceus-dup-inserted" (contains text "Dup");
       check "mir.perceus-rc-balanced-heap" (X_mir.verify_rc body' = [])
   | [] -> check "mir.perceus-heap" false;
       check "mir.perceus-heap-rc" false)

(** ---------- 5.6 XIR ---------- *)

let test_xir () =
  let fib_src =
    "function fib(n: integer) -> integer {\n\
     if n < 2 { n } else { fib(n - 1) + fib(n - 2) }\n}\n"
  in
  let mir = mir_of fib_src in
  let xir = X_xir.from_mir_program mir in
  check "xir.verify-clean" (X_xir.verify_module xir = []);
  (match X_xir.apply_conversion X_xir.tier1_target xir with
   | Ok _ -> check "xir.legalize-ok" true
   | Error _ -> check "xir.legalize-ok" false);
  check "xir.prints-func"
    (contains (X_xir.module_to_string xir) "func @fib");
  (* x.target before legalisation is an error *)
  let bad_op =
    X_xir.make_op "x.target" "sse2.sqrt" [ 0 ] [ 1 ] [] []
  in
  let blk : X_xir.block =
    { blk_args = [ 0 ];
      blk_ops =
        [ bad_op;
          X_xir.make_op "x.core" "return" [ 1 ] [] [] [] ] }
  in
  let func =
    X_xir.make_op "x.core" "func" [] []
      [ ("name", "g"); ("param_values", "0") ]
      [ { reg_blocks = [ blk ] } ]
  in
  let bad_module : X_xir.module_ = { m_ops = [ func ] } in
  let errs = X_xir.verify_module bad_module in
  check "xir.target-before-legalize-error"
    (List.exists (fun e -> contains e "before legalisation") errs);
  let conv = X_xir.apply_conversion X_xir.tier1_target bad_module in
  let rejected = match conv with Error _ -> true | Ok _ -> false in
  check "xir.illegal-op-rejected" rejected

(** ---------- 5.8 ABI ---------- *)

let test_abi () =
  check "abi.layout-consistency" (X_abi.check_layouts () = Ok ());
  check "abi.xvalue-16" (X_abi.xvalue_layout.lsize = 16);
  check "abi.header-32" (X_abi.header_layout.lsize = 32);
  let wasm = X_abi.parse_triple "wasm32-wasi" in
  check "abi.wasm32-pointer" (wasm.pointer_width = 4);
  check "abi.wasm-os" (wasm.os = "wasi");
  let native = X_abi.parse_triple "x86_64-pc-linux-gnu" in
  check "abi.native-pointer" (native.pointer_width = 8);
  check "abi.c-header-asserts"
    (contains (X_abi.generate_c_header native) "_Static_assert");
  check "abi.zig-constants"
    (contains (X_abi.generate_zig_constants native) "xvalue_size = 16");
  check "abi.layout-hash-differs-across-targets"
    (X_abi.layout_hash native <> X_abi.layout_hash wasm);
  check "abi.list-layout"
    (X_abi.list_layout 8 3 =
     X_abi.list_layout 8 3
     && (X_abi.list_layout 8 3).lsize >= 32 + 8)

(** ---------- 5.12 driver / 5.13 interpreter ---------- *)

let test_driver_interp () =
  let run_src src = fst (interp src) in
  check_eq_str "interp.hello" "Hello, World!"
    (stdout_of (run_src "println(\"Hello, World!\")\n"));
  check_eq_str "interp.add" "8"
    (stdout_of (run_src "let a = 3\nlet b = 5\nprintln(a + b)\n"));
  check_eq_str "interp.fib10" "55"
    (stdout_of
       (run_src
          "function fib(n: integer) -> integer {\n\
           if n < 2 { n } else { fib(n - 1) + fib(n - 2) }\n}\n\
           println(fib(10))\n"));
  check_eq_str "interp.while-sum" "15"
    (stdout_of
       (run_src
          "let mutable total = 0\nlet mutable i = 1\n\
           while i <= 5 { total += i\ni += 1 }\nprintln(total)\n"));
  check_eq_str "interp.closure-counter" "1\n2"
    (stdout_of
       (run_src
          "function makeCounter() {\n\
           let mutable count = 0\n\
           function() { count = count + 1\ncount }\n}\n\
           let counter = makeCounter()\n\
           println(counter())\nprintln(counter())\n"));
  check_eq_str "interp.match-option" "42"
    (stdout_of
       (run_src
          "enum Option<T> { Some(T) None }\n\
           let x = Option.Some(42)\n\
           when x is {\n  Option.Some(v) => println(v)\n\
           Option.None => println(0)\n}\n"));
  check_eq_str "interp.for-range" "55"
    (stdout_of
       (run_src
          "let mutable total = 0\nfor i in 1..=10 { total += i }\n\
           println(total)\n"));
  check_eq_str "interp.string-concat-int" "n=7"
    (stdout_of (run_src "let n = 7\nprintln(\"n=\" + n)\n"));
  let (_run, has_errors) = interp "let x: integer = \"s\"\n" in
  check "interp.type-error-blocks-run" has_errors;
  (* query-backed session: second check recomputes nothing *)
  let s = session_of "function fib(n: integer) -> integer { n }\n" in
  ignore (X_driver.check s 0);
  let fir_count1 = X_driver.compute_count s "fir:0" in
  ignore (X_driver.check s 0);
  check "driver.second-check-cached"
    (fir_count1 = 1 && X_driver.compute_count s "fir:0" = 1);
  ignore
    (X_driver.set_source s 0 "function fib(n: integer) -> integer { n + 1 }\n");
  ignore (X_driver.check s 0);
  check "driver.edit-recomputes"
    (X_driver.compute_count s "fir:0" = 2);
  (* definition lookup *)
  let src2 = "function foo(x: integer) -> integer { x }\nlet y = foo(1)\n" in
  let s2 = session_of src2 in
  let pos = find_substring src2 "foo(1)" in
  check "driver.definition-at"
    (X_driver.definition_at s2 0 pos = Some "foo");
  (* emit paths *)
  check "driver.emit-fir"
    (match X_driver.emit s2 0 X_driver.Emit_fir with
     | Ok t -> contains t "foo"
     | Error _ -> false);
  check "driver.emit-mir"
    (match X_driver.emit s2 0 X_driver.Emit_mir with
     | Ok t -> contains t "fn foo"
     | Error _ -> false)

(** ---------- 5.7 backends ---------- *)

let test_codegen () =
  let s =
    session_of
      "function fib(n: integer) -> integer {\n\
       if n < 2 { n } else { fib(n - 1) + fib(n - 2) }\n}\n"
  in
  (match X_driver.compile_emit s 0 "c" with
   | Ok text ->
       check "codegen.c-fib" (contains text "int64_t fib");
       check "codegen.c-goto" (contains text "goto bb")
   | Error e -> check ("codegen.c-fib: " ^ e) false);
  (match X_driver.compile_emit s 0 "llvm" with
   | Ok text ->
       check "codegen.llvm-define" (contains text "define i64 @fib");
       check "codegen.llvm-phi" (contains text "phi i64")
   | Error e -> check ("codegen.llvm: " ^ e) false);
  (match X_driver.compile_emit s 0 "js" with
   | Ok text ->
       check "codegen.js-function" (contains text "function fib");
       check "codegen.js-state-machine" (contains text "switch (pc)")
   | Error e -> check ("codegen.js: " ^ e) false);
  (match X_driver.compile_emit s 0 "zig" with
   | Ok text -> check "codegen.zig-emits" (contains text "fn fib")
   | Error e -> check ("codegen.zig: " ^ e) false);
  (match X_driver.compile_emit s 0 "llvm-wasm" with
   | Ok _ -> check "codegen.unknown-backend" false
   | Error _ -> check "codegen.unknown-backend" true);
  (* wasm is a target of the LLVM backend, not a backend (ADR-013) *)
  let wasm = X_abi.parse_triple "wasm32-wasi" in
  let s2 =
    X_driver.create_session
      { X_driver.default_config with target = wasm }
  in
  ignore
    (X_driver.set_source s2 0
       "function fib(n: integer) -> integer {\n\
        if n < 2 { n } else { fib(n - 1) + fib(n - 2) }\n}\n");
  (match X_driver.compile_emit s2 0 "llvm" with
   | Ok text ->
       check "codegen.llvm-wasm-target"
         (contains text "wasm32-wasi")
   | Error e -> check ("codegen.llvm-wasm-target: " ^ e) false)

(** ---------- 5.14 package ---------- *)

let test_package () =
  let toml =
    "[package]\nname = \"app\"\nversion = \"0.1.0\"\nedition = \"2026\"\n\n\
     [dependencies]\nhttp = { path = \"../http\" }\n\n\
     [workspace]\nmembers = [\"crates/*\"]\n"
  in
  let pkg = X_package.parse_x_toml toml in
  check_eq_str "package.name" "app" pkg.pkg_name;
  check_eq_str "package.version" "0.1.0" pkg.pkg_version;
  check "package.members" (pkg.pkg_members = [ "crates/*" ]);
  check "package.deps"
    (List.exists (fun (n, _) -> n = "http") pkg.pkg_dependencies);
  let key1 =
    X_package.package_cache_key "ocaml-5.2" (X_abi.host_target ()) "release"
      "let a = 1" []
  in
  let key2 =
    X_package.package_cache_key "ocaml-5.2" (X_abi.host_target ()) "release"
      "let a = 1" []
  in
  let key3 =
    X_package.package_cache_key "ocaml-5.2" (X_abi.host_target ()) "release"
      "let a = 2" []
  in
  check "package.cache-key-stable" (key1 = key2);
  check "package.cache-key-source-sensitive" (key1 <> key3);
  let lock =
    X_package.generate_lockfile
      [ { lock_name = "b"; lock_version = "1.0"; lock_hash = "h2" };
        { lock_name = "a"; lock_version = "2.0"; lock_hash = "h1" } ]
  in
  let parsed = X_package.parse_lockfile lock in
  check "package.lock-roundtrip-sorted"
    (List.map (fun (e : X_package.lock_entry) -> e.lock_name) parsed = [ "a"; "b" ]);
  let tmp_base =
    try Sys.getenv "TEMP" with Not_found -> "/tmp"
  in
  let dir =
    Filename.concat tmp_base
      "x_ocaml_cache_test"
  in
  ignore (X_package.cache_put dir "key123" "payload");
  check_eq_str "package.cache-put-get" "payload"
    (match X_package.cache_get dir "key123" with Some v -> v | None -> "");
  check "package.cache-miss" (X_package.cache_get dir "nope" = None)

(** ---------- 5.15 conformance ---------- *)

let test_conformance () =
  let suite = X_conformance.run_suite X_conformance.default_cases in
  check "conformance.all-pass"
    (suite.sr_failed = 0 && suite.sr_total = suite.sr_passed);
  check "conformance.type-error-diagnostic"
    (X_conformance.expect_diagnostic
       "let x: integer = \"hello\"\n" "E0308")

(** ---------- benchmark-subset features: loops, match, lists, print ---------- *)

let test_benchmarks_subset () =
  let src =
    "enum Opt { Some(integer) None }\n\
     function main() -> integer {\n\
     let mutable xs = []\n\
     xs.push(1.0)\n\
     xs.push(2.0)\n\
     let mutable s = 0.0\n\
     let mutable i = 0\n\
     while i < xs.length { s = s + xs[i]\n\
     i = i + 1 }\n\
     when Opt.Some(1) is { Opt.Some(v) => println(v) Opt.None => println(0) }\n\
     println(s)\n\
     0\n\
     }\n"
  in
  let session = session_of src in
  let result = X_driver.check session 0 in
  check "bench-subset.check-clean" (not result.has_errors);
  let mir = X_driver.query_mir session 0 in
  check "bench-subset.mir-no-lowering-errors" (mir.errors = []);
  check "bench-subset.mir-verifies"
    (List.for_all (fun b -> X_mir.verify_mir b = []) mir.bodies);
  (match X_driver.query_xir session 0 with
   | Ok _ -> check "bench-subset.xir-ok" true
   | Error _ -> check "bench-subset.xir-ok" false);
  (match X_driver.compile_emit session 0 "c" with
   | Ok text -> check "bench-subset.c-uses-list-runtime" (contains text "xlistf_push")
   | Error _ -> check "bench-subset.c-uses-list-runtime" false);
  (* the x86-64 native backend: a freestanding static ELF executable *)
  (match X_driver.compile_emit session 0 "x86" with
   | Ok bytes ->
       let le16 off =
         Char.code bytes.[off]
         lor (Char.code bytes.[off + 1] lsl 8)
       in
       let le64 off =
         let v = ref 0L in
         for i = 7 downto 0 do
           v := Int64.logor (Int64.shift_left !v 8)
                  (Int64.of_int (Char.code bytes.[off + i]))
         done;
         !v
       in
       check "bench-subset.x86-elf-executable"
         (String.length bytes > 512
          && String.starts_with ~prefix:"\127ELF" bytes
          && le16 16 = 2 (* ET_EXEC *)
          && le16 18 = 62 (* EM_X86_64 *)
          && le64 24 = 0x401000L (* e_entry *)
          && le64 32 = 64L (* e_phoff *)
          && le64 56 = 1L (* e_phnum *));
       (* no libc symbol names may leak into the artifact *)
       let has_needle needle =
         let n = String.length needle in
         let rec go i =
           i + n <= String.length bytes
           && (String.sub bytes i n = needle || go (i + 1))
         in
         n = 0 || go 0
       in
       check "bench-subset.x86-freestanding"
         (not (has_needle "malloc\000")
          && not (has_needle "printf\000")
          && not (has_needle "xrt_"))
   | Error _ ->
       check "bench-subset.x86-elf-executable" false;
       check "bench-subset.x86-freestanding" false);
  let run = X_interpreter.run_program ~echo:false result.fir in
  check_eq_str "bench-subset.interp-output" "1\n3" (stdout_of run);
  (* print pieces accumulate into one line until println *)
  let (run2, _) =
    interp "function main() -> integer { print(\"a\")\nprint(1)\nprintln(\"b\")\n0 }\n"
  in
  check_eq_str "bench-subset.print-pieces" "a1b" (stdout_of run2)

let () =
  test_base ();
  test_query ();
  test_syntax ();
  test_semantic ();
  test_mir ();
  test_xir ();
  test_abi ();
  test_driver_interp ();
  test_codegen ();
  test_package ();
  test_conformance ();
  test_benchmarks_subset ();
  Printf.printf "\n%d/%d tests passed\n" (!total - !failures) !total;
  if !failures > 0 then exit 1
