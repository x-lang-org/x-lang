// X standard library: operating-system user and group information (module user)
//
// Reads the current account identity from the runtime primitives (uid, gid,
// supplementary groups, home directory) and environment-provided names.
// Arbitrary operating-system account database lookups are not available in
// this subset; lookup functions resolve the current account and report
// not_found for other names or ids.

module user

import errors
import filesystem
import os
import osx

record User {
    uid: string,
    gid: string,
    username: string,
    name: string,
    home_dir: string,
}

record Group {
    gid: string,
    name: string,
}

function user_current_username() -> string {
    if os.is_windows() then {
        when os.environment("USERNAME") is {
            Option.some(value: name) => {
                if name.length() > 0 then { return name }
            }
            Option.none => { }
        }
    }
    when os.environment("USER") is {
        Option.some(value: name) => {
            if name.length() > 0 then { return name }
        }
        Option.none => { }
    }
    when os.environment("USERNAME") is {
        Option.some(value: name) => {
            if name.length() > 0 then { return name }
        }
        Option.none => { }
    }
    return ""
}

function user_current_home() -> string {
    when os.home_directory() is {
        Option.some(value: home) => { return home }
        Option.none => { return "" }
    }
}

function user_current() -> Result<User, Error> {
    let username = user_current_username()
    if username.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.not_found,
            message: "user.current: cannot determine the current user name"))
    }
    return Result.ok(value: User(
        uid: string(osx.user_id()),
        gid: string(osx.group_id()),
        username: username,
        name: username,
        home_dir: user_current_home()))
}

function user_lookup(username: string) -> Result<User, Error> {
    let current = user_current()
    when current is {
        Result.error(problem: ignored) => { }
        Result.ok(value: account) => {
            if account.username == username then {
                return Result.ok(value: account)
            }
        }
    }
    let parsed = user_find_user_in_text(user_read_passwd_text(), username)
    when parsed is {
        Option.some(value: account) => { return Result.ok(value: account) }
        Option.none => { }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "user: unknown user " + username))
}

function user_lookup_id(uid: string) -> Result<User, Error> {
    let current = user_current()
    when current is {
        Result.error(problem: ignored) => { }
        Result.ok(value: account) => {
            if account.uid == uid then {
                return Result.ok(value: account)
            }
        }
    }
    let parsed = user_find_user_by_id_in_text(user_read_passwd_text(), uid)
    when parsed is {
        Option.some(value: account) => { return Result.ok(value: account) }
        Option.none => { }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "user: unknown user id " + uid))
}

function user_lookup_group(name: string) -> Result<Group, Error> {
    if name.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.not_found,
            message: "user: unknown group " + name))
    }
    let parsed = user_find_group_in_text(user_read_group_text(), name)
    when parsed is {
        Option.some(value: group) => { return Result.ok(value: group) }
        Option.none => { }
    }
    let gid = string(osx.group_id())
    if name == gid then {
        return Result.ok(value: Group(gid: gid, name: name))
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "user: unknown group " + name))
}

function user_lookup_group_id(gid: string) -> Result<Group, Error> {
    if gid.length() == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.not_found,
            message: "user: unknown group id " + gid))
    }
    let parsed = user_find_group_by_id_in_text(user_read_group_text(), gid)
    when parsed is {
        Option.some(value: group) => { return Result.ok(value: group) }
        Option.none => { }
    }
    if gid == string(osx.group_id()) then {
        return Result.ok(value: Group(gid: gid, name: gid))
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "user: unknown group id " + gid))
}

function user_group_ids(account: User) -> Result<[string], Error> {
    let mutable ids: [string] = []
    let groups = osx.groups()
    let mutable index = 0
    while index < groups.length() {
        ids.push(string(groups[index]))
        index += 1
    }
    if account.gid.length() > 0 then {
        let mutable present = false
        index = 0
        while index < ids.length() {
            if ids[index] == account.gid then { present = true }
            index += 1
        }
        if not present then {
            ids.push(account.gid)
        }
    }
    let supplemental = user_group_ids_from_text(account, user_read_group_text())
    index = 0
    while index < supplemental.length() {
        let gid = supplemental[index]
        let mutable present = false
        let mutable scan = 0
        while scan < ids.length() {
            if ids[scan] == gid then { present = true }
            scan += 1
        }
        if not present then {
            ids.push(gid)
        }
        index += 1
    }
    return Result.ok(value: ids)
}

// ---- passwd/group database parsing helpers ----

function user_split_colon(line: string) -> [string] {
    let mutable parts: [string] = []
    let mutable start = 0
    let mutable index = 0
    while index <= line.length() {
        if index == line.length() or line[index] == ':' then {
            parts.push(line[from start until index])
            start = index + 1
        }
        index += 1
    }
    return parts
}

function user_parse_passwd_line(line: string) -> Option<User> {
    if line.length() == 0 or line[0] == '#' then {
        return Option.none
    }
    let parts = user_split_colon(line)
    if parts.length() < 6 then {
        return Option.none
    }
    if parts[0].length() == 0 or parts[2].length() == 0 then {
        return Option.none
    }
    return Option.some(value: User(
        uid: parts[2],
        gid: parts[3],
        username: parts[0],
        name: parts[4],
        home_dir: parts[5]))
}

function user_parse_group_line(line: string) -> Option<Group> {
    if line.length() == 0 or line[0] == '#' then {
        return Option.none
    }
    let parts = user_split_colon(line)
    if parts.length() < 3 then {
        return Option.none
    }
    if parts[0].length() == 0 or parts[2].length() == 0 then {
        return Option.none
    }
    return Option.some(value: Group(gid: parts[2], name: parts[0]))
}

function user_parse_passwd_text(text: string) -> [User] {
    let mutable accounts: [User] = []
    let mutable start = 0
    let mutable index = 0
    while index <= text.length() {
        if index == text.length() or text[index] == '\n' then {
            let mutable line = text[from start until index]
            if line.length() > 0 and line[line.length() - 1] == '\r' then {
                line = line[from 0 until line.length() - 1]
            }
            when user_parse_passwd_line(line) is {
                Option.some(value: account) => { accounts.push(account) }
                Option.none => { }
            }
            start = index + 1
        }
        index += 1
    }
    return accounts
}

function user_parse_group_text(text: string) -> [Group] {
    let mutable groups: [Group] = []
    let mutable start = 0
    let mutable index = 0
    while index <= text.length() {
        if index == text.length() or text[index] == '\n' then {
            let mutable line = text[from start until index]
            if line.length() > 0 and line[line.length() - 1] == '\r' then {
                line = line[from 0 until line.length() - 1]
            }
            when user_parse_group_line(line) is {
                Option.some(value: group) => { groups.push(group) }
                Option.none => { }
            }
            start = index + 1
        }
        index += 1
    }
    return groups
}

function user_find_user_in_text(text: string, username: string) -> Option<User> {
    let accounts = user_parse_passwd_text(text)
    let mutable index = 0
    while index < accounts.length() {
        if accounts[index].username == username then {
            return Option.some(value: accounts[index])
        }
        index += 1
    }
    return Option.none
}

function user_find_user_by_id_in_text(text: string, uid: string) -> Option<User> {
    let accounts = user_parse_passwd_text(text)
    let mutable index = 0
    while index < accounts.length() {
        if accounts[index].uid == uid then {
            return Option.some(value: accounts[index])
        }
        index += 1
    }
    return Option.none
}

function user_find_group_in_text(text: string, name: string) -> Option<Group> {
    let groups = user_parse_group_text(text)
    let mutable index = 0
    while index < groups.length() {
        if groups[index].name == name then {
            return Option.some(value: groups[index])
        }
        index += 1
    }
    return Option.none
}

function user_find_group_by_id_in_text(text: string, gid: string) -> Option<Group> {
    let groups = user_parse_group_text(text)
    let mutable index = 0
    while index < groups.length() {
        if groups[index].gid == gid then {
            return Option.some(value: groups[index])
        }
        index += 1
    }
    return Option.none
}

function user_group_line_gid_if_member(line: string, username: string) -> Option<string> {
    if line.length() == 0 or line[0] == '#' then {
        return Option.none
    }
    let parts = user_split_colon(line)
    if parts.length() < 4 or parts[2].length() == 0 then {
        return Option.none
    }
    let members = parts[3]
    let mutable start = 0
    let mutable index = 0
    while index <= members.length() {
        if index == members.length() or members[index] == ',' then {
            let mutable start_trim = start
            let mutable end_trim = index
            while start_trim < end_trim and members[start_trim] == ' ' {
                start_trim += 1
            }
            while end_trim > start_trim and members[end_trim - 1] == ' ' {
                end_trim -= 1
            }
            if members[from start_trim until end_trim] == username and username.length() > 0 then {
                return Option.some(value: parts[2])
            }
            start = index + 1
        }
        index += 1
    }
    return Option.none
}

function user_group_ids_from_text(account: User, text: string) -> [string] {
    let mutable ids: [string] = []
    let mutable start = 0
    let mutable index = 0
    while index <= text.length() {
        if index == text.length() or text[index] == '\n' then {
            let mutable line = text[from start until index]
            if line.length() > 0 and line[line.length() - 1] == '\r' then {
                line = line[from 0 until line.length() - 1]
            }
            when user_group_line_gid_if_member(line, account.username) is {
                Option.some(value: gid) => { ids.push(gid) }
                Option.none => { }
            }
            start = index + 1
        }
        index += 1
    }
    return ids
}

function user_read_passwd_text() -> string {
    if os.is_windows() then {
        return ""
    }
    let loaded = filesystem.read_text("/etc/passwd")
    when loaded is {
        Result.ok(value: text) => { return text }
        Result.error(problem: ignored) => { return "" }
    }
    return ""
}

function user_read_group_text() -> string {
    if os.is_windows() then {
        return ""
    }
    let loaded = filesystem.read_text("/etc/group")
    when loaded is {
        Result.ok(value: text) => { return text }
        Result.error(problem: ignored) => { return "" }
    }
    return ""
}
