(** X-Query (XCA2 section 5.2, ADR-001): a self-developed memoising query
    engine.  Every compiler phase is a query over this database, so the CLI,
    the LSP and the tests share one cache through a single [Session].

    Semantics implemented here:
    - input queries are set explicitly and bump the revision;
    - derived queries record the dependencies they actually read;
    - a stale entry is *backdated* (re-verified) when every dependency is
      still valid at the current revision, instead of recomputed;
    - dependency cycles during computation are detected and reported;
    - cancellation is a flag checked at every query entry; a cancelled
      query raises [Cancelled] (cancellation is not an error, section 5.2).

    Values are stored type-erased ([Obj.t]); the key namespace is owned by
    the caller (the driver uses keys like ["cst:0"], ["fir:0"]), so mixing
    types under one key is a programming error, as with the erased key in
    the Rust design (section 5.2.2).  Parallelism: OCaml domains could run
    independent queries concurrently; this implementation is sequential and
    deterministic (sorted logs), which satisfies the "parallel == serial
    output" invariant trivially. *)

type query_error =
  | Cycle of string list
  | Cancelled
  | Missing of string

exception Query_error of query_error

let string_of_query_error = function
  | Cycle path -> "query cycle: " ^ String.concat " -> " path
  | Cancelled -> "query cancelled"
  | Missing k -> "missing input query: " ^ k

type entry = {
  mutable value : Obj.t;
  mutable verified_at : int;
  mutable changed_at : int;
    (** revision at which the current value was produced; backdating a
        verification does not move this *)
  deps : string list; (** direct dependencies, as recorded at compute time *)
}

type db = {
  entries : (string, entry) Hashtbl.t;
  computes : (string, int) Hashtbl.t;
  mutable revision : int;
  cancelled : bool ref;
  stack : string list ref; (** keys currently being computed, innermost first *)
  frames : string list list ref; (** dependency recorders, innermost first *)
}

let create_db () : db =
  {
    entries = Hashtbl.create 63;
    computes = Hashtbl.create 63;
    revision = 0;
    cancelled = ref false;
    stack = ref [];
    frames = ref [];
  }

let revision (db : db) : int = db.revision

let cancel (db : db) : unit = db.cancelled := true
let is_cancelled (db : db) : bool = !(db.cancelled)
let clear_cancel (db : db) : unit = db.cancelled := false

let check_cancel (db : db) : unit =
  if !(db.cancelled) then raise (Query_error Cancelled)

(** Declare (or replace) an input query.  Bumping the revision is the only
    invalidation mechanism; derived entries re-verify against it. *)
let set_input (db : db) (key : string) (value : 'a) : int =
  db.revision <- db.revision + 1;
  Hashtbl.replace db.entries key
    { value = Obj.repr value; verified_at = db.revision;
      changed_at = db.revision; deps = [] };
  db.revision

let compute_count (db : db) (key : string) : int =
  match Hashtbl.find_opt db.computes key with Some n -> n | None -> 0

let total_computes (db : db) : int =
  Hashtbl.fold (fun _ n acc -> acc + n) db.computes 0

let query_keys (db : db) : string list =
  X_base.sort_strings
    (Hashtbl.fold (fun k _ acc -> k :: acc) db.entries [])

let query_log (db : db) : string =
  let lines =
    List.map
      (fun k ->
        let e = Hashtbl.find db.entries k in
        Printf.sprintf "%s verified_at=%d computes=%d deps=[%s]" k e.verified_at
          (compute_count db k)
          (String.concat "," (X_base.sort_strings e.deps)))
      (query_keys db)
  in
  String.concat "\n" lines

(** An entry is self-consistent when every dependency's value was
    produced no later than the entry's own verification and is itself
    self-consistent.  Changing an input bumps its [changed_at] past the
    verified_at of every dependent, which is exactly what makes those
    dependents recompute while untouched subgraphs backdate for free. *)
let rec self_consistent (db : db) (key : string) (seen : string list) : bool =
  if List.mem key seen then false
  else
    match Hashtbl.find_opt db.entries key with
    | None -> false
    | Some e ->
        List.for_all
          (fun d ->
            match Hashtbl.find_opt db.entries d with
            | None -> false
            | Some de ->
                de.changed_at <= e.verified_at
                && self_consistent db d (key :: seen))
          e.deps

(** Is [key] still valid at the current revision?  Backdates the entry
    (without touching [changed_at]) when it is self-consistent. *)
let is_valid (db : db) (key : string) (_seen : string list) : bool =
  match Hashtbl.find_opt db.entries key with
  | None -> false
  | Some e ->
      if e.verified_at = db.revision then true
      else if self_consistent db key [] then (
        e.verified_at <- db.revision;
        true)
      else false

(** Record that the innermost computing query depended on [key]. *)
let record_dep (db : db) (key : string) : unit =
  match !(db.frames) with
  | [] -> ()
  | frame :: rest ->
      if not (List.mem key frame) then db.frames := (key :: frame) :: rest

(** The context threaded into compute functions.  Compute functions must
    read other queries only through [cx_query]. *)
type cx = { cx_db : db }

let rec cx_query (cx : cx) (key : string) (compute : unit -> 'a) : 'a =
  record_dep cx.cx_db key; (* the caller depends on [key] *)
  query cx.cx_db key compute

and query (db : db) (key : string) (compute : unit -> 'a) : 'a =
  check_cancel db;
  (match Hashtbl.find_opt db.entries key with
  | Some e when is_valid db key [] -> Obj.obj e.value
  | _ ->
      (* cycle check *)
      if List.mem key !(db.stack) then
        raise (Query_error (Cycle (key :: !(db.stack))));
      let deps = ref [] in
      db.stack := key :: !(db.stack);
      db.frames := !deps :: !(db.frames);
      let result =
        try compute ()
        with exn ->
          db.stack := List.tl !(db.stack);
          db.frames := List.tl !(db.frames);
          raise exn
      in
      (* the recorded dependencies live in the top frame (record_dep
         rewrites the stack head, not the [deps] ref) *)
      let recorded_deps =
        match !(db.frames) with f :: _ -> f | [] -> !deps
      in
      db.frames := List.tl !(db.frames);
      db.stack := List.tl !(db.stack);
      Hashtbl.replace db.computes key (compute_count db key + 1);
      Hashtbl.replace db.entries key
        { value = Obj.repr result; verified_at = db.revision;
          changed_at = db.revision; deps = recorded_deps };
      result)

(** Convenience: read an input without a compute function.  Reading an
    input inside a computation records it as a dependency, so revision
    backdating stays sound. *)
let get_input (db : db) (key : string) : 'a option =
  record_dep db key;
  match Hashtbl.find_opt db.entries key with
  | Some e when is_valid db key [] -> Some (Obj.obj e.value)
  | _ -> None

let get_input_exn (db : db) (key : string) : 'a =
  match get_input db key with
  | Some v -> v
  | None -> raise (Query_error (Missing key))
