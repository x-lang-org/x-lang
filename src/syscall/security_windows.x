// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/security_windows.go
module syscall

import unsafe

export const STANDARD_RIGHTS_REQUIRED = 0xf0000

export const STANDARD_RIGHTS_READ = 0x20000

export const STANDARD_RIGHTS_WRITE = 0x20000

export const STANDARD_RIGHTS_EXECUTE = 0x20000

export const STANDARD_RIGHTS_ALL = 0x1F0000

export const NAME_UNKNOWN = 0

export const NAME_FULLY_QUALIFIED_DN = 1

export const NAME_SAM_COMPATIBLE = 2

export const NAME_DISPLAY = 3

export const NAME_UNIQUE_ID = 6

export const NAME_CANONICAL = 7

export const NAME_USER_PRINCIPAL = 8

export const NAME_CANONICAL_EX = 9

export const NAME_SERVICE_PRINCIPAL = 10

export const NAME_DNS_DOMAIN = 12

//go:linkname translate_account_name syscall.TranslateAccountName
// translate_account_name converts a directory service
// object name from one format to another.
export function translate_account_name(username: string, from: uint32, to: uint32, init_size: integer) -> (string, Error) {
    let (u, mutable e) = utf16_ptr_from_string(username)
    if e != nil {
        return ("", e)
    }
    let mutable n = 50 as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        e = translate_name(u, from, to, &b[0], &n)
        if e == nil {
            return (utf16_to_string(b[..<n]), nil)
        }
        if e != ERROR_INSUFFICIENT_BUFFER {
            return ("", e)
        }
        if n <= b.length() as uint32 {
            return ("", e)
        }
    }
}

// do not reorder
export const NET_SETUP_UNKNOWN_STATUS = 0

export const NET_SETUP_UNJOINED = 1

export const NET_SETUP_WORKGROUP_NAME = 2

export const NET_SETUP_DOMAIN_NAME = 3

export struct UserInfo10 {
    export name: &uint16,
    export comment: &uint16,
    export usr_comment: &uint16,
    export full_name: &uint16,
}

// do not reorder
export const SID_TYPE_USER = 1

export const SID_TYPE_GROUP = 2

export const SID_TYPE_DOMAIN = 3

export const SID_TYPE_ALIAS = 4

export const SID_TYPE_WELL_KNOWN_GROUP = 5

export const SID_TYPE_DELETED_ACCOUNT = 6

export const SID_TYPE_INVALID = 7

export const SID_TYPE_UNKNOWN = 8

export const SID_TYPE_COMPUTER = 9

export const SID_TYPE_LABEL = 10

// The security identifier (SID) structure is a variable-length
// structure used to uniquely identify users or groups.
export struct SID {}

//go:linkname string_to_sid syscall.StringToSid
// string_to_sid converts a string-format security identifier
// sid into a valid, functional sid.
export function string_to_sid(s: string) -> (&SID, Error) {
    let mutable sid: &SID = nil
    let (p, mutable e) = utf16_ptr_from_string(s)
    if e != nil {
        return (nil, e)
    }
    e = convert_string_sid_to_sid(p, &sid)
    if e != nil {
        return (nil, e)
    }
    defer local_free(sid as unsafe::Pointer as Handle)
    return sid.copy()
}

//go:linkname lookup_sid syscall.LookupSID
// lookup_sid retrieves a security identifier sid for the account
// and the name of the domain on which the account was found.
// System specify target computer to search.
export function lookup_sid(system: string, account: string) -> (&SID, string, uint32, Error) {
    let mutable sid: &SID = nil
    let mutable acc_type: uint32 = 0
    if account.length() == 0 {
        return (nil, "", 0, EINVAL)
    }
    let (acc, mutable e) = utf16_ptr_from_string(account)
    if e != nil {
        return (nil, "", 0, e)
    }
    let mutable sys: &uint16 = nil
    if system.length() > 0 {
        (sys, e) = utf16_ptr_from_string(system)
        if e != nil {
            return (nil, "", 0, e)
        }
    }
    let mutable n = 50 as uint32
    let mutable dn = 50 as uint32
    loop {
        let mutable b = ([byte])::with_length(n)
        let mutable db = ([uint16])::with_length(dn)
        sid = (&b[0]) as unsafe::Pointer as &SID
        e = lookup_account_name(sys, acc, sid, &n, &db[0], &dn, &acc_type)
        if e == nil {
            return (sid, utf16_to_string(db), acc_type, nil)
        }
        if e != ERROR_INSUFFICIENT_BUFFER {
            return (nil, "", 0, e)
        }
        if n <= b.length() as uint32 {
            return (nil, "", 0, e)
        }
    }
}

// SID.string converts sid to a string format
// suitable for display, storage, or transmission.
export function (sid: &SID).string() -> (string, Error) {
    let mutable s: &uint16 = nil
    let e = convert_sid_to_string_sid(sid, &s)
    if e != nil {
        return ("", e)
    }
    defer local_free(s as unsafe::Pointer as Handle)
    return (utf16_ptr_to_string(s), nil)
}

// SID.len returns the length, in bytes, of a valid security identifier sid.
export function (sid: &SID).len() -> integer {
    return get_length_sid(sid) as integer
}

// SID.copy creates a duplicate of security identifier sid.
export function (mutable sid: &SID).copy() -> (&SID, Error) {
    let mutable b = ([byte])::with_length(sid.len())
    let sid2 = (&b[0]) as unsafe::Pointer as &SID
    let e = copy_sid(b.length() as uint32, sid2, sid)
    if e != nil {
        return (nil, e)
    }
    return (sid2, nil)
}

// SID.lookup_account retrieves the name of the account for this sid
// and the name of the first domain on which this sid is found.
// System specify target computer to search for.
export function (sid: &SID).lookup_account(system: string) -> (string, string, uint32, Error) {
    let mutable acc_type: uint32 = 0
    let mutable err: Error = nil
    let mutable sys: &uint16 = nil
    if system.length() > 0 {
        (sys, err) = utf16_ptr_from_string(system)
        if err != nil {
            return ("", "", 0, err)
        }
    }
    let mutable n = 50 as uint32
    let mutable dn = 50 as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        let mutable db = ([uint16])::with_length(dn)
        let e = lookup_account_sid(sys, sid, &b[0], &n, &db[0], &dn, &acc_type)
        if e == nil {
            return (utf16_to_string(b), utf16_to_string(db), acc_type, nil)
        }
        if e != ERROR_INSUFFICIENT_BUFFER {
            return ("", "", 0, e)
        }
        if n <= b.length() as uint32 {
            return ("", "", 0, e)
        }
    }
}

// do not reorder
export const TOKEN_ASSIGN_PRIMARY = 1

export const TOKEN_DUPLICATE = 2

export const TOKEN_IMPERSONATE = 4

export const TOKEN_QUERY = 8

export const TOKEN_QUERY_SOURCE = 16

export const TOKEN_ADJUST_PRIVILEGES = 32

export const TOKEN_ADJUST_GROUPS = 64

export const TOKEN_ADJUST_DEFAULT = 128

export const TOKEN_ADJUST_SESSIONID = 256

export const TOKEN_ALL_ACCESS = STANDARD_RIGHTS_REQUIRED | TOKEN_ASSIGN_PRIMARY | TOKEN_DUPLICATE | TOKEN_IMPERSONATE | TOKEN_QUERY | TOKEN_QUERY_SOURCE | TOKEN_ADJUST_PRIVILEGES | TOKEN_ADJUST_GROUPS | TOKEN_ADJUST_DEFAULT | TOKEN_ADJUST_SESSIONID

export const TOKEN_READ = STANDARD_RIGHTS_READ | TOKEN_QUERY

export const TOKEN_WRITE = STANDARD_RIGHTS_WRITE | TOKEN_ADJUST_PRIVILEGES | TOKEN_ADJUST_GROUPS | TOKEN_ADJUST_DEFAULT

export const TOKEN_EXECUTE = STANDARD_RIGHTS_EXECUTE

// do not reorder
export const TOKEN_USER = 1

export const TOKEN_GROUPS = 2

export const TOKEN_PRIVILEGES = 3

export const TOKEN_OWNER = 4

export const TOKEN_PRIMARY_GROUP = 5

export const TOKEN_DEFAULT_DACL = 6

export const TOKEN_SOURCE = 7

export const TOKEN_TYPE = 8

export const TOKEN_IMPERSONATION_LEVEL = 9

export const TOKEN_STATISTICS = 10

export const TOKEN_RESTRICTED_SIDS = 11

export const TOKEN_SESSION_ID = 12

export const TOKEN_GROUPS_AND_PRIVILEGES = 13

export const TOKEN_SESSION_REFERENCE = 14

export const TOKEN_SAND_BOX_INERT = 15

export const TOKEN_AUDIT_POLICY = 16

export const TOKEN_ORIGIN = 17

export const TOKEN_ELEVATION_TYPE = 18

export const TOKEN_LINKED_TOKEN = 19

export const TOKEN_ELEVATION = 20

export const TOKEN_HAS_RESTRICTIONS = 21

export const TOKEN_ACCESS_INFORMATION = 22

export const TOKEN_VIRTUALIZATION_ALLOWED = 23

export const TOKEN_VIRTUALIZATION_ENABLED = 24

export const TOKEN_INTEGRITY_LEVEL = 25

export const TOKEN_UI_ACCESS = 26

export const TOKEN_MANDATORY_POLICY = 27

export const TOKEN_LOGON_SID = 28

export const MAX_TOKEN_INFO_CLASS = 29

export struct SIDAndAttributes {
    export sid: &SID,
    export attributes: uint32,
}

export struct Tokenuser {
    export user: SIDAndAttributes,
}

export struct Tokenprimarygroup {
    export primary_group: &SID,
}

// An access token contains the security information for a logon session.
// The system creates an access token when a user logs on, and every
// process executed on behalf of the user has a copy of the token.
// The token identifies the user, the user's groups, and the user's
// privileges. The system uses the token to control access to securable
// objects and to control the ability of the user to perform various
// system-related operations on the local computer.
export type Token = Handle

//go:linkname open_current_process_token syscall.OpenCurrentProcessToken
// open_current_process_token opens the access token
// associated with current process.
export function open_current_process_token() -> (Token, Error) {
    let (p, mutable e) = get_current_process()
    if e != nil {
        return (0, e)
    }
    let mutable t: Token = 0
    e = open_process_token(p, TOKEN_QUERY, &t)
    if e != nil {
        return (0, e)
    }
    return (t, nil)
}

// Token.close releases access to access token.
export function (t: Token).close() -> Error {
    return close_handle(t as Handle)
}

// Token.get_info retrieves a specified type of information about an access token.
function (t: Token).get_info(class_val: uint32, init_size: integer) -> (unsafe::Pointer, Error) {
    let mutable n = init_size as uint32
    loop {
        let mutable b = ([byte])::with_length(n)
        let e = get_token_information(t, class_val, &b[0], b.length() as uint32, &n)
        if e == nil {
            return ((&b[0]) as unsafe::Pointer, nil)
        }
        if e != ERROR_INSUFFICIENT_BUFFER {
            return (nil, e)
        }
        if n <= b.length() as uint32 {
            return (nil, e)
        }
    }
}

// Token.get_token_user retrieves access token t user account information.
export function (t: Token).get_token_user() -> (&Tokenuser, Error) {
    let (i, e) = t.get_info(TOKEN_USER, 50)
    if e != nil {
        return (nil, e)
    }
    return (i as &Tokenuser, nil)
}

// Token.get_token_primary_group retrieves access token t primary group information.
// A pointer to a SID structure representing a group that will become
// the primary group of any objects created by a process using this access token.
export function (t: Token).get_token_primary_group() -> (&Tokenprimarygroup, Error) {
    let (i, e) = t.get_info(TOKEN_PRIMARY_GROUP, 50)
    if e != nil {
        return (nil, e)
    }
    return (i as &Tokenprimarygroup, nil)
}

// Token.get_user_profile_directory retrieves path to the
// root directory of the access token t user's profile.
export function (t: Token).get_user_profile_directory() -> (string, Error) {
    let mutable n = 100 as uint32
    loop {
        let mutable b = ([uint16])::with_length(n)
        let e = get_user_profile_directory(t, &b[0], &n)
        if e == nil {
            return (utf16_to_string(b), nil)
        }
        if e != ERROR_INSUFFICIENT_BUFFER {
            return ("", e)
        }
        if n <= b.length() as uint32 {
            return ("", e)
        }
    }
}
