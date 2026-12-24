// X standard library: Go-compatible debug/buildinfo interface in module buildinfo
module buildinfo

import bytes
import errors
import filesystem

// Go build information parser (debug/buildinfo): parses inline build info
// headers written by the Go linker and the module info text format.

record BuildInfoModule {
    path: string,
    version: string,
    sum: string,
    replace_path: string,
    replace_version: string,
    replace_sum: string,
}

record BuildInfoSetting {
    key: string,
    value: string,
}

record BuildInfo {
    go_version: string,
    path: string,
    main: BuildInfoModule,
    deps: [BuildInfoModule],
    settings: [BuildInfoSetting],
}

function buildinfo_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function buildinfo_find_magic(data: Bytes) -> integer {
    let magic = [255, 32, 71, 111, 32, 98, 117, 105, 108, 100, 105, 110, 102, 58]
    let total = bytes.length(data)
    let mutable i = 0
    while i + 14 <= total {
        let mutable match = true
        let mutable k = 0
        while k < 14 and match {
            if (_runtime_bytes_get(data, i + k) & 255) != magic[k] then {
                match = false
            }
            k += 1
        }
        if match then { return i }
        i += 1
    }
    return -1
}

function buildinfo_uleb128(data: Bytes, offset: integer) -> integer {
    let mutable pos = offset
    let mutable shift = 0
    let mutable value = 0
    let total = bytes.length(data)
    let mutable running = true
    while running and pos < total {
        let b = _runtime_bytes_get(data, pos) & 255
        pos += 1
        value = value | ((b & 127) << shift)
        if (b & 128) == 0 then { running = false } else { shift += 7 }
    }
    return value
}

function buildinfo_uvarint_size(data: Bytes, offset: integer) -> integer {
    let total = bytes.length(data)
    let mutable pos = offset
    let mutable count = 0
    let mutable running = true
    while running and pos < total {
        let b = _runtime_bytes_get(data, pos) & 255
        pos += 1
        count += 1
        if (b & 128) == 0 then { running = false }
    }
    return count
}

function buildinfo_split_tabs(text: string) -> [string] {
    let mutable out: [string] = []
    let mutable out_builder = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '\t' then {
            out.push(out_builder.to_string())
            out_builder = new_string_builder()
        } else if ch != '\n' and ch != '\r' then {
            out_builder.append_char(ch)
        }
        i += 1
    }
    out.push(out_builder.to_string())
    return out
}

function buildinfo_bytes_match(data: Bytes, offset: integer, pattern: [integer]) -> boolean {
    let mutable i = 0
    while i < pattern.length() {
        if (_runtime_bytes_get(data, offset + i) & 255) != pattern[i] then {
            return false
        }
        i += 1
    }
    return true
}

function buildinfo_parse_modinfo(mod: string) -> Result<BuildInfo, Error> {
    let mutable info = BuildInfo(go_version: "", path: "", main: BuildInfoModule(path: "", version: "", sum: "", replace_path: "", replace_version: "", replace_sum: ""), deps: [], settings: [])
    let mutable i = 0
    let mutable pending_replace = false
    let mutable dep_index = -1
    while i < mod.length() {
        let mutable j = i
        while j < mod.length() and mod[j] != '\n' {
            j += 1
        }
        let mutable line_builder = new_string_builder()
        let mutable k = i
        while k < j {
            line_builder.append_char(mod[k])
            k += 1
        }
        let line_text = line_builder.to_string()
        if line_text.length() > 0 then {
            let parts = buildinfo_split_tabs(line_text)
            if parts[0] != "mod" and parts[0] != "dep" and parts[0] != "=>" then {
                dep_index = -1
                pending_replace = false
            }
            if parts[0] == "path" and parts.length() >= 2 then {
                info.path = parts[1]
            } else if parts[0] == "mod" and parts.length() >= 4 then {
                info.main = BuildInfoModule(path: parts[1], version: parts[2], sum: parts[3], replace_path: "", replace_version: "", replace_sum: "")
                dep_index = -1
                pending_replace = true
            } else if parts[0] == "dep" and parts.length() >= 4 then {
                info.deps.push(BuildInfoModule(path: parts[1], version: parts[2], sum: parts[3], replace_path: "", replace_version: "", replace_sum: ""))
                dep_index = info.deps.length() - 1
                pending_replace = true
            } else if parts[0] == "=>" and parts.length() >= 3 then {
                if pending_replace then {
                    if dep_index >= 0 then {
                        let old = info.deps[dep_index]
                        info.deps[dep_index] = BuildInfoModule(path: old.path, version: old.version, sum: old.sum, replace_path: parts[1], replace_version: parts[2], replace_sum: parts[3])
                    } else {
                        let old = info.main
                        info.main = BuildInfoModule(path: old.path, version: old.version, sum: old.sum, replace_path: parts[1], replace_version: parts[2], replace_sum: parts[3])
                    }
                }
                dep_index = -1
                pending_replace = false
            } else if parts[0] == "build" and parts.length() >= 2 then {
                let mutable sep = -1
                let kv = parts[1]
                let mutable idx = 0
                while idx < kv.length() and sep < 0 {
                    if kv[idx] == '=' then { sep = idx }
                    idx += 1
                }
                if sep >= 0 then {
                    let mutable key_builder = new_string_builder()
                    let mutable v = 0
                    while v < sep {
                        key_builder.append_char(kv[v])
                        v += 1
                    }
                    let mutable val_builder = new_string_builder()
                    v = sep + 1
                    while v < kv.length() {
                        val_builder.append_char(kv[v])
                        v += 1
                    }
                    info.settings.push(BuildInfoSetting(key: key_builder.to_string(), value: val_builder.to_string()))
                }
            }
        }
        i = j + 1
    }
    return Result.ok(value: info)
}

function buildinfo_parse_blob(data: Bytes) -> Result<BuildInfo, Error> {
    let offset = buildinfo_find_magic(data)
    if offset < 0 then {
        return Result.error(problem: buildinfo_data_error("buildinfo: not a Go executable"))
    }
    if offset + 32 > bytes.length(data) then {
        return Result.error(problem: buildinfo_data_error("buildinfo: truncated header"))
    }
    let flags = _runtime_bytes_get(data, offset + 15) & 255
    let mutable version = ""
    if (flags & 2) == 0 then {
        return Result.error(problem: buildinfo_data_error("buildinfo: pointer-format build info is not supported without image base"))
    }
    let mutable pos = offset + 32
    let vlen = buildinfo_uleb128(data, pos)
    pos += buildinfo_uvarint_size(data, pos)
    if vlen < 0 or pos + vlen > bytes.length(data) then {
        return Result.error(problem: buildinfo_data_error("buildinfo: truncated version string"))
    }
    let vtext = bytes.to_string(bytes.slice(data, pos, pos + vlen))
    when vtext is {
        Result.ok(value: text) => { version = text }
        Result.error(problem: e) => { return Result.error(problem: buildinfo_data_error("buildinfo: version is not valid text")) }
    }
    pos += vlen
    let mlen = buildinfo_uleb128(data, pos)
    pos += buildinfo_uvarint_size(data, pos)
    if mlen < 0 or pos + mlen > bytes.length(data) then {
        return Result.error(problem: buildinfo_data_error("buildinfo: truncated module string"))
    }
    let mutable mod = ""
    let mutable framed = false
    if mlen >= 33 and (_runtime_bytes_get(data, pos + mlen - 17) & 255) == 10 then {
        // Go module framing: infoStart + module text + infoEnd (cmd/go/internal/modload).
        let start_sentinel = [48, 119, 175, 12, 146, 116, 8, 2, 65, 225, 193, 7, 230, 214, 24, 230]
        let end_sentinel = [249, 50, 67, 49, 134, 24, 32, 114, 0, 130, 66, 16, 65, 22, 216, 242]
        if buildinfo_bytes_match(data, pos, start_sentinel) and buildinfo_bytes_match(data, pos + mlen - 16, end_sentinel) then {
            framed = true
        }
    }
    if framed then {
        let mtext = bytes.to_string(bytes.slice(data, pos + 16, pos + mlen - 16))
        when mtext is {
            Result.ok(value: text) => { mod = text }
            Result.error(problem: e) => { return Result.error(problem: buildinfo_data_error("buildinfo: module info is not valid text")) }
        }
    }
    let parsed = buildinfo_parse_modinfo(mod)
    when parsed is {
        Result.ok(value: info) => {
            let out_info = BuildInfo(go_version: version, path: info.path, main: info.main, deps: info.deps, settings: info.settings)
            return Result.ok(value: out_info)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: buildinfo_data_error("buildinfo: invalid module info"))
}

function buildinfo_read(data: Bytes) -> Result<BuildInfo, Error> {
    return buildinfo_parse_blob(data)
}

function buildinfo_read_file(path: string) -> Result<BuildInfo, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.ok(value: data) => { return buildinfo_parse_blob(data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: buildinfo_data_error("buildinfo.read_file: failed to read file"))
}

// ---- Go API constants (values verified against Go 1.27 debug packages) ----

