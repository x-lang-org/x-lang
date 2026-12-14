// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/cgroup/cgroup_test.go
module cgroup_test

import fmt
import internal.runtime.cgroup
import io
import strings
import testing
import unsafe as _

//go:linkname test_parse_v1_number internal/runtime/cgroup.TestParseV1Number
export function test_parse_v1_number(mutable t: &testing::T) {
    let tests: [struct { name: string, contents: string, want: int64, want_err: boolean }] = [
        struct { name: string, contents: string, want: int64, want_err: boolean } { name: "disabled", contents: "-1\n", want: -1 },
        struct { name: string, contents: string, want: int64, want_err: boolean } { name: "500000", contents: "500000\n", want: 500000 },
        struct { name: string, contents: string, want: int64, want_err: boolean } { name: "MaxInt64", contents: "9223372036854775807\n", want: 9223372036854775807 },
        struct { name: string, contents: string, want: int64, want_err: boolean } { name: "missing-newline", contents: "500000", want_err: true },
        struct { name: string, contents: string, want: int64, want_err: boolean } { name: "not-a-number", contents: "123max\n", want_err: true },
        struct { name: string, contents: string, want: int64, want_err: boolean } { name: "v2", contents: "1000 5000\n", want_err: true }
    ]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (got, err) = cgroup::parse_v1_number(tc.contents as [byte])
            if tc.want_err {
                if err == nil {
                    t.fatalf("parseV1Number got err nil want non-nil")
                }
                return
            }
            if err != nil {
                t.fatalf("parseV1Number got err %v want nil", err)
            }
            if got != tc.want {
                t.errorf("parseV1Number got %d want %d", got, tc.want)
            }
        })
    }
}

//go:linkname test_parse_v2_limit internal/runtime/cgroup.TestParseV2Limit
export function test_parse_v2_limit(mutable t: &testing::T) {
    let tests: [struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean }] = [struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } { name: "disabled", contents: "max 100000\n", want_ok: false }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } {
        name: "5",
        contents: "500000 100000\n",
        want: 5,
        want_ok: true,
    }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } {
        name: "0.5",
        contents: "50000 100000\n",
        want: 0.5,
        want_ok: true,
    }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } {
        name: "2.5",
        contents: "250000 100000\n",
        want: 2.5,
        want_ok: true,
    }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } {
        name: "MaxInt64",
        contents: "9223372036854775807 9223372036854775807\n",
        want: 1,
        want_ok: true,
    }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } { name: "missing-newline", contents: "500000 100000", want_err: true }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } { name: "v1", contents: "500000\n", want_err: true }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } { name: "quota-not-a-number", contents: "500000us 100000\n", want_err: true }, struct { name: string, contents: string, want: float, want_ok: boolean, want_err: boolean } { name: "period-not-a-number", contents: "500000 100000us\n", want_err: true }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (got, got_ok, err) = cgroup::parse_v2_limit(tc.contents as [byte])
            if tc.want_err {
                if err == nil {
                    t.fatalf("parseV1Limit got err nil want non-nil")
                }
                return
            }
            if err != nil {
                t.fatalf("parseV2Limit got err %v want nil", err)
            }
            if got_ok != tc.want_ok {
                t.errorf("parseV2Limit got ok %v want %v", got_ok, tc.want_ok)
            }
            if tc.want_ok and got != tc.want {
                t.errorf("parseV2Limit got %f want %f", got, tc.want)
            }
        })
    }
}

//go:linkname read_string internal/runtime/cgroup.readString
function read_string(contents: string) -> (integer, [byte]) -> (integer, uintptr) {
    let mutable r = strings::new_reader(contents)
    return function(fd: integer, b: [byte]) -> (integer, uintptr) {
        let (n, err) = r.read(b)
        if err != nil and err != io::eof {
            const DUMMY_ERRNO = 42
            return (n, DUMMY_ERRNO)
        }
        return (n, 0)
    }
}

//go:linkname test_parse_cpu_cgroup internal/runtime/cgroup.TestParseCPUCgroup
export function test_parse_cpu_cgroup(mutable t: &testing::T) {
    let very_long_path_name = strings::repeat("a", cgroup::PATH_SIZE + 10)
    let even_longer_path_name = strings::repeat("a", cgroup::PARSE_SIZE + 10)
    let tests: [struct { name: string, contents: string, want: string, want_ver: cgroup::Version, want_err: boolean }] = [struct { name: string, contents: string, want: string, want_ver: cgroup::Version, want_err: boolean } { name: "empty", contents: "", want_err: true }, struct { name: string, contents: string, want: string, want_ver: cgroup::Version, want_err: boolean } { name: "too-long", contents: "0::/" + very_long_path_name + "\n", want_err: true }, struct { name: string, contents: string, want: string, want_ver: cgroup::Version, want_err: boolean } { name: "too-long-line", contents: "0::/" + even_longer_path_name + "\n", want_err: true }, struct { name: string, contents: string, want: string, want_ver: cgroup::Version, want_err: boolean } {
        name: "v1",
        contents: "2:cpu,cpuacct:/a/b/cpu\n1:blkio:/a/b/blkio\n",
        want: "/a/b/cpu",
        want_ver: cgroup::V1,
    }, struct { name: string, contents: string, want: string, want_ver: cgroup::Version, want_err: boolean } {
        name: "v2",
        contents: "0::/a/b/c\n",
        want: "/a/b/c",
        want_ver: cgroup::V2,
    }, struct { name: string, contents: string, want: string, want_ver: cgroup::Version, want_err: boolean } {
        name: "mixed",
        contents: "2:cpu,cpuacct:/a/b/cpu\n1:blkio:/a/b/blkio\n0::/a/b/v2\n",
        want: "/a/b/cpu",
        want_ver: cgroup::V1,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let got: [byte; cgroup::PATH_SIZE] = ([byte; 4096])::zero()
            let scratch: [byte; cgroup::PARSE_SIZE] = ([byte; 65536])::zero()
            let (n, got_ver, err) = cgroup::parse_cpu_cgroup(0, read_string(tc.contents), got[..], scratch[..])
            if (err != nil) != tc.want_err {
                t.fatalf("parseCPURelativePath got err %v want %v", err, tc.want_err)
            }
            if got_ver != tc.want_ver {
                t.errorf("parseCPURelativePath got cgroup version %d want %d", got_ver, tc.want_ver)
            }
            if got[..<n] as string != tc.want {
                t.errorf("parseCPURelativePath got %q want %q", got[..<n] as string, tc.want)
            }
        })
    }
}

//go:linkname test_parse_cpu_cgroup_malformed internal/runtime/cgroup.TestParseCPUCgroupMalformed
export function test_parse_cpu_cgroup_malformed(mutable t: &testing::T) {
    for contents in ["\n", "0\n", "0:\n", "0::\n", "0::a\n"] {
        t.run("", function(mutable t: &testing::T) {
            let got: [byte; cgroup::PATH_SIZE] = ([byte; 4096])::zero()
            let scratch: [byte; cgroup::PARSE_SIZE] = ([byte; 65536])::zero()
            let (n, v, err) = cgroup::parse_cpu_cgroup(0, read_string(contents), got[..], scratch[..])
            if err != cgroup::err_malformed_file {
                t.errorf("ParseCPUCgroup got %q (v%d), %v, want ErrMalformedFile", got[..<n] as string, v, err)
            }
        })
    }
}

//go:linkname test_contains_cpu internal/runtime/cgroup.TestContainsCPU
export function test_contains_cpu(mutable t: &testing::T) {
    let tests: [struct { in: string, want: boolean }] = [
        struct { in: string, want: boolean } { in: "", want: false },
        struct { in: string, want: boolean } { in: ",", want: false },
        struct { in: string, want: boolean } { in: "cpu", want: true },
        struct { in: string, want: boolean } { in: "memory,cpu", want: true },
        struct { in: string, want: boolean } { in: "cpu,memory", want: true },
        struct { in: string, want: boolean } { in: "memory,cpu,block", want: true },
        struct { in: string, want: boolean } { in: "memory,cpuacct,block", want: false }
    ]
    for tc in tests {
        t.run(tc.in, function(mutable t: &testing::T) {
            let got = cgroup::contains_cpu(tc.in as [byte])
            if got != tc.want {
                t.errorf("containsCPU(%q) got %v want %v", tc.in, got, tc.want)
            }
        })
    }
}

//go:linkname test_parse_cpu_mount internal/runtime/cgroup.TestParseCPUMount
export function test_parse_cpu_mount(mutable t: &testing::T) {
    // Used for v2-longline. We want an overlayfs mount to have an option
    // so long that the entire line can't possibly fit in the scratch
    // buffer.
    const LOWER_PATH = "/so/many/overlay/layers"
    let mutable overlay_long_lower_dir = LOWER_PATH
    {
        let mutable i = 0
        while overlay_long_lower_dir.length() < cgroup::SCRATCH_SIZE {
            overlay_long_lower_dir += fmt::sprintf(":%s%d", LOWER_PATH, i)
            i += 1
        }
    }
    let mutable long_path: [byte; 4090] = ([byte; 4090])::zero()
    for i in 0..<long_path.length() {
        long_path[i] = i as byte
    }
    let escaped_long_path = escape_path(long_path[..] as string)
    if escaped_long_path.length() <= cgroup::PATH_SIZE {
        t.fatalf("escapedLongPath is too short to test")
    }
    let tests: [struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean }] = [struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } { name: "empty", contents: "", want_err: true }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "invalid-root",
        contents: "56 22 0:40 /\\1 /sys/fs/cgroup/cpu rw - cgroup cgroup rw,cpu,cpuacct\n",
        cgroup: "/",
        version: cgroup::V1,
        want_err: true,
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "invalid-mount",
        contents: "56 22 0:40 / /sys/fs/cgroup/\\1 rw - cgroup cgroup rw,cpu,cpuacct\n",
        cgroup: "/",
        version: cgroup::V1,
        want_err: true,
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "v1",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n49 22 0:37 / /sys/fs/cgroup/memory rw - cgroup cgroup rw,memory\n54 22 0:38 / /sys/fs/cgroup/io rw - cgroup cgroup rw,io\n56 22 0:40 / /sys/fs/cgroup/cpu rw - cgroup cgroup rw,cpu,cpuacct\n58 22 0:42 / /sys/fs/cgroup/net rw - cgroup cgroup rw,net\n59 22 0:43 / /sys/fs/cgroup/cpuset rw - cgroup cgroup rw,cpuset\n",
        cgroup: "/",
        version: cgroup::V1,
        want: "/sys/fs/cgroup/cpu",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "v2",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 / /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/",
        version: cgroup::V2,
        want: "/sys/fs/cgroup",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "mixed",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 / /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n49 22 0:37 / /sys/fs/cgroup/memory rw - cgroup cgroup rw,memory\n54 22 0:38 / /sys/fs/cgroup/io rw - cgroup cgroup rw,io\n56 22 0:40 / /sys/fs/cgroup/cpu rw - cgroup cgroup rw,cpu,cpuacct\n58 22 0:42 / /sys/fs/cgroup/net rw - cgroup cgroup rw,net\n59 22 0:43 / /sys/fs/cgroup/cpuset rw - cgroup cgroup rw,cpuset\n",
        cgroup: "/",
        version: cgroup::V1,
        want: "/sys/fs/cgroup/cpu",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "mixed-choose-v2",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 / /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n49 22 0:37 / /sys/fs/cgroup/memory rw - cgroup cgroup rw,memory\n54 22 0:38 / /sys/fs/cgroup/io rw - cgroup cgroup rw,io\n56 22 0:40 / /sys/fs/cgroup/cpu rw - cgroup cgroup rw,cpu,cpuacct\n58 22 0:42 / /sys/fs/cgroup/net rw - cgroup cgroup rw,net\n59 22 0:43 / /sys/fs/cgroup/cpuset rw - cgroup cgroup rw,cpuset\n",
        cgroup: "/",
        version: cgroup::V2,
        want: "/sys/fs/cgroup",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "v2-escaped",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 / /sys/fs/cgroup/tab\\011tab rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/",
        version: cgroup::V2,
        want: "/sys/fs/cgroup/tab\ttab",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "v2-longline",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n262 31 0:72 / /tmp/overlay2/0143e063b02f4801de9c847ad1c5ddc21fd2ead00653064d0c72ea967b248870/merged rw,relatime shared:729 - overlay overlay rw,lowerdir=" + overlay_long_lower_dir + ",upperdir=/tmp/diff,workdir=/tmp/work\n25 21 0:22 / /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/",
        version: cgroup::V2,
        want: "/sys/fs/cgroup",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "long-escaped-path",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 / /sys/" + escaped_long_path + " rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/",
        version: cgroup::V2,
        want: "/sys/" + (long_path[..] as string),
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "too-long-escaped-path",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 / /sys/" + escaped_long_path + " rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/container",
        version: cgroup::V2,
        want_err: true,
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "non-root_mount",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 /sand /unrelated/cgroup1 rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n25 21 0:22 /stone /unrelated/cgroup2 rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n25 21 0:22 /sandbox/container/group /sys/fs/cgroup/mygroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n25 21 0:22 /sandbox /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n25 21 0:22 / /ignored/second/match rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/sandbox/container",
        version: cgroup::V2,
        want: "/sys/fs/cgroup/container",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "v2-escaped-root",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 /tab\\011tab /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/tab	tab/container",
        version: cgroup::V2,
        want: "/sys/fs/cgroup/container",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "non-root_cgroup",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 / /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n",
        cgroup: "/sandbox/container",
        version: cgroup::V2,
        want: "/sys/fs/cgroup/sandbox/container",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "mixed_non-root",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n25 21 0:22 /sandbox /sys/fs/cgroup rw,nosuid,nodev,noexec - cgroup2 cgroup2 rw\n49 22 0:37 /sandbox /sys/fs/cgroup/memory rw - cgroup cgroup rw,memory\n54 22 0:38 /sandbox /sys/fs/cgroup/io rw - cgroup cgroup rw,io\n56 22 0:40 /sand /unrelated/cgroup1 rw - cgroup cgroup rw,cpu,cpuacct\n56 22 0:40 /stone /unrelated/cgroup2 rw - cgroup cgroup rw,cpu,cpuacct\n56 22 0:40 /sandbox /sys/fs/cgroup/cpu rw - cgroup cgroup rw,cpu,cpuacct\n56 22 0:40 /sandbox/container/group /sys/fs/cgroup/cpu/mygroup rw - cgroup cgroup rw,cpu,cpuacct\n56 22 0:40 / /ignored/second/match rw - cgroup cgroup rw,cpu,cpuacct\n58 22 0:42 /sandbox /sys/fs/cgroup/net rw - cgroup cgroup rw,net\n59 22 0:43 /sandbox /sys/fs/cgroup/cpuset rw - cgroup cgroup rw,cpuset\n",
        cgroup: "/sandbox/container",
        version: cgroup::V1,
        want: "/sys/fs/cgroup/cpu/container",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "out_of_namespace",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n1243 61 0:26 /../../.. /mnt rw,nosuid,nodev,noexec,relatime shared:4 - cgroup2 cgroup2 rw\n29 22 0:26 /../../../.. /sys/fs/cgroup rw,nosuid,nodev,noexec,relatime shared:4 - cgroup2 cgroup2 rw",
        cgroup: "/../../../../init.scope",
        version: cgroup::V2,
        want: "/sys/fs/cgroup/init.scope",
    }, struct { name: string, contents: string, cgroup: string, version: cgroup::Version, want: string, want_err: boolean } {
        name: "out_of_namespace-root",
        contents: "22 1 8:1 / / rw,relatime - ext4 /dev/root rw\n20 22 0:19 / /proc rw,nosuid,nodev,noexec - proc proc rw\n21 22 0:20 / /sys rw,nosuid,nodev,noexec - sysfs sysfs rw\n1243 61 0:26 /../../.. /mnt rw,nosuid,nodev,noexec,relatime shared:4 - cgroup2 cgroup2 rw\n29 22 0:26 /../../../.. /sys/fs/cgroup rw,nosuid,nodev,noexec,relatime shared:4 - cgroup2 cgroup2 rw",
        cgroup: "/../../../..",
        version: cgroup::V2,
        want: "/sys/fs/cgroup",
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let got: [byte; cgroup::PATH_SIZE] = ([byte; 4096])::zero()
            let scratch: [byte; cgroup::PARSE_SIZE] = ([byte; 65536])::zero()
            let mutable n = got[..].copy_from(tc.cgroup)
            let mutable err: any = any::zero()
            (n, err) = cgroup::parse_cpu_mount(0, read_string(tc.contents), got[..], got[..<n], tc.version, scratch[..])
            if (err != nil) != tc.want_err {
                t.fatalf("parseCPUMount got err %v want %v", err, tc.want_err)
            }
            if got[..<n] as string != tc.want {
                t.errorf("parseCPUMount got %q want %q", got[..<n] as string, tc.want)
            }
        })
    }
}

//go:linkname test_parse_cpu_mount_malformed internal/runtime/cgroup.TestParseCPUMountMalformed
export function test_parse_cpu_mount_malformed(mutable t: &testing::T) {
    for contents in [
        "\n", "22\n", "22 1 8:1\n", "22 1 8:1 /\n", "22 1 8:1 / /cgroup\n",
        "22 1 8:1 / /cgroup rw\n", "22 1 8:1 / /cgroup rw -\n", "22 1 8:1 / /cgroup rw - \n",
        "22 1 8:1 / /cgroup rw - cgroup\n", "22 1 8:1 / /cgroup rw - cgroup cgroup\n",
        "22 1 8:1 a /cgroup rw - cgroup cgroup cpu\n"
    ] {
        t.run("", function(mutable t: &testing::T) {
            let got: [byte; cgroup::PATH_SIZE] = ([byte; 4096])::zero()
            let scratch: [byte; cgroup::PARSE_SIZE] = ([byte; 65536])::zero()
            let (n, err) = cgroup::parse_cpu_mount(0, read_string(contents), got[..], "/" as [byte], cgroup::V1, scratch[..])
            if err != cgroup::err_malformed_file {
                t.errorf("parseCPUMount got %q, %v, want ErrMalformedFile", got[..<n] as string, err)
            }
        })
    }
}

//go:linkname escape_path internal/runtime/cgroup.escapePath
// escape_path performs escaping equivalent to Linux's show_path.
// That is, '\', ' ', '\t', and '\n' are converted to octal escape sequences,
// like '\040' for space.
function escape_path(s: string) -> string {
    let mutable out = ([byte])::with_capacity(s.length())
    for c in s as [byte] {
        when c is {
            '\\' | ' ' | '\t' | '\n' => {
                out = fmt::appendf(out, "\\%03o", c)
            }
            _ => {
                out = out.appending(c)
            }
        }
    }
    return out as string
}

//go:linkname test_escape_path internal/runtime/cgroup.TestEscapePath
export function test_escape_path(mutable t: &testing::T) {
    let tests: [struct { name: string, unescaped: string, escaped: string }] = [
        struct { name: string, unescaped: string, escaped: string } { name: "boring", unescaped: "/a/b/c", escaped: "/a/b/c" },
        struct { name: string, unescaped: string, escaped: string } { name: "space", unescaped: "/a/b b/c", escaped: "/a/b\\040b/c" },
        struct { name: string, unescaped: string, escaped: string } { name: "tab", unescaped: "/a/b\tb/c", escaped: "/a/b\\011b/c" },
        struct { name: string, unescaped: string, escaped: string } { name: "newline", unescaped: "/a/b\nb/c", escaped: "/a/b\\012b/c" },
        struct { name: string, unescaped: string, escaped: string } { name: "slash", unescaped: "/a/b\\b/c", escaped: "/a/b\\134b/c" },
        struct { name: string, unescaped: string, escaped: string } { name: "beginning", unescaped: "\\b/c", escaped: "\\134b/c" },
        struct { name: string, unescaped: string, escaped: string } { name: "ending", unescaped: "/a/\\", escaped: "/a/\\134" },
        struct { name: string, unescaped: string, escaped: string } { name: "non-utf8", unescaped: "/a/b\xff\x20/c", escaped: "/a/b\xff\\040/c" }
    ]
    t.run("escapePath", function(mutable t: &testing::T) {
        for tc in tests {
            t.run(tc.name, function(mutable t: &testing::T) {
                let got = escape_path(tc.unescaped)
                if got != tc.escaped {
                    t.errorf("escapePath got %q want %q", got, tc.escaped)
                }
            })
        }
    })
    t.run("unescapePath", function(mutable t: &testing::T) {
        for tc in tests {
            let run_test = function(in: [byte], out: [byte]) {
                let (n, err) = cgroup::unescape_path(out, in)
                if err != nil {
                    t.errorf("unescapePath got err %v want nil", err)
                }
                let got = out[..<n] as string
                if got != tc.unescaped {
                    t.errorf("unescapePath got %q want %q", got, tc.escaped)
                }
            }
            t.run(tc.name, function(t: &testing::T) {
                let in = tc.escaped as [byte]
                let out = ([byte])::with_length(in.length())
                run_test(in, out)
            })
            t.run("inplace/" + tc.name, function(t: &testing::T) {
                let in = tc.escaped as [byte]
                run_test(in, in)
            })
        }
    })
}

//go:linkname test_unescape_invalid_path internal/runtime/cgroup.TestUnescapeInvalidPath
export function test_unescape_invalid_path(mutable t: &testing::T) {
    for in in [
        "/a/b\\c", "/a/b\\01", "/a/b\\018", "/a/b\\01c", "/a/b\\777", "01234567890123456789",
        "\\001\\002\\003\\004\\005\\006\\007\\010\\011"
    ] {
        let out = ([byte])::with_length(8)
        t.run(in, function(mutable t: &testing::T) {
            let (_, err) = cgroup::unescape_path(out, in as [byte])
            if err == nil {
                t.errorf("unescapePath got nil err, want non-nil")
            }
        })
    }
}
