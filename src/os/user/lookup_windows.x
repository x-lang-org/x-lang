// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/user/lookup_windows.go
module user

import errors
import fmt
import internal.syscall.windows
import internal.syscall.windows.registry
import runtime
import syscall
import unsafe

function is_domain_joined() -> (boolean, Error) {
    let mutable domain: &uint16 = nil
    let mutable status: uint32 = 0
    let err = syscall::net_get_join_information(nil, &domain, &status)
    if err != nil {
        return (false, err)
    }
    syscall::net_api_buffer_free(domain as unsafe::Pointer as &byte)
    return (status == syscall::NET_SETUP_DOMAIN_NAME, nil)
}

function lookup_full_name_domain(domain_and_user: string) -> (string, Error) {
    return syscall::translate_account_name(domain_and_user, syscall::NAME_SAM_COMPATIBLE, syscall::NAME_DISPLAY, 50)
}

function lookup_full_name_server(servername: string, username: string) -> (string, Error) {
    let (s, mutable e) = syscall::utf16_ptr_from_string(servername)
    if e != nil {
        return ("", e)
    }
    let mutable u: &uint16 = nil
    (u, e) = syscall::utf16_ptr_from_string(username)
    if e != nil {
        return ("", e)
    }
    let mutable p: &byte = nil
    e = syscall::net_user_get_info(s, u, 10, &p)
    if e != nil {
        return ("", e)
    }
    defer syscall::net_api_buffer_free(p)
    let i = p as unsafe::Pointer as &syscall::UserInfo10
    return (windows::utf16_ptr_to_string(i.full_name), nil)
}

function lookup_full_name(domain: string, username: string, domain_and_user: string) -> (string, Error) {
    let (joined, mutable err) = is_domain_joined()
    if err == nil and joined {
        let (name, err) = lookup_full_name_domain(domain_and_user)
        if err == nil {
            return (name, nil)
        }
    }
    let mutable name: string = ""
    (name, err) = lookup_full_name_server(domain, username)
    if err == nil {
        return (name, nil)
    }
    return (username, nil)
}

// get_profiles_directory retrieves the path to the root directory
// where user profiles are stored.
function get_profiles_directory() -> (string, Error) {
    let mutable n = 100 as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        let e = windows::get_profiles_directory(&b[0], &n)
        if e == nil {
            return (syscall::utf16_to_string(b), nil)
        }
        if e != syscall::ERROR_INSUFFICIENT_BUFFER {
            return ("", e)
        }
        if n <= b.length() as uint32 {
            return ("", e)
        }
    }
}

function is_service_account(sid: &syscall::SID) -> boolean {
    if not windows::is_valid_sid(sid) {
        return false
    }
    if windows::get_sid_sub_authority_count(sid) != windows::SID_REVISION or windows::get_sid_identifier_authority(sid) != windows::security_nt_authority {
        return false
    }
    when windows::get_sid_sub_authority(sid, 0) is {
        windows::SECURITY_LOCAL_SYSTEM_RID | windows::SECURITY_LOCAL_SERVICE_RID | windows::SECURITY_NETWORK_SERVICE_RID => {
            return true
        }
    }
    return false
}

function is_valid_user_account_type(sid: &syscall::SID, sid_type: uint32) -> boolean {
    when sid_type is {
        syscall::SID_TYPE_USER => {
            return true
        }
        syscall::SID_TYPE_WELL_KNOWN_GROUP => {
            return is_service_account(sid)
        }
    }
    return false
}

function is_valid_group_account_type(sid_type: uint32) -> boolean {
    when sid_type is {
        syscall::SID_TYPE_GROUP => {
            return true
        }
        syscall::SID_TYPE_WELL_KNOWN_GROUP => {
            return true
        }
        syscall::SID_TYPE_ALIAS => {
            return true
        }
    }
    return false
}

// lookup_username_and_domain obtains the username and domain for usid.
function lookup_username_and_domain(mutable usid: &syscall::SID) -> (string, string, uint32, Error) {
    let mutable username: string = ""
    let mutable domain: string = ""
    let mutable sid_type: uint32 = 0
    let mutable e: Error = nil
    (username, domain, sid_type, e) = usid.lookup_account("")
    if e != nil {
        return ("", "", 0, e)
    }
    if not is_valid_user_account_type(usid, sid_type) {
        return ("", "", 0, fmt::errorf("user: should be user account type, not %d", sid_type))
    }
    return (username, domain, sid_type, nil)
}

// find_home_dir_in_registry finds the user home path based on the uid.
function find_home_dir_in_registry(uid: string) -> (string, Error) {
    let mutable dir: string = ""
    let mutable e: Error = nil
    let mutable k: registry::Key = 0
    (k, e) = registry::open_key(registry::LOCAL_MACHINE, "SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\\ProfileList\\" + uid, registry::QUERY_VALUE)
    if e != nil {
        return ("", e)
    }
    defer k.close()
    (dir, _, e) = k.get_string_value("ProfileImagePath")
    if e != nil {
        return ("", e)
    }
    return (dir, nil)
}

// lookup_group_name accepts the name of a group and retrieves the group SID.
function lookup_group_name(groupname: string) -> (string, Error) {
    let (mutable sid, _, t, e) = syscall::lookup_sid("", groupname)
    if e != nil {
        return ("", e)
    }
    if not is_valid_group_account_type(t) {
        return ("", fmt::errorf("lookupGroupName: should be group account type, not %d", t))
    }
    return sid.string()
}

// list_groups_for_username_and_domain accepts username and domain and retrieves
// a SID list of the local groups where this user is a member.
function list_groups_for_username_and_domain(username: string, domain: string) -> ([string], Error) {
    let mutable query: string = ""
    let (joined, mutable err) = is_domain_joined()
    if err == nil and joined and domain.length() != 0 {
        query = domain + "\\" + username
    } else {
        query = username
    }
    let mutable q: &uint16 = nil
    (q, err) = syscall::utf16_ptr_from_string(query)
    if err != nil {
        return (nil, err)
    }
    let mutable p0: &byte = nil
    let mutable entries_read: uint32 = 0
    let mutable total_entries: uint32 = 0
    err = windows::net_user_get_local_groups(nil, q, 0, windows::LG_INCLUDE_INDIRECT, &p0, windows::MAX_PREFERRED_LENGTH, &entries_read, &total_entries)
    if err != nil {
        return (nil, err)
    }
    defer syscall::net_api_buffer_free(p0)
    if entries_read == 0 {
        return (nil, nil)
    }
    let entries = (p0 as unsafe::Pointer as &[windows::LocalGroupUserInfo0; 1024])[..<entries_read].clip()
    let mutable sids: [string] = nil
    for entry in entries {
        if entry.name == nil {
            continue
        }
        let (sid, err) = lookup_group_name(windows::utf16_ptr_to_string(entry.name))
        if err != nil {
            return (nil, err)
        }
        sids = sids.appending(sid)
    }
    return (sids, nil)
}

function new_user(uid: string, gid: string, dir: string, username: string, domain: string) -> (&User, Error) {
    let domain_and_user = domain + "\\" + username
    let (name, e) = lookup_full_name(domain, username, domain_and_user)
    if e != nil {
        return (nil, e)
    }
    let u = &User { uid: uid, gid: gid, username: domain_and_user, name: name, home_dir: dir }
    return (u, nil)
}

// unused variables (in this implementation)
// modified during test to exercise code paths in the cgo implementation.
let user_buffer = 0

let group_buffer = 0

function current_inner() -> (&User, Error) {
    let mutable usr: &User = nil
    let err = run_as_process_owner(function() -> Error {
        let (t, mutable e) = syscall::open_current_process_token()
        if e != nil {
            return e
        }
        defer t.close()
        let mutable u: &syscall::Tokenuser = nil
        (u, e) = t.get_token_user()
        if e != nil {
            return e
        }
        let mutable pg: &syscall::Tokenprimarygroup = nil
        (pg, e) = t.get_token_primary_group()
        if e != nil {
            return e
        }
        let mutable uid: string = ""
        (uid, e) = u.user.sid.string()
        if e != nil {
            return e
        }
        let mutable gid: string = ""
        (gid, e) = pg.primary_group.string()
        if e != nil {
            return e
        }
        let mutable dir: string = ""
        (dir, e) = t.get_user_profile_directory()
        if e != nil {
            return e
        }
        let mutable username: string = ""
        (username, e) = windows::get_user_name(syscall::NAME_SAM_COMPATIBLE)
        if e != nil {
            return e
        }
        let mutable display_name: string = ""
        (display_name, e) = windows::get_user_name(syscall::NAME_DISPLAY)
        if e != nil {
            display_name = username
        }
        usr = &User { uid: uid, gid: gid, username: username, name: display_name, home_dir: dir }
        return nil
    })
    return (usr, err)
}

// run_as_process_owner runs f in the context of the current process owner,
// that is, removing any impersonation that may be in effect before calling f,
// and restoring the impersonation afterwards.
function run_as_process_owner(f: () -> Error) -> Error {
    let mutable impersonation_rollback_err: Error = nil
    runtime::lock_os_thread()
    defer function() {
        if impersonation_rollback_err != nil {
            println("os/user: failed to revert to previous token:", impersonation_rollback_err.error())
            runtime::goexit()
        } else {
            runtime::unlock_os_thread()
        }
    }()
    let (prev_token, is_process_token, mutable err) = get_current_token()
    if err != nil {
        return fmt::errorf("os/user: failed to get current token: %w", err)
    }
    defer prev_token.close()
    if not is_process_token {
        {
            err = windows::revert_to_self()
            if err != nil {
                return fmt::errorf("os/user: failed to revert to self: %w", err)
            }
        }
        defer function() {
            impersonation_rollback_err = windows::impersonate_logged_on_user(prev_token)
        }()
    }
    return f()
}

// get_current_token returns the current thread token, or
// the process token if the thread doesn't have a token.
function get_current_token() -> (syscall::Token, boolean, Error) {
    let mutable t: syscall::Token = 0
    let mutable is_process_token: boolean = false
    let mutable err: Error = nil
    let (thread, _) = windows::get_current_thread()
    err = windows::open_thread_token(thread, syscall::TOKEN_QUERY | syscall::TOKEN_DUPLICATE | syscall::TOKEN_IMPERSONATE, true, &t)
    if errors::is(err, windows::ERROR_NO_TOKEN) {
        is_process_token = true
        (t, err) = syscall::open_current_process_token()
    }
    return (t, is_process_token, err)
}

// lookup_user_primary_group obtains the primary group SID for a user using this method:
// https://support.microsoft.com/en-us/help/297951/how-to-use-the-primarygroupid-attribute-to-find-the-primary-group-for
// The method follows this formula: domainRID + "-" + primaryGroupRID
function lookup_user_primary_group(username: string, domain: string) -> (string, Error) {
    let (mutable sid, _, t, mutable e) = syscall::lookup_sid("", domain)
    if e != nil {
        return ("", e)
    }
    if t != syscall::SID_TYPE_DOMAIN {
        return ("", fmt::errorf("lookupUserPrimaryGroup: should be domain account type, not %d", t))
    }
    let mutable domain_rid: string = ""
    (domain_rid, e) = sid.string()
    if e != nil {
        return ("", e)
    }
    let (joined, err) = is_domain_joined()
    if err == nil and joined {
        return (domain_rid + "-513", nil)
    }
    let mutable u: &uint16 = nil
    (u, e) = syscall::utf16_ptr_from_string(username)
    if e != nil {
        return ("", e)
    }
    let mutable d: &uint16 = nil
    (d, e) = syscall::utf16_ptr_from_string(domain)
    if e != nil {
        return ("", e)
    }
    let mutable p: &byte = nil
    e = syscall::net_user_get_info(d, u, 4, &p)
    if e != nil {
        return ("", e)
    }
    defer syscall::net_api_buffer_free(p)
    let i = p as unsafe::Pointer as &windows::UserInfo4
    return (fmt::sprintf("%s-%d", domain_rid, i.primary_group_id), nil)
}

function new_user_from_sid(mutable usid: &syscall::SID) -> (&User, Error) {
    let (username, domain, sid_type, mutable e) = lookup_username_and_domain(usid)
    if e != nil {
        return (nil, e)
    }
    let mutable uid: string = ""
    (uid, e) = usid.string()
    if e != nil {
        return (nil, e)
    }
    let mutable gid: string = ""
    if sid_type == syscall::SID_TYPE_WELL_KNOWN_GROUP {
        gid = uid
    } else {
        (gid, e) = lookup_user_primary_group(username, domain)
        if e != nil {
            return (nil, e)
        }
    }
    let mutable dir: string = ""
    (dir, e) = find_home_dir_in_registry(uid)
    if e != nil {
        (dir, e) = get_profiles_directory()
        if e != nil {
            return (nil, e)
        }
        dir += "\\" + username
    }
    return new_user(uid, gid, dir, username, domain)
}

function lookup_user(username: string) -> (&User, Error) {
    let (sid, _, t, e) = syscall::lookup_sid("", username)
    if e != nil {
        return (nil, e)
    }
    if not is_valid_user_account_type(sid, t) {
        return (nil, fmt::errorf("user: should be user account type, not %d", t))
    }
    return new_user_from_sid(sid)
}

function lookup_user_id(uid: string) -> (&User, Error) {
    let (sid, e) = syscall::string_to_sid(uid)
    if e != nil {
        return (nil, e)
    }
    return new_user_from_sid(sid)
}

function lookup_group_inner(groupname: string) -> (&Group, Error) {
    let (sid, err) = lookup_group_name(groupname)
    if err != nil {
        return (nil, err)
    }
    return (&Group { name: groupname, gid: sid }, nil)
}

function lookup_group_id_inner(gid: string) -> (&Group, Error) {
    let (mutable sid, mutable err) = syscall::string_to_sid(gid)
    if err != nil {
        return (nil, err)
    }
    let mutable groupname: string = ""
    let mutable t: uint32 = 0
    (groupname, _, t, err) = sid.lookup_account("")
    if err != nil {
        return (nil, err)
    }
    if not is_valid_group_account_type(t) {
        return (nil, fmt::errorf("lookupGroupId: should be group account type, not %d", t))
    }
    return (&Group { name: groupname, gid: gid }, nil)
}

function list_groups(user: &User) -> ([string], Error) {
    let mutable sids: [string] = nil
    {
        let (u, err) = current()
        if err == nil and u.uid == user.uid {
            let err = run_as_process_owner(function() -> Error {
                let (t, mutable err) = syscall::open_current_process_token()
                if err != nil {
                    return err
                }
                defer t.close()
                let mutable groups: &windows::TOKEN_GROUPS = nil
                (groups, err) = windows::get_token_groups(t)
                if err != nil {
                    return err
                }
                for g in groups.all_groups() {
                    let (sid, err) = g.sid.string()
                    if err != nil {
                        return err
                    }
                    sids = sids.appending(sid)
                }
                return nil
            })
            if err != nil {
                return (nil, err)
            }
        } else {
            let (sid, mutable err) = syscall::string_to_sid(user.uid)
            if err != nil {
                return (nil, err)
            }
            let mutable username: string = ""
            let mutable domain: string = ""
            (username, domain, _, err) = lookup_username_and_domain(sid)
            if err != nil {
                return (nil, err)
            }
            (sids, err) = list_groups_for_username_and_domain(username, domain)
            if err != nil {
                return (nil, err)
            }
        }
    }
    for sid in sids {
        if sid == user.gid {
            return (sids, nil)
        }
    }
    return (sids.appending(user.gid), nil)
}
