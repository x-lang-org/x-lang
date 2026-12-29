// X stage1 self-hosting compiler: pure-X parallel compilation scheduling
// framework (module stage1_parallel)
//
// Mirrors the Stage 0 OCaml scheduler in `compiler/lib/driver/xparallel.ml`
// (work-aware, largest-first scheduling policy) and adds a pure-X dependency
// graph planner for multi-task compilation units.
//
// Stage 0 uses OCaml 5 domains; the pure-X runtime executes X code under a
// global interpreter lock, so this module is a deterministic *planner* plus
// an ordered executor: it computes the same schedule fields as Stage 0
// (`workers`, `total_work`, `largest_first_order`, `parallel`,
// `parallel_quantum`, `thread_cutoff`, `small_program_work`), runs tasks in
// largest-first order and returns results in the original input order.
//
// Public API (module-qualified calls use the `stage1_parallel.` prefix):
//   stage1_parallel_default_policy() -> Stage1ParallelPolicy
//       parallel_quantum=128, thread_cutoff=4, small_program_work=2048,
//       max_workers = positive X_JOBS env value, else
//       os.available_parallelism() (at least 1).
//   stage1_parallel_default_policy_with_workers(n) -> Stage1ParallelPolicy
//       default policy with max_workers = max(1, n).
//   stage1_parallel_plan(policy, work) -> Stage1ParallelSchedule
//       `work` is a list of non-negative work estimates (one per item).
//       total_work = sum(max(0, w)); largest_first_order sorts item indices
//       by descending work, ties by ascending index; workers is 1 when
//       n <= 1, max_workers <= 1, total_work < small_program_work,
//       n < thread_cutoff or total_work < parallel_quantum, otherwise
//       max(1, min(max_workers, min(n, max(1, total_work / parallel_quantum)))).
//   stage1_parallel_map_ordered<T, U>(policy, work, f, items)
//       -> ([U], Stage1ParallelSchedule)
//       Applies `f` to every item in largest-first order and returns results
//       in the original item order together with the schedule.
//   stage1_parallel_plan_dag(policy, tasks)
//       -> Result<Stage1ParallelDagPlan, string>
//       Plans a dependency graph of `Stage1ParallelTask(name, work, deps)`:
//       validates unique names and known dependencies, computes a
//       deterministic largest-first topological order (ready task with the
//       largest work, ties by original index), levels/waves, weighted
//       critical path, and a greedy list-schedule assigning each task to the
//       worker that can start it earliest (ties by lowest worker id).
//       Cycles and invalid graphs return Result.error with a message.
//   stage1_parallel_schedule_text(schedule) -> string
//   stage1_parallel_dag_plan_text(plan) -> string
//
// The planner is deterministic and side-effect free; the only environment
// read is `X_JOBS` in `default_policy`.

module stage1_parallel

import maps
import os
import strings

record Stage1ParallelPolicy {
    parallel_quantum: integer,
    thread_cutoff: integer,
    small_program_work: integer,
    max_workers: integer,
}

record Stage1ParallelSchedule {
    workers: integer,
    total_work: integer,
    largest_first_order: [integer],
    parallel: boolean,
    parallel_quantum: integer,
    thread_cutoff: integer,
    small_program_work: integer,
}

record Stage1ParallelTask {
    pt_name: string,
    pt_work: integer,
    pt_deps: [string],
}

record Stage1ParallelDagPlan {
    dp_schedule: Stage1ParallelSchedule,
    dp_order: [string],
    dp_waves: [[string]],
    dp_levels: {string: integer},
    dp_workers: {string: integer},
    dp_finish: {string: integer},
    dp_critical_path: integer,
    dp_makespan: integer,
    dp_parallel: boolean,
}

// ---------------------------------------------------------------- policy

function stage1_parallel_parse_positive_int(raw: string) -> Option<integer> {
    let text = strings.trim(raw)
    let length = text.length()
    if length == 0 then {
        return Option.none
    }
    let mutable value = 0
    let mutable i = 0
    while i < length {
        let code = text[i] as integer
        if code < 48 or code > 57 then {
            return Option.none
        }
        let digit = code - 48
        if value > (9223372036854775807 - digit) / 10 then {
            return Option.none
        }
        value = value * 10 + digit
        i += 1
    }
    if value <= 0 then {
        return Option.none
    }
    return Option.some(value: value)
}

function stage1_parallel_default_policy() -> Stage1ParallelPolicy {
    let mutable max_workers = os.available_parallelism()
    if max_workers < 1 then {
        max_workers = 1
    }
    when os.environment("X_JOBS") is {
        Option.some(value: raw) => {
            when stage1_parallel_parse_positive_int(raw) is {
                Option.some(value: n) => { max_workers = n }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    return Stage1ParallelPolicy(
        parallel_quantum: 128,
        thread_cutoff: 4,
        small_program_work: 2048,
        max_workers: max_workers)
}

function stage1_parallel_default_policy_with_workers(n: integer) -> Stage1ParallelPolicy {
    let base = stage1_parallel_default_policy()
    let mutable workers = n
    if workers < 1 then {
        workers = 1
    }
    return Stage1ParallelPolicy(
        parallel_quantum: base.parallel_quantum,
        thread_cutoff: base.thread_cutoff,
        small_program_work: base.small_program_work,
        max_workers: workers)
}

// ---------------------------------------------------------------- work-aware plan

// Stable descending sort of item indices by work (ties keep ascending index).
function stage1_parallel_largest_first(work: [integer]) -> [integer] {
    let n = work.length()
    let mutable order: [integer] = []
    let mutable i = 0
    while i < n {
        order.push(i)
        i += 1
    }
    // Selection sort: deterministic, O(n^2), fine for per-function counts.
    let mutable a = 0
    while a < n {
        let mutable best = a
        let mutable b = a + 1
        while b < n {
            let wb = work[order[b]]
            let wbest = work[order[best]]
            if wb > wbest or (wb == wbest and order[b] < order[best]) then {
                best = b
            }
            b += 1
        }
        if best != a then {
            let tmp = order[a]
            order[a] = order[best]
            order[best] = tmp
        }
        a += 1
    }
    return order
}

function stage1_parallel_plan(policy: Stage1ParallelPolicy, work: [integer]) -> Stage1ParallelSchedule {
    let n = work.length()
    let mutable total_work = 0
    let mutable i = 0
    while i < n {
        if work[i] > 0 then {
            total_work += work[i]
        }
        i += 1
    }
    let order = stage1_parallel_largest_first(work)
    let mutable workers = 1
    if (n > 1 and policy.max_workers > 1 and total_work >= policy.small_program_work
        and n >= policy.thread_cutoff and total_work >= policy.parallel_quantum) then {
        let mutable cap = total_work / policy.parallel_quantum
        if cap < 1 then {
            cap = 1
        }
        let mutable w = policy.max_workers
        if n < w then {
            w = n
        }
        if cap < w then {
            w = cap
        }
        if w < 1 then {
            w = 1
        }
        workers = w
    }
    return Stage1ParallelSchedule(
        workers: workers,
        total_work: total_work,
        largest_first_order: order,
        parallel: workers > 1,
        parallel_quantum: policy.parallel_quantum,
        thread_cutoff: policy.thread_cutoff,
        small_program_work: policy.small_program_work)
}

// Ordered map: run `f` in largest-first order, return results in input order.
function stage1_parallel_map_ordered<T, U>(
    policy: Stage1ParallelPolicy,
    work: [integer],
    f: function(T) -> U,
    items: [T]) -> ([U], Stage1ParallelSchedule) {
    let n = items.length()
    let mutable effective_work: [integer] = []
    let mutable i = 0
    while i < n {
        if i < work.length() then {
            effective_work.push(work[i])
        } else {
            effective_work.push(0)
        }
        i += 1
    }
    let schedule = stage1_parallel_plan(policy, effective_work)
    let mutable pairs: [(integer, U)] = []
    let mutable k = 0
    while k < schedule.largest_first_order.length() {
        let idx = schedule.largest_first_order[k]
        if idx >= 0 and idx < n then {
            pairs.push((idx, f(items[idx])))
        }
        k += 1
    }
    // Sort results back into original item order (selection sort by index).
    let m = pairs.length()
    let mutable a = 0
    while a < m {
        let mutable best = a
        let mutable b = a + 1
        while b < m {
            let (ib, _vb) = pairs[b]
            let (ibest, _vbest) = pairs[best]
            if ib < ibest then {
                best = b
            }
            b += 1
        }
        if best != a then {
            let tmp = pairs[a]
            pairs[a] = pairs[best]
            pairs[best] = tmp
        }
        a += 1
    }
    let mutable results: [U] = []
    let mutable r = 0
    while r < m {
        let (_idx, value) = pairs[r]
        results.push(value)
        r += 1
    }
    return (results, schedule)
}

// ---------------------------------------------------------------- dependency graph

function stage1_parallel_task_index(tasks: [Stage1ParallelTask], name: string) -> integer {
    let mutable i = 0
    while i < tasks.length() {
        if tasks[i].pt_name == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_parallel_dep_contains(deps: [string], name: string) -> boolean {
    let mutable i = 0
    while i < deps.length() {
        if deps[i] == name then {
            return true
        }
        i += 1
    }
    return false
}

// Validates unique task names and known dependencies.  Returns an error
// message or "".
function stage1_parallel_validate_tasks(tasks: [Stage1ParallelTask]) -> string {
    let n = tasks.length()
    let mutable i = 0
    while i < n {
        let name = tasks[i].pt_name
        if name == "" then {
            return "task at index " + string(i) + " has an empty name"
        }
        let mutable j = 0
        while j < i {
            if tasks[j].pt_name == name then {
                return "duplicate task `" + name + "`"
            }
            j += 1
        }
        let deps = tasks[i].pt_deps
        let mutable di = 0
        while di < deps.length() {
            let dep = deps[di]
            if stage1_parallel_task_index(tasks, dep) < 0 then {
                return "task `" + name + "` depends on unknown task `" + dep + "`"
            }
            di += 1
        }
        i += 1
    }
    return ""
}

// Deterministic largest-first topological order.  Returns (order, cycle_flag).
// When a cycle exists, `order` contains the acyclic prefix and `cycle_flag`
// is true.
function stage1_parallel_topological_order(tasks: [Stage1ParallelTask]) -> ([string], boolean) {
    let n = tasks.length()
    let mutable indegree: [integer] = []
    let mutable i = 0
    while i < n {
        indegree.push(0)
        i += 1
    }
    // Count distinct dependencies per task.
    i = 0
    while i < n {
        let deps = tasks[i].pt_deps
        let mutable seen: [string] = []
        let mutable di = 0
        while di < deps.length() {
            let dep = deps[di]
            if not stage1_parallel_dep_contains(seen, dep) then {
                seen.push(dep)
                indegree[i] += 1
            }
            di += 1
        }
        i += 1
    }
    let mutable done: [boolean] = []
    i = 0
    while i < n {
        done.push(false)
        i += 1
    }
    let mutable order: [string] = []
    let mutable remaining = n
    while remaining > 0 {
        // Pick the ready task (indegree 0, not done) with the largest work,
        // ties by original index.
        let mutable best = -1
        let mutable bi = 0
        while bi < n {
            if not done[bi] and indegree[bi] == 0 then {
                if best < 0 then {
                    best = bi
                } else if tasks[bi].pt_work > tasks[best].pt_work then {
                    best = bi
                }
            }
            bi += 1
        }
        if best < 0 then {
            return (order, true)
        }
        done[best] = true
        remaining -= 1
        order.push(tasks[best].pt_name)
        // Release dependents of `best`.
        let bname = tasks[best].pt_name
        let mutable ti = 0
        while ti < n {
            if not done[ti] and stage1_parallel_dep_contains(tasks[ti].pt_deps, bname) then {
                indegree[ti] -= 1
            }
            ti += 1
        }
    }
    return (order, false)
}

function stage1_parallel_plan_dag(policy: Stage1ParallelPolicy, tasks: [Stage1ParallelTask]) -> Result<Stage1ParallelDagPlan, string> {
    let invalid = stage1_parallel_validate_tasks(tasks)
    if invalid != "" then {
        return Result.error(problem: invalid)
    }
    let n = tasks.length()
    let (order, has_cycle) = stage1_parallel_topological_order(tasks)
    if has_cycle then {
        let mutable stuck: [string] = []
        let mutable i = 0
        while i < n {
            if not stage1_parallel_dep_contains(order, tasks[i].pt_name) then {
                stuck.push(tasks[i].pt_name)
            }
            i += 1
        }
        return Result.error(problem: "dependency cycle detected among tasks: " + strings.join(stuck, ", "))
    }
    // Levels and weighted critical path (longest path ending at each task).
    let mutable levels: {string: integer} = {}
    let mutable critical: {string: integer} = {}
    let mutable max_level = 0
    let mutable max_critical = 0
    let mutable oi = 0
    while oi < order.length() {
        let name = order[oi]
        let idx = stage1_parallel_task_index(tasks, name)
        let task = tasks[idx]
        let mutable level = 0
        let mutable best_dep_critical = 0
        let mutable di = 0
        while di < task.pt_deps.length() {
            let dep = task.pt_deps[di]
            when maps.get(levels, dep) is {
                Option.some(value: dl) => {
                    if dl + 1 > level then {
                        level = dl + 1
                    }
                }
                Option.none => { }
            }
            when maps.get(critical, dep) is {
                Option.some(value: dc) => {
                    if dc > best_dep_critical then {
                        best_dep_critical = dc
                    }
                }
                Option.none => { }
            }
            di += 1
        }
        let work = task.pt_work
        let mutable w = work
        if w < 0 then {
            w = 0
        }
        maps.set(levels, name, level)
        maps.set(critical, name, best_dep_critical + w)
        if level > max_level then {
            max_level = level
        }
        if best_dep_critical + w > max_critical then {
            max_critical = best_dep_critical + w
        }
        oi += 1
    }
    // Waves: tasks grouped by level, each wave sorted largest-first (ties by
    // original task index).
    let mutable waves: [[string]] = []
    let mutable lv = 0
    while lv <= max_level {
        let mutable wave: [string] = []
        let mutable ti = 0
        while ti < n {
            when maps.get(levels, tasks[ti].pt_name) is {
                Option.some(value: tl) => {
                    if tl == lv then {
                        wave.push(tasks[ti].pt_name)
                    }
                }
                Option.none => { }
            }
            ti += 1
        }
        // Sort wave by descending work, ties by original index.
        let wn = wave.length()
        let mutable a = 0
        while a < wn {
            let mutable best = a
            let mutable b = a + 1
            while b < wn {
                let ia = stage1_parallel_task_index(tasks, wave[b])
                let ib = stage1_parallel_task_index(tasks, wave[best])
                let wa = tasks[ia].pt_work
                let wb = tasks[ib].pt_work
                if wa > wb or (wa == wb and ia < ib) then {
                    best = b
                }
                b += 1
            }
            if best != a then {
                let tmp = wave[a]
                wave[a] = wave[best]
                wave[best] = tmp
            }
            a += 1
        }
        if wave.length() > 0 then {
            waves.push(wave)
        }
        lv += 1
    }
    // Work list in original task order for the work-aware schedule.
    let mutable work: [integer] = []
    let mutable wi = 0
    while wi < n {
        work.push(tasks[wi].pt_work)
        wi += 1
    }
    let schedule = stage1_parallel_plan(policy, work)
    let workers = schedule.workers
    let mutable worker_free: [integer] = []
    let mutable w = 0
    while w < workers {
        worker_free.push(0)
        w += 1
    }
    let mutable worker_of: {string: integer} = {}
    let mutable finish_of: {string: integer} = {}
    let mutable makespan = 0
    oi = 0
    while oi < order.length() {
        let name = order[oi]
        let idx = stage1_parallel_task_index(tasks, name)
        let task = tasks[idx]
        let mutable earliest = 0
        let mutable di = 0
        while di < task.pt_deps.length() {
            when maps.get(finish_of, task.pt_deps[di]) is {
                Option.some(value: df) => {
                    if df > earliest then {
                        earliest = df
                    }
                }
                Option.none => { }
            }
            di += 1
        }
        // Choose the worker that can start earliest (ties: lowest worker id).
        let mutable chosen = 0
        let mutable best_start = 0
        let mutable first = true
        let mutable k = 0
        while k < workers {
            let mutable start = worker_free[k]
            if earliest > start then {
                start = earliest
            }
            if first or start < best_start then {
                first = false
                best_start = start
                chosen = k
            }
            k += 1
        }
        let mutable wwork = task.pt_work
        if wwork < 0 then {
            wwork = 0
        }
        let finish = best_start + wwork
        worker_free[chosen] = finish
        maps.set(worker_of, name, chosen)
        maps.set(finish_of, name, finish)
        if finish > makespan then {
            makespan = finish
        }
        oi += 1
    }
    return Result.ok(value: Stage1ParallelDagPlan(
        dp_schedule: schedule,
        dp_order: order,
        dp_waves: waves,
        dp_levels: levels,
        dp_workers: worker_of,
        dp_finish: finish_of,
        dp_critical_path: max_critical,
        dp_makespan: makespan,
        dp_parallel: schedule.parallel))
}

// ---------------------------------------------------------------- text helpers

function stage1_parallel_int_list_text(items: [integer]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(string(items[i]))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_parallel_string_list_text(items: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(items[i])
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_parallel_schedule_text(schedule: Stage1ParallelSchedule) -> string {
    let mutable out = new_string_builder()
    out.append("workers=")
    out.append(string(schedule.workers))
    out.append(" total_work=")
    out.append(string(schedule.total_work))
    out.append(" parallel=")
    if schedule.parallel then {
        out.append("true")
    } else {
        out.append("false")
    }
    out.append(" largest_first_order=")
    out.append(stage1_parallel_int_list_text(schedule.largest_first_order))
    return out.to_string()
}

function stage1_parallel_dag_plan_text(plan: Stage1ParallelDagPlan) -> string {
    let mutable out = new_string_builder()
    out.append("order=")
    out.append(stage1_parallel_string_list_text(plan.dp_order))
    out.append(" critical_path=")
    out.append(string(plan.dp_critical_path))
    out.append(" makespan=")
    out.append(string(plan.dp_makespan))
    out.append(" parallel=")
    if plan.dp_parallel then {
        out.append("true")
    } else {
        out.append("false")
    }
    return out.to_string()
}
