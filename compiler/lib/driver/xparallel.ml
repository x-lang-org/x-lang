(* Work-aware, largest-first parallel scheduling inspired by FTLC's
   support/parallel policy: small programs stay single-threaded; larger work
   is distributed over OCaml 5 domains in descending-work order while the
   result list keeps the original deterministic order. *)

type policy = {
  parallel_quantum : int;
  thread_cutoff : int;
  small_program_work : int;
  max_workers : int;
}

let env_int name default =
  match Sys.getenv_opt name with
  | Some s -> (
      match int_of_string_opt (String.trim s) with
      | Some n when n > 0 -> n
      | _ -> default)
  | None -> default

let default_policy () =
  let max_workers =
    match Sys.getenv_opt "X_JOBS" with
    | Some s -> (
        match int_of_string_opt (String.trim s) with
        | Some n when n > 0 -> n
        | _ -> max 1 (Domain.recommended_domain_count ()))
    | None -> max 1 (Domain.recommended_domain_count ())
  in
  {
    parallel_quantum = 128;
    thread_cutoff = 4;
    small_program_work = 2048;
    max_workers;
  }

let default_policy_with_workers n =
  let p = default_policy () in
  { p with max_workers = max 1 n }

type schedule = {
  workers : int;
  total_work : int;
  largest_first_order : int list;
  parallel : bool;
  parallel_quantum : int;
  thread_cutoff : int;
  small_program_work : int;
}

let plan ~policy ~work items =
  let n = List.length items in
  let indexed = List.mapi (fun i w -> (i, w)) work in
  let total_work = List.fold_left (fun acc (_, w) -> acc + max 0 w) 0 indexed in
  let order =
    List.sort
      (fun (ia, wa) (ib, wb) ->
        let c = compare wb wa in
        if c <> 0 then c else compare ia ib)
      indexed
    |> List.map fst
  in
  let workers =
    if n <= 1 || policy.max_workers <= 1 || total_work < policy.small_program_work
       || n < policy.thread_cutoff || total_work < policy.parallel_quantum
    then 1
    else
      let cap = max 1 (total_work / policy.parallel_quantum) in
      max 1 (min policy.max_workers (min n cap))
  in
  {
    workers;
    total_work;
    largest_first_order = order;
    parallel = workers > 1;
    parallel_quantum = policy.parallel_quantum;
    thread_cutoff = policy.thread_cutoff;
    small_program_work = policy.small_program_work;
  }

let map_ordered ?(policy = default_policy ()) ~work f items =
  let schedule = plan ~policy ~work items in
  if schedule.workers <= 1 then (List.map f items, schedule)
  else begin
    let items_arr = Array.of_list items in
    let order = Array.of_list schedule.largest_first_order in
    let n = Array.length items_arr in
    let next = Atomic.make 0 in
    let worker () =
      let acc = ref [] in
      let rec loop () =
        let slot = Atomic.fetch_and_add next 1 in
        if slot < n then begin
          let idx = order.(slot) in
          let result =
            try Ok (f items_arr.(idx)) with exn -> Error exn
          in
          acc := (idx, result) :: !acc;
          loop ()
        end
      in
      loop ();
      !acc
    in
    let spawned =
      List.init (schedule.workers - 1) (fun _ -> Domain.spawn worker)
    in
    let main_results = worker () in
    let all =
      main_results
      @ List.concat_map (fun d -> Domain.join d) spawned
    in
    let sorted = List.sort (fun (a, _) (b, _) -> compare a b) all in
    let results =
      List.map
        (fun (_, r) ->
           match r with
           | Ok v -> v
           | Error exn -> raise exn)
        sorted
    in
    (results, schedule)
  end
