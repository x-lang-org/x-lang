(* Static consistency checks for X `interface` declarations.
   The parser currently records interface declarations in the AST, while
   lowering only registers their names and does not inspect their method
   sets.  This pass adds a syntax-independent frontend check before lowering
   runs, without changing parser, AST or lowering:

   - duplicate interface declaration names;
   - duplicate method names or type parameters inside an interface;
   - malformed method signatures (repeated/out-of-place `self`, duplicate
     parameter names);
   - opt-in record implementation checks.

   The language grammar has no `record ... implements ...` clause.  Until
   such a binding exists, the checker supports an explicit, conservative
   naming convention: a record named `<I>Impl` claims to implement an
   interface named `<I>` if that interface is declared in the same loaded
   program.  Records ending in `Impl` with no matching interface are ignored
   (legacy modules such as `TraitImpl` remain unaffected).  Every interface
   method must be present on the record with the same receiver form where
   applicable and compatible parameter/return types.

   Type comparisons use the AST type structure.  Signatures that mention
   generic type parameters (`<T>` / method `<U>`), aliases, `Self`, `any` or
   `_` are treated conservatively as compatible so generic or aliased legacy
   code is not rejected.  Concrete mismatches such as `integer` versus
   `string`, different named types, wrong tuple/list/function shape, or
   parameter/return arity differences are reported. *)

open Ast

let error = Ast.error

let collect_aliases (decls : decl list) =
  let aliases = Hashtbl.create 31 in
  List.iter
    (function
      | DAlias (name, _, _, _) -> Hashtbl.replace aliases name ()
      | _ -> ())
    decls;
  aliases

(* A type is conservatively compatible when it mentions a declared type
   parameter, an alias, `Self`, or the dynamic/wildcard top type. *)
let rec type_mentions_compatible_symbol aliases vars = function
  | TInfer -> true
  | TBasic _ -> false
  | TNamed (name, args) ->
      List.mem name vars
      || String.equal name "Self"
      || String.equal name "any"
      || Hashtbl.mem aliases name
      || List.exists (type_mentions_compatible_symbol aliases vars) args
  | TList t | TArray (t, _) | TChannel (t, _) ->
      type_mentions_compatible_symbol aliases vars t
  | TMap (k, v) ->
      type_mentions_compatible_symbol aliases vars k
      || type_mentions_compatible_symbol aliases vars v
  | TTuple ts | TUnion ts ->
      List.exists (type_mentions_compatible_symbol aliases vars) ts
  | TFunc (args, ret) ->
      List.exists (type_mentions_compatible_symbol aliases vars) args
      || type_mentions_compatible_symbol aliases vars ret

let rec types_compatible aliases vars a b =
  if type_mentions_compatible_symbol aliases vars a
     || type_mentions_compatible_symbol aliases vars b
  then true
  else
    match a, b with
    | TInfer, _ | _, TInfer -> true
    | TBasic x, TBasic y -> String.equal x y
    | TNamed (n1, a1), TNamed (n2, a2) ->
        String.equal n1 n2
        && List.length a1 = List.length a2
        && List.for_all2 (types_compatible aliases vars) a1 a2
    | TList x, TList y -> types_compatible aliases vars x y
    | TArray (x, nx), TArray (y, ny) ->
        nx = ny && types_compatible aliases vars x y
    | TMap (k1, v1), TMap (k2, v2) ->
        types_compatible aliases vars k1 k2
        && types_compatible aliases vars v1 v2
    | TTuple xs, TTuple ys ->
        List.length xs = List.length ys
        && List.for_all2 (types_compatible aliases vars) xs ys
    | TUnion xs, TUnion ys ->
        let normalize ts =
          List.sort String.compare (List.map string_of_type ts)
        in
        normalize xs = normalize ys
    | TFunc (args1, r1), TFunc (args2, r2) ->
        List.length args1 = List.length args2
        && List.for_all2 (types_compatible aliases vars) args1 args2
        && types_compatible aliases vars r1 r2
    | TChannel (x, d1), TChannel (y, d2) ->
        d1 = d2 && types_compatible aliases vars x y
    | _ -> false

let normalize_return = function
  | Some t -> t
  | None -> TBasic "unit"

let check_unique_type_params context names pos =
  let seen = Hashtbl.create 7 in
  List.iter
    (fun name ->
       if Hashtbl.mem seen name then
         error pos
           (Printf.sprintf "%s declares type parameter `%s` more than once"
              context name);
       Hashtbl.add seen name ())
    names

let check_self_params iface (m : func_decl) =
  let selfs = List.filter (fun p -> p.pself) m.fparams in
  match selfs with
  | [] -> ()
  | first_self :: (_ :: _ as rest) ->
      let second = List.hd rest in
      error second.ppos
        (Printf.sprintf
           "interface `%s` method `%s` declares `self` more than once"
           iface.iface_name m.fname)
  | _ ->
      (match m.fparams with
       | p :: _ when p.pself -> ()
       | _ ->
           let p = List.hd selfs in
           error p.ppos
             (Printf.sprintf
                "interface `%s` method `%s` must declare `self` as its first parameter"
                iface.iface_name m.fname))

let check_unique_params iface (m : func_decl) =
  let seen = Hashtbl.create 7 in
  List.iter
    (fun p ->
       if not p.pself then begin
         if Hashtbl.mem seen p.pname then
           error p.ppos
             (Printf.sprintf
                "interface `%s` method `%s` has duplicate parameter `%s`"
                iface.iface_name m.fname p.pname);
         Hashtbl.add seen p.pname ()
       end)
    m.fparams

let check_interface_decl (iface : interface_decl) =
  check_unique_type_params
    (Printf.sprintf "interface `%s`" iface.iface_name)
    iface.iface_type_params iface.iface_pos;
  let methods = Hashtbl.create 11 in
  List.iter
    (fun ((m : func_decl), mpos) ->
       if Hashtbl.mem methods m.fname then
         error mpos
           (Printf.sprintf
              "interface `%s` declares method `%s` more than once"
              iface.iface_name m.fname);
       Hashtbl.add methods m.fname mpos;
       check_unique_type_params
         (Printf.sprintf "interface `%s` method `%s`" iface.iface_name m.fname)
         m.ftype_params mpos;
       check_self_params iface m;
       check_unique_params iface m)
    iface.iface_methods

let impl_interface_name rec_name =
  let suffix = "Impl" in
  let n = String.length rec_name and s = String.length suffix in
  if n > s && String.sub rec_name (n - s) s = suffix then
    Some (String.sub rec_name 0 (n - s))
  else None

let record_method_mismatch rd iface mname =
  Printf.sprintf
    "record `%s` method `%s` does not match interface `%s`: "
    rd.rec_name mname iface.iface_name

let check_record_method_against_interface aliases iface rd im rm =
  let vars =
    iface.iface_type_params @ im.ftype_params
    @ rd.rec_type_params @ rm.ftype_params
  in
  let prefix = record_method_mismatch rd iface im.fname in
  let iparams = im.fparams and rparams = rm.fparams in
  let ni = List.length iparams and nr = List.length rparams in
  if ni <> nr then
    error rm.fpos
      (prefix
       ^ Printf.sprintf
           "parameter count mismatch (interface has %d parameter%s, record has %d)"
           ni (if ni = 1 then "" else "s") nr);
  List.iteri
    (fun idx (ip, rp) ->
       let param_no = idx + 1 in
       if ip.pself <> rp.pself then
         error rm.fpos
           (prefix
            ^ Printf.sprintf
                "receiver mismatch at parameter %d (interface %s, record %s)"
                param_no
                (if ip.pself then "expects `self`" else "does not use `self`")
                (if rp.pself then "uses `self`" else "does not use `self`"));
       if ip.pself then begin
         if ip.pmutable <> rp.pmutable then
           error rm.fpos
             (prefix
              ^ Printf.sprintf
                  "receiver mutability mismatch (interface expects `%s`, record has `%s`)"
                  (if ip.pmutable then "mutable self" else "self")
                  (if rp.pmutable then "mutable self" else "self"))
       end else if not (types_compatible aliases vars ip.ptype rp.ptype) then
         error rm.fpos
           (prefix
            ^ Printf.sprintf
                "parameter %d (`%s`) type mismatch (interface expects `%s`, record has `%s`)"
                param_no rp.pname
                (string_of_type ip.ptype) (string_of_type rp.ptype)))
    (List.combine iparams rparams);
  let iret = normalize_return im.fret in
  let rret = normalize_return rm.fret in
  if not (types_compatible aliases vars iret rret) then
    error rm.fpos
      (prefix
       ^ Printf.sprintf
           "return type mismatch (interface expects `%s`, record has `%s`)"
           (string_of_type iret) (string_of_type rret))

let check_record_impl aliases interfaces (rd : record_decl) =
  match impl_interface_name rd.rec_name with
  | None -> ()
  | Some iname ->
      (match Hashtbl.find_opt interfaces iname with
       | None -> ()
       | Some iface ->
           let methods = Hashtbl.create 11 in
           List.iter
             (fun (m : func_decl) ->
                if not (Hashtbl.mem methods m.fname) then
                  Hashtbl.add methods m.fname m)
             rd.rec_methods;
           List.iter
             (fun ((im : func_decl), _impos) ->
                match Hashtbl.find_opt methods im.fname with
                | None ->
                    error rd.rec_pos
                      (Printf.sprintf
                         "record `%s` does not implement interface `%s`: missing method `%s`"
                         rd.rec_name iface.iface_name im.fname)
                | Some rm ->
                    check_record_method_against_interface
                      aliases iface rd im rm)
             iface.iface_methods)

let check_program (prog : program) : unit =
  let decls = prog.declarations in
  let aliases = collect_aliases decls in
  let interfaces = Hashtbl.create 31 in
  let seen_interfaces = Hashtbl.create 31 in
  List.iter
    (function
      | DInterface iface ->
          (match Hashtbl.find_opt seen_interfaces iface.iface_name with
           | Some first ->
               error iface.iface_pos
                 (Printf.sprintf
                    "interface `%s` is declared more than once (first declaration at line %d, column %d)"
                    iface.iface_name first.line first.col)
           | None ->
               Hashtbl.add seen_interfaces iface.iface_name iface.iface_pos);
          check_interface_decl iface;
          Hashtbl.replace interfaces iface.iface_name iface
      | _ -> ())
    decls;
  List.iter
    (function
      | DRecord rd -> check_record_impl aliases interfaces rd
      | _ -> ())
    decls
