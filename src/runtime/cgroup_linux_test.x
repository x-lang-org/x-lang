// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/cgroup_linux_test.go
module runtime_test

import fmt
import internal.cgrouptest
import runtime
import strings
import syscall
import testing
import unsafe

//go:linkname must_have_four_cp_us runtime.mustHaveFourCPUs
function must_have_four_cp_us(mutable t: &testing::T) {
    if runtime::num_cpu() < 4 {
        t.helper()
        t.skip("skipping test: fewer than 4 CPUs")
    }
}

//go:linkname test_cgroup_gomaxprocs runtime.TestCgroupGOMAXPROCS
export function test_cgroup_gomaxprocs(mutable t: &testing::T) {
    must_have_four_cp_us(t)
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    let tests: [struct { godebug: integer, want: integer }] = [struct { godebug: integer, want: integer } { godebug: 1, want: 3 }, struct { godebug: integer, want: integer } { godebug: 0, want: runtime::num_cpu() }]
    for tc in tests {
        t.run(fmt::sprintf("containermaxprocs=%d", tc.godebug), function(mutable t: &testing::T) {
            cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
                {
                    let err = c.set_cpu_max(300000, 100000)
                    if err != nil {
                        t.fatalf("unable to set CPU limit: %v", err)
                    }
                }
                let got = run_built_test_prog(t, exe, "PrintGOMAXPROCS", fmt::sprintf("GODEBUG=containermaxprocs=%d", tc.godebug))
                let want = fmt::sprintf("%d\n", tc.want)
                if got != want {
                    t.fatalf("output got %q want %q", got, want)
                }
            })
        })
    }
}

//go:linkname test_cgroup_gomaxprocs_no_limit runtime.TestCgroupGOMAXPROCSNoLimit
// Without a cgroup limit, GOMAXPROCS uses NumCPU.
export function test_cgroup_gomaxprocs_no_limit(mutable t: &testing::T) {
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
        {
            let err = c.set_cpu_max(-1, 100000)
            if err != nil {
                t.fatalf("unable to set CPU limit: %v", err)
            }
        }
        let got = run_built_test_prog(t, exe, "PrintGOMAXPROCS")
        let want = fmt::sprintf("%d\n", runtime::num_cpu())
        if got != want {
            t.fatalf("output got %q want %q", got, want)
        }
    })
}

//go:linkname test_cgroup_gomaxprocs_higher_than_num_cpu runtime.TestCgroupGOMAXPROCSHigherThanNumCPU
// If the cgroup limit is higher than NumCPU, GOMAXPROCS uses NumCPU.
export function test_cgroup_gomaxprocs_higher_than_num_cpu(mutable t: &testing::T) {
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
        {
            let err = c.set_cpu_max(2 * (runtime::num_cpu() as int64) * 100000, 100000)
            if err != nil {
                t.fatalf("unable to set CPU limit: %v", err)
            }
        }
        let got = run_built_test_prog(t, exe, "PrintGOMAXPROCS")
        let want = fmt::sprintf("%d\n", runtime::num_cpu())
        if got != want {
            t.fatalf("output got %q want %q", got, want)
        }
    })
}

//go:linkname test_cgroup_gomaxprocs_round runtime.TestCgroupGOMAXPROCSRound
export function test_cgroup_gomaxprocs_round(mutable t: &testing::T) {
    must_have_four_cp_us(t)
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    let tests: [struct { quota: int64, want: integer }] = [
        struct { quota: int64, want: integer } { quota: 200001, want: 3 },
        struct { quota: int64, want: integer } { quota: 250000, want: 3 },
        struct { quota: int64, want: integer } { quota: 299999, want: 3 },
        struct { quota: int64, want: integer } { quota: 50000, want: 2 },
        struct { quota: int64, want: integer } { quota: 100000, want: 2 },
        struct { quota: int64, want: integer } { quota: 150000, want: 2 }
    ]
    for tc in tests {
        t.run(fmt::sprintf("%d", tc.quota), function(mutable t: &testing::T) {
            cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
                {
                    let err = c.set_cpu_max(tc.quota, 100000)
                    if err != nil {
                        t.fatalf("unable to set CPU limit: %v", err)
                    }
                }
                let got = run_built_test_prog(t, exe, "PrintGOMAXPROCS")
                let want = fmt::sprintf("%d\n", tc.want)
                if got != want {
                    t.fatalf("output got %q want %q", got, want)
                }
            })
        })
    }
}

//go:linkname test_cgroup_gomaxprocs_environment runtime.TestCgroupGOMAXPROCSEnvironment
// Environment variable takes precedence over defaults.
export function test_cgroup_gomaxprocs_environment(mutable t: &testing::T) {
    must_have_four_cp_us(t)
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
        {
            let err = c.set_cpu_max(200000, 100000)
            if err != nil {
                t.fatalf("unable to set CPU limit: %v", err)
            }
        }
        let got = run_built_test_prog(t, exe, "PrintGOMAXPROCS", "GOMAXPROCS=3")
        let want = "3\n"
        if got != want {
            t.fatalf("output got %q want %q", got, want)
        }
    })
}

//go:linkname test_cgroup_gomaxprocs_sched_affinity runtime.TestCgroupGOMAXPROCSSchedAffinity
// CPU affinity takes priority if lower than cgroup limit.
export function test_cgroup_gomaxprocs_sched_affinity(mutable t: &testing::T) {
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
        {
            let err = c.set_cpu_max(300000, 100000)
            if err != nil {
                t.fatalf("unable to set CPU limit: %v", err)
            }
        }
        runtime::lock_os_thread()
        defer runtime::unlock_os_thread()
        const MAX_CP_US = 64 * 1024
        let mutable orig: [byte; MAX_CP_US / 8] = ([byte; 8192])::zero()
        let (_, _, mutable errno) = syscall::syscall6(syscall::SYS_SCHED_GETAFFINITY, 0, unsafe::sizeof(orig), (&orig[0]) as unsafe::Pointer as uintptr, 0, 0, 0)
        if errno != 0 {
            t.fatalf("unable to get CPU affinity: %v", errno)
        }
        if orig[0] & 0b11 != 0b11 {
            t.skipf("skipping test: CPUs 0 and 1 not available")
        }
        let mutable mask: [byte; MAX_CP_US / 8] = ([byte; 8192])::zero()
        mask[0] = 0b11
        (_, _, errno) = syscall::syscall6(syscall::SYS_SCHED_SETAFFINITY, 0, unsafe::sizeof(mask), (&mask[0]) as unsafe::Pointer as uintptr, 0, 0, 0)
        if errno != 0 {
            t.fatalf("unable to set CPU affinity: %v", errno)
        }
        defer function() {
            (_, _, errno) = syscall::syscall6(syscall::SYS_SCHED_SETAFFINITY, 0, unsafe::sizeof(orig), (&orig[0]) as unsafe::Pointer as uintptr, 0, 0, 0)
            if errno != 0 {
                t.fatalf("unable to restore CPU affinity: %v", errno)
            }
        }()
        let got = run_built_test_prog(t, exe, "PrintGOMAXPROCS")
        let want = "2\n"
        if got != want {
            t.fatalf("output got %q want %q", got, want)
        }
    })
}

//go:linkname test_cgroup_gomaxprocs_set_default runtime.TestCgroupGOMAXPROCSSetDefault
export function test_cgroup_gomaxprocs_set_default(mutable t: &testing::T) {
    must_have_four_cp_us(t)
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    let tests: [struct { godebug: integer, want: integer }] = [struct { godebug: integer, want: integer } { godebug: 1, want: 3 }, struct { godebug: integer, want: integer } { godebug: 0, want: runtime::num_cpu() }]
    for tc in tests {
        t.run(fmt::sprintf("containermaxprocs=%d", tc.godebug), function(mutable t: &testing::T) {
            cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
                let env = [fmt::sprintf("GO_TEST_CPU_MAX_PATH=%s", c.cpu_max_path()), "GO_TEST_CPU_MAX_QUOTA=300000", fmt::sprintf("GODEBUG=containermaxprocs=%d", tc.godebug)]
                let got = run_built_test_prog(t, exe, "SetLimitThenDefaultGOMAXPROCS", env...)
                let want = fmt::sprintf("%d\n", tc.want)
                if got != want {
                    t.fatalf("output got %q want %q", got, want)
                }
            })
        })
    }
}

//go:linkname test_cgroup_gomaxprocs_update runtime.TestCgroupGOMAXPROCSUpdate
export function test_cgroup_gomaxprocs_update(mutable t: &testing::T) {
    must_have_four_cp_us(t)
    if testing::short() {
        t.skip("skipping test: long sleeps")
    }
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
        let got = run_built_test_prog(t, exe, "UpdateGOMAXPROCS", fmt::sprintf("GO_TEST_CPU_MAX_PATH=%s", c.cpu_max_path()))
        if not strings::contains(got, "OK") {
            t.fatalf("output got %q want OK", got)
        }
    })
}

//go:linkname test_cgroup_gomaxprocs_dont_update runtime.TestCgroupGOMAXPROCSDontUpdate
export function test_cgroup_gomaxprocs_dont_update(mutable t: &testing::T) {
    must_have_four_cp_us(t)
    if testing::short() {
        t.skip("skipping test: long sleeps")
    }
    let (exe, err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    for v in ["GOMAXPROCS=4", "GODEBUG=updatemaxprocs=0"] {
        t.run(v, function(mutable t: &testing::T) {
            cgrouptest::in_cgroup_v2(t, function(mutable c: &cgrouptest::CgroupV2) {
                let got = run_built_test_prog(t, exe, "DontUpdateGOMAXPROCS", fmt::sprintf("GO_TEST_CPU_MAX_PATH=%s", c.cpu_max_path()), v)
                if not strings::contains(got, "OK") {
                    t.fatalf("output got %q want OK", got)
                }
            })
        })
    }
}
