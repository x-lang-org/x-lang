// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/security_windows.go
module windows

import runtime
import syscall
import unsafe

export const SECURITY_ANONYMOUS = 0

export const SECURITY_IDENTIFICATION = 1

export const SECURITY_IMPERSONATION = 2

export const SECURITY_DELEGATION = 3

export const TOKEN_ADJUST_PRIVILEGES = 0x0020

export const SE_PRIVILEGE_ENABLED = 0x00000002

export struct LUID {
    export low_part: uint32,
    export high_part: int32,
}

export struct LUID_AND_ATTRIBUTES {
    export luid: LUID,
    export attributes: uint32,
}

export struct TOKEN_PRIVILEGES {
    export privilege_count: uint32,
    export privileges: [LUID_AND_ATTRIBUTES; 1],
}

//go:linkname adjust_token_privileges internal/syscall/windows.AdjustTokenPrivileges
export function adjust_token_privileges(token: syscall::Token, disable_all_privileges: boolean, newstate: &TOKEN_PRIVILEGES, buflen: uint32, prevstate: &TOKEN_PRIVILEGES, returnlen: &uint32) -> Error {
    let (ret, err) = adjust_token_privileges_inner(token, disable_all_privileges, newstate, buflen, prevstate, returnlen)
    if ret == 0 {
        return err
    }
    if err == syscall::EINVAL {
        return nil
    }
    return err
}

export struct SID_AND_ATTRIBUTES {
    export sid: &syscall::SID,
    export attributes: uint32,
}

export struct TOKEN_MANDATORY_LABEL {
    export label: SID_AND_ATTRIBUTES,
}

export function (tml: &TOKEN_MANDATORY_LABEL).size() -> uint32 {
    return (unsafe::sizeof(TOKEN_MANDATORY_LABEL {}) as uint32) + syscall::get_length_sid(tml.label.sid)
}

export const SE_GROUP_INTEGRITY = 0x00000020

export type TokenType = uint32

export const TOKEN_PRIMARY: TokenType = 1

export const TOKEN_IMPERSONATION: TokenType = 2

export const LG_INCLUDE_INDIRECT = 0x1

export const MAX_PREFERRED_LENGTH = 0xFFFFFFFF

export struct LocalGroupUserInfo0 {
    export name: &uint16,
}

export const NERR_USER_NOT_FOUND: syscall::Errno = 2221

export const NERR_USER_EXISTS: syscall::Errno = 2224

export const USER_PRIV_USER = 1

export struct UserInfo1 {
    export name: &uint16,
    export password: &uint16,
    export password_age: uint32,
    export priv: uint32,
    export home_dir: &uint16,
    export comment: &uint16,
    export flags: uint32,
    export script_path: &uint16,
}

export struct UserInfo4 {
    export name: &uint16,
    export password: &uint16,
    export password_age: uint32,
    export priv: uint32,
    export home_dir: &uint16,
    export comment: &uint16,
    export flags: uint32,
    export script_path: &uint16,
    export auth_flags: uint32,
    export full_name: &uint16,
    export usr_comment: &uint16,
    export parms: &uint16,
    export workstations: &uint16,
    export last_logon: uint32,
    export last_logoff: uint32,
    export acct_expires: uint32,
    export max_storage: uint32,
    export units_per_week: uint32,
    export logon_hours: &byte,
    export bad_pw_count: uint32,
    export num_logons: uint32,
    export logon_server: &uint16,
    export country_code: uint32,
    export code_page: uint32,
    export user_sid: &syscall::SID,
    export primary_group_id: uint32,
    export profile: &uint16,
    export home_dir_drive: &uint16,
    export password_expired: uint32,
}

// get_system_directory retrieves the path to current location of the system
// directory, which is typically, though not always, `C:\Windows\System32`.
//go:linkname get_system_directory internal/syscall/windows.GetSystemDirectory
export extern function get_system_directory() -> string

//go:linkname get_user_name internal/syscall/windows.GetUserName
// get_user_name retrieves the user name of the current thread
// in the specified format.
export function get_user_name(format: uint32) -> (string, Error) {
    let mutable n = 50 as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        let e = syscall::get_user_name_ex(format, &b[0], &n)
        if e == nil {
            return (syscall::utf16_to_string(b[..<n]), nil)
        }
        if e != syscall::ERROR_MORE_DATA {
            return ("", e)
        }
        if n <= b.length() as uint32 {
            return ("", e)
        }
    }
}

//go:linkname get_token_info internal/syscall/windows.getTokenInfo
// get_token_info retrieves a specified type of information about an access token.
function get_token_info(t: syscall::Token, class_val: uint32, init_size: integer) -> (unsafe::Pointer, Error) {
    let mutable n = init_size as uint32
    loop {
        let mutable b = ([byte])::with_length(n)
        let e = syscall::get_token_information(t, class_val, &b[0], b.length() as uint32, &n)
        if e == nil {
            return ((&b[0]) as unsafe::Pointer, nil)
        }
        if e != syscall::ERROR_INSUFFICIENT_BUFFER {
            return (nil, e)
        }
        if n <= b.length() as uint32 {
            return (nil, e)
        }
    }
}

export struct TOKEN_GROUPS {
    export group_count: uint32,
    export groups: [SID_AND_ATTRIBUTES; 1],
}

export function (mutable g: &TOKEN_GROUPS).all_groups() -> [SID_AND_ATTRIBUTES] {
    return ((&g.groups[0]) as unsafe::Pointer as &[SID_AND_ATTRIBUTES; (1 << 28) - 1])[..<g.group_count].clip()
}

//go:linkname get_token_groups internal/syscall/windows.GetTokenGroups
export function get_token_groups(t: syscall::Token) -> (&TOKEN_GROUPS, Error) {
    let (i, e) = get_token_info(t, syscall::TOKEN_GROUPS, 50)
    if e != nil {
        return (nil, e)
    }
    return (i as &TOKEN_GROUPS, nil)
}

// https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-sid_identifier_authority
export struct SID_IDENTIFIER_AUTHORITY {
    export value: [byte; 6],
}

export const SID_REVISION = 1

// https://learn.microsoft.com/en-us/windows/win32/services/localsystem-account
export const SECURITY_LOCAL_SYSTEM_RID = 18

// https://learn.microsoft.com/en-us/windows/win32/services/localservice-account
export const SECURITY_LOCAL_SERVICE_RID = 19

// https://learn.microsoft.com/en-us/windows/win32/services/networkservice-account
export const SECURITY_NETWORK_SERVICE_RID = 20

//go:linkname security_nt_authority internal/syscall/windows.SECURITY_NT_AUTHORITY
export let security_nt_authority = SID_IDENTIFIER_AUTHORITY { value: ([byte; 6]) { 0, 0, 0, 0, 0, 5 } }

//go:linkname get_sid_identifier_authority internal/syscall/windows.GetSidIdentifierAuthority
//go:nocheckptr
export function get_sid_identifier_authority(sid: &syscall::SID) -> SID_IDENTIFIER_AUTHORITY {
    defer runtime::keep_alive(sid)
    return *(get_sid_identifier_authority_inner(sid) as unsafe::Pointer as &SID_IDENTIFIER_AUTHORITY)
}

//go:linkname get_sid_sub_authority internal/syscall/windows.GetSidSubAuthority
//go:nocheckptr
export function get_sid_sub_authority(sid: &syscall::SID, sub_authority_idx: uint32) -> uint32 {
    defer runtime::keep_alive(sid)
    return *(get_sid_sub_authority_inner(sid, sub_authority_idx) as unsafe::Pointer as &uint32)
}

//go:linkname get_sid_sub_authority_count internal/syscall/windows.GetSidSubAuthorityCount
//go:nocheckptr
export function get_sid_sub_authority_count(sid: &syscall::SID) -> uint8 {
    defer runtime::keep_alive(sid)
    return *(get_sid_sub_authority_count_inner(sid) as unsafe::Pointer as &uint8)
}
