// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (((unix && !android) || (js && wasm) || wasip1) && ((!cgo && !darwin) || osusergo)) || aix

// Translated from go1.27.5 src/os/user/listgroups_unix_test.go
module user

import fmt
import slices
import strings
import testing

let test_group_file = "# See the opendirectoryd(8) man page for additional\n# information about Open Directory.\n##\nnobody:*:-2:\nnogroup:*:-1:\nwheel:*:0:root\nemptyid:*::root\ninvalidgid:*:notanumber:root\n+plussign:*:20:root\n-minussign:*:21:root\n# Next line is invalid (empty group name)\n:*:22:root\n\ndaemon:*:1:root\n    indented:*:7:root\n# comment:*:4:found\n     # comment:*:4:found\nkmem:*:2:root\nmanymembers:x:777:jill,jody,john,jack,jov,user777\n" + large_group()

function large_group() -> string {
    let mutable b = strings::Builder {}
    b.write_string("largegroup:x:1000:user1")
    {
        let mutable i = 2
        while i <= 7500 {
            fmt::fprintf(&b, ",user%d", i)
            i += 1
        }
    }
    return b.string()
}

let list_groups_tests: [struct { in: string, user: string, gid: string, gids: [string], err: boolean }] = [struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "root",
    gid: "0",
    gids: ["0", "1", "2", "7"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "jill",
    gid: "33",
    gids: ["33", "777"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "jody",
    gid: "34",
    gids: ["34", "777"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "john",
    gid: "35",
    gids: ["35", "777"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "jov",
    gid: "37",
    gids: ["37", "777"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "user777",
    gid: "7",
    gids: ["7", "777", "1000"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "user1111",
    gid: "1111",
    gids: ["1111", "1000"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "user1000",
    gid: "1000",
    gids: ["1000"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "user7500",
    gid: "7500",
    gids: ["1000", "7500"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: test_group_file,
    user: "no-such-user",
    gid: "2345",
    gids: ["2345"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: "",
    user: "no-such-user",
    gid: "2345",
    gids: ["2345"],
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: "",
    user: "",
    gid: "2345",
    err: true,
}, struct { in: string, user: string, gid: string, gids: [string], err: boolean } {
    in: "",
    user: "joanna",
    gid: "bad",
    err: true,
}]

export function test_list_groups(mutable t: &testing::T) {
    for tc in list_groups_tests {
        let u = &User { username: tc.user, gid: tc.gid }
        let (got, err) = list_groups_from_reader(u, strings::new_reader(tc.in))
        if tc.err {
            if err == nil {
                t.common.errorf("listGroups(%q): got nil; want error", tc.user)
            }
            continue
        }
        if err != nil {
            t.common.errorf("listGroups(%q): got %v error, want nil", tc.user, err)
            continue
        }
        check_same_i_ds(t, got, tc.gids)
    }
}

function check_same_i_ds(mutable t: &testing::T, got: [string], want: [string]) {
    t.common.helper()
    if got.length() != want.length() {
        t.common.errorf("ID list mismatch: got %v; want %v", got, want)
        return
    }
    slices::sort(got)
    slices::sort(want)
    let mutable mismatch = -1
    for (i, g) in want {
        if got[i] != g {
            mismatch = i
            break
        }
    }
    if mismatch != -1 {
        t.common.errorf("ID list mismatch (at index %d): got %v; want %v", mismatch, got, want)
    }
}
