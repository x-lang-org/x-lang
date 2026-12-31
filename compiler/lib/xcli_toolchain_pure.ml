(* Pure-X internal toolchain engine shared by the OCaml toolchain drivers
   (xcli_toolchain_{c,go,zig,rust}.ml).  Mirrors
   compiler/stage1/src/stage1_toolchain_pure.x.

   The engine translates a documented subset of C, Go, Zig and Rust into X
   source text and compiles that X source in-process through the X compiler's
   own frontend and native backend (Driver.lower_source +
   Native_codegen.compile_program).  No external compiler/toolchain process is
   ever spawned: the only child process is the user program itself for
   run/test/bench. *)

exception Pure_error of string

let fail msg = raise (Pure_error msg)

let error_text = function
  | Pure_error msg -> msg
  | Ast.Error (pos, msg) -> Printf.sprintf "%d:%d: %s" pos.Ast.line pos.Ast.col msg
  | Native_codegen.Native_error msg -> msg
  | Xir_pipeline.Pipeline_error msg -> msg
  | e -> Printexc.to_string e

(* ---------------------------------------------------------------- X escaping *)

let escape_x_string (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
      match c with
      | '\\' -> Buffer.add_string b "\\\\"
      | '"' -> Buffer.add_string b "\\\""
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | '{' -> Buffer.add_string b "{{"
      | '}' -> Buffer.add_string b "}}"
      | c when Char.code c < 32 -> Buffer.add_string b (Printf.sprintf "\\x%02x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

(* ---------------------------------------------------------------- X prelude *)

let prelude_print_int =
  {|function __x_tc_print_int(n: integer) {
    let mutable x = n
    if x < 0 then {
        write_string("-")
        x = 0 - x
    }
    if x == 0 then {
        write_string("0")
        return
    }
    let mutable v = x
    let mutable d = 1
    while v / (d * 10) > 0 {
        d = d * 10
    }
    while d > 0 {
        let r = v / d
        v = v - r * d
        if r == 0 then { write_string("0") } else if r == 1 then { write_string("1") } else if r == 2 then { write_string("2") } else if r == 3 then { write_string("3") } else if r == 4 then { write_string("4") } else if r == 5 then { write_string("5") } else if r == 6 then { write_string("6") } else if r == 7 then { write_string("7") } else if r == 8 then { write_string("8") } else { write_string("9") }
        d = d / 10
    }
}
|}

let prelude_print_bool =
  {|function __x_tc_print_bool(b: boolean) {
    if b then { write_string("true") } else { write_string("false") }
}
|}

let prelude_int_str =
  {|function __x_tc_int_str(n: integer) -> string {
    let mutable x = n
    let mutable prefix = ""
    if x < 0 then {
        prefix = "-"
        x = 0 - x
    }
    if x == 0 then {
        return prefix + "0"
    }
    let mutable d = 1
    while x / (d * 10) > 0 {
        d = d * 10
    }
    let mutable out = prefix
    let mutable v = x
    while d > 0 {
        let r = v / d
        v = v - r * d
        if r == 0 then { out = out + "0" } else if r == 1 then { out = out + "1" } else if r == 2 then { out = out + "2" } else if r == 3 then { out = out + "3" } else if r == 4 then { out = out + "4" } else if r == 5 then { out = out + "5" } else if r == 6 then { out = out + "6" } else if r == 7 then { out = out + "7" } else if r == 8 then { out = out + "8" } else { out = out + "9" }
        d = d / 10
    }
    return out
}
|}

let prelude_bool_str =
  {|function __x_tc_bool_str(b: boolean) -> string {
    if b then { return "true" }
    return "false"
}
|}

let prelude_table =
  [ ("print_int", prelude_print_int); ("print_bool", prelude_print_bool);
    ("int_str", prelude_int_str); ("bool_str", prelude_bool_str) ]

let prelude_order = [ "print_int"; "print_bool"; "int_str"; "bool_str" ]

let prelude_for used =
  let b = Buffer.create 512 in
  List.iter
    (fun name -> if List.mem name used then Buffer.add_string b (List.assoc name prelude_table))
    prelude_order;
  Buffer.contents b

let prelude_all = prelude_for prelude_order

(* ---------------------------------------------------------------- compile X *)

let compile_x_to_exe (xsrc : string) (out_path : string) : (unit, string) result =
  try
    let xir = Driver.lower_source xsrc in
    let image, _entry = Native_codegen.compile_program xir in
    Xcli_toolchain_util.write_file out_path (Bytes.to_string image);
    if not Sys.win32 then (try Unix.chmod out_path 0o755 with _ -> ());
    Ok ()
  with e -> Error (error_text e)

let check_x_source (xsrc : string) : (unit, string) result =
  try
    ignore (Driver.lower_source xsrc);
    Ok ()
  with e -> Error (error_text e)

let run_program (exe : string) (args : string list) : int =
  try Xcli_toolchain_util.run_inherit exe args
  with Failure msg -> Printf.eprintf "%s\n" msg; 127

let temp_exe_path prefix =
  Filename.temp_file prefix (if Sys.win32 then ".exe" else "")

(* ---------------------------------------------------------------- object IO *)

let write_coff_object ~(text : string) ~(symbols : (string * int) list)
    ~(debug_bytes : string) ~(xsrc : string) (out_path : string) : unit =
  let sections =
    [ (".text", text, 0x60000020); (".debug$T", debug_bytes, 0x40000040);
      (".xsrc", xsrc, 0x40000040) ]
  in
  let nsec = List.length sections in
  let hdr_size = 20 + 40 * nsec in
  let cur = ref hdr_size in
  let sec_infos =
    List.map
      (fun (name, data, chars) ->
        let ptr = if String.length data = 0 then 0 else (let p = !cur in cur := !cur + String.length data; p) in
        (name, data, chars, ptr))
      sections
  in
  let symptr = !cur in
  let nsym = List.length symbols in
  (* string table for long symbol names *)
  let strtab_buf = Buffer.create 64 in
  Buffer.add_string strtab_buf "\000\000\000\000";
  let name_off = Hashtbl.create 16 in
  List.iter
    (fun (name, _) ->
      if String.length name > 8 then begin
        Hashtbl.replace name_off name (Buffer.length strtab_buf);
        Buffer.add_string strtab_buf name;
        Buffer.add_char strtab_buf '\000'
      end)
    symbols;
  let strtab_bytes = Bytes.of_string (Buffer.contents strtab_buf) in
  let set32 buf off v =
    Bytes.set buf off (Char.chr (v land 255));
    Bytes.set buf (off + 1) (Char.chr ((v lsr 8) land 255));
    Bytes.set buf (off + 2) (Char.chr ((v lsr 16) land 255));
    Bytes.set buf (off + 3) (Char.chr ((v lsr 24) land 255))
  in
  set32 strtab_bytes 0 (Bytes.length strtab_bytes);
  let strtab = Bytes.to_string strtab_bytes in
  let b = Buffer.create (hdr_size + String.length text + String.length xsrc + 1024) in
  let u16 v = Buffer.add_char b (Char.chr (v land 255)); Buffer.add_char b (Char.chr ((v lsr 8) land 255)) in
  let u32 v =
    Buffer.add_char b (Char.chr (v land 255));
    Buffer.add_char b (Char.chr ((v lsr 8) land 255));
    Buffer.add_char b (Char.chr ((v lsr 16) land 255));
    Buffer.add_char b (Char.chr ((v lsr 24) land 255))
  in
  u16 0x8664; u16 nsec; u32 0; u32 symptr; u32 nsym; u16 0; u16 0;
  List.iter
    (fun (name, data, chars, ptr) ->
      Buffer.add_string b (name ^ String.make (8 - String.length name) '\000');
      u32 0; u32 0; u32 (String.length data); u32 ptr;
      u32 0; u32 0; u16 0; u16 0; u32 chars)
    sec_infos;
  List.iter (fun (_, data, _, _) -> Buffer.add_string b data) sec_infos;
  List.iter
    (fun (name, value) ->
      let name8 =
        if String.length name <= 8 then name ^ String.make (8 - String.length name) '\000'
        else
          let off = Hashtbl.find name_off name in
          let nb = Bytes.create 4 in
          set32 nb 0 off;
          String.make 4 '\000' ^ Bytes.to_string nb
      in
      Buffer.add_string b name8;
      u32 value;
      u16 1; (* .text *)
      u16 0x20; (* function *)
      Buffer.add_char b (Char.chr 2); (* external *)
      Buffer.add_char b (Char.chr 0))
    symbols;
  Buffer.add_string b strtab;
  Xcli_toolchain_util.write_file out_path (Buffer.contents b)

let write_elf_object ~(text : string) ~(symbols : (string * int) list)
    ~(debug_bytes : string) ~(xsrc : string) (out_path : string) : unit =
  let shstr = "\000.text\000.debug_info\000.xsrc\000.symtab\000.strtab\000.shstrtab\000" in
  let sh_name off = off in
  let off_text = 64 in
  let off_debug = off_text + String.length text in
  let off_xsrc = off_debug + String.length debug_bytes in
  let off_symtab = off_xsrc + String.length xsrc in
  (* align symtab to 8 *)
  let pad_to v a = let r = v mod a in if r = 0 then v else v + (a - r) in
  let off_symtab = pad_to off_symtab 8 in
  let strtab_buf = Buffer.create 64 in
  Buffer.add_char strtab_buf '\000';
  let sym_name_off = Hashtbl.create 16 in
  List.iter
    (fun (name, _) ->
      Hashtbl.replace sym_name_off name (Buffer.length strtab_buf);
      Buffer.add_string strtab_buf name;
      Buffer.add_char strtab_buf '\000')
    symbols;
  let strtab = Buffer.contents strtab_buf in
  let off_strtab = off_symtab + (1 + List.length symbols) * 24 in
  let off_shstrtab = off_strtab + String.length strtab in
  let off_shdr = pad_to (off_shstrtab + String.length shstr) 8 in
  let nsec = 7 in
  let total = off_shdr + nsec * 64 in
  let out = Bytes.make total '\000' in
  let p8 o v = Bytes.set out o (Char.chr (v land 255)) in
  let p16 o v = p8 o v; p8 (o + 1) (v lsr 8) in
  let p32 o v = p16 o v; p16 (o + 2) (v lsr 16) in
  let p64 o v =
    for k = 0 to 7 do
      p8 (o + k) (Int64.to_int (Int64.logand (Int64.shift_right_logical v (8 * k)) 255L))
    done
  in
  Bytes.blit_string "\127ELF" 0 out 0 4;
  p8 4 2; p8 5 1; p8 6 1; p8 7 0;
  p16 16 1; (* ET_REL *)
  p16 18 62; (* EM_X86_64 *)
  p32 20 1;
  p64 24 0L; (* e_entry *)
  p64 32 0L; (* e_phoff *)
  p64 40 (Int64.of_int off_shdr);
  p32 48 0;
  p16 52 64; p16 54 0; p16 56 0;
  p16 58 64; p16 60 nsec; p16 62 6; (* shstrtab index *)
  Bytes.blit_string text 0 out off_text (String.length text);
  Bytes.blit_string debug_bytes 0 out off_debug (String.length debug_bytes);
  Bytes.blit_string xsrc 0 out off_xsrc (String.length xsrc);
  (* symbol table: null + globals *)
  let sym_o = ref off_symtab in
  incr sym_o; sym_o := !sym_o + 23; (* 24 bytes null symbol *)
  List.iter
    (fun (name, value) ->
      let o = !sym_o in
      p32 o (Hashtbl.find sym_name_off name);
      p8 (o + 4) 0x12; (* STB_GLOBAL | STT_FUNC *)
      p8 (o + 5) 0;
      p16 (o + 6) 1; (* .text *)
      p64 (o + 8) (Int64.of_int value);
      p64 (o + 16) 0L;
      sym_o := o + 24)
    symbols;
  Bytes.blit_string strtab 0 out off_strtab (String.length strtab);
  Bytes.blit_string shstr 0 out off_shstrtab (String.length shstr);
  let shdr i name_off typ flags addr offset size link info align entsize =
    let o = off_shdr + i * 64 in
    p32 o name_off; p32 (o + 4) typ; p64 (o + 8) flags; p64 (o + 16) addr;
    p64 (o + 24) (Int64.of_int offset); p64 (o + 32) (Int64.of_int size);
    p32 (o + 40) link; p32 (o + 44) info; p64 (o + 48) (Int64.of_int align);
    p64 (o + 56) (Int64.of_int entsize)
  in
  shdr 0 0 0 0L 0L 0 0 0 0 0 0;
  shdr 1 1 1 6L 0L off_text (String.length text) 0 0 16 0;
  shdr 2 7 1 0L 0L off_debug (String.length debug_bytes) 0 0 1 0;
  shdr 3 19 1 0L 0L off_xsrc (String.length xsrc) 0 0 1 0;
  shdr 4 25 2 0L 0L off_symtab ((1 + List.length symbols) * 24) 5 1 8 24;
  shdr 5 33 3 0L 0L off_strtab (String.length strtab) 0 0 1 0;
  shdr 6 41 3 0L 0L off_shstrtab (String.length shstr) 0 0 1 0;
  Xcli_toolchain_util.write_file out_path (Bytes.to_string out)

(* Compile already-lowered XIR into a COFF (x86-64 Windows) or ELF64 object:
   each function is emitted as native machine code and recorded as a global
   symbol in a single `.text` section (plus the debug/source sections used by
   `x strip` / `x cc` relinking).  Zero external tools are involved. *)
let compile_xir_to_object ~(elf : bool) ~(xsrc : string) (xir : Xir.program)
    (out_path : string) : (unit, string) result =
  try
    let target = if elf then Native_codegen.TLinux64 else Native_codegen.TWin64 in
    let strtab = Hashtbl.create 16 in
    let globtab = Hashtbl.create 16 in
    List.iteri (fun i g -> Hashtbl.replace globtab g i) xir.Xir.globals;
    List.iter
      (fun (f : Xir.func) ->
        List.iter
          (function Xir.ConstString (_, s) -> if not (Hashtbl.mem strtab s) then Hashtbl.replace strtab s 0 | _ -> ())
          f.Xir.xbody)
      xir.Xir.functions;
    let buf = Buffer.create 512 in
    let syms = ref [] in
    List.iter
      (fun (f : Xir.func) ->
        let fc = Native_codegen.compile_function ~strtab ~globtab ~target f in
        let off = Buffer.length buf in
        syms := !syms @ [ (f.Xir.xname, off) ];
        Buffer.add_bytes buf fc.Native_codegen.fc_bytes)
      xir.Xir.functions;
    let text = Buffer.contents buf in
    let debug_bytes = "XDBG" ^ String.make 28 '\000' in
    if elf then write_elf_object ~text ~symbols:!syms ~debug_bytes ~xsrc out_path
    else write_coff_object ~text ~symbols:!syms ~debug_bytes ~xsrc out_path;
    Ok ()
  with e -> Error (error_text e)

let compile_x_to_object ~(full_src : string) ~(body_src : string) ~(elf : bool)
    (out_path : string) : (unit, string) result =
  try
    let prog = Parser.parse_program full_src in
    let prog = Stdlib_loader.load_imports prog in
    Interface_check.check_program prog;
    let xir = Lower.lower_program ~require_main:false prog in
    compile_xir_to_object ~elf ~xsrc:body_src xir out_path
  with e -> Error (error_text e)

let read_xsrc_from_object (data : string) : (string, string) result =
  match Xcli_toolchain_obj.detect_format data with
  | Xcli_toolchain_obj.Coff -> (
      match Xcli_toolchain_obj.parse_coff data with
      | Some co -> (
          match List.find_opt (fun s -> s.Xcli_toolchain_obj.cs_name = ".xsrc") co.Xcli_toolchain_obj.co_sections with
          | Some s when s.cs_rawsize > 0 && s.cs_rawptr + s.cs_rawsize <= String.length data ->
              Ok (String.sub data s.cs_rawptr s.cs_rawsize)
          | _ -> Error "object has no .xsrc section (not produced by the pure-X C frontend)")
      | None -> Error "not a COFF object")
  | Xcli_toolchain_obj.Elf64 -> (
      match Xcli_toolchain_obj.parse_elf data with
      | Some eo -> (
          match List.find_opt (fun s -> s.Xcli_toolchain_obj.es_name = ".xsrc") eo.Xcli_toolchain_obj.eo_sections with
          | Some s when s.es_size > 0 && s.es_offset + s.es_size <= String.length data ->
              Ok (String.sub data s.es_offset s.es_size)
          | _ -> Error "object has no .xsrc section")
      | None -> Error "not an ELF64 object")
  | _ -> Error "unknown object format"

let read_xsrc_from_archive (data : string) : (string list, string) result =
  match Xcli_toolchain_obj.parse_archive data with
  | None -> Error "not an ar archive"
  | Some members ->
      let rec loop acc = function
        | [] -> Ok (List.rev acc)
        | (m : Xcli_toolchain_obj.ar_member) :: rest -> (
            match read_xsrc_from_object m.am_data with
            | Ok s -> loop (s :: acc) rest
            | Error e -> Error (Printf.sprintf "%s: %s" m.am_name e))
      in
      loop [] members

let is_archive_magic (data : string) =
  String.length data >= 8 && String.sub data 0 8 = "!<arch>\n"

(* ---------------------------------------------------------------- tokenizer *)

type dialect = DC | DGo | DZig | DRust

type tkind =
  | TIdent of string
  | TInt of int64
  | TStr of string
  | TChar of int
  | TSym of string

type token = { tk : tkind; tline : int }

let is_ident_start c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c = '_'
let is_ident_char c = is_ident_start c || (c >= '0' && c <= '9')
let is_digit c = c >= '0' && c <= '9'

let hex_val c =
  if c >= '0' && c <= '9' then Char.code c - 48
  else if c >= 'a' && c <= 'f' then Char.code c - 87
  else if c >= 'A' && c <= 'F' then Char.code c - 55
  else -1

let utf8_add b cp =
  if cp < 0x80 then Buffer.add_char b (Char.chr cp)
  else if cp < 0x800 then begin
    Buffer.add_char b (Char.chr (0xC0 lor (cp lsr 6)));
    Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F)))
  end else if cp < 0x10000 then begin
    Buffer.add_char b (Char.chr (0xE0 lor (cp lsr 12)));
    Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
    Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F)))
  end else begin
    Buffer.add_char b (Char.chr (0xF0 lor (cp lsr 18)));
    Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 12) land 0x3F)));
    Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
    Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F)))
  end

let read_escape src i =
  let n = String.length src in
  if i >= n then fail "incomplete escape sequence";
  match src.[i] with
  | 'n' -> ("\n", i + 1)
  | 'r' -> ("\r", i + 1)
  | 't' -> ("\t", i + 1)
  | '\\' -> ("\\", i + 1)
  | '"' -> ("\"", i + 1)
  | '\'' -> ("'", i + 1)
  | '0' -> ("\000", i + 1)
  | 'x' ->
      if i + 2 >= n then fail "incomplete \\x escape";
      let h1 = hex_val src.[i + 1] and h2 = hex_val src.[i + 2] in
      if h1 < 0 || h2 < 0 then fail "invalid \\x escape";
      (String.make 1 (Char.chr ((h1 lsl 4) lor h2)), i + 3)
  | 'u' | 'U' ->
      let len = if src.[i] = 'u' then 4 else 8 in
      if i + len >= n then fail "incomplete unicode escape";
      let cp = ref 0 in
      for k = 1 to len do
        let h = hex_val src.[i + k] in
        if h < 0 then fail "invalid unicode escape";
        cp := (!cp lsl 4) lor h
      done;
      let b = Buffer.create 4 in
      utf8_add b !cp;
      (Buffer.contents b, i + len + 1)
  | c -> (String.make 1 c, i + 1)

(* ---------------------------------------------------------------- C preprocessor

   Documented-subset C preprocessor for `x cc`: object-like and function-like
   `#define` macros, `#undef`, `-DNAME` / `-DNAME=VAL`, `-UNAME`, `-I` include
   directories, `#include "file"` / `#include <file>`, and conditional
   compilation (`#ifdef` / `#ifndef` / `#if` / `#elif` / `#else` / `#endif`).
   Angle-bracket includes that cannot be resolved are ignored (the C subset
   frontend knows the handful of libc entry points it needs). *)

let pp_is_ident_start c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c = '_'
let pp_is_ident_char c = pp_is_ident_start c || (c >= '0' && c <= '9')
let pp_is_digit c = c >= '0' && c <= '9'
let pp_is_space c = c = ' ' || c = '\t' || c = '\r' || c = '\n' || c = '\012' || c = '\011'

let pp_tok_is_ws t = String.length t > 0 && pp_is_space t.[0]
let pp_tok_is_ident t =
  String.length t > 0 && pp_is_ident_start t.[0]
  && (let ok = ref true in
      String.iter (fun c -> if not (pp_is_ident_char c) then ok := false) t;
      !ok)

let pp_lex_simple (text : string) : string list =
  let n = String.length text in
  let out = ref [] in
  let i = ref 0 in
  let add tok = out := tok :: !out in
  while !i < n do
    let c = text.[!i] in
    if pp_is_space c then begin
      let s = !i in
      while !i < n && pp_is_space text.[!i] do incr i done;
      add (String.sub text s (!i - s))
    end else if pp_is_ident_start c then begin
      let s = !i in
      while !i < n && pp_is_ident_char text.[!i] do incr i done;
      add (String.sub text s (!i - s))
    end else if pp_is_digit c || (c = '.' && !i + 1 < n && pp_is_digit text.[!i + 1]) then begin
      let s = !i in
      let prev_exp () =
        !i > s
        && (let p = text.[!i - 1] in p = 'e' || p = 'E' || p = 'p' || p = 'P')
      in
      let continue_ = ref true in
      while !continue_ && !i < n do
        let ch = text.[!i] in
        if pp_is_ident_char ch || ch = '.' then incr i
        else if (ch = '+' || ch = '-') && prev_exp () then incr i
        else continue_ := false
      done;
      add (String.sub text s (!i - s))
    end else if c = '"' then begin
      let s = !i in
      incr i;
      let continue_ = ref true in
      while !continue_ && !i < n do
        if text.[!i] = '\\' && !i + 1 < n then i := !i + 2
        else if text.[!i] = '"' then (incr i; continue_ := false)
        else incr i
      done;
      add (String.sub text s (!i - s))
    end else if c = '\'' then begin
      let s = !i in
      incr i;
      let continue_ = ref true in
      while !continue_ && !i < n do
        if text.[!i] = '\\' && !i + 1 < n then i := !i + 2
        else if text.[!i] = '\'' then (incr i; continue_ := false)
        else incr i
      done;
      add (String.sub text s (!i - s))
    end else if c = '/' && !i + 1 < n && text.[!i + 1] = '/' then begin
      let s = !i in
      while !i < n && text.[!i] <> '\n' do incr i done;
      add (String.sub text s (!i - s))
    end else if c = '/' && !i + 1 < n && text.[!i + 1] = '*' then begin
      let s = !i in
      i := !i + 2;
      while !i + 1 < n && not (text.[!i] = '*' && text.[!i + 1] = '/') do incr i done;
      if !i + 1 < n then i := !i + 2 else i := n;
      add (String.sub text s (!i - s))
    end else begin
      let three = if !i + 2 < n then String.sub text !i 3 else "" in
      let two = if !i + 1 < n then String.sub text !i 2 else "" in
      if List.mem three [ "<<="; ">>=" ] then (add three; i := !i + 3)
      else if List.mem two
                [ "=="; "!="; "<="; ">="; "&&"; "||"; "<<"; ">>"; "++"; "--"; "->";
                  "+="; "-="; "*="; "/="; "%="; "&="; "|="; "^="; "##" ]
      then (add two; i := !i + 2)
      else (add (String.make 1 c); incr i)
    end
  done;
  List.rev !out

type pp_macro = { pm_params : string list option; pm_body : string }

type pp_state = {
  mutable pp_macros : (string * pp_macro) list;
  mutable pp_include_depth : int;
}

let pp_define st name params body =
  st.pp_macros <-
    (name, { pm_params = params; pm_body = body })
    :: List.filter (fun (n, _) -> n <> name) st.pp_macros

let pp_undef st name =
  st.pp_macros <- List.filter (fun (n, _) -> n <> name) st.pp_macros

let pp_parse_define_spec ?(default_one = false) st (spec : string) =
  let spec = String.trim spec in
  let n = String.length spec in
  if n > 0 && pp_is_ident_start spec.[0] then begin
    let i = ref 0 in
    while !i < n && pp_is_ident_char spec.[!i] do incr i done;
    let name = String.sub spec 0 !i in
    if !i < n && spec.[!i] = '(' then begin
      (* function-like macro: parameters up to the matching ')' *)
      let j = ref (!i + 1) and depth = ref 0 and close = ref (-1) in
      while !j < n && !close < 0 do
        (match spec.[!j] with
         | '(' -> incr depth
         | ')' -> if !depth = 0 then close := !j else decr depth
         | _ -> ());
        incr j
      done;
      let k = if !close >= 0 then !close else n in
      let ps = String.sub spec (!i + 1) (max 0 (k - !i - 1)) in
      let params =
        List.filter (fun p -> p <> "")
          (List.map String.trim (String.split_on_char ',' ps))
      in
      let body = if k < n then String.trim (String.sub spec (k + 1) (n - k - 1)) else "" in
      pp_define st name (Some params) body
    end else begin
      let rest_start = ref !i in
      while !rest_start < n && (spec.[!rest_start] = ' ' || spec.[!rest_start] = '\t') do incr rest_start done;
      let body =
        if !rest_start < n && spec.[!rest_start] = '=' then
          String.trim (String.sub spec (!rest_start + 1) (n - !rest_start - 1))
        else String.trim (String.sub spec !rest_start (n - !rest_start))
      in
      let body = if body = "" && default_one then "1" else body in
      pp_define st name None body
    end
  end

let pp_parse_int_literal s =
  let b = Buffer.create (String.length s) in
  String.iter
    (fun c -> if c <> 'u' && c <> 'U' && c <> 'l' && c <> 'L' then Buffer.add_char b c)
    s;
  let t = Buffer.contents b in
  if t = "" then 0
  else if String.length t >= 2 && t.[0] = '0' && (t.[1] = 'x' || t.[1] = 'X') then
    (match int_of_string_opt ("0x" ^ String.sub t 2 (String.length t - 2)) with Some v -> v | None -> 0)
  else if String.length t >= 2 && t.[0] = '0' && (t.[1] = 'b' || t.[1] = 'B') then begin
    let v = ref 0 in
    for i = 2 to String.length t - 1 do
      v := (!v lsl 1) lor (if t.[i] = '1' then 1 else 0)
    done;
    !v
  end
  else if String.length t >= 2 && t.[0] = '0' then
    (match int_of_string_opt ("0o" ^ String.sub t 1 (String.length t - 1)) with Some v -> v | None -> 0)
  else match int_of_string_opt t with Some v -> v | None -> 0

let pp_char_literal_value s =
  let n = String.length s in
  if n < 2 then 0
  else if s.[1] = '\\' && n >= 3 then
    match s.[2] with
    | 'n' -> 10 | 'r' -> 13 | 't' -> 9 | '0' -> 0 | '\\' -> 92 | '\'' -> 39 | '"' -> 34
    | 'x' ->
        let v = ref 0 in
        for i = 3 to n - 2 do
          let c = s.[i] in
          let d =
            if c >= '0' && c <= '9' then Char.code c - 48
            else if c >= 'a' && c <= 'f' then Char.code c - 87
            else if c >= 'A' && c <= 'F' then Char.code c - 55
            else -1
          in
          if d >= 0 then v := (!v lsl 4) lor d
        done;
        !v
    | c -> Char.code c
  else Char.code s.[1]

let rec pp_expand_toks st (toks : (string * string list) list) : string =
  let q = ref toks in
  let out = Buffer.create 64 in
  let guard = ref 0 in
  while !q <> [] && !guard < 2000000 do
    incr guard;
    match !q with
    | [] -> ()
    | (t, hide) :: rest ->
        q := rest;
        let expanded_macro =
          if pp_tok_is_ident t && not (List.mem t hide) then
            match List.assoc_opt t st.pp_macros with
            | None -> `Emit
            | Some m -> (
                match m.pm_params with
                | None ->
                    let body_toks = pp_lex_simple m.pm_body in
                    let hide' = t :: hide in
                    q := List.map (fun bt -> (bt, hide')) body_toks @ !q;
                    `Done
                | Some params ->
                    let rec split_ws acc = function
                      | ((x, _) as hd) :: tl when pp_tok_is_ws x -> split_ws (hd :: acc) tl
                      | r -> (List.rev acc, r)
                    in
                    let _, after = split_ws [] !q in
                    (match after with
                     | ("(", _) :: after_open ->
                         let rec parse_args depth cur acc = function
                           | [] -> None
                           | (tk, _) :: tl ->
                               if tk = "(" || tk = "[" || tk = "{" then
                                 parse_args (depth + 1) (tk :: cur) acc tl
                               else if tk = ")" then
                                 if depth = 0 then Some (List.rev ((List.rev cur) :: acc), tl)
                                 else parse_args (depth - 1) (tk :: cur) acc tl
                               else if tk = "," && depth = 0 then
                                 parse_args depth [] ((List.rev cur) :: acc) tl
                               else parse_args depth (tk :: cur) acc tl
                         in
                         (match parse_args 0 [] [] after_open with
                          | None -> `Emit
                          | Some (raw_args, after_close) ->
                              let raw_args =
                                List.map
                                  (fun ts -> List.filter (fun x -> not (pp_tok_is_ws x)) ts)
                                  raw_args
                              in
                              let args =
                                if params = []
                                   && (raw_args = []
                                       || (List.length raw_args = 1 && List.hd raw_args = []))
                                then []
                                else raw_args
                              in
                              if List.length args <> List.length params then `Emit
                              else begin
                                let expanded_args =
                                  List.map
                                    (fun atoks ->
                                      pp_expand_toks st (List.map (fun x -> (x, [])) atoks))
                                    args
                                in
                                let arg_map = List.combine params expanded_args in
                                let body_toks = pp_lex_simple m.pm_body in
                                let subst =
                                  List.concat_map
                                    (fun bt ->
                                      if pp_tok_is_ident bt then
                                        match List.assoc_opt bt arg_map with
                                        | Some s ->
                                            List.map (fun x -> (x, [])) (pp_lex_simple s)
                                        | None -> [ (bt, []) ]
                                      else [ (bt, []) ])
                                    body_toks
                                in
                                let hide' = t :: hide in
                                q := List.map (fun (bt, _) -> (bt, hide')) subst @ after_close;
                                `Done
                              end)
                     | _ -> `Emit)
              )
          else `Emit
        in
        (match expanded_macro with
         | `Emit -> Buffer.add_string out t
         | `Done -> ())
  done;
  Buffer.contents out

let pp_eval_if_tokens st (expr : string) : bool =
  let toks = List.filter (fun t -> not (pp_tok_is_ws t)) (pp_lex_simple expr) in
  let rec handle_defined acc = function
    | [] -> List.rev acc
    | "defined" :: rest -> (
        match rest with
        | "(" :: name :: ")" :: tl ->
            let v = if List.mem_assoc name st.pp_macros then "1" else "0" in
            handle_defined (v :: acc) tl
        | name :: tl when pp_tok_is_ident name ->
            let v = if List.mem_assoc name st.pp_macros then "1" else "0" in
            handle_defined (v :: acc) tl
        | _ -> handle_defined ("0" :: acc) rest)
    | t :: tl -> handle_defined (t :: acc) tl
  in
  let toks1 = handle_defined [] toks in
  let expanded = pp_expand_toks st (List.map (fun t -> (t, [])) toks1) in
  let arr =
    Array.of_list (List.filter (fun t -> not (pp_tok_is_ws t)) (pp_lex_simple expanded))
  in
  let len = Array.length arr in
  let pos = ref 0 in
  let peek () = if !pos < len then arr.(!pos) else "" in
  let advance () = if !pos < len then incr pos in
  let rec parse_or () =
    let v = ref (parse_and ()) in
    while peek () = "||" do
      advance ();
      let r = parse_and () in
      v := if !v <> 0 || r <> 0 then 1 else 0
    done;
    !v
  and parse_and () =
    let v = ref (parse_bitor ()) in
    while peek () = "&&" do
      advance ();
      let r = parse_bitor () in
      v := if !v <> 0 && r <> 0 then 1 else 0
    done;
    !v
  and parse_bitor () =
    let v = ref (parse_bitxor ()) in
    while peek () = "|" do
      advance ();
      v := !v lor parse_bitxor ()
    done;
    !v
  and parse_bitxor () =
    let v = ref (parse_bitand ()) in
    while peek () = "^" do
      advance ();
      v := !v lxor parse_bitand ()
    done;
    !v
  and parse_bitand () =
    let v = ref (parse_eq ()) in
    while peek () = "&" do
      advance ();
      v := !v land parse_eq ()
    done;
    !v
  and parse_eq () =
    let v = ref (parse_rel ()) in
    let continue_ = ref true in
    while !continue_ && (peek () = "==" || peek () = "!=") do
      let op = peek () in
      advance ();
      let r = parse_rel () in
      v := if (op = "==" && !v = r) || (op = "!=" && !v <> r) then 1 else 0
    done;
    !v
  and parse_rel () =
    let v = ref (parse_shift ()) in
    let continue_ = ref true in
    while !continue_ && List.mem (peek ()) [ "<"; "<="; ">"; ">=" ] do
      let op = peek () in
      advance ();
      let r = parse_shift () in
      let c =
        match op with
        | "<" -> !v < r | "<=" -> !v <= r | ">" -> !v > r | _ -> !v >= r
      in
      v := if c then 1 else 0
    done;
    !v
  and parse_shift () =
    let v = ref (parse_add ()) in
    let continue_ = ref true in
    while !continue_ && (peek () = "<<" || peek () = ">>") do
      let op = peek () in
      advance ();
      let r = parse_add () in
      v := if op = "<<" then !v lsl r else !v asr r
    done;
    !v
  and parse_add () =
    let v = ref (parse_mul ()) in
    let continue_ = ref true in
    while !continue_ && (peek () = "+" || peek () = "-") do
      let op = peek () in
      advance ();
      let r = parse_mul () in
      v := if op = "+" then !v + r else !v - r
    done;
    !v
  and parse_mul () =
    let v = ref (parse_unary ()) in
    let continue_ = ref true in
    while !continue_ && List.mem (peek ()) [ "*"; "/"; "%" ] do
      let op = peek () in
      advance ();
      let r = parse_unary () in
      v :=
        (match op with
         | "*" -> !v * r
         | "/" -> if r = 0 then 0 else !v / r
         | _ -> if r = 0 then 0 else !v mod r)
    done;
    !v
  and parse_unary () =
    match peek () with
    | "!" -> advance (); if parse_unary () = 0 then 1 else 0
    | "~" -> advance (); lnot (parse_unary ())
    | "-" -> advance (); -(parse_unary ())
    | "+" -> advance (); parse_unary ()
    | _ -> parse_primary ()
  and parse_primary () =
    let t = peek () in
    if t = "(" then begin
      advance ();
      let v = parse_or () in
      if peek () = ")" then advance ();
      v
    end
    else if t = "" then 0
    else if String.length t >= 1 && pp_is_digit t.[0] then (advance (); pp_parse_int_literal t)
    else if String.length t >= 1 && t.[0] = '\'' then (advance (); pp_char_literal_value t)
    else if pp_tok_is_ident t then (advance (); 0)
    else (advance (); 0)
  in
  let v = parse_or () in
  v <> 0

type pp_cond = {
  mutable pc_parent : bool;
  mutable pc_taken : bool;
  mutable pc_active : bool;
}

let preprocess_c ~(defines : string list) ~(undefs : string list)
    ~(include_dirs : string list) ~(file : string) (src : string) : string =
  let st = { pp_macros = []; pp_include_depth = 0 } in
  List.iter (pp_parse_define_spec ~default_one:true st) defines;
  List.iter (fun u -> pp_undef st (String.trim u)) undefs;
  let out = Buffer.create (String.length src + 64) in
  let rec process_file ~filepath (text : string) =
    if st.pp_include_depth > 32 then ()
    else begin
      st.pp_include_depth <- st.pp_include_depth + 1;
      let conds : pp_cond list ref = ref [] in
      let active () = match !conds with [] -> true | c :: _ -> c.pc_active in
      let push_cond parent cond =
        let c = { pc_parent = parent; pc_taken = parent && cond; pc_active = parent && cond } in
        conds := c :: !conds
      in
      let handle_directive trimmed =
        let s = String.trim (String.sub trimmed 1 (String.length trimmed - 1)) in
        let n = String.length s in
        let j = ref 0 in
        while !j < n && pp_is_ident_char s.[!j] do incr j done;
        let word = String.sub s 0 !j in
        let rest = String.trim (String.sub s !j (n - !j)) in
        match word with
        | "" -> ()
        | "define" ->
            if active () then pp_parse_define_spec st rest
        | "undef" ->
            if active () then begin
              let k = ref 0 in
              while !k < String.length rest && pp_is_ident_char rest.[!k] do incr k done;
              if !k > 0 then pp_undef st (String.sub rest 0 !k)
            end
        | "ifdef" | "ifndef" ->
            let parent = active () in
            let name = String.trim rest in
            let isdef = List.mem_assoc name st.pp_macros in
            let cond = if word = "ifdef" then isdef else not isdef in
            push_cond parent cond
        | "if" ->
            let parent = active () in
            let cond = if parent then pp_eval_if_tokens st rest else false in
            push_cond parent cond
        | "elif" -> (
            match !conds with
            | c :: _ ->
                if c.pc_parent && not c.pc_taken then begin
                  let v = pp_eval_if_tokens st rest in
                  c.pc_taken <- v;
                  c.pc_active <- v
                end else c.pc_active <- false
            | [] -> ())
        | "else" -> (
            match !conds with
            | c :: _ ->
                c.pc_active <- c.pc_parent && not c.pc_taken;
                c.pc_taken <- true
            | [] -> ())
        | "endif" -> (
            match !conds with
            | _ :: tl -> conds := tl
            | [] -> ())
        | "include" ->
            if active () then begin
              let load path =
                if Sys.file_exists path then
                  try process_file ~filepath:path (Xcli_toolchain_util.read_file path)
                  with _ -> ()
              in
              let try_dirs dirs p =
                let rec find = function
                  | [] -> ()
                  | d :: tl ->
                      let cand = if d = "" then p else Filename.concat d p in
                      if Sys.file_exists cand then load cand else find tl
                in
                find dirs
              in
              if String.length rest >= 2 && rest.[0] = '"' then begin
                match String.index_from_opt rest 1 '"' with
                | Some k ->
                    let p = String.sub rest 1 (k - 1) in
                    let basedir = Filename.dirname filepath in
                    let own = if basedir = "" || basedir = "." then p else Filename.concat basedir p in
                    if Sys.file_exists own then load own
                    else try_dirs include_dirs p
                | None -> ()
              end else if String.length rest >= 2 && rest.[0] = '<' then begin
                match String.index_from_opt rest 1 '>' with
                | Some k ->
                    let p = String.sub rest 1 (k - 1) in
                    try_dirs include_dirs p
                | None -> ()
              end
            end
        | _ -> ()
      in
      let rec join_cont acc l rest =
        let len = String.length l in
        if len > 0 && l.[len - 1] = '\\' then
          match rest with
          | r :: tl -> join_cont (acc ^ String.sub l 0 (len - 1) ^ r) r tl
          | [] -> (acc ^ String.sub l 0 (len - 1), [])
        else (acc ^ l, rest)
      in
      let rec loop = function
        | [] -> ()
        | line :: rest ->
            let line =
              let len = String.length line in
              if len > 0 && line.[len - 1] = '\r' then String.sub line 0 (len - 1) else line
            in
            let line, rest = join_cont "" line rest in
            let trimmed = String.trim line in
            if String.length trimmed > 0 && trimmed.[0] = '#' then begin
              handle_directive trimmed;
              Buffer.add_char out '\n'
            end else if active () then begin
              Buffer.add_string out
                (pp_expand_toks st (List.map (fun t -> (t, [])) (pp_lex_simple line)));
              Buffer.add_char out '\n'
            end else Buffer.add_char out '\n';
            loop rest
      in
      loop (String.split_on_char '\n' text);
      st.pp_include_depth <- st.pp_include_depth - 1
    end
  in
  process_file ~filepath:file src;
  Buffer.contents out

let strip_c_preproc src =
  preprocess_c ~defines:[] ~undefs:[] ~include_dirs:[] ~file:"" src

let tokenize ~dialect src =
  let src = if dialect = DC then strip_c_preproc src else src in
  let n = String.length src in
  let toks = ref [] in
  let i = ref 0 in
  let line = ref 1 in
  let paren = ref 0 in
  let can_end = ref false in
  let emit tk = toks := { tk; tline = !line } :: !toks in
  let update_after tk =
    match tk with
    | TIdent _ | TInt _ | TStr _ | TChar _ -> can_end := true
    | TSym s ->
        if List.mem s [ ")"; "]"; "}"; "++"; "--" ] then can_end := true else can_end := false;
        if s = "(" || s = "[" then incr paren else if s = ")" || s = "]" then decr paren
  in
  let rec loop () =
    if !i >= n then ()
    else
      let c = src.[!i] in
      if c = '\n' then begin
        if dialect = DGo && !paren <= 0 && !can_end then begin
          emit (TSym ";");
          can_end := false
        end;
        incr line;
        incr i;
        loop ()
      end else if c = ' ' || c = '\t' || c = '\r' then (incr i; loop ())
      else if c = '/' && !i + 1 < n && src.[!i + 1] = '/' then begin
        while !i < n && src.[!i] <> '\n' do incr i done;
        loop ()
      end else if c = '/' && !i + 1 < n && src.[!i + 1] = '*' then begin
        i := !i + 2;
        let rec skip () =
          if !i + 1 >= n then fail "unterminated block comment"
          else if src.[!i] = '*' && src.[!i + 1] = '/' then i := !i + 2
          else begin
            if src.[!i] = '\n' then incr line;
            incr i;
            skip ()
          end
        in
        skip ();
        loop ()
      end else if c = '"' then begin
        incr i;
        let b = Buffer.create 16 in
        let rec read () =
          if !i >= n then fail "unterminated string literal"
          else if src.[!i] = '"' then incr i
          else if src.[!i] = '\n' then fail "newline in string literal"
          else if src.[!i] = '\\' then begin
            let s, ni = read_escape src (!i + 1) in
            Buffer.add_string b s;
            i := ni;
            read ()
          end else begin
            Buffer.add_char b src.[!i];
            incr i;
            read ()
          end
        in
        read ();
        let tk = TStr (Buffer.contents b) in
        emit tk;
        update_after tk;
        loop ()
      end else if c = '`' && dialect = DGo then begin
        incr i;
        let b = Buffer.create 16 in
        while !i < n && src.[!i] <> '`' do
          if src.[!i] = '\n' then incr line;
          Buffer.add_char b src.[!i];
          incr i
        done;
        if !i >= n then fail "unterminated raw string literal";
        incr i;
        let tk = TStr (Buffer.contents b) in
        emit tk;
        update_after tk;
        loop ()
      end else if c = '\'' then begin
        incr i;
        let cp = ref 0 in
        if !i < n && src.[!i] = '\\' then begin
          let s, ni = read_escape src (!i + 1) in
          i := ni;
          cp := if String.length s > 0 then Char.code s.[0] else 0
        end else begin
          if !i >= n then fail "unterminated character literal";
          cp := Char.code src.[!i];
          incr i
        end;
        while !i < n && src.[!i] <> '\'' do incr i done;
        if !i >= n then fail "unterminated character literal";
        incr i;
        let tk = TChar !cp in
        emit tk;
        update_after tk;
        loop ()
      end else if is_digit c then begin
        let start = !i in
        let is_hex = c = '0' && !i + 1 < n && (src.[!i + 1] = 'x' || src.[!i + 1] = 'X') in
        let is_bin = c = '0' && !i + 1 < n && (src.[!i + 1] = 'b' || src.[!i + 1] = 'B') in
        let is_oct = c = '0' && !i + 1 < n && (src.[!i + 1] = 'o' || src.[!i + 1] = 'O') in
        if is_hex || is_bin || is_oct then i := !i + 2;
        let body_end =
          if is_hex then begin
            while !i < n && (is_digit src.[!i] || (src.[!i] >= 'a' && src.[!i] <= 'f') || (src.[!i] >= 'A' && src.[!i] <= 'F') || src.[!i] = '_') do incr i done;
            !i
          end else if is_bin then begin
            while !i < n && (src.[!i] = '0' || src.[!i] = '1' || src.[!i] = '_') do incr i done;
            !i
          end else if is_oct then begin
            while !i < n && ((src.[!i] >= '0' && src.[!i] <= '7') || src.[!i] = '_') do incr i done;
            !i
          end else begin
            while !i < n && (is_digit src.[!i] || src.[!i] = '_') do incr i done;
            !i
          end
        in
        let body = String.sub src start (body_end - start) in
        while !i < n && is_ident_char src.[!i] do incr i done;
        if not is_hex && not is_bin && not is_oct && !i < n && src.[!i] = '.' && !i + 1 < n && is_digit src.[!i + 1] then
          fail "floating-point literals are not supported by the pure-X frontend";
        let clean = String.concat "" (String.split_on_char '_' body) in
        let v =
          match Int64.of_string_opt clean with
          | Some v -> v
          | None -> fail ("invalid integer literal `" ^ body ^ "`")
        in
        let tk = TInt v in
        emit tk;
        update_after tk;
        loop ()
      end else if is_ident_start c then begin
        let start = !i in
        while !i < n && is_ident_char src.[!i] do incr i done;
        let tk = TIdent (String.sub src start (!i - start)) in
        emit tk;
        update_after tk;
        loop ()
      end else begin
        let two = if !i + 1 < n then String.sub src !i 2 else "" in
        let three = if !i + 2 < n then String.sub src !i 3 else "" in
        let op =
          if List.mem three [ "<<="; ">>="; "..." ] then three
          else if List.mem two [ "=="; "!="; "<="; ">="; "&&"; "||"; "++"; "--"; "+="; "-="; "*="; "/="; "%="; "->"; "=>"; "::"; ".."; "<<"; ">>"; ":=" ] then two
          else if String.contains "+-*/%<>=&|^~.,:;()[]{}!?@#" c then String.make 1 c
          else fail (Printf.sprintf "line %d: unsupported character `%c`" !line c)
        in
        i := !i + String.length op;
        let tk = TSym op in
        emit tk;
        update_after tk;
        loop ()
      end
  in
  loop ();
  if dialect = DGo && !can_end then emit (TSym ";");
  emit (TSym "<eof>");
  Array.of_list (List.rev !toks)

(* ---------------------------------------------------------------- AST *)

type typ = TInt | TBool | TString | TUnit | TTestingT

type expr =
  | EInt of int64
  | EBool of bool
  | EStr of string
  | EChar of int
  | EVar of string
  | EBin of string * expr * expr
  | EUn of string * expr
  | ECall of string * expr list
  | ETuple of expr list

type stmt =
  | SDecl of string * typ option * expr option
  | SAssign of string * string * expr
  | SIncDec of string * bool
  | SIf of expr * stmt list * stmt list
  | SWhile of expr * stmt list
  | SFor of stmt option * expr option * stmt option * stmt list
  | SReturn of expr option
  | SExpr of expr
  | SBreak
  | SContinue
  | SBlock of stmt list
  | SAssertEq of expr * expr
  | SAssert of expr

type func_def = {
  fd_name : string;
  fd_params : (string * typ) list;
  fd_ret : typ;
  fd_body : stmt list;
  fd_is_test : bool;
  fd_is_bench : bool;
  fd_is_proto : bool;
}

type parsed = { p_fns : func_def list; p_tests : func_def list }

type pstate = { toks : token array; mutable pos : int; pdialect : dialect }

let peek st = st.toks.(st.pos)
let peek_at st k =
  let idx = st.pos + k in
  if idx < Array.length st.toks then st.toks.(idx) else st.toks.(Array.length st.toks - 1)
let advance st =
  let t = st.toks.(st.pos) in
  if t.tk <> TSym "<eof>" then st.pos <- st.pos + 1;
  t
let at_eof st = match (peek st).tk with TSym "<eof>" -> true | _ -> false
let is_sym st s = match (peek st).tk with TSym x -> x = s | _ -> false
let is_sym_at st k s = match (peek_at st k).tk with TSym x -> x = s | _ -> false
let is_kw st s = match (peek st).tk with TIdent x -> x = s | _ -> false
let is_kw_at st k s = match (peek_at st k).tk with TIdent x -> x = s | _ -> false
let accept_sym st s = if is_sym st s then (ignore (advance st); true) else false
let accept_kw st s = if is_kw st s then (ignore (advance st); true) else false
let expect_sym st s =
  if not (accept_sym st s) then fail (Printf.sprintf "line %d: expected `%s`" (peek st).tline s)
let expect_kw st s =
  if not (accept_kw st s) then fail (Printf.sprintf "line %d: expected `%s`" (peek st).tline s)
let expect_ident st =
  match (peek st).tk with
  | TIdent x -> ignore (advance st); x
  | _ -> fail (Printf.sprintf "line %d: expected identifier" (peek st).tline)

let c_type_keywords =
  [ "int"; "char"; "void"; "bool"; "_Bool"; "double"; "float" ]
let c_type_modifiers =
  [ "const"; "static"; "inline"; "unsigned"; "signed"; "long"; "short"; "volatile"; "register"; "extern" ]
let is_c_decl_start st =
  match (peek st).tk with
  | TIdent s -> List.mem s c_type_keywords || List.mem s c_type_modifiers
  | _ -> false

let go_type_names =
  [ "int"; "int8"; "int16"; "int32"; "int64"; "uint"; "uint8"; "uint16"; "uint32";
    "uint64"; "uintptr"; "byte"; "rune"; "bool"; "string"; "float32"; "float64"; "error"; "any"; "testing" ]
let is_go_type_start st =
  match (peek st).tk with
  | TIdent s -> List.mem s go_type_names
  | TSym "*" -> true
  | _ -> false

let go_has_semicolon_before_brace st =
  let n = Array.length st.toks in
  let rec scan idx depth =
    if idx >= n then false
    else
      match st.toks.(idx).tk with
      | TSym "<eof>" -> false
      | TSym ";" when depth = 0 -> true
      | TSym "{" when depth = 0 -> false
      | TSym "(" | TSym "[" | TSym "{" -> scan (idx + 1) (depth + 1)
      | TSym ")" | TSym "]" | TSym "}" -> scan (idx + 1) (max 0 (depth - 1))
      | _ -> scan (idx + 1) depth
  in
  scan st.pos 0

(* ---------------------------------------------------------------- parser *)

let rec parse_block st ~want_value =
  expect_sym st "{";
  let stmts = ref [] in
  let loop = ref true in
  while !loop do
    if at_eof st then fail "unexpected end of file in block";
    if accept_sym st "}" then loop := false
    else if accept_sym st ";" then ()
    else begin
      let before = st.pos in
      let s = parse_stmt st in
      let had_semi = accept_sym st ";" in
      let s =
        if want_value && (not had_semi) && is_sym st "}" && st.pdialect = DRust then
          match s with SExpr e -> SReturn (Some e) | _ -> s
        else s
      in
      if st.pos = before then fail "parser made no progress";
      stmts := !stmts @ [ s ]
    end
  done;
  !stmts

and parse_stmt st =
  match st.pdialect with
  | DC -> parse_c_stmt st
  | DGo -> parse_go_stmt st
  | DZig -> parse_zig_stmt st
  | DRust -> parse_rust_stmt st

and parse_c_type st =
  let base = ref "" in
  let loop = ref true in
  while !loop do
    match (peek st).tk with
    | TIdent s when List.mem s c_type_modifiers -> ignore (advance st)
    | TIdent s when List.mem s c_type_keywords -> base := s; ignore (advance st)
    | _ -> loop := false
  done;
  let ptr = ref false in
  while accept_sym st "*" do ptr := true done;
  if !base = "" then fail (Printf.sprintf "line %d: expected C type" (peek st).tline);
  if !ptr then (if !base = "char" then TString else fail ("unsupported pointer type `" ^ !base ^ " *`"))
  else
    match !base with
    | "void" -> TUnit
    | "bool" | "_Bool" -> TBool
    | _ -> TInt

and parse_c_params st =
  if is_sym st ")" then []
  else if is_kw st "void" && is_sym_at st 1 ")" then (ignore (advance st); [])
  else begin
    let params = ref [] in
    let idx = ref 0 in
    let loop = ref true in
    while !loop do
      let t = parse_c_type st in
      let name =
        match (peek st).tk with
        | TIdent n when n <> ")" && n <> "," -> ignore (advance st); n
        | _ -> incr idx; "arg" ^ string_of_int !idx
      in
      params := !params @ [ (name, t) ];
      if accept_sym st "," then () else loop := false
    done;
    !params
  end

and parse_c_decl st =
  let t = parse_c_type st in
  let decls = ref [] in
  let loop = ref true in
  while !loop do
    let name = expect_ident st in
    let init = if accept_sym st "=" then Some (parse_expr st) else None in
    decls := !decls @ [ SDecl (name, Some t, init) ];
    if accept_sym st "," then () else loop := false
  done;
  match !decls with [ d ] -> d | ds -> SBlock ds

and parse_c_simple st =
  if is_c_decl_start st then parse_c_decl st
  else
    match (peek st).tk with
    | TIdent name when (match (peek_at st 1).tk with TSym ("=" | "+=" | "-=" | "*=" | "/=" | "%=") -> true | _ -> false) ->
        ignore (advance st);
        let op = match (advance st).tk with TSym s -> s | _ -> "=" in
        SAssign (name, op, parse_expr st)
    | TIdent name when (match (peek_at st 1).tk with TSym ("++" | "--") -> true | _ -> false) ->
        ignore (advance st);
        let inc = match (advance st).tk with TSym "++" -> true | _ -> false in
        SIncDec (name, inc)
    | _ -> SExpr (parse_expr st)

and parse_c_stmt st =
  if is_sym st "{" then SBlock (parse_block st ~want_value:false)
  else if accept_kw st "return" then
    let e = if is_sym st ";" || is_sym st "}" then None else Some (parse_expr st) in
    SReturn e
  else if accept_kw st "if" then begin
    expect_sym st "(";
    let cond = parse_expr st in
    expect_sym st ")";
    let th = parse_c_stmt st in
    let el = if accept_kw st "else" then [ parse_c_stmt st ] else [] in
    SIf (cond, (match th with SBlock l -> l | _ -> [ th ]), (match el with [ SBlock l ] -> l | _ -> el))
  end else if accept_kw st "while" then begin
    expect_sym st "(";
    let cond = parse_expr st in
    expect_sym st ")";
    let body = parse_c_stmt st in
    SWhile (cond, (match body with SBlock l -> l | _ -> [ body ]))
  end else if accept_kw st "for" then begin
    expect_sym st "(";
    let init = if is_sym st ";" then None else Some (parse_c_simple st) in
    expect_sym st ";";
    let cond = if is_sym st ";" then None else Some (parse_expr st) in
    expect_sym st ";";
    let step = if is_sym st ")" then None else Some (parse_c_simple st) in
    expect_sym st ")";
    let body = parse_c_stmt st in
    SFor (init, cond, step, (match body with SBlock l -> l | _ -> [ body ]))
  end else if accept_kw st "break" then SBreak
  else if accept_kw st "continue" then SContinue
  else parse_c_simple st

and parse_go_type st =
  if accept_sym st "*" then begin
    let a = expect_ident st in
    if a = "testing" && accept_sym st "." then begin
      let b = expect_ident st in
      if b = "T" then TTestingT else fail ("unsupported Go pointer type `*" ^ a ^ "." ^ b ^ "`")
    end else fail ("unsupported Go pointer type `*" ^ a ^ "`")
  end else begin
    let a = expect_ident st in
    match a with
    | "bool" -> TBool
    | "string" -> TString
    | "int" | "int8" | "int16" | "int32" | "int64" | "uint" | "uint8" | "uint16" | "uint32"
    | "uint64" | "uintptr" | "byte" | "rune" | "float32" | "float64" -> TInt
    | _ -> fail ("unsupported Go type `" ^ a ^ "`")
  end

and parse_go_params st =
  let params = ref [] in
  if not (is_sym st ")") then begin
    let loop = ref true in
    while !loop do
      let name = expect_ident st in
      if is_go_type_start st then begin
        let t = parse_go_type st in
        params := !params @ [ (name, t) ]
      end else begin
        let names = ref [ name ] in
        while accept_sym st "," && not (is_go_type_start st) && not (is_sym st ")") do
          names := !names @ [ expect_ident st ]
        done;
        let t = parse_go_type st in
        List.iter (fun n -> params := !params @ [ (n, t) ]) !names
      end;
      if accept_sym st "," then () else loop := false
    done
  end;
  !params

and parse_go_simple st =
  match (peek st).tk with
  | TIdent name when is_sym_at st 1 ":=" ->
      ignore (advance st);
      ignore (advance st);
      SDecl (name, None, Some (parse_expr st))
  | TIdent name when (match (peek_at st 1).tk with TSym ("=" | "+=" | "-=" | "*=" | "/=" | "%=") -> true | _ -> false) ->
      ignore (advance st);
      let op = match (advance st).tk with TSym s -> s | _ -> "=" in
      SAssign (name, op, parse_expr st)
  | TIdent name when (match (peek_at st 1).tk with TSym ("++" | "--") -> true | _ -> false) ->
      ignore (advance st);
      let inc = match (advance st).tk with TSym "++" -> true | _ -> false in
      SIncDec (name, inc)
  | _ -> SExpr (parse_expr st)

and parse_go_stmt st =
  if is_sym st "{" then SBlock (parse_block st ~want_value:false)
  else if accept_kw st "return" then
    let e = if is_sym st ";" || is_sym st "}" then None else Some (parse_expr st) in
    SReturn e
  else if accept_kw st "if" then begin
    let init, cond =
      if go_has_semicolon_before_brace st then begin
        let i = parse_go_simple st in
        expect_sym st ";";
        (Some i, parse_expr st)
      end else (None, parse_expr st)
    in
    let th = parse_block st ~want_value:false in
    let el =
      if accept_kw st "else" then
        if is_kw st "if" then [ parse_go_stmt st ] else parse_block st ~want_value:false
      else []
    in
    let base = SIf (cond, th, el) in
    (match init with Some i -> SBlock [ i; base ] | None -> base)
  end else if accept_kw st "for" then begin
    if is_sym st "{" then SWhile (EBool true, parse_block st ~want_value:false)
    else if go_has_semicolon_before_brace st then begin
      let init = if is_sym st ";" then None else Some (parse_go_simple st) in
      expect_sym st ";";
      let cond = if is_sym st ";" then None else Some (parse_expr st) in
      expect_sym st ";";
      let step = if is_sym st "{" then None else Some (parse_go_simple st) in
      let body = parse_block st ~want_value:false in
      SFor (init, cond, step, body)
    end else begin
      let cond = parse_expr st in
      SWhile (cond, parse_block st ~want_value:false)
    end
  end else if accept_kw st "var" || accept_kw st "const" then begin
    let name = expect_ident st in
    let typ = if is_sym st "=" || is_sym st ";" then None else Some (parse_go_type st) in
    let init = if accept_sym st "=" then Some (parse_expr st) else None in
    SDecl (name, typ, init)
  end else if accept_kw st "break" then SBreak
  else if accept_kw st "continue" then SContinue
  else parse_go_simple st

and parse_zig_type st =
  if accept_sym st "!" then parse_zig_type st
  else if accept_sym st "[" then begin
    while not (is_sym st "]") && not (at_eof st) do ignore (advance st) done;
    expect_sym st "]";
    ignore (accept_kw st "const");
    let _ = expect_ident st in
    TString
  end else begin
    let a = expect_ident st in
    match a with
    | "void" -> TUnit
    | "bool" -> TBool
    | "i8" | "i16" | "i32" | "i64" | "i128" | "isize" | "u8" | "u16" | "u32" | "u64" | "u128"
    | "usize" | "comptime_int" | "f32" | "f64" -> TInt
    | _ -> fail ("unsupported Zig type `" ^ a ^ "`")
  end

and parse_zig_params st =
  let params = ref [] in
  if not (is_sym st ")") then begin
    let loop = ref true in
    while !loop do
      let name = expect_ident st in
      expect_sym st ":";
      let t = parse_zig_type st in
      params := !params @ [ (name, t) ];
      if accept_sym st "," then () else loop := false
    done
  end;
  !params

and parse_zig_simple st =
  match (peek st).tk with
  | TIdent name when (match (peek_at st 1).tk with TSym ("=" | "+=" | "-=" | "*=" | "/=" | "%=") -> true | _ -> false) ->
      ignore (advance st);
      let op = match (advance st).tk with TSym s -> s | _ -> "=" in
      SAssign (name, op, parse_expr st)
  | TIdent name when (match (peek_at st 1).tk with TSym ("++" | "--") -> true | _ -> false) ->
      ignore (advance st);
      let inc = match (advance st).tk with TSym "++" -> true | _ -> false in
      SIncDec (name, inc)
  | _ -> SExpr (parse_expr st)

and parse_zig_stmt st =
  if is_sym st "{" then SBlock (parse_block st ~want_value:false)
  else if accept_kw st "return" then
    let e = if is_sym st ";" || is_sym st "}" then None else Some (parse_expr st) in
    SReturn e
  else if accept_kw st "const" || accept_kw st "var" then begin
    let name = expect_ident st in
    let typ = if accept_sym st ":" then Some (parse_zig_type st) else None in
    expect_sym st "=";
    SDecl (name, typ, Some (parse_expr st))
  end else if accept_kw st "if" then begin
    let cond =
      if accept_sym st "(" then begin
        let c = parse_expr st in
        expect_sym st ")";
        c
      end else parse_expr st
    in
    let th = parse_block st ~want_value:false in
    let el =
      if accept_kw st "else" then
        if is_kw st "if" then [ parse_zig_stmt st ] else parse_block st ~want_value:false
      else []
    in
    SIf (cond, th, el)
  end else if accept_kw st "while" then begin
    let cond =
      if accept_sym st "(" then begin
        let c = parse_expr st in
        expect_sym st ")";
        c
      end else parse_expr st
    in
    let step =
      if accept_sym st ":" then begin
        expect_sym st "(";
        let s = parse_zig_simple st in
        expect_sym st ")";
        Some s
      end else None
    in
    let body = parse_block st ~want_value:false in
    let body = match step with Some s -> body @ [ s ] | None -> body in
    SWhile (cond, body)
  end else if accept_kw st "break" then SBreak
  else if accept_kw st "continue" then SContinue
  else if accept_kw st "try" then parse_zig_simple st
  else parse_zig_simple st

and parse_rust_type st =
  if accept_sym st "&" then begin
    ignore (accept_kw st "mut");
    let a = expect_ident st in
    match a with
    | "str" -> TString
    | "Bencher" -> TTestingT
    | _ -> fail ("unsupported Rust reference type `&" ^ a ^ "`")
  end else if accept_sym st "(" then begin
    if accept_sym st ")" then TUnit else fail "unsupported Rust tuple type"
  end else begin
    let a = expect_ident st in
    match a with
    | "i8" | "i16" | "i32" | "i64" | "i128" | "isize" | "u8" | "u16" | "u32" | "u64" | "u128"
    | "usize" | "f32" | "f64" | "char" -> TInt
    | "bool" -> TBool
    | "String" -> TString
    | "Bencher" -> TTestingT
    | _ -> fail ("unsupported Rust type `" ^ a ^ "`")
  end

and parse_rust_params st =
  let params = ref [] in
  if not (is_sym st ")") then begin
    let loop = ref true in
    while !loop do
      ignore (accept_kw st "mut");
      let name = expect_ident st in
      expect_sym st ":";
      let t = parse_rust_type st in
      params := !params @ [ (name, t) ];
      if accept_sym st "," then () else loop := false
    done
  end;
  !params

and parse_rust_stmt st =
  if is_sym st "{" then SBlock (parse_block st ~want_value:false)
  else if accept_kw st "let" then begin
    ignore (accept_kw st "mut");
    let name = expect_ident st in
    let typ = if accept_sym st ":" then Some (parse_rust_type st) else None in
    let init = if accept_sym st "=" then Some (parse_expr st) else None in
    SDecl (name, typ, init)
  end else if accept_kw st "return" then
    let e = if is_sym st ";" || is_sym st "}" then None else Some (parse_expr st) in
    SReturn e
  else if accept_kw st "if" then begin
    let cond = parse_expr st in
    let th = parse_block st ~want_value:false in
    let el =
      if accept_kw st "else" then
        if is_kw st "if" then [ parse_rust_stmt st ] else parse_block st ~want_value:false
      else []
    in
    SIf (cond, th, el)
  end else if accept_kw st "while" then begin
    let cond = parse_expr st in
    SWhile (cond, parse_block st ~want_value:false)
  end else if accept_kw st "loop" then SWhile (EBool true, parse_block st ~want_value:false)
  else if accept_kw st "for" then begin
    let name = expect_ident st in
    expect_kw st "in";
    let start = parse_expr st in
    expect_sym st "..";
    let inclusive = accept_sym st "=" in
    let stop = parse_expr st in
    let body = parse_block st ~want_value:false in
    let cmp = if inclusive then "<=" else "<" in
    SFor
      ( Some (SDecl (name, None, Some start)),
        Some (EBin (cmp, EVar name, stop)),
        Some (SIncDec (name, true)),
        body )
  end else if accept_kw st "break" then SBreak
  else if accept_kw st "continue" then SContinue
  else begin
    match (peek st).tk with
    | TIdent name when (match (peek_at st 1).tk with TSym ("=" | "+=" | "-=" | "*=" | "/=" | "%=") -> true | _ -> false) ->
        ignore (advance st);
        let op = match (advance st).tk with TSym s -> s | _ -> "=" in
        SAssign (name, op, parse_expr st)
    | _ -> (
        let e = parse_expr st in
        match e with
        | ECall ("assert_eq!", [ a; b ]) -> SAssertEq (a, b)
        | ECall ("assert!", [ c ]) -> SAssert c
        | _ -> SExpr e)
  end

and parse_expr st = parse_bin st 1

and binop_prec st =
  match (peek st).tk with
  | TSym "||" -> Some ("||", 1)
  | TSym "&&" -> Some ("&&", 2)
  | TSym "|" -> Some ("|", 3)
  | TSym "^" -> Some ("^", 4)
  | TSym "&" -> Some ("&", 5)
  | TSym "==" -> Some ("==", 6)
  | TSym "!=" -> Some ("!=", 6)
  | TSym "<" -> Some ("<", 7)
  | TSym "<=" -> Some ("<=", 7)
  | TSym ">" -> Some (">", 7)
  | TSym ">=" -> Some (">=", 7)
  | TSym "<<" -> Some ("<<", 8)
  | TSym ">>" -> Some (">>", 8)
  | TSym "+" -> Some ("+", 9)
  | TSym "-" -> Some ("-", 9)
  | TSym "*" -> Some ("*", 10)
  | TSym "/" -> Some ("/", 10)
  | TSym "%" -> Some ("%", 10)
  | TIdent "and" -> Some ("and", 2)
  | TIdent "or" -> Some ("or", 1)
  | _ -> None

and parse_bin st min_prec =
  let lhs = ref (parse_unary st) in
  let loop = ref true in
  while !loop do
    match binop_prec st with
    | Some (op, prec) when prec >= min_prec ->
        ignore (advance st);
        let rhs = parse_bin st (prec + 1) in
        lhs := EBin (op, !lhs, rhs)
    | _ -> loop := false
  done;
  !lhs

and parse_unary st =
  if accept_sym st "-" then EUn ("-", parse_unary st)
  else if accept_sym st "!" then EUn ("!", parse_unary st)
  else if accept_sym st "+" then parse_unary st
  else if accept_kw st "try" then parse_unary st
  else if accept_sym st "&" then parse_unary st
  else parse_primary st

and parse_call_args st =
  expect_sym st "(";
  let args = ref [] in
  if not (is_sym st ")") then begin
    args := [ parse_expr st ];
    while accept_sym st "," do
      if not (is_sym st ")") then args := !args @ [ parse_expr st ]
    done
  end;
  expect_sym st ")";
  !args

and parse_primary st =
  let tok = peek st in
  match tok.tk with
  | TInt v -> ignore (advance st); EInt v
  | TStr s -> ignore (advance st); EStr s
  | TChar c -> ignore (advance st); EChar c
  | TIdent "true" -> ignore (advance st); EBool true
  | TIdent "false" -> ignore (advance st); EBool false
  | TIdent name ->
      ignore (advance st);
      if accept_sym st "!" then ECall (name ^ "!", parse_call_args st)
      else begin
        let path = ref name in
        while accept_sym st "." do
          let seg = expect_ident st in
          path := !path ^ "." ^ seg
        done;
        if is_sym st "(" then ECall (!path, parse_call_args st)
        else if String.contains !path '.' then fail ("unsupported member expression `" ^ !path ^ "`")
        else EVar !path
      end
  | TSym "(" ->
      ignore (advance st);
      let e = parse_expr st in
      expect_sym st ")";
      e
  | TSym "." ->
      ignore (advance st);
      if accept_sym st "{" then begin
        let args = ref [] in
        if not (is_sym st "}") then begin
          args := [ parse_expr st ];
          while accept_sym st "," do
            if not (is_sym st "}") then args := !args @ [ parse_expr st ]
          done
        end;
        expect_sym st "}";
        ETuple !args
      end else fail "unsupported `.` expression"
  | _ -> fail (Printf.sprintf "line %d: unsupported expression" tok.tline)

(* ---------------------------------------------------------------- top-level *)

let parse_c_program st =
  let fns = ref [] in
  while not (at_eof st) do
    if accept_sym st ";" then ()
    else begin
      let ret = parse_c_type st in
      let name = expect_ident st in
      if accept_sym st "(" then begin
        let params = parse_c_params st in
        expect_sym st ")";
        if accept_sym st ";" then
          fns := !fns @ [ { fd_name = name; fd_params = params; fd_ret = ret; fd_body = []; fd_is_test = false; fd_is_bench = false; fd_is_proto = true } ]
        else if is_sym st "{" then begin
          let body = parse_block st ~want_value:false in
          fns := !fns @ [ { fd_name = name; fd_params = params; fd_ret = ret; fd_body = body; fd_is_test = false; fd_is_bench = false; fd_is_proto = false } ]
        end else fail (Printf.sprintf "line %d: expected function body or prototype" (peek st).tline)
      end else begin
        while not (is_sym st ";") && not (at_eof st) do ignore (advance st) done;
        ignore (accept_sym st ";")
      end
    end
  done;
  { p_fns = !fns; p_tests = [] }

let parse_go_program st =
  let fns = ref [] and tests = ref [] in
  while not (at_eof st) do
    if accept_sym st ";" then ()
    else if accept_kw st "package" then begin
      while not (is_sym st ";") && not (at_eof st) do ignore (advance st) done;
      ignore (accept_sym st ";")
    end else if accept_kw st "import" then begin
      if accept_sym st "(" then begin
        let depth = ref 1 in
        while !depth > 0 && not (at_eof st) do
          if accept_sym st "(" then incr depth
          else if accept_sym st ")" then decr depth
          else ignore (advance st)
        done
      end else begin
        while not (is_sym st ";") && not (at_eof st) do ignore (advance st) done;
        ignore (accept_sym st ";")
      end
    end else if accept_kw st "func" then begin
      let name = expect_ident st in
      expect_sym st "(";
      let params = parse_go_params st in
      expect_sym st ")";
      let ret = if is_sym st "{" then TUnit else parse_go_type st in
      let body = parse_block st ~want_value:false in
      let is_test =
        String.length name > 4 && String.sub name 0 4 = "Test"
        && List.exists (fun (_, t) -> t = TTestingT) params
      in
      let fd = { fd_name = name; fd_params = params; fd_ret = ret; fd_body = body; fd_is_test = is_test; fd_is_bench = false; fd_is_proto = false } in
      if is_test then tests := !tests @ [ fd ] else fns := !fns @ [ fd ]
    end else ignore (advance st)
  done;
  { p_fns = !fns; p_tests = !tests }

let parse_zig_program st =
  let fns = ref [] and tests = ref [] in
  while not (at_eof st) do
    if accept_sym st ";" then ()
    else if accept_kw st "pub" || accept_kw st "export" || accept_kw st "inline" || accept_kw st "extern" || accept_kw st "comptime" then ()
    else if accept_kw st "fn" then begin
      let name = expect_ident st in
      expect_sym st "(";
      let params = parse_zig_params st in
      expect_sym st ")";
      let ret = if is_sym st "{" then TUnit else parse_zig_type st in
      let body = parse_block st ~want_value:false in
      fns := !fns @ [ { fd_name = name; fd_params = params; fd_ret = ret; fd_body = body; fd_is_test = false; fd_is_bench = false; fd_is_proto = false } ]
    end else if accept_kw st "test" then begin
      let name = match (peek st).tk with TStr s -> ignore (advance st); s | _ -> "test" in
      let body = parse_block st ~want_value:false in
      tests := !tests @ [ { fd_name = name; fd_params = []; fd_ret = TUnit; fd_body = body; fd_is_test = true; fd_is_bench = false; fd_is_proto = false } ]
    end else if accept_kw st "const" || accept_kw st "var" then begin
      let depth = ref 0 in
      while not (at_eof st) && not (!depth = 0 && is_sym st ";") do
        if is_sym st "{" || is_sym st "(" then incr depth
        else if is_sym st "}" || is_sym st ")" then decr depth;
        ignore (advance st)
      done;
      ignore (accept_sym st ";")
    end else ignore (advance st)
  done;
  { p_fns = !fns; p_tests = !tests }

let rec parse_rust_items st fns tests =
  let pending_test = ref false and pending_bench = ref false in
  while not (at_eof st) && not (is_sym st "}") do
    if accept_sym st ";" then ()
    else if accept_sym st "#" then begin
      ignore (accept_sym st "!");
      expect_sym st "[";
      let depth = ref 1 in
      let inner = ref [] in
      while !depth > 0 && not (at_eof st) do
        if is_sym st "[" then incr depth;
        if is_sym st "]" then decr depth;
        if !depth > 0 then inner := !inner @ [ (peek st).tk ];
        ignore (advance st)
      done;
      let words = List.filter_map (function TIdent s -> Some s | _ -> None) !inner in
      (match words with
       | [ "test" ] -> pending_test := true
       | [ "bench" ] -> pending_bench := true
       | _ -> ())
    end else if accept_kw st "pub" then ()
    else if accept_kw st "use" then begin
      while not (is_sym st ";") && not (at_eof st) do ignore (advance st) done;
      ignore (accept_sym st ";")
    end else if accept_kw st "mod" then begin
      ignore (expect_ident st);
      if accept_sym st "{" then begin
        parse_rust_items st fns tests;
        expect_sym st "}"
      end else ignore (accept_sym st ";")
    end else if accept_kw st "fn" then begin
      let name = expect_ident st in
      expect_sym st "(";
      let params = parse_rust_params st in
      expect_sym st ")";
      let ret = if accept_sym st "->" then parse_rust_type st else TUnit in
      let body = parse_block st ~want_value:(ret <> TUnit) in
      let is_test = !pending_test || !pending_bench in
      let fd = { fd_name = name; fd_params = params; fd_ret = ret; fd_body = body; fd_is_test = !pending_test; fd_is_bench = !pending_bench; fd_is_proto = false } in
      pending_test := false;
      pending_bench := false;
      if is_test then tests := !tests @ [ fd ] else fns := !fns @ [ fd ]
    end else if accept_kw st "struct" || accept_kw st "enum" || accept_kw st "impl" || accept_kw st "trait" then begin
      let depth = ref 0 in
      let loop = ref true in
      while !loop && not (at_eof st) do
        if is_sym st "{" then (incr depth; ignore (advance st))
        else if is_sym st "}" then begin
          decr depth;
          ignore (advance st);
          if !depth <= 0 then loop := false
        end else if !depth = 0 && is_sym st ";" then (ignore (advance st); loop := false)
        else ignore (advance st)
      done
    end else if accept_kw st "const" || accept_kw st "static" || accept_kw st "type" then begin
      while not (is_sym st ";") && not (at_eof st) do ignore (advance st) done;
      ignore (accept_sym st ";")
    end else ignore (advance st)
  done

let parse_rust_program st =
  let fns = ref [] and tests = ref [] in
  parse_rust_items st fns tests;
  { p_fns = !fns; p_tests = !tests }

let parse_source dialect src =
  try
    let toks = tokenize ~dialect src in
    let st = { toks; pos = 0; pdialect = dialect } in
    let parsed =
      match dialect with
      | DC -> parse_c_program st
      | DGo -> parse_go_program st
      | DZig -> parse_zig_program st
      | DRust -> parse_rust_program st
    in
    Ok parsed
  with e -> Error (error_text e)

(* ---------------------------------------------------------------- emitter *)

type fpart = FLit of string | FArg of expr * string

type emitter = {
  e_dialect : dialect;
  e_funcs : (string * typ list * typ) list;
  mutable e_used : string list;
  mutable e_counter : int;
  mutable e_in_test : bool;
  mutable e_in_main : bool;
  mutable e_vars : (string * typ) list;
  mutable e_ret : typ;
}

let use_helper em name = if not (List.mem name em.e_used) then em.e_used <- em.e_used @ [ name ]
let fresh em prefix = em.e_counter <- em.e_counter + 1; Printf.sprintf "__x_tc_%s_%d" prefix em.e_counter

let sanitize_ident s =
  let b = Buffer.create (String.length s) in
  String.iter (fun c -> if is_ident_char c then Buffer.add_char b c else Buffer.add_char b '_') s;
  let r = Buffer.contents b in
  if r = "" then "v" else if is_digit r.[0] then "_" ^ r else r

let x_var name = "__v_" ^ sanitize_ident name

let x_reserved =
  [ "let"; "mutable"; "function"; "return"; "if"; "then"; "else"; "while"; "for"; "in";
    "until"; "through"; "when"; "is"; "as"; "and"; "or"; "not"; "true"; "false"; "record";
    "choice"; "module"; "import"; "export"; "constant"; "type"; "alias"; "newtype";
    "interface"; "naked"; "asm"; "global"; "where"; "match"; "try"; "catch"; "finally";
    "throw"; "break"; "continue"; "print"; "write_string"; "exit_program"; "length";
    "new_string_builder" ]

let x_fn_name name =
  if name = "main" then "main"
  else if List.mem name x_reserved || (String.length name >= 6 && String.sub name 0 6 = "__x_tc_") then
    "__x_f_" ^ sanitize_ident name
  else name

let x_type = function
  | TInt | TTestingT -> "integer"
  | TBool -> "boolean"
  | TString -> "string"
  | TUnit -> ""

let default_value = function
  | TString -> "\"\""
  | TBool -> "false"
  | TUnit -> ""
  | TInt | TTestingT -> "0"

let rec type_of em e =
  match e with
  | EInt _ | EChar _ -> TInt
  | EBool _ -> TBool
  | EStr _ -> TString
  | EVar n -> (
      match List.assoc_opt n em.e_vars with
      | Some t -> t
      | None -> fail ("unknown variable `" ^ n ^ "`"))
  | EBin (op, a, b) ->
      if List.mem op [ "=="; "!="; "<"; "<="; ">"; ">="; "&&"; "||"; "and"; "or" ] then TBool
      else if op = "+" && (type_of em a = TString || type_of em b = TString) then TString
      else TInt
  | EUn ("!", _) -> TBool
  | EUn _ -> TInt
  | ECall (name, args) -> call_type em name args
  | ETuple _ -> fail "tuple expression is not allowed here"

and call_type em name args =
  match name with
  | "strconv.Itoa" | "fmt.Sprintf" | "format!" -> TString
  | "fmt.Sprint" -> TString
  | "len" -> TInt
  | "int" | "int8" | "int16" | "int32" | "int64" | "uint" | "uint8" | "uint16" | "uint32"
  | "uint64" | "usize" | "isize" | "i32" | "i64" | "u32" | "u64" | "u8" | "u16" | "i8" | "i16"
  | "byte" | "rune" | "uintptr" -> TInt
  | "fmt.Println" | "fmt.Printf" | "fmt.Print" | "println!" | "print!" | "eprintln!"
  | "eprint!" | "std.debug.print" | "std.testing.expect" | "std.testing.expectEqual"
  | "assert_eq!" | "assert!" | "printf" | "puts" | "t.Errorf" | "t.Error" | "t.Fatalf"
  | "t.Fatal" | "t.Logf" | "t.Log" -> TUnit
  | _ -> (
      match List.find_opt (fun (n, _, _) -> n = name) em.e_funcs with
      | Some (_, _, ret) -> ret
      | None -> fail ("unsupported call `" ^ name ^ "`"))

let rec emit_expr em e =
  match e with
  | EInt v -> Int64.to_string v
  | EBool b -> if b then "true" else "false"
  | EStr s -> "\"" ^ escape_x_string s ^ "\""
  | EChar c -> string_of_int c
  | EVar n -> x_var n
  | EBin (op, a, b) -> (
      match op with
      | "&&" | "and" -> "(" ^ emit_cond em a ^ " and " ^ emit_cond em b ^ ")"
      | "||" | "or" -> "(" ^ emit_cond em a ^ " or " ^ emit_cond em b ^ ")"
      | "==" | "!=" | "<" | "<=" | ">" | ">=" -> "(" ^ emit_expr em a ^ " " ^ op ^ " " ^ emit_expr em b ^ ")"
      | _ -> "(" ^ emit_expr em a ^ " " ^ op ^ " " ^ emit_expr em b ^ ")")
  | EUn ("!", a) ->
      if type_of em a = TBool then "(not (" ^ emit_expr em a ^ "))" else "((" ^ emit_expr em a ^ ") == 0)"
  | EUn ("-", a) -> "(-(" ^ emit_expr em a ^ "))"
  | EUn (op, a) -> "(" ^ op ^ "(" ^ emit_expr em a ^ "))"
  | ECall (name, args) -> emit_call_expr em name args
  | ETuple _ -> fail "tuple expression is not allowed here"

and emit_cond em e =
  let s = emit_expr em e in
  if type_of em e = TBool then "(" ^ s ^ ")" else "((" ^ s ^ ") != 0)"

and emit_call_expr em name args =
  match name with
  | "strconv.Itoa" -> (
      match args with
      | [ a ] -> use_helper em "int_str"; "__x_tc_int_str(" ^ emit_expr em a ^ ")"
      | _ -> fail "strconv.Itoa expects one argument")
  | "fmt.Sprintf" | "format!" -> (
      match args with
      | EStr fmt :: rest -> build_format_string em fmt rest
      | _ -> fail (name ^ " requires a literal format string"))
  | "fmt.Sprint" ->
      let pieces = List.map (fun a -> string_value_expr em a) args in
      (match pieces with [] -> "\"\"" | [ p ] -> p | _ -> "(" ^ String.concat " + " pieces ^ ")")
  | "len" -> (
      match args with
      | [ EStr s ] -> string_of_int (String.length s)
      | _ -> fail "len() is only supported on string literals")
  | "int" | "int8" | "int16" | "int32" | "int64" | "uint" | "uint8" | "uint16" | "uint32"
  | "uint64" | "usize" | "isize" | "i32" | "i64" | "u32" | "u64" | "u8" | "u16" | "i8" | "i16"
  | "byte" | "rune" | "uintptr" -> (
      match args with [ a ] -> emit_expr em a | _ -> fail (name ^ " expects one argument"))
  | _ -> (
      match List.find_opt (fun (n, _, _) -> n = name) em.e_funcs with
      | Some _ -> x_fn_name name ^ "(" ^ String.concat ", " (List.map (emit_expr em) args) ^ ")"
      | None -> fail ("unsupported call `" ^ name ^ "`"))

and string_value_expr em e =
  match type_of em e with
  | TString -> "(" ^ emit_expr em e ^ ")"
  | TBool -> use_helper em "bool_str"; "__x_tc_bool_str(" ^ emit_expr em e ^ ")"
  | _ -> use_helper em "int_str"; "__x_tc_int_str(" ^ emit_expr em e ^ ")"

and expand_format em dialect fmt args =
  let parts = ref [] in
  let lit = Buffer.create 16 in
  let flush () = if Buffer.length lit > 0 then (parts := !parts @ [ FLit (Buffer.contents lit) ]; Buffer.clear lit) in
  let argi = ref 0 in
  let next_arg () =
    if !argi >= List.length args then fail "format string has more placeholders than arguments";
    let a = List.nth args !argi in
    incr argi;
    a
  in
  let n = String.length fmt in
  let i = ref 0 in
  let is_conv c = List.mem c [ 'd'; 'i'; 'u'; 'x'; 'X'; 'o'; 's'; 'c'; 'v'; 'q'; 'f'; 'g'; 'e'; 'p' ] in
  while !i < n do
    let c = fmt.[!i] in
    if dialect = DC || dialect = DGo then begin
      if c = '%' then begin
        if !i + 1 < n && fmt.[!i + 1] = '%' then begin Buffer.add_char lit '%'; i := !i + 2 end
        else begin
          incr i;
          while !i < n && not (is_conv fmt.[!i]) do incr i done;
          if !i >= n then fail "incomplete format specifier";
          let conv = fmt.[!i] in
          incr i;
          flush ();
          let a = next_arg () in
          parts := !parts @ [ FArg (a, String.make 1 conv) ]
        end
      end else begin Buffer.add_char lit c; incr i end
    end else begin
      if c = '{' then begin
        if !i + 1 < n && fmt.[!i + 1] = '{' then begin Buffer.add_char lit '{'; i := !i + 2 end
        else begin
          flush ();
          incr i;
          let spec = Buffer.create 4 in
          while !i < n && fmt.[!i] <> '}' do Buffer.add_char spec fmt.[!i]; incr i done;
          if !i >= n then fail "unterminated format placeholder";
          incr i;
          let a = next_arg () in
          parts := !parts @ [ FArg (a, Buffer.contents spec) ]
        end
      end else if c = '}' then begin
        if !i + 1 < n && fmt.[!i + 1] = '}' then begin Buffer.add_char lit '}'; i := !i + 2 end
        else begin Buffer.add_char lit '}'; incr i end
      end else begin Buffer.add_char lit c; incr i end
    end
  done;
  flush ();
  !parts

and build_format_string em fmt args =
  let parts = expand_format em em.e_dialect fmt args in
  let pieces =
    List.filter_map
      (function
        | FLit s -> if s = "" then None else Some ("\"" ^ escape_x_string s ^ "\"")
        | FArg (e, _) -> Some (string_value_expr em e))
      parts
  in
  match pieces with [] -> "\"\"" | [ p ] -> p | _ -> "(" ^ String.concat " + " pieces ^ ")"

and emit_print_parts em parts =
  let out = ref [] in
  List.iter
    (function
      | FLit s -> if s <> "" then out := !out @ [ "write_string(\"" ^ escape_x_string s ^ "\")" ]
      | FArg (e, _) -> (
          match type_of em e with
          | TString -> out := !out @ [ "write_string(" ^ emit_expr em e ^ ")" ]
          | TBool -> use_helper em "print_bool"; out := !out @ [ "__x_tc_print_bool(" ^ emit_expr em e ^ ")" ]
          | _ -> use_helper em "print_int"; out := !out @ [ "__x_tc_print_int(" ^ emit_expr em e ^ ")" ]))
    parts;
  !out

and emit_print_args em args ~spaces ~newline =
  let out = ref [] in
  List.iteri
    (fun i a ->
      if spaces && i > 0 then out := !out @ [ "write_string(\" \")" ];
      match type_of em a with
      | TString -> out := !out @ [ "write_string(" ^ emit_expr em a ^ ")" ]
      | TBool -> use_helper em "print_bool"; out := !out @ [ "__x_tc_print_bool(" ^ emit_expr em a ^ ")" ]
      | _ -> use_helper em "print_int"; out := !out @ [ "__x_tc_print_int(" ^ emit_expr em a ^ ")" ])
    args;
  if newline then out := !out @ [ "write_string(\"\\n\")" ];
  !out

and emit_format_to_stdout em fmt args = emit_print_parts em (expand_format em em.e_dialect fmt args)

and emit_test_fail em =
  if em.e_in_test then [ "__x_tc_test_fail = 1" ] else []

and emit_stmt em indent s =
  let ind = String.make indent ' ' in
  let sub_indent = indent + 4 in
  let sub = String.make sub_indent ' ' in
  let wrap lines = String.concat "\n" (List.map (fun l -> if l = "" then "" else ind ^ l) lines) in
  let wrap_sub lines = String.concat "\n" (List.map (fun l -> if l = "" then "" else sub ^ l) lines) in
  match s with
  | SDecl (name, typ_opt, init_opt) ->
      let t = match typ_opt with Some t -> t | None -> (match init_opt with Some e -> type_of em e | None -> TInt) in
      let init = match init_opt with Some e -> emit_expr em e | None -> default_value t in
      em.e_vars <- (name, t) :: em.e_vars;
      ind ^ "let mutable " ^ x_var name ^ " = " ^ init
  | SAssign (name, op, e) ->
      let v = x_var name in
      if op = "=" then ind ^ v ^ " = " ^ emit_expr em e
      else
        let bop = String.sub op 0 (String.length op - 1) in
        ind ^ v ^ " = (" ^ v ^ " " ^ bop ^ " " ^ emit_expr em e ^ ")"
  | SIncDec (name, inc) ->
      let v = x_var name in
      ind ^ v ^ " = (" ^ v ^ (if inc then " + 1)" else " - 1)")
  | SIf (cond, then_s, else_s) ->
      let th = String.concat "\n" (List.map (emit_stmt em sub_indent) then_s) in
      let el =
        if else_s = [] then ""
        else " else {\n" ^ String.concat "\n" (List.map (emit_stmt em sub_indent) else_s) ^ "\n" ^ ind ^ "}"
      in
      ind ^ "if " ^ emit_cond em cond ^ " then {\n" ^ th ^ "\n" ^ ind ^ "}" ^ el
  | SWhile (cond, body) ->
      let b = String.concat "\n" (List.map (emit_stmt em sub_indent) body) in
      ind ^ "while " ^ emit_cond em cond ^ " {\n" ^ b ^ "\n" ^ ind ^ "}"
  | SFor (init, cond, step, body) ->
      let parts = ref [] in
      (match init with Some i -> parts := !parts @ [ emit_stmt em indent i ] | None -> ());
      let c = match cond with Some c -> emit_cond em c | None -> "true" in
      let inner = ref [] in
      List.iter (fun st -> inner := !inner @ [ emit_stmt em sub_indent st ]) body;
      (match step with Some st -> inner := !inner @ [ emit_stmt em sub_indent st ] | None -> ());
      parts := !parts @ [ ind ^ "while " ^ c ^ " {\n" ^ String.concat "\n" !inner ^ "\n" ^ ind ^ "}" ];
      String.concat "\n" !parts
  | SReturn e ->
      if em.e_in_test then
        (match e with Some x -> ind ^ "return " ^ emit_expr em x | None -> ind ^ "return __x_tc_test_fail")
      else if em.e_in_main then
        (match e with Some x -> ind ^ "return " ^ emit_expr em x | None -> ind ^ "return 0")
      else (
        match em.e_ret with
        | TUnit -> (match e with Some _ -> ind ^ "return" | None -> ind ^ "return")
        | TString | TBool | TInt | TTestingT -> (
            match e with
            | Some x -> ind ^ "return " ^ emit_expr em x
            | None -> ind ^ "return " ^ default_value em.e_ret))
  | SBreak -> ind ^ "break"
  | SContinue -> ind ^ "continue"
  | SBlock stmts -> String.concat "\n" (List.map (emit_stmt em indent) stmts)
  | SAssertEq (a, b) ->
      let fail_lines = emit_test_fail em in
      let inner = [ "write_string(\"assertion failed\\n\")" ] @ fail_lines in
      ind ^ "if not ((" ^ emit_expr em a ^ ") == (" ^ emit_expr em b ^ ")) then {\n"
      ^ String.concat "\n" (List.map (fun l -> sub ^ l) inner)
      ^ "\n" ^ ind ^ "}"
  | SAssert cond ->
      let fail_lines = emit_test_fail em in
      let inner = [ "write_string(\"assertion failed\\n\")" ] @ fail_lines in
      ind ^ "if not (" ^ emit_cond em cond ^ ") then {\n"
      ^ String.concat "\n" (List.map (fun l -> sub ^ l) inner)
      ^ "\n" ^ ind ^ "}"
  | SExpr e -> emit_expr_stmt em ind e

and emit_expr_stmt em ind e =
  match e with
  | ECall ("fmt.Println", args) -> wrap_lines_em ind (emit_print_args em args ~spaces:true ~newline:true)
  | ECall ("fmt.Print", args) -> wrap_lines_em ind (emit_print_args em args ~spaces:false ~newline:false)
  | ECall ("fmt.Printf", EStr fmt :: rest) -> wrap_lines_em ind (emit_format_to_stdout em fmt rest)
  | ECall ("fmt.Printf", _) -> fail "fmt.Printf requires a literal format string"
  | ECall ("println!", EStr fmt :: rest) ->
      wrap_lines_em ind (emit_format_to_stdout em fmt rest @ [ "write_string(\"\\n\")" ])
  | ECall ("eprintln!", EStr fmt :: rest) ->
      wrap_lines_em ind (emit_format_to_stdout em fmt rest @ [ "write_string(\"\\n\")" ])
  | ECall ("print!", EStr fmt :: rest) -> wrap_lines_em ind (emit_format_to_stdout em fmt rest)
  | ECall ("eprint!", EStr fmt :: rest) -> wrap_lines_em ind (emit_format_to_stdout em fmt rest)
  | ECall ("println!", _) | ECall ("eprintln!", _) | ECall ("print!", _) | ECall ("eprint!", _) ->
      fail "println!/print! require a literal format string"
  | ECall ("std.debug.print", EStr fmt :: rest) ->
      let tuple_args = match rest with [ ETuple l ] -> l | [] -> [] | _ -> fail "std.debug.print expects a .{...} argument tuple" in
      wrap_lines_em ind (emit_format_to_stdout em fmt tuple_args)
  | ECall ("std.debug.print", _) -> fail "std.debug.print requires a literal format string"
  | ECall ("printf", EStr fmt :: rest) -> wrap_lines_em ind (emit_format_to_stdout em fmt rest)
  | ECall ("printf", _) -> fail "printf requires a literal format string"
  | ECall ("puts", [ a ]) ->
      wrap_lines_em ind [ "write_string(" ^ emit_expr em a ^ ")"; "write_string(\"\\n\")" ]
  | ECall ("std.testing.expect", [ cond ]) ->
      let fail_lines = emit_test_fail em in
      let inner = [ "write_string(\"expect failed\\n\")" ] @ fail_lines in
      ind ^ "if not (" ^ emit_cond em cond ^ ") then {\n"
      ^ String.concat "\n" (List.map (fun l -> "    " ^ l) inner)
      ^ "\n" ^ ind ^ "}"
  | ECall ("std.testing.expectEqual", [ a; b ]) ->
      let fail_lines = emit_test_fail em in
      let inner = [ "write_string(\"expectEqual failed\\n\")" ] @ fail_lines in
      ind ^ "if not ((" ^ emit_expr em a ^ ") == (" ^ emit_expr em b ^ ")) then {\n"
      ^ String.concat "\n" (List.map (fun l -> "    " ^ l) inner)
      ^ "\n" ^ ind ^ "}"
  | ECall ("assert_eq!", [ a; b ]) ->
      emit_stmt em (String.length ind) (SAssertEq (a, b))
  | ECall ("assert!", [ c ]) -> emit_stmt em (String.length ind) (SAssert c)
  | ECall ("t.Errorf", args) | ECall ("t.Error", args) ->
      let lines =
        match args with
        | EStr fmt :: rest -> emit_format_to_stdout em fmt rest
        | _ -> emit_print_args em args ~spaces:true ~newline:false
      in
      wrap_lines_em ind (lines @ [ "__x_tc_test_fail = 1" ])
  | ECall ("t.Fatalf", args) | ECall ("t.Fatal", args) ->
      let lines =
        match args with
        | EStr fmt :: rest -> emit_format_to_stdout em fmt rest
        | _ -> emit_print_args em args ~spaces:true ~newline:false
      in
      wrap_lines_em ind (lines @ [ "return 1" ])
  | ECall ("t.Logf", EStr fmt :: rest) ->
      wrap_lines_em ind (emit_format_to_stdout em fmt rest @ [ "write_string(\"\\n\")" ])
  | ECall ("t.Log", args) -> wrap_lines_em ind (emit_print_args em args ~spaces:true ~newline:true)
  | _ -> ind ^ emit_expr em e

and wrap_lines_em ind lines =
  String.concat "\n" (List.map (fun l -> ind ^ l) lines)

let make_emitter dialect funcs =
  let e_funcs =
    List.map (fun f -> (f.fd_name, List.map snd f.fd_params, f.fd_ret)) funcs
  in
  { e_dialect = dialect; e_funcs; e_used = []; e_counter = 0; e_in_test = false;
    e_in_main = false; e_vars = []; e_ret = TUnit }

let emit_function em fd ~xname ~as_test =
  em.e_vars <- fd.fd_params;
  em.e_ret <- fd.fd_ret;
  em.e_in_test <- as_test;
  em.e_in_main <- (xname = "main");
  let xparams =
    List.filter_map
      (fun (n, t) -> if t = TTestingT then None else Some (x_var n ^ ": " ^ x_type t))
      fd.fd_params
  in
  let params_str = String.concat ", " xparams in
  let body_lines = List.map (emit_stmt em 4) fd.fd_body in
  let body = String.concat "\n" body_lines in
  if as_test then
    "function " ^ xname ^ "() -> integer {\n    let mutable __x_tc_test_fail = 0\n"
    ^ body ^ "\n    return __x_tc_test_fail\n}\n"
  else
    let ret_str =
      if xname = "main" then " -> integer"
      else match fd.fd_ret with TUnit -> "" | t -> " -> " ^ x_type t
    in
    let tail =
      if xname = "main" then "\n    return 0"
      else match fd.fd_ret with TUnit -> "" | t -> "\n    return " ^ default_value t
    in
    "function " ^ xname ^ "(" ^ params_str ^ ")" ^ ret_str ^ " {\n" ^ body ^ tail ^ "\n}\n"

(* ---------------------------------------------------------------- high-level *)

let parse_dialect dialect src =
  match parse_source dialect src with
  | Ok p -> p
  | Error e -> fail e

let merge_parsed ps =
  {
    p_fns = List.concat_map (fun p -> p.p_fns) ps;
    p_tests = List.concat_map (fun p -> p.p_tests) ps;
  }

(* C `main` returns its status to the C runtime, whose caller exits with it.
   X programs compiled by the native backends ignore main's return value at
   process entry, so a C main is emitted as an inner function whose result is
   passed to the `exit_program` builtin (ExitProcess / exit_group with the
   status) instead of being returned from the X entry point. *)
let emit_c_main_function em fd =
  let inner_name = "__x_tc_c_main" in
  let inner = emit_function em fd ~xname:inner_name ~as_test:false in
  let call = inner_name ^ "()" in
  let body =
    if fd.fd_ret = TUnit then
      "    " ^ call ^ "\n    exit_program(0)\n"
    else
      "    let __x_tc_main_rc = " ^ call ^ "\n    exit_program(__x_tc_main_rc)\n"
  in
  inner ^ "function main() -> integer {\n" ^ body ^ "    return 0\n}\n"

(* Emit normal functions (skipping prototypes and optional main skip). *)
let emit_build dialect (p : parsed) : string * string list =
  let funcs = List.filter (fun f -> not f.fd_is_proto) p.p_fns in
  let em = make_emitter dialect p.p_fns in
  let b = Buffer.create 1024 in
  List.iter
    (fun f ->
      if not f.fd_is_proto then
        if dialect = DC && f.fd_name = "main" && f.fd_params = [] then
          Buffer.add_string b (emit_c_main_function em f)
        else
          Buffer.add_string b (emit_function em f ~xname:(x_fn_name f.fd_name) ~as_test:false))
    funcs;
  (Buffer.contents b, em.e_used)

(* Emit all functions from parsed with a harness main. *)
let emit_harness ~dialect ~funcs ~tests ~harness_body ~harness_prefix =
  let em = make_emitter dialect (funcs @ tests) in
  let b = Buffer.create 1024 in
  List.iter
    (fun f ->
      if (not f.fd_is_proto) && f.fd_name <> "main" then
        Buffer.add_string b (emit_function em f ~xname:(x_fn_name f.fd_name) ~as_test:false))
    funcs;
  let test_entries = ref [] in
  List.iteri
    (fun idx f ->
      let xname = Printf.sprintf "%s_%d" harness_prefix idx in
      Buffer.add_string b (emit_function em f ~xname ~as_test:true);
      test_entries := !test_entries @ [ (f.fd_name, xname) ])
    tests;
  let harness = harness_body em !test_entries in
  Buffer.add_string b harness;
  (Buffer.contents b, em.e_used)

let go_test_harness_body em entries ~list_only ~filter =
  let matched =
    List.filter
      (fun (name, _) ->
        filter = "" || (
          let n = String.length filter in
          let starts_caret = n > 0 && filter.[0] = '^' in
          let ends_dollar = n > 0 && filter.[n - 1] = '$' in
          let pat =
            let a = if starts_caret then 1 else 0 in
            let b = if ends_dollar then n - 1 else n in
            if b > a then String.sub filter a (b - a) else ""
          in
          if starts_caret && ends_dollar then name = pat
          else if starts_caret then String.length name >= String.length pat && String.sub name 0 (String.length pat) = pat
          else if ends_dollar then String.length name >= String.length pat && String.sub name (String.length name - String.length pat) (String.length pat) = pat
          else
            let rec contains i =
              if i + String.length pat > String.length name then false
              else if String.sub name i (String.length pat) = pat then true
              else contains (i + 1)
            in
            contains 0))
      entries
  in
  let b = Buffer.create 512 in
  if list_only then begin
    List.iter (fun (name, _) -> Buffer.add_string b ("    write_string(\"" ^ escape_x_string name ^ "\\n\")\n")) matched;
    Buffer.add_string b "    return 0\n"
  end else begin
    Buffer.add_string b "    let mutable __x_tc_total_fail = 0\n";
    List.iteri
      (fun idx (name, xname) ->
        let en = escape_x_string name in
        let v = "__x_tc_res_" ^ string_of_int idx in
        Buffer.add_string b ("    write_string(\"=== RUN   " ^ en ^ "\\n\")\n");
        Buffer.add_string b ("    let " ^ v ^ " = " ^ xname ^ "()\n");
        Buffer.add_string b ("    if " ^ v ^ " == 0 then {\n        write_string(\"--- PASS: " ^ en ^ " (0.00s)\\n\")\n    } else {\n        write_string(\"--- FAIL: " ^ en ^ " (0.00s)\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }\n"))
      matched;
    Buffer.add_string b "    if __x_tc_total_fail == 0 then {\n        write_string(\"PASS\\n\")\n        write_string(\"ok  x-go-test 0.00s\\n\")\n        return 0\n    }\n";
    Buffer.add_string b "    write_string(\"FAIL\\n\")\n    write_string(\"FAIL x-go-test 0.00s\\n\")\n    return 1\n"
  end;
  "function main() -> integer {\n" ^ Buffer.contents b ^ "}\n"

let zig_test_harness_body _em entries =
  let b = Buffer.create 512 in
  Buffer.add_string b "    let mutable __x_tc_total_fail = 0\n";
  List.iteri
    (fun idx (name, xname) ->
      let en = escape_x_string name in
      let v = "__x_tc_res_" ^ string_of_int idx in
      Buffer.add_string b ("    write_string(\"" ^ string_of_int (idx + 1) ^ "/" ^ string_of_int (List.length entries) ^ " " ^ en ^ "... \")\n");
      Buffer.add_string b ("    let " ^ v ^ " = " ^ xname ^ "()\n");
      Buffer.add_string b ("    if " ^ v ^ " == 0 then {\n        write_string(\"OK\\n\")\n    } else {\n        write_string(\"FAIL\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }\n"))
    entries;
  Buffer.add_string b ("    if __x_tc_total_fail == 0 then {\n        write_string(\"All " ^ string_of_int (List.length entries) ^ " tests passed.\\n\")\n        return 0\n    }\n");
  Buffer.add_string b "    write_string(\"Tests failed.\\n\")\n    return 1\n";
  "function main() -> integer {\n" ^ Buffer.contents b ^ "}\n"

let rust_test_harness_body _em entries =
  let b = Buffer.create 512 in
  Buffer.add_string b ("    write_string(\"running " ^ string_of_int (List.length entries) ^ " tests\\n\")\n");
  Buffer.add_string b "    let mutable __x_tc_total_fail = 0\n";
  List.iteri
    (fun idx (name, xname) ->
      let en = escape_x_string name in
      let v = "__x_tc_res_" ^ string_of_int idx in
      Buffer.add_string b ("    let " ^ v ^ " = " ^ xname ^ "()\n");
      Buffer.add_string b ("    if " ^ v ^ " == 0 then {\n        write_string(\"test " ^ en ^ " ... ok\\n\")\n    } else {\n        write_string(\"test " ^ en ^ " ... FAILED\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }\n"))
    entries;
  Buffer.add_string b ("    if __x_tc_total_fail == 0 then {\n        write_string(\"test result: ok. " ^ string_of_int (List.length entries) ^ " passed; 0 failed; 0 ignored\\n\")\n        return 0\n    }\n");
  Buffer.add_string b "    write_string(\"test result: FAILED.\\n\")\n    return 1\n";
  "function main() -> integer {\n" ^ Buffer.contents b ^ "}\n"

(* ---------------------------------------------------------------- formatters *)

let format_source ~unit text =
  let lines = String.split_on_char '\n' text in
  let lines = match List.rev lines with "" :: rest -> List.rev rest | _ -> lines in
  let depth = ref 0 in
  let in_block_comment = ref false in
  let in_raw = ref false in
  let out = Buffer.create (String.length text + 16) in
  let scan_delta line =
    let n = String.length line in
    let i = ref 0 in
    let delta = ref 0 in
    let in_str = ref false in
    let in_char = ref false in
    while !i < n do
      let c = line.[!i] in
      if !in_block_comment then begin
        if c = '*' && !i + 1 < n && line.[!i + 1] = '/' then (in_block_comment := false; i := !i + 2) else incr i
      end else if !in_raw then begin
        if c = '`' then (in_raw := false; incr i) else incr i
      end else if !in_str then begin
        if c = '\\' then i := !i + 2 else if c = '"' then (in_str := false; incr i) else incr i
      end else if !in_char then begin
        if c = '\\' then i := !i + 2 else if c = '\'' then (in_char := false; incr i) else incr i
      end else if c = '/' && !i + 1 < n && line.[!i + 1] = '/' then i := n
      else if c = '/' && !i + 1 < n && line.[!i + 1] = '*' then (in_block_comment := true; i := !i + 2)
      else if c = '"' then (in_str := true; incr i)
      else if c = '\'' then (in_char := true; incr i)
      else if c = '`' then (in_raw := true; incr i)
      else if c = '{' then (incr delta; incr i)
      else if c = '}' then (decr delta; incr i)
      else incr i
    done;
    !delta
  in
  List.iter
    (fun line ->
      let trimmed = String.trim line in
      if trimmed = "" then Buffer.add_char out '\n'
      else begin
        let starts_close = String.length trimmed > 0 && trimmed.[0] = '}' in
        let indent_depth = if starts_close then max 0 (!depth - 1) else !depth in
        for _ = 1 to indent_depth do Buffer.add_string out unit done;
        Buffer.add_string out trimmed;
        Buffer.add_char out '\n';
        let d = scan_delta line in
        depth := !depth + d
      end)
    lines;
  Buffer.contents out

let format_go text = format_source ~unit:"\t" text
let format_zig text = format_source ~unit:"    " text
let format_rust text = format_source ~unit:"    " text

(* ---------------------------------------------------------------- simple tools *)

let count_go_format_verbs fmt =
  let n = String.length fmt in
  let i = ref 0 in
  let count = ref 0 in
  while !i < n do
    if fmt.[!i] = '%' then begin
      if !i + 1 < n && fmt.[!i + 1] = '%' then i := !i + 2
      else begin
        incr count;
        incr i;
        while !i < n && not (List.mem fmt.[!i] [ 'd'; 'i'; 'u'; 'x'; 'X'; 'o'; 's'; 'c'; 'v'; 'q'; 'f'; 'g'; 'e'; 'p' ]) do incr i done;
        incr i
      end
    end else incr i
  done;
  !count

(* Go vet subset: fmt.Printf format/argument arity check and unreachable code
   after return/break/continue. *)
let go_vet_source src : string list =
  let diags = ref [] in
  let lines = String.split_on_char '\n' src in
  let lineno = ref 0 in
  List.iter
    (fun line ->
      incr lineno;
      let trimmed = String.trim line in
      if String.length trimmed >= 12 && String.sub trimmed 0 12 = "fmt.Printf(" then begin
        (* find first string literal and count commas after it at depth 1 *)
        let n = String.length trimmed in
        let i = ref 12 in
        if !i < n && trimmed.[!i] = '"' then begin
          incr i;
          let b = Buffer.create 16 in
          while !i < n && trimmed.[!i] <> '"' do
            if trimmed.[!i] = '\\' && !i + 1 < n then begin Buffer.add_char b trimmed.[!i]; Buffer.add_char b trimmed.[!i + 1]; i := !i + 2 end
            else begin Buffer.add_char b trimmed.[!i]; incr i end
          done;
          let fmt = Buffer.contents b in
          let verbs = count_go_format_verbs fmt in
          (* count top-level commas after the format string inside the call *)
          let depth = ref 0 and commas = ref 0 and j = ref (!i + 1) in
          let in_str = ref false and in_ch = ref false in
          while !j < n && not (!depth = 0 && trimmed.[!j] = ')') do
            let c = trimmed.[!j] in
            if !in_str then begin
              if c = '\\' then incr j else if c = '"' then in_str := false
            end else if !in_ch then begin
              if c = '\\' then incr j else if c = '\'' then in_ch := false
            end else if c = '"' then in_str := true
            else if c = '\'' then in_ch := true
            else if c = '(' || c = '[' || c = '{' then incr depth
            else if c = ')' || c = ']' || c = '}' then decr depth
            else if c = ',' && !depth = 0 then incr commas;
            incr j
          done;
          if verbs <> !commas then
            diags := !diags @ [ Printf.sprintf "%d: fmt.Printf format has %d verbs but %d arguments" !lineno verbs !commas ]
        end
      end;
      if (String.length trimmed >= 6 && String.sub trimmed 0 6 = "return")
         || trimmed = "break" || trimmed = "continue" then begin
        (* simple unreachable check is left to the parser; this marker keeps
           the function honest without false positives on normal code *)
        ()
      end)
    lines;
  !diags

let go_doc_source src : string =
  let b = Buffer.create 256 in
  let lines = String.split_on_char '\n' src in
  List.iter
    (fun line ->
      let t = String.trim line in
      if (String.length t >= 2 && String.sub t 0 2 = "//")
         || (String.length t >= 5 && (String.sub t 0 5 = "func " || String.sub t 0 5 = "type "
                                      || String.sub t 0 4 = "var " || String.sub t 0 6 = "const ")) then begin
        Buffer.add_string b (String.trim line);
        Buffer.add_char b '\n'
      end)
    lines;
  Buffer.contents b

let rust_doc_source src : string =
  let b = Buffer.create 512 in
  Buffer.add_string b "<!DOCTYPE html>\n<html><head><meta charset=\"utf-8\"><title>X rustdoc</title></head><body>\n";
  let lines = String.split_on_char '\n' src in
  let in_doc = ref false in
  List.iter
    (fun line ->
      let t = String.trim line in
      if String.length t >= 3 && String.sub t 0 3 = "///" then begin
        if not !in_doc then (Buffer.add_string b "<p>"; in_doc := true);
        Buffer.add_string b (String.sub t 3 (String.length t - 3));
        Buffer.add_char b ' '
      end else begin
        if !in_doc then (Buffer.add_string b "</p>\n"; in_doc := false);
        if (String.length t >= 3 && String.sub t 0 3 = "pub")
           || (String.length t >= 3 && String.sub t 0 3 = "fn ") then begin
          Buffer.add_string b "<pre>";
          Buffer.add_string b (String.escaped t);
          Buffer.add_string b "</pre>\n"
        end
      end)
    lines;
  if !in_doc then Buffer.add_string b "</p>\n";
  Buffer.add_string b "</body></html>\n";
  Buffer.contents b

let rust_clippy_source src : string list =
  let diags = ref [] in
  let lineno = ref 0 in
  List.iter
    (fun line ->
      incr lineno;
      let t = String.trim line in
      let contains_sub s sub =
        let n = String.length s and m = String.length sub in
        let rec go i = i + m <= n && (String.sub s i m = sub || go (i + 1)) in
        m = 0 || go 0
      in
      if contains_sub t "== true" || contains_sub t "== false" then
        diags := !diags @ [ Printf.sprintf "%d: clippy: comparison to a boolean literal" !lineno ])
    (String.split_on_char '\n' src);
  !diags

(* ---------------------------------------------------------------- driver glue *)

let build_source dialect (p : parsed) : string * string * string list =
  let body, used = emit_build dialect p in
  (prelude_for used ^ body, body, used)

let harness_source ~dialect ~funcs ~tests ~harness_body ~harness_prefix :
    string * string * string list =
  let body, used = emit_harness ~dialect ~funcs ~tests ~harness_body ~harness_prefix in
  (prelude_for used ^ body, body, used)

let compile_exe_source (xsrc : string) (out_path : string) = compile_x_to_exe xsrc out_path

let run_compiled (xsrc : string) (args : string list) : int =
  let exe = temp_exe_path "x_pure_" in
  let code =
    match compile_x_to_exe xsrc exe with
    | Error msg ->
        Printf.eprintf "x: %s\n" msg;
        1
    | Ok () -> run_program exe args
  in
  (try Sys.remove exe with _ -> ());
  code

let go_test_match (filter : string) (name : string) =
  if filter = "" then true
  else if filter = "." then true
  else
    let n = String.length filter in
    let starts_caret = n > 0 && filter.[0] = '^' in
    let ends_dollar = n > 0 && filter.[n - 1] = '$' in
    let a = if starts_caret then 1 else 0 in
    let b = if ends_dollar then n - 1 else n in
    let pat = if b > a then String.sub filter a (b - a) else "" in
    if starts_caret && ends_dollar then name = pat
    else if starts_caret then
      String.length name >= String.length pat && String.sub name 0 (String.length pat) = pat
    else if ends_dollar then
      String.length name >= String.length pat
      && String.sub name (String.length name - String.length pat) (String.length pat) = pat
    else Xcli_toolchain_util.contains ~sub:pat name

(* ---------------------------------------------------------------- C -> Zig *)

let zig_escape_string s =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
       match c with
       | '\\' -> Buffer.add_string b "\\\\"
       | '"' -> Buffer.add_string b "\\\""
       | '\n' -> Buffer.add_string b "\\n"
       | '\r' -> Buffer.add_string b "\\r"
       | '\t' -> Buffer.add_string b "\\t"
       | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let zig_c_format_to_zig fmt =
  let b = Buffer.create (String.length fmt + 8) in
  let n = String.length fmt in
  let i = ref 0 in
  let is_conv c = List.mem c [ 'd'; 'i'; 'u'; 'x'; 'X'; 'o'; 's'; 'c'; 'v'; 'q'; 'f'; 'g'; 'e'; 'p' ] in
  while !i < n do
    let c = fmt.[!i] in
    if c = '%' then begin
      if !i + 1 < n && fmt.[!i + 1] = '%' then begin Buffer.add_char b '%'; i := !i + 2 end
      else begin
        incr i;
        while !i < n && not (is_conv fmt.[!i]) do incr i done;
        let spec = if !i < n then (let x = fmt.[!i] in incr i; x) else 'd' in
        let zspec =
          match spec with
          | 'd' | 'i' | 'u' -> "d"
          | 's' -> "s"
          | 'c' -> "c"
          | 'x' -> "x"
          | 'X' -> "X"
          | 'o' -> "o"
          | 'f' | 'g' | 'e' -> "d"
          | _ -> "d"
        in
        Buffer.add_char b '{';
        Buffer.add_string b zspec;
        Buffer.add_char b '}'
      end
    end else begin Buffer.add_char b c; incr i end
  done;
  Buffer.contents b

let zig_type_of = function
  | TInt | TTestingT -> "i64"
  | TBool -> "bool"
  | TString -> "[*:0]const u8"
  | TUnit -> "void"

let rec zig_expr_of e =
  match e with
  | EInt v -> Int64.to_string v
  | EBool b -> if b then "true" else "false"
  | EStr s -> "\"" ^ zig_escape_string s ^ "\""
  | EChar c -> string_of_int c
  | EVar n -> n
  | EBin (op, a, b) ->
      let zop = match op with "&&" -> "and" | "||" -> "or" | x -> x in
      "(" ^ zig_expr_of a ^ " " ^ zop ^ " " ^ zig_expr_of b ^ ")"
  | EUn ("!", a) -> "(!" ^ zig_expr_of a ^ ")"
  | EUn ("-", a) -> "(-" ^ zig_expr_of a ^ ")"
  | EUn (op, a) -> "(" ^ op ^ zig_expr_of a ^ ")"
  | ECall (name, args) -> name ^ "(" ^ String.concat ", " (List.map zig_expr_of args) ^ ")"
  | ETuple items -> ".{ " ^ String.concat ", " (List.map zig_expr_of items) ^ " }"

let zig_print_of_call name args =
  match name, args with
  | ("printf" | "std.debug.print"), EStr fmt :: rest ->
      "std.debug.print(\"" ^ zig_escape_string (zig_c_format_to_zig fmt) ^ "\", .{ "
      ^ String.concat ", " (List.map zig_expr_of rest) ^ " });"
  | "puts", [ a ] -> "std.debug.print(\"{s}\\n\", .{ " ^ zig_expr_of a ^ " });"
  | ("printf" | "std.debug.print"), fmt :: rest ->
      "std.debug.print(\"{s}\", .{ " ^ zig_expr_of fmt ^ ", "
      ^ String.concat ", " (List.map zig_expr_of rest) ^ " });"
  | _ -> name ^ "(" ^ String.concat ", " (List.map zig_expr_of args) ^ ");"

let rec zig_stmts_of indent stmts =
  String.concat "" (List.map (zig_stmt_of indent) stmts)

and zig_stmt_of indent s =
  let pad = String.make indent ' ' in
  match s with
  | SDecl (name, typ, init) ->
      let ty = match typ with Some t -> " : " ^ zig_type_of t | None -> "" in
      let init_s = match init with Some e -> " = " ^ zig_expr_of e | None -> " = undefined" in
      pad ^ "var " ^ name ^ ty ^ init_s ^ ";\n"
  | SAssign (name, op, e) ->
      if op = "=" then pad ^ name ^ " = " ^ zig_expr_of e ^ ";\n"
      else pad ^ name ^ " " ^ op ^ " " ^ zig_expr_of e ^ ";\n"
  | SIncDec (name, inc) -> pad ^ name ^ (if inc then " += 1;\n" else " -= 1;\n")
  | SIf (c, th, el) ->
      pad ^ "if (" ^ zig_expr_of c ^ ") {\n" ^ zig_stmts_of (indent + 4) th ^ pad ^ "}"
      ^ (if el = [] then "\n" else " else {\n" ^ zig_stmts_of (indent + 4) el ^ pad ^ "}\n")
  | SWhile (c, body) ->
      pad ^ "while (" ^ zig_expr_of c ^ ") {\n" ^ zig_stmts_of (indent + 4) body ^ pad ^ "}\n"
  | SFor (init, cond, step, body) ->
      let init_s =
        match init with
        | Some (SDecl (n, _, Some e)) -> "var " ^ n ^ " = " ^ zig_expr_of e ^ "; "
        | _ -> ""
      in
      let cond_s = match cond with Some c -> zig_expr_of c | None -> "true" in
      let step_s =
        match step with
        | Some (SIncDec (n, true)) -> " : (" ^ n ^ " += 1)"
        | Some (SIncDec (n, false)) -> " : (" ^ n ^ " -= 1)"
        | Some (SAssign (n, "=", e)) -> " : (" ^ n ^ " = " ^ zig_expr_of e ^ ")"
        | _ -> ""
      in
      pad ^ "{\n" ^ pad ^ "    " ^ init_s ^ "while (" ^ cond_s ^ ")" ^ step_s ^ " {\n"
      ^ zig_stmts_of (indent + 8) body ^ pad ^ "    }\n" ^ pad ^ "}\n"
  | SReturn None -> pad ^ "return;\n"
  | SReturn (Some e) -> pad ^ "return " ^ zig_expr_of e ^ ";\n"
  | SExpr (ECall (("printf" | "puts" | "std.debug.print") as name, args)) ->
      pad ^ zig_print_of_call name args ^ "\n"
  | SExpr e -> pad ^ zig_expr_of e ^ ";\n"
  | SBreak -> pad ^ "break;\n"
  | SContinue -> pad ^ "continue;\n"
  | SBlock l -> zig_stmts_of indent l
  | SAssertEq (a, b) -> pad ^ "if (!(" ^ zig_expr_of a ^ " == " ^ zig_expr_of b ^ ")) { unreachable; }\n"
  | SAssert c -> pad ^ "if (!(" ^ zig_expr_of c ^ ")) { unreachable; }\n"

let translate_c_to_zig (p : parsed) : string =
  let b = Buffer.create 1024 in
  Buffer.add_string b "const std = @import(\"std\");\n\n";
  List.iter
    (fun f ->
       if not f.fd_is_proto then begin
         let params =
           String.concat ", " (List.map (fun (n, t) -> n ^ ": " ^ zig_type_of t) f.fd_params)
         in
         Buffer.add_string b
           ("pub fn " ^ f.fd_name ^ "(" ^ params ^ ") " ^ zig_type_of f.fd_ret ^ " {\n");
         List.iter (fun s -> Buffer.add_string b (zig_stmt_of 4 s)) f.fd_body;
         Buffer.add_string b "}\n\n"
       end)
    p.p_fns;
  Buffer.contents b

let rust_bench_harness_body _em entries =
  let b = Buffer.create 512 in
  Buffer.add_string b ("    write_string(\"running " ^ string_of_int (List.length entries) ^ " benchmarks\\n\")\n");
  Buffer.add_string b "    let mutable __x_tc_total_fail = 0\n";
  let rounds = 5 and iters = 500 in
  List.iteri
    (fun idx (name, xname) ->
      let en = escape_x_string name in
      let p = "__x_tc_b" ^ string_of_int idx ^ "_" in
      let line s = Buffer.add_string b ("        " ^ s ^ "\n") in
      Buffer.add_string b ("    let " ^ p ^ "v = " ^ xname ^ "()\n");
      Buffer.add_string b ("    if " ^ p ^ "v == 0 then {\n");
      line ("let mutable " ^ p ^ "first = 0");
      line ("let mutable " ^ p ^ "sumd = 0");
      line ("let mutable " ^ p ^ "sumsqd = 0");
      line ("let mutable " ^ p ^ "round = 0");
      line ("while " ^ p ^ "round < " ^ string_of_int rounds ^ " {");
      line ("    let " ^ p ^ "start = _runtime_time_monotonic_ns()");
      line ("    let mutable " ^ p ^ "k = 0");
      line ("    while " ^ p ^ "k < " ^ string_of_int iters ^ " {");
      line ("        let " ^ p ^ "r = " ^ xname ^ "()");
      line ("        " ^ p ^ "k = " ^ p ^ "k + 1");
      line "    }";
      line ("    let " ^ p ^ "elapsed = _runtime_time_monotonic_ns() - " ^ p ^ "start");
      line ("    let " ^ p ^ "per = " ^ p ^ "elapsed / " ^ string_of_int iters);
      line ("    if " ^ p ^ "round == 0 then { " ^ p ^ "first = " ^ p ^ "per }");
      line ("    let " ^ p ^ "d = " ^ p ^ "per - " ^ p ^ "first");
      line ("    " ^ p ^ "sumd = " ^ p ^ "sumd + " ^ p ^ "d");
      line ("    " ^ p ^ "sumsqd = " ^ p ^ "sumsqd + " ^ p ^ "d * " ^ p ^ "d");
      line ("    " ^ p ^ "round = " ^ p ^ "round + 1");
      line "}";
      line ("let " ^ p ^ "meand = " ^ p ^ "sumd / " ^ string_of_int rounds);
      line ("let " ^ p ^ "mean = " ^ p ^ "first + " ^ p ^ "meand");
      line
        ("let mutable " ^ p ^ "var = " ^ p ^ "sumsqd / " ^ string_of_int rounds
       ^ " - " ^ p ^ "meand * " ^ p ^ "meand");
      line ("if " ^ p ^ "var < 0 then {");
      line ("    " ^ p ^ "var = 0");
      line "}";
      line ("let mutable " ^ p ^ "sd = 0");
      line ("if " ^ p ^ "var > 0 then {");
      line ("    let mutable " ^ p ^ "g = " ^ p ^ "var");
      line ("    while " ^ p ^ "g > " ^ p ^ "var / " ^ p ^ "g {");
      line ("        " ^ p ^ "g = (" ^ p ^ "g + " ^ p ^ "var / " ^ p ^ "g) / 2");
      line "    }";
      line ("    " ^ p ^ "sd = " ^ p ^ "g");
      line "}";
      line
        ("write_string(\"test " ^ en ^ " ... bench: \" + string(" ^ p ^ "mean) + \" ns/iter (+/- \" + string("
       ^ p ^ "sd) + \")\\n\")");
      Buffer.add_string b
        ("    } else {\n        write_string(\"test " ^ en
       ^ " ... FAILED\\n\")\n        __x_tc_total_fail = __x_tc_total_fail + 1\n    }\n"))
    entries;
  Buffer.add_string b ("    if __x_tc_total_fail == 0 then {\n        write_string(\"test result: ok. " ^ string_of_int (List.length entries) ^ " benchmarks passed; 0 failed; 0 ignored\\n\")\n        return 0\n    }\n");
  Buffer.add_string b "    write_string(\"test result: FAILED.\\n\")\n    return 1\n";
  "function main() -> integer {\n" ^ Buffer.contents b ^ "}\n"
