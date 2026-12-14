// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix && !android && !cgo && !darwin

// Translated from go1.27.5 src/os/user/lookup_unix_test.go
module user

import reflect
import strings
import testing

let group_tests: [struct { in: string, name: string, gid: string }] = [
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "nobody", gid: "-2" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "kmem", gid: "2" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "notinthefile", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "comment", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "plussign", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "+plussign", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "-minussign", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "minussign", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "emptyid", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "invalidgid", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "indented", gid: "7" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "# comment", gid: "" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "largegroup", gid: "1000" },
    struct { in: string, name: string, gid: string } { in: test_group_file, name: "manymembers", gid: "777" },
    struct { in: string, name: string, gid: string } { in: "", name: "emptyfile", gid: "" }
]

export function test_find_group_name(mutable t: &testing::T) {
    for tt in group_tests {
        let (got, err) = find_group_name(tt.name, strings::new_reader(tt.in))
        if tt.gid == "" {
            if err == nil {
                t.errorf("findGroupName(%s): got nil error, expected err", tt.name)
                continue
            }
            {
                let terr = err
                when terr is {
                    UnknownGroupError as terr => {
                        if terr.error() != "group: unknown group " + tt.name {
                            t.errorf("findGroupName(%s): got %v, want %v", tt.name, terr, tt.name)
                        }
                    }
                    _ => {
                        t.errorf("findGroupName(%s): got unexpected error %v", tt.name, terr)
                    }
                }
            }
        } else {
            if err != nil {
                t.fatalf("findGroupName(%s): got unexpected error %v", tt.name, err)
            }
            if got.gid != tt.gid {
                t.errorf("findGroupName(%s): got gid %v, want %s", tt.name, got.gid, tt.gid)
            }
            if got.name != tt.name {
                t.errorf("findGroupName(%s): got name %s, want %s", tt.name, got.name, tt.name)
            }
        }
    }
}

let group_id_tests: [struct { in: string, gid: string, name: string }] = [
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "-2", name: "nobody" },
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "2", name: "kmem" },
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "notinthefile", name: "" },
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "comment", name: "" },
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "7", name: "indented" },
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "4", name: "" },
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "20", name: "" },
    struct { in: string, gid: string, name: string } { in: test_group_file, gid: "21", name: "" },
    struct { in: string, gid: string, name: string } { in: "", gid: "emptyfile", name: "" }
]

export function test_find_group_id(mutable t: &testing::T) {
    for tt in group_id_tests {
        let (got, err) = find_group_id(tt.gid, strings::new_reader(tt.in))
        if tt.name == "" {
            if err == nil {
                t.errorf("findGroupId(%s): got nil error, expected err", tt.gid)
                continue
            }
            {
                let terr = err
                when terr is {
                    UnknownGroupIdError as terr => {
                        if terr.error() != "group: unknown groupid " + tt.gid {
                            t.errorf("findGroupId(%s): got %v, want %v", tt.name, terr, tt.name)
                        }
                    }
                    _ => {
                        t.errorf("findGroupId(%s): got unexpected error %v", tt.name, terr)
                    }
                }
            }
        } else {
            if err != nil {
                t.fatalf("findGroupId(%s): got unexpected error %v", tt.name, err)
            }
            if got.gid != tt.gid {
                t.errorf("findGroupId(%s): got gid %v, want %s", tt.name, got.gid, tt.gid)
            }
            if got.name != tt.name {
                t.errorf("findGroupId(%s): got name %s, want %s", tt.name, got.name, tt.name)
            }
        }
    }
}

const TEST_USER_FILE = "   # Example user file\nroot:x:0:0:root:/root:/bin/bash\ndaemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin\nbin:x:2:3:bin:/bin:/usr/sbin/nologin\n     indented:x:3:3:indented:/dev:/usr/sbin/nologin\nsync:x:4:65534:sync:/bin:/bin/sync\nnegative:x:-5:60:games:/usr/games:/usr/sbin/nologin\nman:x:6:12:man:/var/cache/man:/usr/sbin/nologin\nallfields:x:6:12:mansplit,man2,man3,man4:/home/allfields:/usr/sbin/nologin\n+plussign:x:8:10:man:/var/cache/man:/usr/sbin/nologin\n-minussign:x:9:10:man:/var/cache/man:/usr/sbin/nologin\n\nmalformed:x:27:12 # more:colons:after:comment\n\nstruid:x:notanumber:12 # more:colons:after:comment\n\n# commented:x:28:12:commented:/var/cache/man:/usr/sbin/nologin\n      # commentindented:x:29:12:commentindented:/var/cache/man:/usr/sbin/nologin\n\nstruid2:x:30:badgid:struid2name:/home/struid:/usr/sbin/nologin\n"

let user_id_tests: [struct { in: string, uid: string, name: string }] = [
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "-5", name: "negative" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "2", name: "bin" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "100", name: "" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "8", name: "" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "9", name: "" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "27", name: "" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "28", name: "" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "29", name: "" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "3", name: "indented" },
    struct { in: string, uid: string, name: string } { in: TEST_USER_FILE, uid: "30", name: "" },
    struct { in: string, uid: string, name: string } { in: "", uid: "1", name: "" }
]

export function test_invalid_user_id(mutable t: &testing::T) {
    let (_, err) = find_user_id("notanumber", strings::new_reader(""))
    if err == nil {
        t.fatalf("findUserId('notanumber'): got nil error")
    }
    {
        let want = "user: invalid userid notanumber"
        if err.error() != want {
            t.errorf("findUserId('notanumber'): got %v, want %s", err, want)
        }
    }
}

export function test_lookup_user_id(mutable t: &testing::T) {
    for tt in user_id_tests {
        let (got, err) = find_user_id(tt.uid, strings::new_reader(tt.in))
        if tt.name == "" {
            if err == nil {
                t.errorf("findUserId(%s): got nil error, expected err", tt.uid)
                continue
            }
            {
                let terr = err
                when terr is {
                    UnknownUserIdError as terr => {
                        {
                            let want = "user: unknown userid " + tt.uid
                            if terr.error() != want {
                                t.errorf("findUserId(%s): got %v, want %v", tt.name, terr, want)
                            }
                        }
                    }
                    _ => {
                        t.errorf("findUserId(%s): got unexpected error %v", tt.name, terr)
                    }
                }
            }
        } else {
            if err != nil {
                t.fatalf("findUserId(%s): got unexpected error %v", tt.name, err)
            }
            if got.uid != tt.uid {
                t.errorf("findUserId(%s): got uid %v, want %s", tt.name, got.uid, tt.uid)
            }
            if got.username != tt.name {
                t.errorf("findUserId(%s): got name %s, want %s", tt.name, got.username, tt.name)
            }
        }
    }
}

export function test_lookup_user_populates_all_fields(mutable t: &testing::T) {
    let (u, err) = find_username("allfields", strings::new_reader(TEST_USER_FILE))
    if err != nil {
        t.fatal(err)
    }
    let want = &User { username: "allfields", uid: "6", gid: "12", name: "mansplit", home_dir: "/home/allfields" }
    if not reflect::deep_equal(u, want) {
        t.errorf("findUsername: got %#v, want %#v", u, want)
    }
}

let user_tests: [struct { in: string, name: string, uid: string }] = [
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "negative", uid: "-5" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "bin", uid: "2" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "notinthefile", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "indented", uid: "3" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "plussign", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "+plussign", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "minussign", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "-minussign", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "   indented", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "commented", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "commentindented", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "malformed", uid: "" },
    struct { in: string, name: string, uid: string } { in: TEST_USER_FILE, name: "# commented", uid: "" },
    struct { in: string, name: string, uid: string } { in: "", name: "emptyfile", uid: "" }
]

export function test_lookup_user(mutable t: &testing::T) {
    for tt in user_tests {
        let (got, err) = find_username(tt.name, strings::new_reader(tt.in))
        if tt.uid == "" {
            if err == nil {
                t.errorf("lookupUser(%s): got nil error, expected err", tt.uid)
                continue
            }
            {
                let terr = err
                when terr is {
                    UnknownUserError as terr => {
                        {
                            let want = "user: unknown user " + tt.name
                            if terr.error() != want {
                                t.errorf("lookupUser(%s): got %v, want %v", tt.name, terr, want)
                            }
                        }
                    }
                    _ => {
                        t.errorf("lookupUser(%s): got unexpected error %v", tt.name, terr)
                    }
                }
            }
        } else {
            if err != nil {
                t.fatalf("lookupUser(%s): got unexpected error %v", tt.name, err)
            }
            if got.uid != tt.uid {
                t.errorf("lookupUser(%s): got uid %v, want %s", tt.name, got.uid, tt.uid)
            }
            if got.username != tt.name {
                t.errorf("lookupUser(%s): got name %s, want %s", tt.name, got.username, tt.name)
            }
        }
    }
}
