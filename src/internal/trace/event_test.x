// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/event_test.go
module trace

import fmt
import internal.diff
import reflect
import slices
import testing
import time

export function test_make_event(mutable t: &testing::T) {
    let check_time = function(mutable t: &testing::T, ev: Event, want: Time) {
        t.common.helper()
        if ev.time() != want {
            t.common.errorf("expected time to be %d, got %d", want, ev.time())
        }
    }
    let check_valid = function(mutable t: &testing::T, err: Error, valid: boolean) -> boolean {
        t.common.helper()
        if valid and err == nil {
            return true
        }
        if valid and err != nil {
            t.common.errorf("expected no error, got %v", err)
        } else if not valid and err == nil {
            t.common.errorf("expected error, got %v", err)
        }
        return false
    }
    type StackType = string
    const SCHED_STACK: StackType = "sched stack"
    const ST_STACK: StackType = "state transition stack"
    let check_stack = function(mutable t: &testing::T, got: Stack, want: Stack, which: StackType) {
        t.common.helper()
        let diff = diff::diff("want", want.string() as [byte], "got", got.string() as [byte])
        if diff.length() > 0 {
            t.common.errorf("unexpected %s: %s", which, diff)
        }
    }
    let stk1 = make_stack([StackFrame { pc: 1, func: "foo", file: "foo.go", line: 10 }, StackFrame { pc: 2, func: "bar", file: "bar.go", line: 20 }])
    let stk2 = make_stack([StackFrame { pc: 1, func: "foo", file: "foo.go", line: 10 }, StackFrame { pc: 2, func: "bar", file: "bar.go", line: 20 }])
    t.run("Metric", function(mutable t: &testing::T) {
        let tests: [struct { name: string, metric: string, val: uint64, stack: Stack, valid: boolean }] = [struct { name: string, metric: string, val: uint64, stack: Stack, valid: boolean } {
            name: "gomaxprocs",
            metric: "/sched/gomaxprocs:threads",
            valid: true,
            val: 1,
            stack: no_stack,
        }, struct { name: string, metric: string, val: uint64, stack: Stack, valid: boolean } {
            name: "gomaxprocs with stack",
            metric: "/sched/gomaxprocs:threads",
            valid: true,
            val: 1,
            stack: stk1,
        }, struct { name: string, metric: string, val: uint64, stack: Stack, valid: boolean } {
            name: "heap objects",
            metric: "/memory/classes/heap/objects:bytes",
            valid: true,
            val: 2,
            stack: no_stack,
        }, struct { name: string, metric: string, val: uint64, stack: Stack, valid: boolean } {
            name: "heap goal",
            metric: "/gc/heap/goal:bytes",
            valid: true,
            val: 3,
            stack: no_stack,
        }, struct { name: string, metric: string, val: uint64, stack: Stack, valid: boolean } {
            name: "invalid metric",
            metric: "/test",
            valid: false,
            val: 4,
            stack: no_stack,
        }]
        for (i, test) in tests {
            t.run(test.name, function(mutable t: &testing::T) {
                let (ev, err) = make_event(EventConfig<Metric> {
                    kind: EVENT_METRIC,
                    time: (42 + i) as Time,
                    details: Metric { name: test.metric, value: uint64_value(test.val) },
                    stack: test.stack,
                })
                if not check_valid(t, err, test.valid) {
                    return
                }
                check_time(t, ev, (42 + i) as Time)
                check_stack(t, ev.stack(), test.stack, SCHED_STACK)
                let got = ev.metric()
                if got.name != test.metric {
                    t.common.errorf("expected name to be %q, got %q", test.metric, got.name)
                }
                if got.value.uint64() != test.val {
                    t.common.errorf("expected value to be %d, got %d", test.val, got.value.uint64())
                }
            })
        }
    })
    t.run("Label", function(mutable t: &testing::T) {
        let (ev, err) = make_event(EventConfig<Label> { kind: EVENT_LABEL, time: 42, details: Label { label: "test", resource: make_resource_id(23 as GoID) } })
        if not check_valid(t, err, true) {
            return
        }
        let label = ev.label()
        if label.label != "test" {
            t.common.errorf("expected label to be test, got %q", label.label)
        }
        if label.resource.kind != RESOURCE_GOROUTINE {
            t.common.errorf("expected label resource to be goroutine, got %d", label.resource.kind)
        }
        if label.resource.id != 23 {
            t.common.errorf("expected label resource to be 23, got %d", label.resource.id)
        }
        check_time(t, ev, 42)
    })
    t.run("Range", function(mutable t: &testing::T) {
        let tests: [struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean }] = [struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "GC concurrent mark phase",
            scope: ResourceID {},
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_ACTIVE,
            name: "GC concurrent mark phase",
            scope: ResourceID {},
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_END,
            name: "GC concurrent mark phase",
            scope: ResourceID {},
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_METRIC,
            name: "GC concurrent mark phase",
            scope: ResourceID {},
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "GC concurrent mark phase - INVALID",
            scope: ResourceID {},
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "GC incremental sweep",
            scope: make_resource_id(1 as ProcID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_ACTIVE,
            name: "GC incremental sweep",
            scope: make_resource_id(2 as ProcID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_END,
            name: "GC incremental sweep",
            scope: make_resource_id(3 as ProcID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_METRIC,
            name: "GC incremental sweep",
            scope: make_resource_id(4 as ProcID),
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "GC incremental sweep - INVALID",
            scope: make_resource_id(5 as ProcID),
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "GC mark assist",
            scope: make_resource_id(1 as GoID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_ACTIVE,
            name: "GC mark assist",
            scope: make_resource_id(2 as GoID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_END,
            name: "GC mark assist",
            scope: make_resource_id(3 as GoID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_METRIC,
            name: "GC mark assist",
            scope: make_resource_id(4 as GoID),
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "GC mark assist - INVALID",
            scope: make_resource_id(5 as GoID),
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "stop-the-world (for a good reason)",
            scope: make_resource_id(1 as GoID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_ACTIVE,
            name: "stop-the-world (for a good reason)",
            scope: make_resource_id(2 as GoID),
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_END,
            name: "stop-the-world (for a good reason)",
            scope: make_resource_id(3 as GoID),
            valid: true,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_METRIC,
            name: "stop-the-world (for a good reason)",
            scope: make_resource_id(4 as GoID),
            valid: false,
        }, struct { kind: EventKind, name: string, scope: ResourceID, valid: boolean } {
            kind: EVENT_RANGE_BEGIN,
            name: "stop-the-world (for a good reason) - INVALID",
            scope: make_resource_id(5 as GoID),
            valid: false,
        }]
        for (i, test) in tests {
            let name = fmt::sprintf("%s/%s/%s", test.kind, test.name, test.scope)
            t.run(name, function(mutable t: &testing::T) {
                let (ev, err) = make_event(EventConfig<Range> { time: (42 + i) as Time, kind: test.kind, details: Range { name: test.name, scope: test.scope } })
                if not check_valid(t, err, test.valid) {
                    return
                }
                let got = ev.range()
                if got.name != test.name {
                    t.common.errorf("expected name to be %q, got %q", test.name, got.name)
                }
                if ev.kind() != test.kind {
                    t.common.errorf("expected kind to be %s, got %s", test.kind, ev.kind())
                }
                if got.scope.string() != test.scope.string() {
                    t.common.errorf("expected scope to be %s, got %s", test.scope.string(), got.scope.string())
                }
                check_time(t, ev, (42 + i) as Time)
            })
        }
    })
    t.run("GoroutineTransition", function(mutable t: &testing::T) {
        const ANOTHER_G = 999
        let tests: [struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean }] = [struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoCreate",
            g: ANOTHER_G,
            stack: stk1,
            st_g: 1,
            from: GO_NOT_EXIST,
            to: GO_RUNNABLE,
            reason: "",
            st_stack: stk2,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoCreateBlocked",
            g: ANOTHER_G,
            stack: stk1,
            st_g: 2,
            from: GO_NOT_EXIST,
            to: GO_WAITING,
            reason: "",
            st_stack: stk2,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoCreateSyscall",
            g: ANOTHER_G,
            stack: no_stack,
            st_g: 3,
            from: GO_NOT_EXIST,
            to: GO_SYSCALL,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoStart",
            g: ANOTHER_G,
            stack: no_stack,
            st_g: 4,
            from: GO_RUNNABLE,
            to: GO_RUNNING,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoDestroy",
            g: 5,
            stack: no_stack,
            st_g: 5,
            from: GO_RUNNING,
            to: GO_NOT_EXIST,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoDestroySyscall",
            g: 6,
            stack: no_stack,
            st_g: 6,
            from: GO_SYSCALL,
            to: GO_NOT_EXIST,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoStop",
            g: 7,
            stack: stk1,
            st_g: 7,
            from: GO_RUNNING,
            to: GO_RUNNABLE,
            reason: "preempted",
            st_stack: stk1,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoBlock",
            g: 8,
            stack: stk1,
            st_g: 8,
            from: GO_RUNNING,
            to: GO_WAITING,
            reason: "blocked",
            st_stack: stk1,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoUnblock",
            g: 9,
            stack: stk1,
            st_g: ANOTHER_G,
            from: GO_WAITING,
            to: GO_RUNNABLE,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoSyscallBegin",
            g: 10,
            stack: stk1,
            st_g: 10,
            from: GO_RUNNING,
            to: GO_SYSCALL,
            reason: "",
            st_stack: stk1,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoSyscallEnd",
            g: 11,
            stack: no_stack,
            st_g: 11,
            from: GO_SYSCALL,
            to: GO_RUNNING,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "EvGoSyscallEndBlocked",
            g: 12,
            stack: no_stack,
            st_g: 12,
            from: GO_SYSCALL,
            to: GO_RUNNABLE,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "GoStatus Undetermined->Waiting",
            g: ANOTHER_G,
            stack: no_stack,
            st_g: 13,
            from: GO_UNDETERMINED,
            to: GO_WAITING,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "GoStatus Undetermined->Running",
            g: ANOTHER_G,
            stack: no_stack,
            st_g: 14,
            from: GO_UNDETERMINED,
            to: GO_RUNNING,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "GoStatusStack Undetermined->Waiting",
            g: ANOTHER_G,
            stack: stk1,
            st_g: 15,
            from: GO_UNDETERMINED,
            to: GO_WAITING,
            reason: "",
            st_stack: stk1,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "GoStatusStack Undetermined->Runnable",
            g: ANOTHER_G,
            stack: stk1,
            st_g: 16,
            from: GO_UNDETERMINED,
            to: GO_RUNNABLE,
            reason: "",
            st_stack: stk1,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "GoStatus Runnable->Runnable",
            g: ANOTHER_G,
            stack: no_stack,
            st_g: 17,
            from: GO_RUNNABLE,
            to: GO_RUNNABLE,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "GoStatus Runnable->Running",
            g: ANOTHER_G,
            stack: no_stack,
            st_g: 18,
            from: GO_RUNNABLE,
            to: GO_RUNNING,
            reason: "",
            st_stack: no_stack,
            valid: true,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "invalid NotExits->NotExists",
            g: ANOTHER_G,
            stack: stk1,
            st_g: 18,
            from: GO_NOT_EXIST,
            to: GO_NOT_EXIST,
            reason: "",
            st_stack: no_stack,
            valid: false,
        }, struct { name: string, g: GoID, stack: Stack, st_g: GoID, from: GoState, to: GoState, reason: string, st_stack: Stack, valid: boolean } {
            name: "invalid Running->Undetermined",
            g: ANOTHER_G,
            stack: stk1,
            st_g: 19,
            from: GO_RUNNING,
            to: GO_UNDETERMINED,
            reason: "",
            st_stack: no_stack,
            valid: false,
        }]
        for (i, test) in tests {
            t.run(test.name, function(mutable t: &testing::T) {
                let mutable st = make_go_state_transition(test.st_g, test.from, test.to)
                st.stack = test.st_stack
                st.reason = test.reason
                let (ev, err) = make_event(EventConfig<StateTransition> {
                    kind: EVENT_STATE_TRANSITION,
                    time: (42 + i) as Time,
                    goroutine: test.g,
                    stack: test.stack,
                    details: st,
                })
                if not check_valid(t, err, test.valid) {
                    return
                }
                check_stack(t, ev.stack(), test.stack, SCHED_STACK)
                if ev.goroutine() != test.g {
                    t.common.errorf("expected goroutine to be %d, got %d", test.g, ev.goroutine())
                }
                let got = ev.state_transition()
                if got.resource.goroutine() != test.st_g {
                    t.common.errorf("expected resource to be %d, got %d", test.st_g, got.resource.goroutine())
                }
                let (from, to) = got.goroutine()
                if from != test.from {
                    t.common.errorf("from got=%s want=%s", from, test.from)
                }
                if to != test.to {
                    t.common.errorf("to got=%s want=%s", to, test.to)
                }
                if got.reason != test.reason {
                    t.common.errorf("expected reason to be %s, got %s", test.reason, got.reason)
                }
                check_stack(t, got.stack, test.st_stack, ST_STACK)
                check_time(t, ev, (42 + i) as Time)
            })
        }
    })
    t.run("ProcTransition", function(mutable t: &testing::T) {
        let tests: [struct { name: string, proc: ProcID, sched_proc: ProcID, from: ProcState, to: ProcState, valid: boolean }] = [struct { name: string, proc: ProcID, sched_proc: ProcID, from: ProcState, to: ProcState, valid: boolean } {
            name: "ProcStart",
            proc: 1,
            sched_proc: 99,
            from: PROC_IDLE,
            to: PROC_RUNNING,
            valid: true,
        }, struct { name: string, proc: ProcID, sched_proc: ProcID, from: ProcState, to: ProcState, valid: boolean } {
            name: "ProcStop",
            proc: 2,
            sched_proc: 2,
            from: PROC_RUNNING,
            to: PROC_IDLE,
            valid: true,
        }, struct { name: string, proc: ProcID, sched_proc: ProcID, from: ProcState, to: ProcState, valid: boolean } {
            name: "ProcSteal",
            proc: 3,
            sched_proc: 99,
            from: PROC_RUNNING,
            to: PROC_IDLE,
            valid: true,
        }, struct { name: string, proc: ProcID, sched_proc: ProcID, from: ProcState, to: ProcState, valid: boolean } {
            name: "ProcSteal lost info",
            proc: 4,
            sched_proc: 99,
            from: PROC_IDLE,
            to: PROC_IDLE,
            valid: true,
        }, struct { name: string, proc: ProcID, sched_proc: ProcID, from: ProcState, to: ProcState, valid: boolean } {
            name: "ProcStatus",
            proc: 5,
            sched_proc: 99,
            from: PROC_UNDETERMINED,
            to: PROC_RUNNING,
            valid: true,
        }]
        for (i, test) in tests {
            t.run(test.name, function(mutable t: &testing::T) {
                let st = make_proc_state_transition(test.proc, test.from, test.to)
                let (ev, err) = make_event(EventConfig<StateTransition> {
                    kind: EVENT_STATE_TRANSITION,
                    time: (42 + i) as Time,
                    proc: test.sched_proc,
                    details: st,
                })
                if not check_valid(t, err, test.valid) {
                    return
                }
                check_time(t, ev, (42 + i) as Time)
                let got_st = ev.state_transition()
                let (from, to) = got_st.proc()
                if from != test.from {
                    t.common.errorf("from got=%s want=%s", from, test.from)
                }
                if to != test.to {
                    t.common.errorf("to got=%s want=%s", to, test.to)
                }
                if ev.proc() != test.sched_proc {
                    t.common.errorf("expected proc to be %d, got %d", test.sched_proc, ev.proc())
                }
                if got_st.resource.proc() != test.proc {
                    t.common.errorf("expected resource to be %d, got %d", test.proc, got_st.resource.proc())
                }
            })
        }
    })
    t.run("Sync", function(mutable t: &testing::T) {
        let tests: [struct { name: string, kind: EventKind, n: integer, clock: &ClockSnapshot, batches: {string: [ExperimentalBatch]}, valid: boolean }] = [struct { name: string, kind: EventKind, n: integer, clock: &ClockSnapshot, batches: {string: [ExperimentalBatch]}, valid: boolean } { name: "invalid kind", n: 1, valid: false }, struct { name: string, kind: EventKind, n: integer, clock: &ClockSnapshot, batches: {string: [ExperimentalBatch]}, valid: boolean } {
            name: "N",
            kind: EVENT_SYNC,
            n: 1,
            batches: ({string: [ExperimentalBatch]})::new(),
            valid: true,
        }, struct { name: string, kind: EventKind, n: integer, clock: &ClockSnapshot, batches: {string: [ExperimentalBatch]}, valid: boolean } {
            name: "N+ClockSnapshot",
            kind: EVENT_SYNC,
            n: 1,
            batches: ({string: [ExperimentalBatch]})::new(),
            clock: &ClockSnapshot { trace: 1, wall: time::unix(59, 123456789), mono: 2 },
            valid: true,
        }, struct { name: string, kind: EventKind, n: integer, clock: &ClockSnapshot, batches: {string: [ExperimentalBatch]}, valid: boolean } {
            name: "N+Batches",
            kind: EVENT_SYNC,
            n: 1,
            batches: { "AllocFree": [ExperimentalBatch { thread: 1, data: [1, 2, 3] }] },
            valid: true,
        }, struct { name: string, kind: EventKind, n: integer, clock: &ClockSnapshot, batches: {string: [ExperimentalBatch]}, valid: boolean } {
            name: "unknown experiment",
            kind: EVENT_SYNC,
            n: 1,
            batches: { "does-not-exist": [ExperimentalBatch { thread: 1, data: [1, 2, 3] }] },
            valid: false,
        }]
        for (i, test) in tests {
            t.run(test.name, function(mutable t: &testing::T) {
                let (ev, err) = make_event(EventConfig<Sync> { kind: test.kind, time: (42 + i) as Time, details: Sync { n: test.n, clock_snapshot: test.clock, experimental_batches: test.batches } })
                if not check_valid(t, err, test.valid) {
                    return
                }
                let got = ev.sync()
                check_time(t, ev, (42 + i) as Time)
                if got.n != test.n {
                    t.common.errorf("expected N to be %d, got %d", test.n, got.n)
                }
                if test.clock != nil and got.clock_snapshot == nil {
                    t.common.fatalf("expected ClockSnapshot to be non-nil")
                } else if test.clock == nil and got.clock_snapshot != nil {
                    t.common.fatalf("expected ClockSnapshot to be nil")
                } else if test.clock != nil and got.clock_snapshot != nil {
                    if got.clock_snapshot.trace != test.clock.trace {
                        t.common.errorf("expected ClockSnapshot.Trace to be %d, got %d", test.clock.trace, got.clock_snapshot.trace)
                    }
                    if not got.clock_snapshot.wall.equal(test.clock.wall) {
                        t.common.errorf("expected ClockSnapshot.Wall to be %s, got %s", test.clock.wall, got.clock_snapshot.wall)
                    }
                    if got.clock_snapshot.mono != test.clock.mono {
                        t.common.errorf("expected ClockSnapshot.Mono to be %d, got %d", test.clock.mono, got.clock_snapshot.mono)
                    }
                }
                if not reflect::deep_equal(got.experimental_batches, test.batches) {
                    t.common.errorf("expected ExperimentalBatches to be %#v, got %#v", test.batches, got.experimental_batches)
                }
            })
        }
    })
    t.run("Task", function(mutable t: &testing::T) {
        let tests: [struct { name: string, kind: EventKind, id: TaskID, parent: TaskID, typ: string, valid: boolean }] = [struct { name: string, kind: EventKind, id: TaskID, parent: TaskID, typ: string, valid: boolean } {
            name: "no task",
            kind: EVENT_TASK_BEGIN,
            id: NO_TASK,
            parent: 1,
            typ: "type-0",
            valid: false,
        }, struct { name: string, kind: EventKind, id: TaskID, parent: TaskID, typ: string, valid: boolean } {
            name: "invalid kind",
            kind: EVENT_METRIC,
            id: 1,
            parent: 2,
            typ: "type-1",
            valid: false,
        }, struct { name: string, kind: EventKind, id: TaskID, parent: TaskID, typ: string, valid: boolean } {
            name: "EvUserTaskBegin",
            kind: EVENT_TASK_BEGIN,
            id: 2,
            parent: 3,
            typ: "type-2",
            valid: true,
        }, struct { name: string, kind: EventKind, id: TaskID, parent: TaskID, typ: string, valid: boolean } {
            name: "EvUserTaskEnd",
            kind: EVENT_TASK_END,
            id: 3,
            parent: 4,
            typ: "type-3",
            valid: true,
        }, struct { name: string, kind: EventKind, id: TaskID, parent: TaskID, typ: string, valid: boolean } {
            name: "no parent",
            kind: EVENT_TASK_BEGIN,
            id: 4,
            parent: NO_TASK,
            typ: "type-4",
            valid: true,
        }]
        for (i, test) in tests {
            t.run(test.name, function(mutable t: &testing::T) {
                let (ev, err) = make_event(EventConfig<Task> { kind: test.kind, time: (42 + i) as Time, details: Task { id: test.id, parent: test.parent, type: test.typ } })
                if not check_valid(t, err, test.valid) {
                    return
                }
                check_time(t, ev, (42 + i) as Time)
                let got = ev.task()
                if got.id != test.id {
                    t.common.errorf("expected ID to be %d, got %d", test.id, got.id)
                }
                if got.parent != test.parent {
                    t.common.errorf("expected Parent to be %d, got %d", test.parent, got.parent)
                }
                if got.type != test.typ {
                    t.common.errorf("expected Type to be %s, got %s", test.typ, got.type)
                }
            })
        }
    })
    t.run("Region", function(mutable t: &testing::T) {
        let tests: [struct { name: string, kind: EventKind, task: TaskID, typ: string, valid: boolean }] = [struct { name: string, kind: EventKind, task: TaskID, typ: string, valid: boolean } {
            name: "invalid kind",
            kind: EVENT_METRIC,
            task: 1,
            typ: "type-1",
            valid: false,
        }, struct { name: string, kind: EventKind, task: TaskID, typ: string, valid: boolean } {
            name: "EvUserRegionBegin",
            kind: EVENT_REGION_BEGIN,
            task: 2,
            typ: "type-2",
            valid: true,
        }, struct { name: string, kind: EventKind, task: TaskID, typ: string, valid: boolean } {
            name: "EvUserRegionEnd",
            kind: EVENT_REGION_END,
            task: 3,
            typ: "type-3",
            valid: true,
        }]
        for (i, test) in tests {
            t.run(test.name, function(mutable t: &testing::T) {
                let (ev, err) = make_event(EventConfig<Region> { kind: test.kind, time: (42 + i) as Time, details: Region { task: test.task, type: test.typ } })
                if not check_valid(t, err, test.valid) {
                    return
                }
                check_time(t, ev, (42 + i) as Time)
                let got = ev.region()
                if got.task != test.task {
                    t.common.errorf("expected Task to be %d, got %d", test.task, got.task)
                }
                if got.type != test.typ {
                    t.common.errorf("expected Type to be %s, got %s", test.typ, got.type)
                }
            })
        }
    })
    t.run("Log", function(mutable t: &testing::T) {
        let tests: [struct { name: string, kind: EventKind, task: TaskID, category: string, message: string, valid: boolean }] = [struct { name: string, kind: EventKind, task: TaskID, category: string, message: string, valid: boolean } {
            name: "invalid kind",
            kind: EVENT_METRIC,
            task: 1,
            category: "category-1",
            message: "message-1",
            valid: false,
        }, struct { name: string, kind: EventKind, task: TaskID, category: string, message: string, valid: boolean } {
            name: "basic",
            kind: EVENT_LOG,
            task: 2,
            category: "category-2",
            message: "message-2",
            valid: true,
        }]
        for (i, test) in tests {
            t.run(test.name, function(mutable t: &testing::T) {
                let (ev, err) = make_event(EventConfig<Log> { kind: test.kind, time: (42 + i) as Time, details: Log { task: test.task, category: test.category, message: test.message } })
                if not check_valid(t, err, test.valid) {
                    return
                }
                check_time(t, ev, (42 + i) as Time)
                let got = ev.log()
                if got.task != test.task {
                    t.common.errorf("expected Task to be %d, got %d", test.task, got.task)
                }
                if got.category != test.category {
                    t.common.errorf("expected Category to be %s, got %s", test.category, got.category)
                }
                if got.message != test.message {
                    t.common.errorf("expected Message to be %s, got %s", test.message, got.message)
                }
            })
        }
    })
    t.run("StackSample", function(mutable t: &testing::T) {
        let tests: [struct { name: string, kind: EventKind, stack: Stack, valid: boolean }] = [struct { name: string, kind: EventKind, stack: Stack, valid: boolean } {
            name: "invalid kind",
            kind: EVENT_METRIC,
            stack: stk1,
            valid: false,
        }, struct { name: string, kind: EventKind, stack: Stack, valid: boolean } {
            name: "basic",
            kind: EVENT_STACK_SAMPLE,
            stack: stk1,
            valid: true,
        }]
        for (i, test) in tests {
            t.run(test.name, function(t: &testing::T) {
                let (ev, err) = make_event(EventConfig<StackSample> { kind: test.kind, time: (42 + i) as Time, stack: test.stack })
                if not check_valid(t, err, test.valid) {
                    return
                }
                check_time(t, ev, (42 + i) as Time)
                let got = ev.stack()
                check_stack(t, got, test.stack, SCHED_STACK)
            })
        }
    })
}

export function test_make_stack(mutable t: &testing::T) {
    let frames: [StackFrame] = [StackFrame { pc: 1, func: "foo", file: "foo.go", line: 10 }, StackFrame { pc: 2, func: "bar", file: "bar.go", line: 20 }]
    let got = slices::collect(make_stack(frames).frames())
    if got.length() != frames.length() {
        t.common.errorf("got=%d want=%d", got.length(), frames.length())
    }
    for i in 0..<got.length() {
        if got[i] != frames[i] {
            t.common.errorf("got=%v want=%v", got[i], frames[i])
        }
    }
}

export function test_panic_event(t: &testing::T) {
    let ev = sync_event(nil, 0, 0)
    must_panic(t, function() {
        _ = ev.range()
    })
    must_panic(t, function() {
        _ = ev.metric()
    })
    must_panic(t, function() {
        _ = ev.log()
    })
    must_panic(t, function() {
        _ = ev.task()
    })
    must_panic(t, function() {
        _ = ev.region()
    })
    must_panic(t, function() {
        _ = ev.label()
    })
    must_panic(t, function() {
        _ = ev.range_attributes()
    })
}

function must_panic(mutable t: &testing::T, f: () -> unit) {
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.fatal("failed to panic")
            }
        }
    }()
    f()
}
