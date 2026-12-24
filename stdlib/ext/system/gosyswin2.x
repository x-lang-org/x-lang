// X standard library compatibility layer: Go syscall Windows security, registry,
// certificate, crypto, NetAPI and DNS helpers (module gosyswin2)
//
// Genuine Win32 calls through gowinffi: process tokens, SID conversion and
// account lookup, user profile directory, registry enumeration/query, system
// certificate stores, CryptoAPI context acquisition, NetAPI join/user info and
// DNS name helpers.

module gosyswin2

import bytes
import errors
import format
import gowinffi
import strings
import syscall
import utf8

record SID {
    raw: Bytes,

    function len(self) -> integer {
        return gosyswin2_sid_len(self)
    }

    function copy(self) -> Result<SID, Error> {
        return gosyswin2_copy_sid_value(self)
    }

    function string(self) -> Result<string, Error> {
        return gosyswin2_convert_sid_to_string_sid(self)
    }

    function lookup_account(self, system: string) -> Result<GowinAccountName, Error> {
        return gosyswin2_sid_lookup_account(self, system)
    }
}

record GowinSIDAndAttributes {
    sid: SID,
    attributes: integer,
}

record GowinTokenUser {
    user: GowinSIDAndAttributes,
}

record GowinTokenPrimaryGroup {
    primary_group: SID,
}

record GowinAccountName {
    account: string,
    domain: string,
    account_type: integer,
}

record GowinSIDLookup {
    sid: SID,
    domain: string,
    account_type: integer,
}

record GowinRegValue {
    value_type: integer,
    data: Bytes,
}

record GowinRegKeyEnum {
    name: string,
    class_name: string,
    last_write_time: Filetime,
}

record GowinRegKeyInfo {
    subkeys: integer,
    max_subkey_len: integer,
    max_class_len: integer,
    values: integer,
    max_value_name_len: integer,
    max_value_len: integer,
    security_len: integer,
    last_write_time: Filetime,
}

record GowinNetJoinInfo {
    name: string,
    buffer_type: integer,
}

record GowinUserInfo10 {
    name: string,
    comment: string,
    user_comment: string,
    full_name: string,
}

// ---- SID helpers -----------------------------------------------------------

function gosyswin2_sid_native_buffer(sid: SID) -> integer {
    let size = bytes.length(sid.raw)
    let mutable alloc_size = 1
    if size > 0 then { alloc_size = size }
    let buffer = _runtime_mem_alloc(alloc_size)
    if size > 0 then { _runtime_mem_write(buffer, sid.raw) }
    return buffer
}

function gosyswin2_sid_fallback_length(pointer: integer) -> integer {
    let sub_authority_count = gowinffi.read_byte(pointer, 1) & 255
    let length = 8 + sub_authority_count * 4
    if length > 1024 then { return 1024 }
    return length
}

function gosyswin2_sid_from_native(pointer: integer) -> SID {
    if pointer == 0 then { return SID(raw: bytes.new()) }
    let found = gowinffi.api("advapi32.dll", "GetLengthSid")
    let mutable length = 0
    when found is {
        Result.ok(value: proc) => {
            let result = gowinffi.call_raw(proc, [pointer])
            length = result.r1 & 4294967295
        }
        Result.error(problem: _) => { length = 0 }
    }
    if length <= 0 or length > 1024 then {
        length = gosyswin2_sid_fallback_length(pointer)
    }
    return SID(raw: gowinffi.read_bytes(pointer, length))
}

function gosyswin2_get_length_sid(sid: SID) -> integer {
    let found = gowinffi.api("advapi32.dll", "GetLengthSid")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: _) => { return 0 }
    }
    let native = gosyswin2_sid_native_buffer(sid)
    let result = gowinffi.call_raw(address, [native])
    _runtime_mem_free(native)
    return result.r1 & 4294967295
}

function gosyswin2_sid_len(sid: SID) -> integer {
    let length = gosyswin2_get_length_sid(sid)
    if length > 0 then { return length }
    return bytes.length(sid.raw)
}

function gosyswin2_copy_sid_value(sid: SID) -> Result<SID, Error> {
    let found = gowinffi.api("advapi32.dll", "CopySid")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let source = gosyswin2_sid_native_buffer(sid)
    let source_len = gosyswin2_get_length_sid(sid)
    let mutable dest_len = source_len
    if dest_len <= 0 then { dest_len = bytes.length(sid.raw) }
    if dest_len <= 0 then {
        _runtime_mem_free(source)
        return Result.error(problem: gowinffi.win_error_code(1337))
    }
    let dest = _runtime_mem_alloc(dest_len + 8)
    let result = gowinffi.call_raw(address, [dest_len, dest, source])
    _runtime_mem_free(source)
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(dest)
        if code == 0 then { code = 1337 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let copied = gowinffi.read_bytes(dest, dest_len)
    _runtime_mem_free(dest)
    return Result.ok(value: SID(raw: copied))
}

function gosyswin2_copy_sid(dest_sid_len: integer, dest_sid: Bytes, src_sid: SID) -> Result<unit, Error> {
    if dest_sid_len <= 0 then {
        return Result.error(problem: gowinffi.win_error_code(87))
    }
    let found = gowinffi.api("advapi32.dll", "CopySid")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let source = gosyswin2_sid_native_buffer(src_sid)
    let dest = _runtime_mem_alloc(dest_sid_len)
    let result = gowinffi.call_raw(address, [dest_sid_len, dest, source])
    _runtime_mem_free(source)
    if result.r1 == 0 then {
        let mutable code = result.errno
        _runtime_mem_free(dest)
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let actual_len = gosyswin2_get_length_sid(src_sid)
    let mutable copy_len = actual_len
    if copy_len <= 0 or copy_len > dest_sid_len then { copy_len = dest_sid_len }
    let copied = gowinffi.read_bytes(dest, copy_len)
    _runtime_mem_free(dest)
    bytes.clear(dest_sid)
    bytes.append_bytes(dest_sid, copied)
    return Result.ok(value: ())
}

function gosyswin2_convert_string_sid_to_sid(text: string) -> Result<SID, Error> {
    let found = gowinffi.api("advapi32.dll", "ConvertStringSidToSidW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let text_ptr = gowinffi.alloc_wstr(text)
    let out_ptr = _runtime_mem_alloc(8)
    gowinffi.write_u64(out_ptr, 0, 0)
    let result = gowinffi.call_raw(address, [text_ptr, out_ptr])
    _runtime_mem_free(text_ptr)
    let sid_ptr = gowinffi.read_pointer(out_ptr, 0)
    _runtime_mem_free(out_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1337 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let sid = gosyswin2_sid_from_native(sid_ptr)
    when gowinffi.local_free(sid_ptr) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    return Result.ok(value: sid)
}

function gosyswin2_string_to_sid(text: string) -> Result<SID, Error> {
    return gosyswin2_convert_string_sid_to_sid(text)
}

function gosyswin2_convert_sid_to_string_sid(sid: SID) -> Result<string, Error> {
    let found = gowinffi.api("advapi32.dll", "ConvertSidToStringSidW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let native = gosyswin2_sid_native_buffer(sid)
    let out_ptr = _runtime_mem_alloc(8)
    gowinffi.write_u64(out_ptr, 0, 0)
    let result = gowinffi.call_raw(address, [native, out_ptr])
    _runtime_mem_free(native)
    let string_ptr = gowinffi.read_pointer(out_ptr, 0)
    _runtime_mem_free(out_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1337 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    let text = gowinffi.read_wstr(string_ptr)
    when gowinffi.local_free(string_ptr) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    return Result.ok(value: text)
}

// ---- account lookup --------------------------------------------------------

function gosyswin2_lookup_account_sid(system: string, sid: SID) -> Result<GowinAccountName, Error> {
    let found = gowinffi.api("advapi32.dll", "LookupAccountSidW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable system_ptr = 0
    if system.length() > 0 then { system_ptr = gowinffi.alloc_wstr(system) }
    let native_sid = gosyswin2_sid_native_buffer(sid)
    let mutable name_capacity = 256
    let mutable domain_capacity = 256
    let name_ptr = _runtime_mem_alloc(65536)
    let domain_ptr = _runtime_mem_alloc(65536)
    let name_len = _runtime_mem_alloc(4)
    let domain_len = _runtime_mem_alloc(4)
    let use_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(name_len, 0, 32768)
    gowinffi.write_u32(domain_len, 0, 32768)
    gowinffi.write_u32(use_ptr, 0, 0)
    let mutable ok = false
    let mutable err_code = 0
    let mutable attempt = 0
    let mutable current_name = name_ptr
    let mutable current_domain = domain_ptr
    while attempt < 3 and not ok {
        let result = gowinffi.call_raw(address, [system_ptr, native_sid, current_name, name_len, current_domain, domain_len, use_ptr])
        if result.r1 != 0 then {
            ok = true
        } else {
            err_code = result.errno
            if err_code != 122 then {
                attempt = 3
            } else {
                attempt += 1
            }
        }
    }
    let mutable account = ""
    let mutable domain = ""
    let mutable account_type = 0
    if ok then {
        account = gowinffi.read_wstr(current_name)
        domain = gowinffi.read_wstr(current_domain)
        account_type = gowinffi.read_u32(use_ptr, 0)
    }
    _runtime_mem_free(name_ptr)
    _runtime_mem_free(domain_ptr)
    _runtime_mem_free(name_len)
    _runtime_mem_free(domain_len)
    _runtime_mem_free(use_ptr)
    _runtime_mem_free(native_sid)
    if system_ptr != 0 then { _runtime_mem_free(system_ptr) }
    if not ok then {
        if err_code == 0 then { err_code = 1337 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: GowinAccountName(account: account, domain: domain, account_type: account_type))
}

function gosyswin2_sid_lookup_account(sid: SID, system: string) -> Result<GowinAccountName, Error> {
    return gosyswin2_lookup_account_sid(system, sid)
}

function gosyswin2_lookup_account_name(system: string, account: string) -> Result<GowinSIDLookup, Error> {
    if account.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "LookupAccountName: empty account name",
            code: SYSCALL_EINVAL))
    }
    let found = gowinffi.api("advapi32.dll", "LookupAccountNameW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable system_ptr = 0
    if system.length() > 0 then { system_ptr = gowinffi.alloc_wstr(system) }
    let account_ptr = gowinffi.alloc_wstr(account)
    let mutable sid_capacity = 256
    let sid_ptr = _runtime_mem_alloc(1024)
    let domain_ptr = _runtime_mem_alloc(65536)
    let sid_len = _runtime_mem_alloc(4)
    let domain_len = _runtime_mem_alloc(4)
    let use_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(sid_len, 0, 256)
    gowinffi.write_u32(domain_len, 0, 32768)
    gowinffi.write_u32(use_ptr, 0, 0)
    let mutable ok = false
    let mutable err_code = 0
    let mutable attempt = 0
    while attempt < 3 and not ok {
        let result = gowinffi.call_raw(address, [system_ptr, account_ptr, sid_ptr, sid_len, domain_ptr, domain_len, use_ptr])
        if result.r1 != 0 then {
            ok = true
        } else {
            err_code = result.errno
            if err_code != 122 then {
                attempt = 3
            } else {
                let need_sid = gowinffi.read_u32(sid_len, 0)
                if need_sid > sid_capacity and need_sid <= 1024 then {
                    gowinffi.write_u32(sid_len, 0, need_sid)
                }
                attempt += 1
            }
        }
    }
    let mutable sid = SID(raw: bytes.new())
    let mutable domain = ""
    let mutable account_type = 0
    if ok then {
        let actual_sid = gowinffi.read_u32(sid_len, 0)
        let mutable copy_len = actual_sid
        if copy_len <= 0 or copy_len > 1024 then { copy_len = gosyswin2_get_length_sid_from_native(sid_ptr) }
        if copy_len <= 0 or copy_len > 1024 then { copy_len = gosyswin2_sid_fallback_length(sid_ptr) }
        sid = SID(raw: gowinffi.read_bytes(sid_ptr, copy_len))
        domain = gowinffi.read_wstr(domain_ptr)
        account_type = gowinffi.read_u32(use_ptr, 0)
    }
    _runtime_mem_free(sid_ptr)
    _runtime_mem_free(domain_ptr)
    _runtime_mem_free(sid_len)
    _runtime_mem_free(domain_len)
    _runtime_mem_free(use_ptr)
    _runtime_mem_free(account_ptr)
    if system_ptr != 0 then { _runtime_mem_free(system_ptr) }
    if not ok then {
        if err_code == 0 then { err_code = 1337 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: GowinSIDLookup(sid: sid, domain: domain, account_type: account_type))
}

function gosyswin2_lookup_sid(system: string, account: string) -> Result<GowinSIDLookup, Error> {
    if account.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "LookupSID: empty account name",
            code: SYSCALL_EINVAL))
    }
    return gosyswin2_lookup_account_name(system, account)
}

function gosyswin2_get_length_sid_from_native(pointer: integer) -> integer {
    let found = gowinffi.api("advapi32.dll", "GetLengthSid")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: _) => { return 0 }
    }
    let result = gowinffi.call_raw(address, [pointer])
    return result.r1 & 4294967295
}

// ---- names: TranslateName / TranslateAccountName / GetUserNameEx ----------

function gosyswin2_translate_name(account_name: string, account_format: integer, desired_format: integer) -> Result<string, Error> {
    let found = gowinffi.api("secur32.dll", "TranslateNameW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let account_ptr = gowinffi.alloc_wstr(account_name)
    let mutable capacity = 256
    let mutable result_text = ""
    let mutable ok = false
    let mutable err_code = 0
    let mutable attempts = 0
    while attempts < 4 and not ok {
        let buffer = _runtime_mem_alloc((capacity + 1) * 2)
        let size_ptr = _runtime_mem_alloc(4)
        gowinffi.write_u32(size_ptr, 0, capacity)
        let result = gowinffi.call_raw(address, [account_ptr, account_format, desired_format, buffer, size_ptr])
        let returned = result.r1 & 255
        if returned != 0 then {
            ok = true
            result_text = gowinffi.read_wstr(buffer)
        } else {
            err_code = result.errno
            let needed = gowinffi.read_u32(size_ptr, 0)
            if needed > capacity and needed <= 65536 then { capacity = needed }
        }
        _runtime_mem_free(buffer)
        _runtime_mem_free(size_ptr)
        attempts += 1
        if not ok and err_code != 122 and err_code != 234 then { attempts = 4 }
    }
    _runtime_mem_free(account_ptr)
    if not ok then {
        if err_code == 0 then { err_code = 1337 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: result_text)
}

function gosyswin2_translate_account_name(username: string, from_format: integer, to_format: integer, init_size: integer) -> Result<string, Error> {
    return gosyswin2_translate_name(username, from_format, to_format)
}

function gosyswin2_get_user_name_ex(name_format: integer) -> Result<string, Error> {
    let found = gowinffi.api("secur32.dll", "GetUserNameExW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable capacity = 256
    let mutable result_text = ""
    let mutable ok = false
    let mutable err_code = 0
    let mutable attempts = 0
    while attempts < 4 and not ok {
        let buffer = _runtime_mem_alloc((capacity + 1) * 2)
        let size_ptr = _runtime_mem_alloc(4)
        gowinffi.write_u32(size_ptr, 0, capacity)
        let result = gowinffi.call_raw(address, [name_format, buffer, size_ptr])
        let returned = result.r1 & 255
        if returned != 0 then {
            ok = true
            result_text = gowinffi.read_wstr(buffer)
        } else {
            err_code = result.errno
            let needed = gowinffi.read_u32(size_ptr, 0)
            if needed > capacity and needed <= 65536 then { capacity = needed }
        }
        _runtime_mem_free(buffer)
        _runtime_mem_free(size_ptr)
        attempts += 1
        if not ok and err_code != 122 and err_code != 234 then { attempts = 4 }
    }
    if not ok then {
        if err_code == 0 then { err_code = 1337 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: result_text)
}

// ---- tokens ----------------------------------------------------------------

function gosyswin2_open_process_token(process_handle: integer, access: integer) -> Result<integer, Error> {
    let found = gowinffi.api("advapi32.dll", "OpenProcessToken")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = _runtime_mem_alloc(8)
    gowinffi.write_u64(out, 0, 0)
    let result = gowinffi.call_raw(address, [process_handle, access, out])
    let token = gowinffi.read_pointer(out, 0)
    _runtime_mem_free(out)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 6 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: token)
}

function gosyswin2_open_current_process_token() -> Result<integer, Error> {
    // TOKEN_QUERY == 0x0008 on Windows (OpenCurrentProcessToken in Go).
    return gosyswin2_open_process_token(-1, 8)
}

function gosyswin2_token_close(token: integer) -> Result<unit, Error> {
    let found = gowinffi.api("kernel32.dll", "CloseHandle")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [token])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin2_get_token_information(token: integer, info_class: integer) -> Result<Bytes, Error> {
    let found = gowinffi.api("advapi32.dll", "GetTokenInformation")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable capacity = 256
    let mutable data = bytes.new()
    let mutable ok = false
    let mutable err_code = 0
    let mutable attempts = 0
    while attempts < 5 and not ok {
        let buffer = _runtime_mem_alloc(capacity)
        let returned_ptr = _runtime_mem_alloc(4)
        gowinffi.write_u32(returned_ptr, 0, 0)
        let result = gowinffi.call_raw(address, [token, info_class, buffer, capacity, returned_ptr])
        if result.r1 != 0 then {
            let returned = gowinffi.read_u32(returned_ptr, 0)
            let mutable actual = returned
            if actual <= 0 or actual > capacity then { actual = capacity }
            data = gowinffi.read_bytes(buffer, actual)
            ok = true
        } else {
            err_code = result.errno
            let needed = gowinffi.read_u32(returned_ptr, 0)
            if needed > capacity and needed <= 1048576 then {
                capacity = needed
            } else if err_code != 122 then {
                attempts = 5
            }
        }
        _runtime_mem_free(buffer)
        _runtime_mem_free(returned_ptr)
        attempts += 1
    }
    if not ok then {
        if err_code == 0 then { err_code = 6 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: data)
}

function gosyswin2_token_information_native(token: integer, info_class: integer, init_size: integer) -> Result<(integer, integer), Error> {
    let found = gowinffi.api("advapi32.dll", "GetTokenInformation")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable capacity = init_size
    let mutable attempts = 0
    let mutable result_ptr = 0
    let mutable result_size = 0
    let mutable err_code = 0
    while attempts < 5 and result_ptr == 0 {
        let buffer = _runtime_mem_alloc(capacity)
        let returned_ptr = _runtime_mem_alloc(4)
        gowinffi.write_u32(returned_ptr, 0, 0)
        let result = gowinffi.call_raw(address, [token, info_class, buffer, capacity, returned_ptr])
        if result.r1 != 0 then {
            result_ptr = buffer
            let returned = gowinffi.read_u32(returned_ptr, 0)
            if returned > 0 and returned <= capacity then { result_size = returned } else { result_size = capacity }
        } else {
            err_code = result.errno
            let needed = gowinffi.read_u32(returned_ptr, 0)
            _runtime_mem_free(buffer)
            if needed > capacity and needed <= 1048576 then {
                capacity = needed
            } else if err_code != 122 then {
                attempts = 5
            }
        }
        _runtime_mem_free(returned_ptr)
        attempts += 1
    }
    if result_ptr == 0 then {
        if err_code == 0 then { err_code = 6 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: (result_ptr, result_size))
}

function gosyswin2_token_get_token_user(token: integer) -> Result<GowinTokenUser, Error> {
    // TOKEN_INFORMATION_CLASS::TokenUser == 1 on Windows.
    let info = gosyswin2_token_information_native(token, 1, 256)
    when info is {
        Result.ok(value: pair) => {
            let (buffer, size) = pair
            let sid_ptr = gowinffi.read_pointer(buffer, 0)
            let attributes = gowinffi.read_u32(buffer, 8)
            let sid = gosyswin2_sid_from_native(sid_ptr)
            _runtime_mem_free(buffer)
            return Result.ok(value: GowinTokenUser(user: GowinSIDAndAttributes(sid: sid, attributes: attributes)))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi.win_error_code(6))
}

function gosyswin2_token_get_token_primary_group(token: integer) -> Result<GowinTokenPrimaryGroup, Error> {
    // TOKEN_INFORMATION_CLASS::TokenPrimaryGroup == 5 on Windows.
    let info = gosyswin2_token_information_native(token, 5, 256)
    when info is {
        Result.ok(value: pair) => {
            let (buffer, size) = pair
            let sid_ptr = gowinffi.read_pointer(buffer, 0)
            let sid = gosyswin2_sid_from_native(sid_ptr)
            _runtime_mem_free(buffer)
            return Result.ok(value: GowinTokenPrimaryGroup(primary_group: sid))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: gowinffi.win_error_code(6))
}

function gosyswin2_get_user_profile_directory(token: integer) -> Result<string, Error> {
    let found = gowinffi.api("userenv.dll", "GetUserProfileDirectoryW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable capacity = 256
    let mutable result_text = ""
    let mutable ok = false
    let mutable err_code = 0
    let mutable attempts = 0
    while attempts < 5 and not ok {
        let buffer = _runtime_mem_alloc((capacity + 1) * 2)
        let size_ptr = _runtime_mem_alloc(4)
        gowinffi.write_u32(size_ptr, 0, capacity)
        let result = gowinffi.call_raw(address, [token, buffer, size_ptr])
        if result.r1 != 0 then {
            ok = true
            result_text = gowinffi.read_wstr(buffer)
        } else {
            err_code = result.errno
            let needed = gowinffi.read_u32(size_ptr, 0)
            if needed > capacity and needed <= 65536 then { capacity = needed }
        }
        _runtime_mem_free(buffer)
        _runtime_mem_free(size_ptr)
        attempts += 1
        if not ok and err_code != 122 then { attempts = 5 }
    }
    if not ok then {
        if err_code == 0 then { err_code = 6 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: result_text)
}

function gosyswin2_token_get_user_profile_directory(token: integer) -> Result<string, Error> {
    return gosyswin2_get_user_profile_directory(token)
}

// ---- registry --------------------------------------------------------------

function gosyswin2_reg_open_key_ex(key: integer, subkey: string, options: integer, desired_access: integer) -> Result<integer, Error> {
    let found = gowinffi.api("advapi32.dll", "RegOpenKeyExW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let subkey_ptr = gowinffi.alloc_wstr(subkey)
    let out = _runtime_mem_alloc(8)
    gowinffi.write_u64(out, 0, 0)
    let result = gowinffi.call_raw(address, [key, subkey_ptr, options, desired_access, out])
    _runtime_mem_free(subkey_ptr)
    let handle = gowinffi.read_pointer(out, 0)
    _runtime_mem_free(out)
    let rc = result.r1 & 4294967295
    if rc != 0 then { return Result.error(problem: gowinffi.win_error_code(rc)) }
    return Result.ok(value: handle)
}

function gosyswin2_reg_close_key(key: integer) -> Result<unit, Error> {
    let found = gowinffi.api("advapi32.dll", "RegCloseKey")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [key])
    let rc = result.r1 & 4294967295
    if rc != 0 then { return Result.error(problem: gowinffi.win_error_code(rc)) }
    return Result.ok(value: ())
}

function gosyswin2_reg_query_value_ex(key: integer, name: string) -> Result<GowinRegValue, Error> {
    let found = gowinffi.api("advapi32.dll", "RegQueryValueExW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable name_ptr = 0
    if name.length() > 0 then { name_ptr = gowinffi.alloc_wstr(name) }
    let type_ptr = _runtime_mem_alloc(4)
    let size_ptr = _runtime_mem_alloc(4)
    gowinffi.write_u32(type_ptr, 0, 0)
    gowinffi.write_u32(size_ptr, 0, 0)
    let first = gowinffi.call_raw(address, [key, name_ptr, 0, type_ptr, 0, size_ptr])
    let first_rc = first.r1 & 4294967295
    if first_rc != 0 and first_rc != 234 then {
        _runtime_mem_free(type_ptr)
        _runtime_mem_free(size_ptr)
        if name_ptr != 0 then { _runtime_mem_free(name_ptr) }
        return Result.error(problem: gowinffi.win_error_code(first_rc))
    }
    let value_type = gowinffi.read_u32(type_ptr, 0)
    let mutable capacity = gowinffi.read_u32(size_ptr, 0)
    if capacity > 67108864 then {
        _runtime_mem_free(type_ptr)
        _runtime_mem_free(size_ptr)
        if name_ptr != 0 then { _runtime_mem_free(name_ptr) }
        return Result.error(problem: gowinffi.win_error_code(87))
    }
    let mutable data = bytes.new()
    let mutable ok = false
    let mutable err_code = 0
    let mutable attempts = 0
    while attempts < 4 and not ok {
        let mutable buffer_size = 1
        if capacity > 0 then { buffer_size = capacity }
        let buffer = _runtime_mem_alloc(buffer_size)
        gowinffi.write_u32(size_ptr, 0, capacity)
        let result = gowinffi.call_raw(address, [key, name_ptr, 0, type_ptr, buffer, size_ptr])
        let rc = result.r1 & 4294967295
        if rc == 0 then {
            let actual = gowinffi.read_u32(size_ptr, 0)
            let mutable copy_len = actual
            if copy_len > capacity then { copy_len = capacity }
            if copy_len > 0 then { data = gowinffi.read_bytes(buffer, copy_len) }
            ok = true
        } else if rc == 234 or rc == 122 then {
            err_code = rc
            let needed = gowinffi.read_u32(size_ptr, 0)
            if needed > capacity and needed <= 67108864 then { capacity = needed }
        } else {
            err_code = rc
            attempts = 4
        }
        _runtime_mem_free(buffer)
        attempts += 1
    }
    _runtime_mem_free(type_ptr)
    _runtime_mem_free(size_ptr)
    if name_ptr != 0 then { _runtime_mem_free(name_ptr) }
    if not ok then {
        if err_code == 0 then { err_code = 2 }
        return Result.error(problem: gowinffi.win_error_code(err_code))
    }
    return Result.ok(value: GowinRegValue(value_type: value_type, data: data))
}

function gosyswin2_reg_enum_key_ex(key: integer, index: integer) -> Result<GowinRegKeyEnum, Error> {
    let found = gowinffi.api("advapi32.dll", "RegEnumKeyExW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let name_ptr = _runtime_mem_alloc(1024)
    let class_ptr = _runtime_mem_alloc(1024)
    let name_len = _runtime_mem_alloc(4)
    let class_len = _runtime_mem_alloc(4)
    let last_write = _runtime_mem_alloc(8)
    gowinffi.write_u32(name_len, 0, 512)
    gowinffi.write_u32(class_len, 0, 512)
    gowinffi.write_u64(last_write, 0, 0)
    let result = gowinffi.call_raw(address, [key, index, name_ptr, name_len, 0, class_ptr, class_len, last_write])
    let rc = result.r1 & 4294967295
    let mutable name = ""
    let mutable class_name = ""
    let mutable write_time = Filetime(lowdatetime: 0, highdatetime: 0)
    if rc == 0 then {
        name = gowinffi.read_wstr(name_ptr)
        class_name = gowinffi.read_wstr(class_ptr)
        write_time = gowinffi.read_filetime(last_write, 0)
    }
    _runtime_mem_free(name_ptr)
    _runtime_mem_free(class_ptr)
    _runtime_mem_free(name_len)
    _runtime_mem_free(class_len)
    _runtime_mem_free(last_write)
    if rc != 0 then { return Result.error(problem: gowinffi.win_error_code(rc)) }
    return Result.ok(value: GowinRegKeyEnum(name: name, class_name: class_name, last_write_time: write_time))
}

function gosyswin2_reg_query_info_key(key: integer) -> Result<GowinRegKeyInfo, Error> {
    let found = gowinffi.api("advapi32.dll", "RegQueryInfoKeyW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = _runtime_mem_alloc(28)
    let last_write = _runtime_mem_alloc(8)
    let mutable i = 0
    while i < 28 {
        gowinffi.write_u32(out, i, 0)
        i += 4
    }
    gowinffi.write_u64(last_write, 0, 0)
    let result = gowinffi.call_raw(address, [key, 0, 0, 0, out, out + 4, out + 8, out + 12, out + 16, out + 20, out + 24, last_write])
    let rc = result.r1 & 4294967295
    let mutable info = GowinRegKeyInfo(
        subkeys: 0,
        max_subkey_len: 0,
        max_class_len: 0,
        values: 0,
        max_value_name_len: 0,
        max_value_len: 0,
        security_len: 0,
        last_write_time: Filetime(lowdatetime: 0, highdatetime: 0))
    if rc == 0 then {
        info = GowinRegKeyInfo(
            subkeys: gowinffi.read_u32(out, 0),
            max_subkey_len: gowinffi.read_u32(out, 4),
            max_class_len: gowinffi.read_u32(out, 8),
            values: gowinffi.read_u32(out, 12),
            max_value_name_len: gowinffi.read_u32(out, 16),
            max_value_len: gowinffi.read_u32(out, 20),
            security_len: gowinffi.read_u32(out, 24),
            last_write_time: gowinffi.read_filetime(last_write, 0))
    }
    _runtime_mem_free(out)
    _runtime_mem_free(last_write)
    if rc != 0 then { return Result.error(problem: gowinffi.win_error_code(rc)) }
    return Result.ok(value: info)
}

// ---- certificates and CryptoAPI -------------------------------------------

function gosyswin2_cert_open_store(store_provider: integer, msg_and_cert_encoding_type: integer, crypt_prov: integer, flags: integer, para: integer) -> Result<integer, Error> {
    let found = gowinffi.api("crypt32.dll", "CertOpenStore")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [store_provider, msg_and_cert_encoding_type, crypt_prov, flags, para])
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin2_cert_open_system_store(hprov: integer, name: string) -> Result<integer, Error> {
    let found = gowinffi.api("crypt32.dll", "CertOpenSystemStoreW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let name_ptr = gowinffi.alloc_wstr(name)
    let result = gowinffi.call_raw(address, [hprov, name_ptr])
    _runtime_mem_free(name_ptr)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin2_cert_close_store(store: integer, flags: integer) -> Result<unit, Error> {
    let found = gowinffi.api("crypt32.dll", "CertCloseStore")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [store, flags])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin2_cert_enum_certificates_in_store(store: integer, prev_context: integer) -> Result<integer, Error> {
    let found = gowinffi.api("crypt32.dll", "CertEnumCertificatesInStore")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [store, prev_context])
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: result.r1)
}

function gosyswin2_cert_free_certificate_context(ctx: integer) -> Result<unit, Error> {
    let found = gowinffi.api("crypt32.dll", "CertFreeCertificateContext")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [ctx])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 1 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

function gosyswin2_cert_free_certificate_chain(ctx: integer) {
    let found = gowinffi.api("crypt32.dll", "CertFreeCertificateChain")
    when found is {
        Result.ok(value: proc) => {
            let result = gowinffi.call_raw(proc, [ctx])
            let code = result.r1
        }
        Result.error(problem: _) => { }
    }
}

function gosyswin2_cert_add_certificate_context_to_store(store: integer, cert_context: integer, add_disposition: integer) -> Result<integer, Error> {
    let found = gowinffi.api("crypt32.dll", "CertAddCertificateContextToStore")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let out = _runtime_mem_alloc(8)
    gowinffi.write_u64(out, 0, 0)
    let result = gowinffi.call_raw(address, [store, cert_context, add_disposition, out])
    let added = gowinffi.read_pointer(out, 0)
    _runtime_mem_free(out)
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: added)
}

function gosyswin2_crypt_acquire_context(container: string, provider: string, prov_type: integer, flags: integer) -> Result<integer, Error> {
    let found = gowinffi.api("advapi32.dll", "CryptAcquireContextW")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable container_ptr = 0
    if container.length() > 0 then { container_ptr = gowinffi.alloc_wstr(container) }
    let mutable provider_ptr = 0
    if provider.length() > 0 then { provider_ptr = gowinffi.alloc_wstr(provider) }
    let out = _runtime_mem_alloc(8)
    gowinffi.write_u64(out, 0, 0)
    let result = gowinffi.call_raw(address, [out, container_ptr, provider_ptr, prov_type, flags])
    let handle = gowinffi.read_pointer(out, 0)
    _runtime_mem_free(out)
    if container_ptr != 0 then { _runtime_mem_free(container_ptr) }
    if provider_ptr != 0 then { _runtime_mem_free(provider_ptr) }
    if result.r1 == 0 then {
        let mutable code = result.errno
        if code == 0 then { code = 1 }
        return Result.error(problem: gowinffi.win_error_code(code))
    }
    return Result.ok(value: handle)
}

function gosyswin2_crypt_release_context(provhandle: integer, flags: integer) -> Result<unit, Error> {
    let found = gowinffi.api("advapi32.dll", "CryptReleaseContext")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [provhandle, flags])
    if result.r1 != 0 then { return Result.ok(value: ()) }
    let mutable code = result.errno
    if code == 0 then { code = 6 }
    return Result.error(problem: gowinffi.win_error_code(code))
}

// ---- NetAPI ----------------------------------------------------------------

function gosyswin2_net_api_buffer_free(buf: integer) -> Result<unit, Error> {
    let found = gowinffi.api("netapi32.dll", "NetApiBufferFree")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let result = gowinffi.call_raw(address, [buf])
    let rc = result.r1 & 4294967295
    if rc != 0 then { return Result.error(problem: gowinffi.win_error_code(rc)) }
    return Result.ok(value: ())
}

function gosyswin2_net_get_join_information(server: string) -> Result<GowinNetJoinInfo, Error> {
    let found = gowinffi.api("netapi32.dll", "NetGetJoinInformation")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable server_ptr = 0
    if server.length() > 0 then { server_ptr = gowinffi.alloc_wstr(server) }
    let name_out = _runtime_mem_alloc(8)
    let type_out = _runtime_mem_alloc(4)
    gowinffi.write_u64(name_out, 0, 0)
    gowinffi.write_u32(type_out, 0, 0)
    let result = gowinffi.call_raw(address, [server_ptr, name_out, type_out])
    let rc = result.r1 & 4294967295
    let mutable name = ""
    let mutable buffer_type = 0
    if rc == 0 then {
        let name_ptr = gowinffi.read_pointer(name_out, 0)
        if name_ptr != 0 then {
            name = gowinffi.read_wstr(name_ptr)
            when gowinffi.call_api("netapi32.dll", "NetApiBufferFree", [name_ptr]) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
        }
        buffer_type = gowinffi.read_u32(type_out, 0)
    }
    _runtime_mem_free(name_out)
    _runtime_mem_free(type_out)
    if server_ptr != 0 then { _runtime_mem_free(server_ptr) }
    if rc != 0 then { return Result.error(problem: gowinffi.win_error_code(rc)) }
    return Result.ok(value: GowinNetJoinInfo(name: name, buffer_type: buffer_type))
}

function gosyswin2_net_user_get_info(server_name: string, user_name: string, level: integer) -> Result<integer, Error> {
    let found = gowinffi.api("netapi32.dll", "NetUserGetInfo")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable server_ptr = 0
    if server_name.length() > 0 then { server_ptr = gowinffi.alloc_wstr(server_name) }
    let mutable user_ptr = 0
    if user_name.length() > 0 then { user_ptr = gowinffi.alloc_wstr(user_name) }
    let out = _runtime_mem_alloc(8)
    gowinffi.write_u64(out, 0, 0)
    let result = gowinffi.call_raw(address, [server_ptr, user_ptr, level, out])
    let ptr = gowinffi.read_pointer(out, 0)
    _runtime_mem_free(out)
    if server_ptr != 0 then { _runtime_mem_free(server_ptr) }
    if user_ptr != 0 then { _runtime_mem_free(user_ptr) }
    let rc = result.r1 & 4294967295
    if rc != 0 then { return Result.error(problem: gowinffi.win_error_code(rc)) }
    return Result.ok(value: ptr)
}

function gosyswin2_net_user_info0_name(pointer: integer) -> string {
    if pointer == 0 then { return "" }
    let name_ptr = gowinffi.read_pointer(pointer, 0)
    return gowinffi.read_wstr(name_ptr)
}

function gosyswin2_net_user_info10(pointer: integer) -> GowinUserInfo10 {
    if pointer == 0 then {
        return GowinUserInfo10(name: "", comment: "", user_comment: "", full_name: "")
    }
    return GowinUserInfo10(
        name: gowinffi.read_wstr(gowinffi.read_pointer(pointer, 0)),
        comment: gowinffi.read_wstr(gowinffi.read_pointer(pointer, 8)),
        user_comment: gowinffi.read_wstr(gowinffi.read_pointer(pointer, 16)),
        full_name: gowinffi.read_wstr(gowinffi.read_pointer(pointer, 24)))
}

// ---- DNS helpers -----------------------------------------------------------

function gosyswin2_dns_name_compare(name1: string, name2: string) -> boolean {
    let found = gowinffi.api("dnsapi.dll", "DnsNameCompare_W")
    let mutable address = 0
    when found is {
        Result.ok(value: proc) => { address = proc }
        Result.error(problem: _) => { return false }
    }
    let p1 = gowinffi.alloc_wstr(name1)
    let p2 = gowinffi.alloc_wstr(name2)
    let result = gowinffi.call_raw(address, [p1, p2])
    _runtime_mem_free(p1)
    _runtime_mem_free(p2)
    return result.r1 != 0
}

function gosyswin2_dns_record_list_free(rl: integer, free_type: integer) {
    let found = gowinffi.api("dnsapi.dll", "DnsRecordListFree")
    when found is {
        Result.ok(value: proc) => {
            let result = gowinffi.call_raw(proc, [rl, free_type])
            let code = result.r1
        }
        Result.error(problem: _) => { }
    }
}

function gosyswin2_free_addr_info_w(addrinfo: integer) {
    let found = gowinffi.api("ws2_32.dll", "FreeAddrInfoW")
    when found is {
        Result.ok(value: proc) => {
            let result = gowinffi.call_raw(proc, [addrinfo])
            let code = result.r1
        }
        Result.error(problem: _) => { }
    }
}
