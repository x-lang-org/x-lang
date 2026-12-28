(* Static consistency checks for X `interface` declarations and generics.
   The parser records interface declarations and `where` constraints in the
   AST, while lowering only registers names and implements the dynamic
   fallback for type parameters.  This pass adds syntax-independent frontend
   checks before lowering runs:

   - duplicate interface declaration names;
   - duplicate method names or type parameters inside an interface;
   - malformed method signatures (repeated/out-of-place `self`, duplicate
     parameter names);
   - opt-in record implementation checks, including generic arity conformance
     between the record and interface type parameters and between method type
     parameters;
   - generic declaration checks (unique type parameters across functions,
     methods, records, choices, interfaces, newtype and alias; every `where`
     constraint must name a declared type parameter; a method constraint on an
     outer type parameter may not narrow it to a conflicting bound);
   - generic type-application arity checks for declared types and rejection
     of type arguments on basic type names or on type parameters themselves.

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

let plural n = if n = 1 then "" else "s"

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
  let iexp = List.length im.ftype_params in
  let ract = List.length rm.ftype_params in
  if iexp <> ract then
    error rm.fpos
      (prefix
       ^ Printf.sprintf
           "method type parameter count mismatch (interface has %d method type parameter%s, record has %d)"
           iexp (plural iexp) ract);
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
           let iexp = List.length iface.iface_type_params in
           let ract = List.length rd.rec_type_params in
           if iexp <> ract then
             error rd.rec_pos
               (Printf.sprintf
                  "record `%s` does not implement interface `%s`: type parameter count mismatch (interface has %d type parameter%s, record has %d)"
                  rd.rec_name iface.iface_name iexp (plural iexp) ract);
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

(* ------------------------------------------------------------------------- *)
(* Generic declaration and type-application checks                           *)
(*                                                                           *)
(* These checks make the statically-known part of X's generics real without  *)
(* requiring full constraint solving or monomorphisation:                    *)
(*                                                                           *)
(* - every declaration's type parameters are unique;                         *)
(* - every `where` constraint names a declared type parameter;               *)
(* - a type application `Name<...>` of a declared record/choice/interface/   *)
(*   newtype/alias (or of a generic type parameter) must supply the declared *)
(*   number of type arguments;                                               *)
(* - a type parameter is a type variable and cannot take type arguments;     *)
(* - basic types (`integer`, `string`, ...) and the built-in `Channel<T>`    *)
(*   cannot be given type arguments of their own.                            *)
(*                                                                           *)
(* Unknown symbols and qualified names stay conservative: only a declared
   type name in the same loaded program (or an in-scope type parameter) is
   checked.  A bare generic name is still accepted in a runtime type test
   (`x is Option`), which lowering treats as a discriminant test.  `where`
   constraints are recorded and validated for well-formedness, but not
   solved: generic bodies keep the dynamic fallback. *)

(* Name of a declared top-level type; only these can receive type arguments. *)
let declared_type_arity = function
  | DRecord rd -> Some (rd.rec_name, List.length rd.rec_type_params)
  | DChoice cd -> Some (cd.choice_name, List.length cd.choice_type_params)
  | DInterface idf -> Some (idf.iface_name, List.length idf.iface_type_params)
  | DNewtype (n, tps, _, _) -> Some (n, List.length tps)
  | DAlias (n, tps, _, _) -> Some (n, List.length tps)
  | DFunction _ | DConstant _ | DGlobalAsm _ | DModule _ | DImport _ -> None

(* Validation of one declaration's type parameters and `where` constraints.
   Unknown bounds stay conservative because they may be interfaces or imported
   type names; a missing bound (`any`/`_`) is rejected.  A method may repeat
   the constraint of an enclosing record/interface type parameter, but the
   repeated bound must be compatible with the enclosing one: a method cannot
   narrow `T: integer` to `T: string`. *)
let check_type_params_and_where aliases ?(outer_params = []) ?(outer_where = [])
    ?outer_context context params where_list pos =
  check_unique_type_params context params pos;
  let allowed = params @ outer_params in
  let seen = Hashtbl.create 7 in
  List.iter
    (fun wc ->
       if not (List.mem wc.wc_param allowed) then
         error wc.wc_pos
           (Printf.sprintf
              "%s has a `where` constraint for `%s`, but `%s` is not one of its type parameters"
              context wc.wc_param wc.wc_param);
       (match wc.wc_bound with
        | TInfer ->
            error wc.wc_pos
              (Printf.sprintf
                 "%s has a `where %s:` constraint with no bound type; name a type, an interface, or a declared type parameter"
                 context wc.wc_param)
        | _ -> ());
       if Hashtbl.mem seen wc.wc_param then
         error wc.wc_pos
           (Printf.sprintf
              "%s has more than one `where` constraint for `%s`"
              context wc.wc_param)
       else Hashtbl.add seen wc.wc_param ();
       (* Method-local type parameters shadow same-named outer parameters, so
          only constraints on an outer parameter can conflict with it. *)
       (match outer_context with
        | Some outer_ctx when not (List.mem wc.wc_param params) ->
            (match List.find_opt
                     (fun o -> String.equal o.wc_param wc.wc_param)
                     outer_where with
             | Some outer_wc
               when not (types_compatible aliases allowed
                           outer_wc.wc_bound wc.wc_bound) ->
                 error wc.wc_pos
                   (Printf.sprintf
                      "%s has a `where` constraint for `%s` with bound `%s`, conflicting with the `where %s: %s` constraint on %s"
                      context wc.wc_param (string_of_type wc.wc_bound)
                      wc.wc_param (string_of_type outer_wc.wc_bound) outer_ctx)
             | _ -> ())
        | _ -> ()))
    where_list

let check_decl_type_params aliases (d : decl) =
  match d with
  | DFunction fd ->
      check_type_params_and_where aliases
        (Printf.sprintf "function `%s`" fd.fname)
        fd.ftype_params fd.fwhere fd.fpos
  | DRecord rd ->
      check_type_params_and_where aliases
        (Printf.sprintf "record `%s`" rd.rec_name)
        rd.rec_type_params rd.rec_where rd.rec_pos;
      List.iter
        (fun (m : func_decl) ->
           check_type_params_and_where aliases ~outer_params:rd.rec_type_params
             ~outer_where:rd.rec_where
             ~outer_context:(Printf.sprintf "record `%s`" rd.rec_name)
             (Printf.sprintf "record `%s` method `%s`" rd.rec_name m.fname)
             m.ftype_params m.fwhere m.fpos)
        rd.rec_methods
  | DChoice cd ->
      check_type_params_and_where aliases
        (Printf.sprintf "choice `%s`" cd.choice_name)
        cd.choice_type_params cd.choice_where cd.choice_pos
  | DInterface idf ->
      check_type_params_and_where aliases
        (Printf.sprintf "interface `%s`" idf.iface_name)
        idf.iface_type_params idf.iface_where idf.iface_pos;
      List.iter
        (fun ((m : func_decl), mpos) ->
           check_type_params_and_where aliases ~outer_params:idf.iface_type_params
             ~outer_where:idf.iface_where
             ~outer_context:(Printf.sprintf "interface `%s`" idf.iface_name)
             (Printf.sprintf "interface `%s` method `%s`" idf.iface_name m.fname)
             m.ftype_params m.fwhere mpos)
        idf.iface_methods
  | DNewtype (name, tps, _, pos) ->
      check_type_params_and_where aliases
        (Printf.sprintf "newtype `%s`" name) tps [] pos
  | DAlias (name, tps, _, pos) ->
      check_type_params_and_where aliases
        (Printf.sprintf "alias `%s`" name) tps [] pos
  | DConstant _ | DGlobalAsm _ | DModule _ | DImport _ -> ()

(* Position-aware generic-application check.  `typ` carries no source
   position, so every call site passes the enclosing declaration or parameter
   position down to the diagnostic. *)
let rec check_type_at ?(allow_bare = false) arity_of in_scope pos ty =
  match ty with
  | TBasic _ | TInfer -> ()
  | TList t | TArray (t, _) | TChannel (t, _) -> check_type_at arity_of in_scope pos t
  | TMap (k, v) ->
      check_type_at arity_of in_scope pos k;
      check_type_at arity_of in_scope pos v
  | TTuple ts | TUnion ts -> List.iter (check_type_at arity_of in_scope pos) ts
  | TFunc (args, ret) ->
      List.iter (check_type_at arity_of in_scope pos) args;
      check_type_at arity_of in_scope pos ret
  | TNamed (name, args) ->
      if not (String.contains name '.') then begin
        if List.mem name in_scope then
          (match args with
           | [] -> ()
           | _ ->
               error pos
                 (Printf.sprintf
                    "type parameter `%s` cannot take type arguments; write `%s` without `<...>`"
                    name name))
        else if List.mem name basic_types then
          (match args with
           | [] -> ()
           | _ ->
               error pos
                 (Printf.sprintf
                    "type `%s` takes no type arguments but got %d"
                    name (List.length args)))
        else
          (match Hashtbl.find_opt arity_of name with
           | Some expected when List.length args <> expected ->
               (* A bare generic name in a runtime type test (`x is Option`)
                  denotes any instantiation and is accepted by lowering as a
                  discriminant test; keep that fallback.  Annotations still
                  require the declared argument count. *)
               if allow_bare && args = [] then ()
               else if expected = 0 then
                 error pos
                   (Printf.sprintf
                      "type `%s` takes no type arguments but got %d"
                      name (List.length args))
               else
                 error pos
                   (Printf.sprintf
                      "type `%s` expects %d type argument%s but got %d"
                      name expected (plural expected) (List.length args))
           | _ -> ())
      end;
      List.iter (check_type_at arity_of in_scope pos) args

let check_func_signature_types arity_of outer_scope (fd : func_decl) =
  let scope = fd.ftype_params @ outer_scope in
  List.iter
    (fun p -> check_type_at arity_of scope p.ppos p.ptype)
    fd.fparams;
  (match fd.fret with
   | Some t -> check_type_at arity_of scope fd.fpos t
   | None -> ())

(* A `where` bound must name a type, an interface, or a declared type
   parameter: list/map/tuple/union/function/channel forms are rejected.  Unknown
   named bounds stay conservative (they may be interfaces or imported types). *)
let valid_where_bound = function
  | TBasic _ | TNamed _ -> true
  | _ -> false

let check_where_bound_types arity_of params where_list =
  List.iter
    (fun wc ->
       (match wc.wc_bound with
        | TInfer -> ()
        | bound when not (valid_where_bound bound) ->
            error wc.wc_pos
              (Printf.sprintf
                 "`where %s:` constraint has bound `%s`; a constraint bound must be a basic type, an interface, a declared type, or a type parameter"
                 wc.wc_param (string_of_type bound))
        | _ -> ());
       check_type_at arity_of params wc.wc_pos wc.wc_bound)
    where_list

let check_decl_where_types arity_of (d : decl) =
  match d with
  | DFunction fd ->
      check_where_bound_types arity_of fd.ftype_params fd.fwhere
  | DRecord rd ->
      check_where_bound_types arity_of rd.rec_type_params rd.rec_where;
      List.iter
        (fun (m : func_decl) ->
           check_where_bound_types arity_of
             (m.ftype_params @ rd.rec_type_params) m.fwhere)
        rd.rec_methods
  | DChoice cd ->
      check_where_bound_types arity_of cd.choice_type_params cd.choice_where
  | DInterface idf ->
      check_where_bound_types arity_of idf.iface_type_params idf.iface_where;
      List.iter
        (fun ((m : func_decl), _mpos) ->
           check_where_bound_types arity_of
             (m.ftype_params @ idf.iface_type_params) m.fwhere)
        idf.iface_methods
  | DNewtype _ | DAlias _ | DConstant _ | DGlobalAsm _ | DModule _
  | DImport _ -> ()

let check_decl_type_applications arity_of (d : decl) =
  match d with
  | DFunction fd -> check_func_signature_types arity_of [] fd
  | DRecord rd ->
      let scope = rd.rec_type_params in
      List.iter
        (fun f -> check_type_at arity_of scope f.fld_pos f.fld_type)
        rd.rec_fields;
      List.iter
        (fun (m : func_decl) ->
           check_func_signature_types arity_of scope m)
        rd.rec_methods
  | DChoice cd ->
      let scope = cd.choice_type_params in
      List.iter
        (fun v ->
           List.iter
             (fun f -> check_type_at arity_of scope f.fld_pos f.fld_type)
             v.var_fields)
        cd.choice_variants
  | DInterface idf ->
      let scope = idf.iface_type_params in
      List.iter
        (fun ((m : func_decl), mpos) ->
           let mscope = m.ftype_params @ scope in
           List.iter
             (fun p -> check_type_at arity_of mscope p.ppos p.ptype)
             m.fparams;
           (match m.fret with
            | Some t -> check_type_at arity_of mscope mpos t
            | None -> ()))
        idf.iface_methods
  | DNewtype (name, tps, ty, pos) ->
      check_type_at arity_of tps pos ty;
      ignore name
  | DAlias (name, tps, ty, pos) ->
      check_type_at arity_of tps pos ty;
      ignore name
  | DConstant (name, ty, _, pos) ->
      (match ty with
       | Some t -> check_type_at arity_of [] pos t
       | None -> ());
      ignore name
  | DGlobalAsm _ | DModule _ | DImport _ -> ()

(* Scan expressions for type annotations that mention generic applications
   (`let x: Box<integer> = ...`) and for type tests/casts (`x is Box<...>`,
   `x as Box<...>`).  Bodies are abstract syntax; positions are approximate
   at statement granularity. *)
let rec check_expr_annotations arity_of scope pos e =
  match e.edesc with
  | EIs (a, ty) | EAs (a, ty) ->
      check_type_at ~allow_bare:true arity_of scope e.epos ty;
      check_expr_annotations arity_of scope pos a
  | EUnary (_, a) -> check_expr_annotations arity_of scope pos a
  | EBinary (_, a, b) | ERange (a, b, _) ->
      check_expr_annotations arity_of scope pos a;
      check_expr_annotations arity_of scope pos b
  | ECall (callee, args) ->
      check_expr_annotations arity_of scope pos callee;
      List.iter
        (fun a -> check_expr_annotations arity_of scope pos a.arg_value)
        args
  | EMethodCall (recv, _, args) ->
      check_expr_annotations arity_of scope pos recv;
      List.iter
        (fun a -> check_expr_annotations arity_of scope pos a.arg_value)
        args
  | EMember (recv, _) -> check_expr_annotations arity_of scope pos recv
  | EIndex (t, i) ->
      check_expr_annotations arity_of scope pos t;
      check_expr_annotations arity_of scope pos i
  | ESlice (t, s, stop) ->
      check_expr_annotations arity_of scope pos t;
      (match s with StartOmitted -> () | StartFrom x -> check_expr_annotations arity_of scope pos x);
      (match stop with
       | StopOmitted -> ()
       | StopUntil x | StopThrough x -> check_expr_annotations arity_of scope pos x)
  | EList xs | ETuple xs ->
      List.iter (check_expr_annotations arity_of scope pos) xs
  | EMap pairs ->
      List.iter
        (fun (k, v) ->
           check_expr_annotations arity_of scope pos k;
           check_expr_annotations arity_of scope pos v)
        pairs
  | ELit (LString frags) ->
      List.iter
        (function SLit _ -> () | SInterp sub -> check_expr_annotations arity_of scope pos sub)
        frags
  | EAnonFunc fd ->
      let inner = fd.ftype_params @ scope in
      List.iter
        (fun p -> check_type_at arity_of inner p.ppos p.ptype)
        fd.fparams;
      (match fd.fret with
       | Some t -> check_type_at arity_of inner fd.fpos t
       | None -> ());
      List.iter (check_stmt_annotations arity_of inner) fd.fbody
  | EChannelNew (elem, _) -> check_type_at arity_of scope e.epos elem
  | EInlineAsm ia ->
      List.iter
        (fun op -> check_expr_annotations arity_of scope pos op.ao_expr)
        (ia.ia_outputs @ ia.ia_inputs)
  | ELit _ | EUnit | EVar _ | ESelf -> ()

and check_stmt_annotations arity_of scope s =
  match s.sdesc with
  | SLet { ty = Some t; value; _ } ->
      check_type_at arity_of scope s.spos t;
      check_expr_annotations arity_of scope s.spos value
  | SLet { ty = None; value; _ } ->
      check_expr_annotations arity_of scope s.spos value
  | SAssign { target; value; _ } ->
      check_expr_annotations arity_of scope s.spos target;
      check_expr_annotations arity_of scope s.spos value
  | SIf { cond; then_block; else_block } ->
      check_expr_annotations arity_of scope s.spos cond;
      List.iter (check_stmt_annotations arity_of scope) then_block;
      (match else_block with
       | Some b -> List.iter (check_stmt_annotations arity_of scope) b
       | None -> ())
  | SWhile { cond; body } ->
      check_expr_annotations arity_of scope s.spos cond;
      List.iter (check_stmt_annotations arity_of scope) body
  | SLoop body -> List.iter (check_stmt_annotations arity_of scope) body
  | SLabeled (_, inner) -> check_stmt_annotations arity_of scope inner
  | SFor { bindings; iterable; body } ->
      check_expr_annotations arity_of scope s.spos iterable;
      List.iter (check_stmt_annotations arity_of scope) body;
      ignore bindings
  | SWhen { subject; arms } ->
      check_expr_annotations arity_of scope s.spos subject;
      List.iter
        (fun arm ->
           List.iter
             (fun pat -> check_pattern_annotations arity_of scope arm.arm_pos pat)
             arm.arm_patterns;
           (match arm.arm_guard with
            | Some g -> check_expr_annotations arity_of scope arm.arm_pos g
            | None -> ());
           List.iter (check_stmt_annotations arity_of scope) arm.arm_body)
        arms
  | SReturn (Some e) | SThrow e -> check_expr_annotations arity_of scope s.spos e
  | SReturn None | SBreak _ | SContinue _ -> ()
  | STry { body; catches; finally } ->
      List.iter (check_stmt_annotations arity_of scope) body;
      List.iter
        (fun c ->
           (match c.catch_type with
            | Some t -> check_type_at ~allow_bare:true arity_of scope c.catch_pos t
            | None -> ());
           List.iter (check_stmt_annotations arity_of scope) c.catch_body)
        catches;
      (match finally with
       | Some b -> List.iter (check_stmt_annotations arity_of scope) b
       | None -> ())
  | SConcurrently body -> List.iter (check_stmt_annotations arity_of scope) body
  | SWaitAny clauses ->
      List.iter
        (fun c ->
           check_expr_annotations arity_of scope c.wait_pos c.wait_expr;
           (match c.wait_binding with
            | Some p -> check_pattern_annotations arity_of scope c.wait_pos p
            | None -> ());
           List.iter (check_stmt_annotations arity_of scope) c.wait_body)
        clauses
  | SExpr e -> check_expr_annotations arity_of scope s.spos e

and check_pattern_annotations arity_of scope pos pat =
  match pat with
  | PType (ty, _) -> check_type_at ~allow_bare:true arity_of scope pos ty
  | PQual (_, Some args) ->
      List.iter
        (fun pa -> check_pattern_annotations arity_of scope pos pa.pat_value)
        args
  | PTuple ps -> List.iter (check_pattern_annotations arity_of scope pos) ps
  | PWild | PLit _ | PVar _ | PQual (_, None) -> ()

let check_decl_bodies arity_of (d : decl) =
  match d with
  | DFunction fd ->
      let scope = fd.ftype_params in
      List.iter (check_stmt_annotations arity_of scope) fd.fbody
  | DRecord rd ->
      let scope = rd.rec_type_params in
      List.iter
        (fun (m : func_decl) ->
           let mscope = m.ftype_params @ scope in
           List.iter (check_stmt_annotations arity_of mscope) m.fbody)
        rd.rec_methods
  | DChoice _ | DInterface _ | DNewtype _ | DAlias _ | DConstant _
  | DGlobalAsm _ | DModule _ | DImport _ -> ()

(* ------------------------------------------------------------------------- *)
(* Static substitution for directly known annotations and constructors        *)
(*                                                                           *)
(* X generics are erased at runtime: a generic function body runs with the    *)
(* same dynamic representation for every instantiation, and a constructor     *)
(* `Box(value: ...)` carries no runtime type argument.  Where the source      *)
(* still gives the checker concrete evidence, this pass recovers it:          *)
(*                                                                           *)
(*   record Box<T> { value: T }                                              *)
(*   let b: Box<integer> = Box(value: "x")   // rejected                     *)
(*   let b: Box<integer> = Box(value: 1)     // accepted                     *)
(*                                                                           *)
(* The check only fires for a *directly known* annotation of a same-program   *)
(* record or choice applied to concrete arguments, when the initializer is a  *)
(* directly matching constructor call whose supplied arguments are literals.  *)
(* It stays conservative (no diagnostic) when:                                *)
(*   - the annotation mentions a type parameter, `Self`, `any`, `_`, an alias *)
(*     or a qualified/unknown type;                                          *)
(*   - the constructor is not declared in the same loaded program;           *)
(*   - the annotated type and the constructor differ;                        *)
(*   - any argument is not a literal (its static type is unknown).           *)
(* Deeper inference through calls, variables, fields, or nested generic      *)
(* positions keeps the dynamic fallback.                                     *)

(* Substitute type parameters with concrete arguments.  Unbound parameters
   stay named, which keeps compatibility conservative. *)
let rec substitute_params bindings ty =
  match ty with
  | TBasic _ | TInfer -> ty
  | TNamed (name, args) ->
      (match List.assoc_opt name bindings with
       | Some bound -> bound
       | None -> TNamed (name, List.map (substitute_params bindings) args))
  | TList t -> TList (substitute_params bindings t)
  | TArray (t, n) -> TArray (substitute_params bindings t, n)
  | TMap (k, v) -> TMap (substitute_params bindings k, substitute_params bindings v)
  | TTuple ts -> TTuple (List.map (substitute_params bindings) ts)
  | TUnion ts -> TUnion (List.map (substitute_params bindings) ts)
  | TFunc (args, ret) ->
      TFunc (List.map (substitute_params bindings) args,
             substitute_params bindings ret)
  | TChannel (t, dir) -> TChannel (substitute_params bindings t, dir)

(* A type is concrete when it names no in-scope type parameter and no dynamic
   escape hatch.  Aliases are not expanded by this pass, so an annotation that
   names an alias stays on the conservative dynamic fallback. *)
let rec type_is_concrete vars ty =
  match ty with
  | TInfer -> false
  | TBasic _ -> true
  | TNamed (name, args) ->
      not (List.mem name vars)
      && not (String.equal name "Self")
      && not (String.equal name "any")
      && List.for_all (type_is_concrete vars) args
  | TList t | TArray (t, _) | TChannel (t, _) -> type_is_concrete vars t
  | TMap (k, v) -> type_is_concrete vars k && type_is_concrete vars v
  | TTuple ts | TUnion ts -> List.for_all (type_is_concrete vars) ts
  | TFunc (args, ret) ->
      List.for_all (type_is_concrete vars) args && type_is_concrete vars ret

(* Conservative static environment used by the substitution check.  Each
   binding records either a static type or [TInfer] for an unknown value;
   [TInfer] still shadows outer names with the same spelling. *)
type static_env = (string * typ) list list

let env_lookup env name =
  let rec go = function
    | [] -> None
    | frame :: rest ->
        (match List.assoc_opt name frame with
         | Some TInfer -> None
         | Some ty -> Some ty
         | None -> go rest)
  in
  go env

let env_bind env name ty =
  match env with
  | [] -> [ [ (name, ty) ] ]
  | frame :: rest -> ((name, ty) :: frame) :: rest

let env_bindings env names ty =
  List.fold_left (fun acc name -> env_bind acc name ty) env names

let env_push env = [] :: env

let rec env_bind_pattern env binding ty_opt =
  match binding with
  | BName name ->
      let ty =
        match ty_opt with
        | Some (TInfer) -> TInfer
        | Some t -> t
        | None -> TInfer
      in
      env_bind env name ty
  | BWild -> env
  | BTuple bs ->
      (match ty_opt with
       | Some (TTuple ts) when List.length bs = List.length ts ->
           List.fold_left2
             (fun acc b t -> env_bind_pattern acc b (Some t))
             env bs ts
       | _ ->
           List.fold_left (fun acc b -> env_bind_pattern acc b None) env bs)

(* Constructor tables for directly known records and choice variants. *)
type constructor_tables = {
  ct_records : (string, string list * field_decl list) Hashtbl.t;
  ct_choices : (string, string list * (string, field_decl list) Hashtbl.t) Hashtbl.t;
  ct_funcs : (string, typ) Hashtbl.t;
}

(* Best-effort static type of an expression, mirroring the stage1 checker:
   literals, known local bindings, `as`, homogeneous lists, all-known tuples,
   channels, arithmetic/comparison operators, and same-program function
   returns.  `None` means "not statically obvious". *)
let rec static_expr_type ct scope env e =
  match e.edesc with
  | ELit (LInt _) -> Some (TBasic "integer")
  | ELit (LFloat _) -> Some (TBasic "float")
  | ELit (LBool _) -> Some (TBasic "boolean")
  | ELit (LChar _) -> Some (TBasic "character")
  | ELit (LString _ | LRawString _) -> Some (TBasic "string")
  | EUnit -> Some (TBasic "unit")
  | EVar name ->
      (match env_lookup env name with
       | Some ty when ty <> TInfer -> Some ty
       | _ -> None)
  | EAs (_, ty) -> Some ty
  | EChannelNew (ty, dir) -> Some (TChannel (ty, dir))
  | EUnary (op, a) ->
      (match op with
       | "-" | "+" -> static_expr_type ct scope env a
       | "not" -> Some (TBasic "boolean")
       | "~" -> Some (TBasic "integer")
       | _ -> None)
  | EBinary (op, a, b) ->
      if List.mem op [ "=="; "!="; "<"; "<="; ">"; ">="; "and"; "or"; "in" ]
      then Some (TBasic "boolean")
      else if List.mem op [ "+"; "-"; "*"; "/"; "%" ] then
        (match static_expr_type ct scope env a,
               static_expr_type ct scope env b with
         | Some (TBasic an), Some (TBasic bn) ->
             if an = "integer" && bn = "integer" then Some (TBasic "integer")
             else if an = "float" && bn = "float" then Some (TBasic "float")
             else if op = "+" && an = "string" && bn = "string" then
               Some (TBasic "string")
             else None
         | _ -> None)
      else if List.mem op [ "&"; "|"; "^"; "<<"; ">>" ] then
        Some (TBasic "integer")
      else None
  | EList xs ->
      (match xs with
       | [] -> None
       | first :: rest ->
           (match static_expr_type ct scope env first with
            | None -> None
            | Some first_ty ->
                if List.for_all
                     (fun x ->
                        match static_expr_type ct scope env x with
                        | Some t -> t = first_ty
                        | None -> false)
                     rest
                then Some (TList first_ty)
                else None))
  | ETuple xs ->
      let rec go acc = function
        | [] -> Some (TTuple (List.rev acc))
        | x :: rest ->
            (match static_expr_type ct scope env x with
             | Some t -> go (t :: acc) rest
             | None -> None)
      in
      go [] xs
  | ECall ({ edesc = EVar name; _ }, _) ->
      (match Hashtbl.find_opt ct.ct_funcs name with
       | Some ty when ty <> TInfer -> Some ty
       | _ -> None)
  | _ -> None

let collect_constructors decls =
  let ct_records = Hashtbl.create 97 in
  let ct_choices = Hashtbl.create 31 in
  let ct_funcs = Hashtbl.create 97 in
  List.iter
    (function
      | DFunction fd ->
          (match fd.fret with
           | Some ty when ty <> TInfer ->
               if not (Hashtbl.mem ct_funcs fd.fname) then
                 Hashtbl.add ct_funcs fd.fname ty
           | _ -> ())
      | DRecord rd ->
          if not (Hashtbl.mem ct_records rd.rec_name) then
            Hashtbl.add ct_records rd.rec_name (rd.rec_type_params, rd.rec_fields)
      | DChoice cd ->
          if not (Hashtbl.mem ct_choices cd.choice_name) then begin
            let variants = Hashtbl.create 11 in
            List.iter
              (fun v ->
                 if not (Hashtbl.mem variants v.var_name) then
                   Hashtbl.add variants v.var_name v.var_fields)
              cd.choice_variants;
            Hashtbl.add ct_choices cd.choice_name (cd.choice_type_params, variants)
          end
      | _ -> ())
    decls;
  { ct_records; ct_choices; ct_funcs }

(* Find the argument for a constructor field: by name when the call is named,
   otherwise by declaration position. *)
let field_argument fields args field_index field_name =
  let named = List.find_opt (fun a -> a.arg_name = Some field_name) args in
  match named with
  | Some a -> Some a
  | None ->
      if List.length fields = List.length args then
        List.nth_opt args field_index
      else None

(* Compare an expected substituted field type with a statically known actual
   type.  Only definite basic mismatches (possibly nested in matching
   containers or same-name generic applications) are reported. *)
let rec check_static_types pos ~what expected actual =
  match expected, actual with
  | TBasic e, TBasic a when e <> a ->
      error pos
        (Printf.sprintf
           "%s expects `%s` but got `%s`; use `as %s` for an explicit conversion"
           what e a e)
  | TList ee, TList aa -> check_static_types pos ~what ee aa
  | TArray (ee, el), TArray (aa, al) when el = al ->
      check_static_types pos ~what ee aa
  | TMap (ek, ev), TMap (ak, av) ->
      check_static_types pos ~what ek ak;
      check_static_types pos ~what ev av
  | TTuple es, TTuple as_ when List.length es = List.length as_ ->
      List.iter2 (fun e a -> check_static_types pos ~what e a) es as_
  | TFunc (ea, er), TFunc (aa, ar) when List.length ea = List.length aa ->
      List.iter2 (fun e a -> check_static_types pos ~what e a) ea aa;
      check_static_types pos ~what er ar
  | TChannel (ee, _), TChannel (aa, _) ->
      check_static_types pos ~what ee aa
  | TNamed (en, eas), TNamed (an, aas)
    when en = an && eas <> [] && List.length eas = List.length aas ->
      List.iter2 (fun e a -> check_static_types pos ~what e a) eas aas
  | _ -> ()

(* Check a value expression against a directly known expected type.  A field
   whose declared type was a type parameter is replaced by the annotation's
   concrete argument and compared with the supplied expression's best-effort
   static type.  Directly nested constructors of the same record/choice are
   checked recursively. *)
let rec check_expected_value ct scope env ~from_param ~context expected e =
  if from_param then begin
    match static_expr_type ct scope env e with
    | Some actual -> check_static_types e.epos ~what:context expected actual
    | None -> ()
  end;
  match expected with
  | TNamed (tname, targs) when not (String.contains tname '.') && targs <> [] ->
      let check_fields what params fields args =
        if List.length params = List.length targs then begin
          let bindings = List.combine params targs in
          List.iteri
            (fun i f ->
               match field_argument fields args i f.fld_name with
               | Some a ->
                   let expected_field = substitute_params bindings f.fld_type in
                   let from_param = expected_field <> f.fld_type in
                   let context =
                     Printf.sprintf "argument `%s` of %s" f.fld_name what
                   in
                   check_expected_value ct scope env ~from_param ~context
                     expected_field a.arg_value
               | None -> ())
            fields
        end
      in
      (match e.edesc with
       | ECall ({ edesc = EVar cname; _ }, args) when cname = tname ->
           (match Hashtbl.find_opt ct.ct_records cname with
            | Some (params, fields) ->
                check_fields (Printf.sprintf "record `%s`" tname)
                  params fields args
            | None -> ())
       | EMethodCall ({ edesc = EVar cname; _ }, vname, args) when cname = tname ->
           (match Hashtbl.find_opt ct.ct_choices cname with
            | Some (params, variants) ->
                (match Hashtbl.find_opt variants vname with
                 | Some fields ->
                     check_fields
                       (Printf.sprintf "variant `%s.%s`" tname vname)
                       params fields args
                 | None -> ())
            | None -> ())
       | _ -> ())
  | _ -> ()

let check_annotated_value ct scope env expected value =
  match expected with
  | TNamed (tname, targs) when not (String.contains tname '.') && targs <> [] ->
      if List.for_all (type_is_concrete scope) targs then
        check_expected_value ct scope env ~from_param:false ~context:"value"
          expected value
  | _ -> ()

(* Walk declarations' bodies for annotated lets, assignments and returns,
   threading a conservative type environment through statements. *)
let rec check_block_static ct scope ret_ty env stmts =
  let env_ref = ref (env_push env) in
  List.iter
    (fun s -> env_ref := check_stmt_static ct scope ret_ty !env_ref s)
    stmts

and check_stmt_static ct scope ret_ty env s =
  match s.sdesc with
  | SLet { ty = Some t; binding; value; _ } ->
      check_annotated_value ct scope env t value;
      check_expr_static ct scope ret_ty env value;
      let bound_ty =
        if t = TInfer then static_expr_type ct scope env value else Some t
      in
      env_bind_pattern env binding bound_ty
  | SLet { ty = None; binding; value; _ } ->
      check_expr_static ct scope ret_ty env value;
      let bound_ty = static_expr_type ct scope env value in
      env_bind_pattern env binding bound_ty
  | SAssign { target; op; value } ->
      (match op, target.edesc with
       | "=", EVar name ->
           (match env_lookup env name with
            | Some expected ->
                check_annotated_value ct scope env expected value
            | None -> ())
       | _ -> ());
      check_expr_static ct scope ret_ty env target;
      check_expr_static ct scope ret_ty env value;
      env
  | SIf { cond; then_block; else_block } ->
      check_expr_static ct scope ret_ty env cond;
      check_block_static ct scope ret_ty env then_block;
      (match else_block with
       | Some b -> check_block_static ct scope ret_ty env b
       | None -> ());
      env
  | SWhile { cond; body } ->
      check_expr_static ct scope ret_ty env cond;
      check_block_static ct scope ret_ty env body;
      env
  | SLoop body ->
      check_block_static ct scope ret_ty env body;
      env
  | SLabeled (_, inner) -> check_stmt_static ct scope ret_ty env inner
  | SFor { bindings; iterable; body } ->
      check_expr_static ct scope ret_ty env iterable;
      let loop_env = env_bindings env bindings TInfer in
      check_block_static ct scope ret_ty loop_env body;
      env
  | SWhen { subject; arms } ->
      check_expr_static ct scope ret_ty env subject;
      List.iter
        (fun arm ->
           (match arm.arm_guard with
            | Some g -> check_expr_static ct scope ret_ty env g
            | None -> ());
           let names = List.concat_map pattern_names arm.arm_patterns in
           let arm_env = env_bindings env names TInfer in
           check_block_static ct scope ret_ty arm_env arm.arm_body)
        arms;
      env
  | SReturn (Some e) ->
      (match ret_ty with
       | Some rt -> check_annotated_value ct scope env rt e
       | None -> ());
      check_expr_static ct scope ret_ty env e;
      env
  | SReturn None | SBreak _ | SContinue _ -> env
  | SThrow e | SExpr e ->
      check_expr_static ct scope ret_ty env e;
      env
  | STry { body; catches; finally } ->
      check_block_static ct scope ret_ty env body;
      List.iter
        (fun c ->
           let catch_env =
             match c.catch_name with
             | Some name -> env_bind env name TInfer
             | None -> env
           in
           check_block_static ct scope ret_ty catch_env c.catch_body)
        catches;
      (match finally with
       | Some b -> check_block_static ct scope ret_ty env b
       | None -> ());
      env
  | SConcurrently body ->
      check_block_static ct scope ret_ty env body;
      env
  | SWaitAny clauses ->
      List.iter
        (fun c ->
           check_expr_static ct scope ret_ty env c.wait_expr;
           let names =
             match c.wait_binding with
             | Some pat -> pattern_names pat
             | None -> []
           in
           let clause_env = env_bindings env names TInfer in
           check_block_static ct scope ret_ty clause_env c.wait_body)
        clauses;
      env

and check_expr_static ct scope ret_ty env e =
  match e.edesc with
  | ELit (LString frags) ->
      List.iter
        (function
          | SLit _ -> ()
          | SInterp sub -> check_expr_static ct scope ret_ty env sub)
        frags
  | EUnary (_, a) | EIs (a, _) | EAs (a, _) ->
      check_expr_static ct scope ret_ty env a
  | EBinary (_, a, b) | ERange (a, b, _) ->
      check_expr_static ct scope ret_ty env a;
      check_expr_static ct scope ret_ty env b
  | ECall (callee, args) ->
      check_expr_static ct scope ret_ty env callee;
      List.iter
        (fun a -> check_expr_static ct scope ret_ty env a.arg_value)
        args
  | EMethodCall (recv, _, args) ->
      check_expr_static ct scope ret_ty env recv;
      List.iter
        (fun a -> check_expr_static ct scope ret_ty env a.arg_value)
        args
  | EMember (recv, _) -> check_expr_static ct scope ret_ty env recv
  | EIndex (t, i) ->
      check_expr_static ct scope ret_ty env t;
      check_expr_static ct scope ret_ty env i
  | ESlice (t, start, stop) ->
      check_expr_static ct scope ret_ty env t;
      (match start with
       | StartOmitted -> ()
       | StartFrom x -> check_expr_static ct scope ret_ty env x);
      (match stop with
       | StopOmitted -> ()
       | StopUntil x | StopThrough x -> check_expr_static ct scope ret_ty env x)
  | EList xs | ETuple xs ->
      List.iter (check_expr_static ct scope ret_ty env) xs
  | EMap pairs ->
      List.iter
        (fun (k, v) ->
           check_expr_static ct scope ret_ty env k;
           check_expr_static ct scope ret_ty env v)
        pairs
  | EAnonFunc fd ->
      let inner = fd.ftype_params @ scope in
      let params_env =
        List.map (fun p -> (p.pname, p.ptype)) fd.fparams :: env
      in
      check_block_static ct inner fd.fret params_env fd.fbody
  | EInlineAsm ia ->
      List.iter
        (fun op -> check_expr_static ct scope ret_ty env op.ao_expr)
        (ia.ia_outputs @ ia.ia_inputs)
  | ELit _ | EUnit | EVar _ | ESelf | EChannelNew _ -> ()

let check_decl_static_constructors ct (d : decl) =
  match d with
  | DFunction fd ->
      let scope = fd.ftype_params in
      let env = [ List.map (fun p -> (p.pname, p.ptype)) fd.fparams ] in
      check_block_static ct scope fd.fret env fd.fbody
  | DRecord rd ->
      let scope = rd.rec_type_params in
      List.iter
        (fun (m : func_decl) ->
           let mscope = m.ftype_params @ scope in
           let env = [ List.map (fun p -> (p.pname, p.ptype)) m.fparams ] in
           check_block_static ct mscope m.fret env m.fbody)
        rd.rec_methods
  | DConstant (_, Some ty, value, _) ->
      check_annotated_value ct [] [] ty value
  | DChoice _ | DInterface _ | DNewtype _ | DAlias _ | DConstant (_, None, _, _)
  | DGlobalAsm _ | DModule _ | DImport _ -> ()

let check_generics (prog : program) : unit =
  let decls = prog.declarations in
  let aliases = collect_aliases decls in
  let arity_of = Hashtbl.create 97 in
  List.iter
    (fun d ->
       match declared_type_arity d with
       | Some (name, n) ->
           if Hashtbl.mem arity_of name then
             (* A duplicate type name is reported by lowering; keep the
                first arity so the arity check itself stays deterministic. *)
             ()
           else Hashtbl.add arity_of name n
       | None -> ())
    decls;
  List.iter (check_decl_type_params aliases) decls;
  List.iter (check_decl_where_types arity_of) decls;
  List.iter (check_decl_type_applications arity_of) decls;
  List.iter (check_decl_bodies arity_of) decls;
  let constructors = collect_constructors decls in
  List.iter (check_decl_static_constructors constructors) decls

let check_program (prog : program) : unit =
  check_generics prog;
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
