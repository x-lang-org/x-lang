// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/user/user_windows_test.go
module user

import crypto.rand
import encoding.base64
import encoding.binary
import errors
import fmt
import internal.syscall.windows
import internal.testenv
import os
import os.exec
import runtime
import slices
import strconv
import strings
import sync
import syscall
import testing
import unicode
import unicode.utf8
import unsafe

// add_user_account creates a local user account.
// It returns the name and password of the new account.
// Multiple programs or tasks calling addUserAccount simultaneously will not choose the same directory.
function add_user_account(mutable t: &testing::T) -> (string, string) {
    let mutable password: string = ""
    t.common.temp_dir()
    let mutable pattern = t.common.name()
    // Windows limits the user name to 20 characters,
    // leave space for a 4 digits random suffix.
    const MAX_NAME_LEN = 20
    const SUFFIX_LEN = 4
    pattern = pattern[..<min(pattern.length(), MAX_NAME_LEN - SUFFIX_LEN)]
    let mapper = function(r: character) -> character {
        if r < utf8::RUNE_SELF {
            if ('0' <= r and r <= '9') or ('a' <= r and r <= 'z') or ('A' <= r and r <= 'Z') {
                return r
            }
        } else if unicode::is_letter(r) or unicode::is_number(r) {
            return r
        }
        return -1
    }
    pattern = strings::map(mapper, pattern)
    let pwd: [byte; 33] = ([byte; 33])::zero()
    rand::read(pwd[..])
    password = base64::std_encoding.encode_to_string(pwd[..]) + "_-As@!%*(1)4#2"
    let (password16, err) = syscall::utf16_ptr_from_string(password)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable try = 0
    loop {
        let suffix: [byte; 2] = ([byte; 2])::zero()
        rand::read(suffix[..])
        let suffix_str = strconv::format_uint(binary::little_endian.uint16(suffix[..]) as uint64, 10)
        let name = pattern + suffix_str[..<min(suffix_str.length(), SUFFIX_LEN)]
        let (name16, mutable err) = syscall::utf16_ptr_from_string(name)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable user_info = windows::UserInfo1 { name: name16, password: password16, priv: windows::USER_PRIV_USER }
        err = windows::net_user_add(nil, 1, (&user_info) as unsafe::Pointer as &byte, nil)
        if errors::is(err, syscall::ERROR_ACCESS_DENIED) {
            t.common.skip("skipping test; don't have permission to create user")
        }
        if errors::is(err, windows::NERR_USER_EXISTS) {
            {
                try += 1
                if try < 1000 {
                    t.common.log("user already exists, trying again with a different name")
                    continue
                }
            }
        }
        if err != nil {
            t.common.fatalf("NetUserAdd failed: %v", err)
        }
        t.common.cleanup(function() {
            {
                let err = windows::net_user_del(nil, name16)
                if err != nil {
                    if not errors::is(err, windows::NERR_USER_NOT_FOUND) {
                        t.common.fatal(err)
                    }
                }
            }
        })
        return (name, password)
    }
}

// windows_test_account creates a test user and returns a token for that user.
// If the user already exists, it will be deleted and recreated.
// The caller is responsible for closing the token.
function windows_test_account(mutable t: &testing::T) -> (syscall::Token, &User) {
    if testenv::builder() == "" {
        t.common.skip("skipping non-hermetic test outside of Go builders")
    }
    let (name, password) = add_user_account(t)
    let (name16, mutable err) = syscall::utf16_ptr_from_string(name)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable pwd16: &uint16 = nil
    (pwd16, err) = syscall::utf16_ptr_from_string(password)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable domain: &uint16 = nil
    (domain, err) = syscall::utf16_ptr_from_string(".")
    if err != nil {
        t.common.fatal(err)
    }
    const LOGON32_PROVIDER_DEFAULT = 0
    const LOGON32_LOGON_INTERACTIVE = 2
    let mutable token: syscall::Token = 0
    {
        err = windows::logon_user(name16, domain, pwd16, LOGON32_LOGON_INTERACTIVE, LOGON32_PROVIDER_DEFAULT, &token)
        if err != nil {
            t.common.fatal(err)
        }
    }
    t.common.cleanup(function() {
        token.close()
    })
    let mutable usr: &User = nil
    (usr, err) = lookup(name)
    if err != nil {
        t.common.fatal(err)
    }
    return (token, usr)
}

export function test_impersonated_self(mutable t: &testing::T) {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    let (want, mutable err) = current_inner()
    if err != nil {
        t.common.fatal(err)
    }
    let levels: [uint32] = [windows::SECURITY_ANONYMOUS, windows::SECURITY_IDENTIFICATION, windows::SECURITY_IMPERSONATION, windows::SECURITY_DELEGATION]
    for level in levels {
        t.run(strconv::itoa(level as integer), function(mutable t: &testing::T) {
            {
                err = windows::impersonate_self(level)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            defer windows::revert_to_self()
            let (got, err) = current_inner()
            if level == windows::SECURITY_ANONYMOUS {
                if err == nil {
                    t.common.fatal("expected error")
                }
                return
            }
            if err != nil {
                t.common.fatal(err)
            }
            compare(t, want, got)
        })
    }
}

export function test_impersonated(mutable t: &testing::T) {
    runtime::lock_os_thread()
    defer runtime::unlock_os_thread()
    let (want, mutable err) = current_inner()
    if err != nil {
        t.common.fatal(err)
    }
    let (token, _) = windows_test_account(t)
    {
        err = windows::impersonate_logged_on_user(token)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer function() {
        err = windows::revert_to_self()
        if err != nil {
            panic(err)
        }
    }()
    let mutable got: &User = nil
    (got, err) = current_inner()
    if err != nil {
        t.common.fatal(err)
    }
    compare(t, want, got)
}

export function test_current_netapi32(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        current()
        let (netapi32, err) = syscall::utf16_ptr_from_string("netapi32.dll")
        if err != nil {
            fmt::fprintf(os::stderr, "error: %s\n", err.error())
            os::exit(9)
            return
        }
        let (mod, _) = windows::get_module_handle(netapi32)
        if mod != 0 {
            fmt::fprintf(os::stderr, "netapi32.dll is loaded\n")
            os::exit(9)
            return
        }
        os::exit(0)
        return
    }
    let exe = testenv::executable(t)
    let mutable cmd = testenv::clean_cmd_env(exec::command(exe, "-test.run=^TestCurrentNetapi32$"))
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%v\n%s", err, out)
    }
}

export function test_group_ids_test_user(mutable t: &testing::T) {
    let (_, mutable user) = windows_test_account(t)
    let (gids, err) = user.group_ids()
    if err != nil {
        t.common.fatal(err)
    }
    if err != nil {
        t.common.fatalf("%+v.GroupIds(): %v", user, err)
    }
    if not slices::contains(gids, user.gid) {
        t.common.errorf("%+v.GroupIds() = %v; does not contain user GID %s", user, gids, user.gid)
    }
}

let is_system_default_lcid_english = sync::once_value(function() -> boolean {
    let (r, _, _) = syscall::must_load_dll("kernel32.dll").must_find_proc("GetSystemDefaultLCID").call()
    let lcid = r as uint32
    let lcid_low = lcid & 0xFF
    return lcid_low == 0x00 or lcid_low == 0x09
})

let service_accounts: [struct { sid: string, name: string }] = [struct { sid: string, name: string } { sid: "S-1-5-18", name: "NT AUTHORITY\\SYSTEM" }, struct { sid: string, name: string } { sid: "S-1-5-19", name: "NT AUTHORITY\\LOCAL SERVICE" }, struct { sid: string, name: string } { sid: "S-1-5-20", name: "NT AUTHORITY\\NETWORK SERVICE" }]

export function test_lookup_service_account(mutable t: &testing::T) {
    t.parallel()
    for tt in service_accounts {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (u, err) = lookup(tt.name)
            if err != nil {
                t.common.logf("Lookup(%q): %v", tt.name, err)
                if not is_system_default_lcid_english() {
                    t.common.skipf("test not supported on non-English Windows")
                }
                t.common.fail()
                return
            }
            if u.uid != tt.sid {
                t.common.errorf("unexpected uid for %q; got %q, want %q", u.name, u.uid, tt.sid)
            }
            t.common.logf("Lookup(%q): %q", tt.name, u.username)
        })
    }
}

export function test_lookup_id_service_account(mutable t: &testing::T) {
    t.parallel()
    for tt in service_accounts {
        let (u, err) = lookup_id(tt.sid)
        if err != nil {
            t.common.errorf("LookupId(%q): %v", tt.sid, err)
            continue
        }
        if u.gid != tt.sid {
            t.common.errorf("unexpected gid for %q; got %q, want %q", u.name, u.gid, tt.sid)
        }
        if u.username != tt.name {
            if is_system_default_lcid_english() {
                t.common.errorf("unexpected user name for %q; got %q, want %q", u.gid, u.username, tt.name)
            } else {
                t.common.logf("user name for %q: %q", u.gid, u.username)
            }
        }
    }
}

export function test_lookup_group_service_account(mutable t: &testing::T) {
    t.parallel()
    for tt in service_accounts {
        t.run(tt.name, function(mutable t: &testing::T) {
            let (g, err) = lookup_group(tt.name)
            if err != nil {
                t.common.logf("LookupGroup(%q): %v", tt.name, err)
                if not is_system_default_lcid_english() {
                    t.common.skipf("test not supported on non-English Windows")
                }
                t.common.fail()
                return
            }
            if g.gid != tt.sid {
                t.common.errorf("unexpected gid for %q; got %q, want %q", g.name, g.gid, tt.sid)
            }
        })
    }
}

export function test_lookup_group_id_service_account(mutable t: &testing::T) {
    t.parallel()
    for tt in service_accounts {
        let (u, err) = lookup_group_id(tt.sid)
        if err != nil {
            t.common.errorf("LookupGroupId(%q): %v", tt.sid, err)
            continue
        }
        if u.gid != tt.sid {
            t.common.errorf("unexpected gid for %q; got %q, want %q", u.name, u.gid, tt.sid)
        }
    }
}
