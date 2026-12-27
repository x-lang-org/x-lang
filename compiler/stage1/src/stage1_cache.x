// X stage1 self-hosting compiler: content-addressed cache helpers and
// incremental compilation cache layer (module stage1_cache)
//
// A small, deterministic cache layer for stage1 build artifacts.  It has no
// third-party dependencies and uses the pure-X SHA-256 implementation in
// `stdlib/core/data/sha256.x`.
//
// STATUS: WIRED (wave 7 program artifact cache, extended in wave 8).
// `stage1_main.x` imports this module and uses the incremental API + SHA-256
// helpers below for all three compiler caches:
//   - runtime variant objects under `<X_CACHE>/runtime/<key>/` (key is an
//     incremental SHA-256 key over the runtime template hash, profile,
//     target, opt/debug, cc, cflags, compile args and exposed runtime
//     symbols; the cached `x_runtime.o` is verified against a sibling
//     SHA-256 metadata file `x_runtime.o.sha256` via `hash_file` /
//     `file_matches_hash` before reuse);
//   - generated program C under `<X_CACHE>/program/<key>/program.c` (key is
//     an incremental SHA-256 key over SHA-256(generated C), profile, target
//     and the same build flags);
//   - final C compiler output under
//     `<X_CACHE>/program_artifact/<key>/{entry.meta,content.bin}` (key
//     includes SHA-256 of generated C plus compiler/runtime/profile/target/
//     flags; hits skip the C compiler; corrupt entries are purged and
//     rebuilt; `-a` bypasses lookup).
// Wave 8 also wires `--no-cache` in `stage1_main.x` for `build`, `run`,
// `bench`, `profile` and `test`: it bypasses cache reads and writes for the
// invocation (runtime object and program C are built in a temporary directory
// outside X_CACHE; program artifact lookup/store are skipped).  Unlike `-a`,
// `--no-cache` does not republish anything; with both flags `--no-cache` wins
// for writes.  The generic helpers and the rest of the incremental API are
// also exercised directly by `compiler/stage1/tests/cache_module_smoke.x`,
// `compiler/stage1/tests/stage1_cache_incremental_smoke.x` and
// `compiler/stage1/tests/cache_wave8_smoke.x`.  This module still does not
// implement driver/CLI flags `--incremental` or `--affected`.
//
// Key composition
// ---------------
// Field sequences are encoded unambiguously as bytes before hashing:
//
//   u64-big-endian field count
//   for each field:
//     u64-big-endian byte length, followed by the raw field bytes
//
// Because every field is length-prefixed, `["ab", "c"]` and `["a", "bc"]`
// produce different encodings.  `stage1_cache_encode_fields` / `_bytes_fields`
// expose the encoding; `stage1_cache_key_from_fields(domain, fields)` and
// `stage1_cache_key_from_bytes_fields(domain, fields)` prepend `domain` as a
// domain-separation field and return the lowercase SHA-256 hex digest (64
// characters).  Field content and domain are never concatenated without a
// length prefix.
//
// Entry metadata
// --------------
// `Stage1CacheEntry` records the format version, kind tag, cache key, content
// hash and content size.  Its canonical serialization is the exact five-line
// UTF-8/LF text:
//
//   x-stage1-cache-entry 1
//   kind <kind>
//   key <64 lowercase hex>
//   hash <64 lowercase hex>
//   size <canonical non-negative decimal>
//
// Parsing validates the header version, every field, and rejects missing or
// extra lines.  Version mismatches report `cache_unsupported_format`.
//
// Filesystem layout
// -----------------
// For a root directory, kind and key, the entry lives in
// `<root>/<kind>/<key>/` with two files:
//
//   entry.meta   serialized `Stage1CacheEntry`
//   content.bin  raw cached bytes
//
// `kind` must be 1..64 characters from `A-Z a-z 0-9 _ -`; `key` must be
// exactly 64 lowercase hex characters.  This rejects path traversal and
// accidental non-digest keys at the API boundary.
//
// Writes are atomic-ish, not strictly atomic everywhere: data is written to a
// sibling temporary file and published with `filesystem.rename`.  POSIX
// `rename` replaces an existing destination atomically, so the first rename
// succeeds in place.  On Windows the runtime uses `_wrename`, which fails with
// `already_exists` when the destination exists; the helper then removes the
// existing destination and retries the rename.  A reader can therefore observe
// a brief missing file during replacement on Windows, and the content and
// metadata files are published as two separate operations (content first,
// metadata second).  Readers verify the metadata size and the actual content
// SHA-256 against the metadata hash, so a crash between the two publishes, a
// stale metadata file, truncated content or modified bytes are all detected
// as `cache_corrupt`.  On write failure temporary files are removed on a
// best-effort basis; a failed metadata publish leaves the content file in
// place, which readers still treat as corrupt/incomplete.
//
// Error handling
// --------------
// All fallible functions return `Result<T, Stage1CacheError>`.  Nothing in
// this module panics on ordinary filesystem errors; `Stage1CacheError.kind`
// distinguishes invalid arguments, missing entries, corrupt/truncated entries,
// unsupported metadata versions and I/O failures.
//
// Incremental compilation layer
// -----------------------------
// The second half of the file adds a caller-owned incremental cache handle
// on top of the generic helpers above:
//
//   Stage1IncrementalKeyInput  = (compiler_build_id, source_hash, profile,
//                                 target, flags)
//
// `incremental_key(input)` hashes the domain `stage1-incremental-v1` together
// with the length-prefixed fields: build id, source hash, profile, target,
// decimal flag count, then each flag.  All fields are length-prefixed, so
// changing any field value, the flag count, flag order, or flag boundaries
// changes the 64-character lowercase hex key.  `incremental_key_checked`
// validates non-empty build id/profile/target, an empty-free flags list, and
// a 64-character lowercase hex source hash before computing the key.
//
// `Stage1IncrementalCache` holds the caller-supplied root and kind plus
// mutable counters (`hits`, `misses`, `corruptions`, `writes`).  Operations
// take a `mutable` cache handle and update counters in place;
// `incremental_stats(cache)` returns a snapshot with `lookups = hits +
// misses`, and `incremental_stats_text(stats)` renders a stable summary line.
//
// Lookup (`incremental_load_bytes` / `incremental_load_text`) returns a
// `Stage1IncrementalLookupBytes` / `Stage1IncrementalLookupText` record on
// success with a `Stage1IncrementalDiagnostic` and an `Option` payload:
//
//   lookup_hit      verified entry loaded; payload some; hits += 1
//   lookup_miss     no entry; payload none; misses += 1
//   lookup_corrupt  metadata/content/size/hash/UTF-8 verification failed;
//                   payload none; misses += 1 and corruptions += 1; the
//                   corrupt `<root>/<kind>/<key>` directory is removed on a
//                   best-effort basis so the next store starts clean.  This
//                   treats corruption as a cache miss instead of a fatal
//                   error and appends the cleanup outcome to the diagnostic.
//
// Invalid arguments and real I/O failures (for example an unreadable metadata
// file) are still returned as `Result.error(Stage1CacheError)`; they are not
// counted as misses.  `incremental_store_bytes` / `incremental_store_text`
// compute the key, create nested directories as needed, publish content and
// metadata through the temp-file + rename helpers above, and increment
// `writes` only after both publishes succeed.  Storing the same input again
// atomically overwrites the existing entry and updates its hash/size metadata.
// `incremental_entry_dir(cache, input)` exposes the validated entry path for
// diagnostics/tests.  `incremental_diagnostic_text(diag)` renders one stable
// line: `lookup <hit|miss|corrupt> kind=<kind> key=<key> path=<path>
// message=<message>`.

module stage1_cache

import bytes
import errors
import filesystem
import os
import path
import sha256
import strings
import time

constant STAGE1_CACHE_FORMAT_VERSION = 1
constant STAGE1_CACHE_KEY_HEX_SIZE = 64
constant STAGE1_CACHE_HASH_HEX_SIZE = 64
constant STAGE1_CACHE_KIND_MAX_LENGTH = 64

choice Stage1CacheErrorKind {
    cache_invalid_argument,
    cache_missing,
    cache_corrupt,
    cache_unsupported_format,
    cache_io_failure,
}

record Stage1CacheError {
    kind: Stage1CacheErrorKind,
    message: string,
}

// Metadata for one cache entry.  `size` is the cached content length in bytes.
record Stage1CacheEntry {
    format_version: integer,
    kind: string,
    key: string,
    content_hash: string,
    size: integer,
}

// ---------------------------------------------------------------- errors

function stage1_cache_error(kind: Stage1CacheErrorKind, message: string) -> Stage1CacheError {
    return Stage1CacheError(kind: kind, message: message)
}

function stage1_cache_io_error(context: string, e: Error) -> Stage1CacheError {
    return Stage1CacheError(
        kind: Stage1CacheErrorKind.cache_io_failure,
        message: context + ": " + e.message)
}

// ---------------------------------------------------------------- validation

function stage1_cache_is_lower_hex(text: string, expected_length: integer) -> boolean {
    if text.length() != expected_length then {
        return false
    }
    let mutable i = 0
    while i < expected_length {
        let code = text[i] as integer
        let digit = (code >= 48 and code <= 57) or (code >= 97 and code <= 102)
        if not digit then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_cache_is_kind_char(code: integer) -> boolean {
    if code >= 48 and code <= 57 then { return true }
    if code >= 65 and code <= 90 then { return true }
    if code >= 97 and code <= 122 then { return true }
    if code == 95 or code == 45 then { return true }
    return false
}

function stage1_cache_validate_kind(kind: string) -> Result<unit, Stage1CacheError> {
    let length = kind.length()
    if length == 0 or length > STAGE1_CACHE_KIND_MAX_LENGTH then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "cache kind must be 1.." + string(STAGE1_CACHE_KIND_MAX_LENGTH) + " characters"))
    }
    let mutable i = 0
    while i < length {
        if not stage1_cache_is_kind_char(kind[i] as integer) then {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_invalid_argument,
                message: "cache kind contains invalid character at index " + string(i)
                    + " (allowed: A-Z a-z 0-9 _ -)"))
        }
        i += 1
    }
    return Result.ok(value: ())
}

function stage1_cache_validate_key(key: string) -> Result<unit, Stage1CacheError> {
    if not stage1_cache_is_lower_hex(key, STAGE1_CACHE_KEY_HEX_SIZE) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "cache key must be " + string(STAGE1_CACHE_KEY_HEX_SIZE)
                + " lowercase hexadecimal characters"))
    }
    return Result.ok(value: ())
}

function stage1_cache_validate_hash(content_hash: string) -> Result<unit, Stage1CacheError> {
    if not stage1_cache_is_lower_hex(content_hash, STAGE1_CACHE_HASH_HEX_SIZE) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "content hash must be " + string(STAGE1_CACHE_HASH_HEX_SIZE)
                + " lowercase hexadecimal characters"))
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- content hashing

// Lowercase SHA-256 hex digest of raw bytes.
function stage1_cache_hash_bytes(data: Bytes) -> string {
    return sha256.hex(data)
}

// Lowercase SHA-256 hex digest of the UTF-8 bytes of `text`.
function stage1_cache_hash_string(text: string) -> string {
    return sha256.hex(bytes.from_string(text))
}

// Lowercase SHA-256 hex digest of the raw bytes of the file at `file_path`.
// I/O failures report `cache_io_failure`.
function stage1_cache_hash_file(file_path: string) -> Result<string, Stage1CacheError> {
    when filesystem.read_bytes(file_path) is {
        Result.ok(value: data) => { return Result.ok(value: sha256.hex(data)) }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "read file `" + file_path + "`", e))
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_io_failure,
        message: "read file `" + file_path + "`: unreachable"))
}

// True only when `file_path` is readable and its SHA-256 hex digest equals
// `expected_hash`, which must itself be 64 lowercase hexadecimal characters.
// Missing/unreadable files and malformed hashes return false.
function stage1_cache_file_matches_hash(file_path: string, expected_hash: string) -> boolean {
    if not stage1_cache_is_lower_hex(expected_hash, STAGE1_CACHE_HASH_HEX_SIZE) then {
        return false
    }
    when stage1_cache_hash_file(file_path) is {
        Result.ok(value: actual) => { return actual == expected_hash }
        Result.error(problem: _) => { return false }
    }
    return false
}

// ---------------------------------------------------------------- key composition

function stage1_cache_append_u64_be(out: Bytes, value: integer) {
    let mutable shift = 56
    while shift >= 0 {
        bytes.append(out, (value >> shift) & 255)
        shift -= 8
    }
}

// Encodes a byte-field sequence as u64 count plus (u64 length, bytes) per
// field.  The result is self-delimiting: changing field boundaries or order
// changes the encoding.
function stage1_cache_encode_bytes_fields(fields: [Bytes]) -> Bytes {
    let out = bytes.new()
    stage1_cache_append_u64_be(out, fields.length())
    let mutable i = 0
    while i < fields.length() {
        let field = fields[i]
        stage1_cache_append_u64_be(out, bytes.length(field))
        bytes.append_bytes(out, field)
        i += 1
    }
    return out
}

// Encodes string fields as their UTF-8 bytes using the same length-prefixed
// format as `stage1_cache_encode_bytes_fields`.
function stage1_cache_encode_fields(fields: [string]) -> Bytes {
    let mutable items: [Bytes] = []
    let mutable i = 0
    while i < fields.length() {
        items.push(bytes.from_string(fields[i]))
        i += 1
    }
    return stage1_cache_encode_bytes_fields(items)
}

// Encodes `domain` followed by `fields`, with every field length-prefixed.
function stage1_cache_encode_key_fields(domain: string, fields: [string]) -> Bytes {
    let mutable items: [Bytes] = []
    items.push(bytes.from_string(domain))
    let mutable i = 0
    while i < fields.length() {
        items.push(bytes.from_string(fields[i]))
        i += 1
    }
    return stage1_cache_encode_bytes_fields(items)
}

// Same as `stage1_cache_encode_key_fields` for byte-valued fields.
function stage1_cache_encode_key_bytes_fields(domain: string, fields: [Bytes]) -> Bytes {
    let mutable items: [Bytes] = []
    items.push(bytes.from_string(domain))
    let mutable i = 0
    while i < fields.length() {
        items.push(fields[i])
        i += 1
    }
    return stage1_cache_encode_bytes_fields(items)
}

// SHA-256 hex digest of the canonical length-prefixed encoding of `fields`.
function stage1_cache_combined_hash(fields: [string]) -> string {
    return sha256.hex(stage1_cache_encode_fields(fields))
}

// SHA-256 hex digest of the canonical length-prefixed encoding of byte fields.
function stage1_cache_combined_hash_bytes(fields: [Bytes]) -> string {
    return sha256.hex(stage1_cache_encode_bytes_fields(fields))
}

// Derives a cache key from a domain tag and string fields.  The domain is
// encoded as the first length-prefixed field, then the SHA-256 digest is
// rendered as 64 lowercase hex characters.
function stage1_cache_key_from_fields(domain: string, fields: [string]) -> string {
    return sha256.hex(stage1_cache_encode_key_fields(domain, fields))
}

// Derives a cache key from a domain tag and byte fields.
function stage1_cache_key_from_bytes_fields(domain: string, fields: [Bytes]) -> string {
    return sha256.hex(stage1_cache_encode_key_bytes_fields(domain, fields))
}

// ---------------------------------------------------------------- entry metadata

function stage1_cache_entry_validate(entry: Stage1CacheEntry) -> Result<unit, Stage1CacheError> {
    if entry.format_version != STAGE1_CACHE_FORMAT_VERSION then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_unsupported_format,
            message: "unsupported cache entry format version " + string(entry.format_version)
                + " (expected " + string(STAGE1_CACHE_FORMAT_VERSION) + ")"))
    }
    when stage1_cache_validate_kind(entry.kind) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_validate_key(entry.key) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_validate_hash(entry.content_hash) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if entry.size < 0 then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "cache entry size must not be negative"))
    }
    return Result.ok(value: ())
}

// Builds and validates metadata at the current format version.
function stage1_cache_entry_new(kind: string, key: string, content_hash: string, size: integer) -> Result<Stage1CacheEntry, Stage1CacheError> {
    let entry = Stage1CacheEntry(
        format_version: STAGE1_CACHE_FORMAT_VERSION,
        kind: kind,
        key: key,
        content_hash: content_hash,
        size: size)
    when stage1_cache_entry_validate(entry) is {
        Result.ok(value: _) => { return Result.ok(value: entry) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_invalid_argument,
        message: "unreachable"))
}

// Deterministic canonical text for an entry.  Validates the entry first.
function stage1_cache_entry_serialize(entry: Stage1CacheEntry) -> Result<string, Stage1CacheError> {
    when stage1_cache_entry_validate(entry) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable out = new_string_builder()
    out.append("x-stage1-cache-entry ")
    out.append(string(entry.format_version))
    out.append("\nkind ")
    out.append(entry.kind)
    out.append("\nkey ")
    out.append(entry.key)
    out.append("\nhash ")
    out.append(entry.content_hash)
    out.append("\nsize ")
    out.append(string(entry.size))
    out.append("\n")
    return Result.ok(value: out.to_string())
}

function stage1_cache_parse_size(text: string) -> Option<integer> {
    let length = text.length()
    if length == 0 then {
        return Option.none
    }
    if length > 1 and text[0] == '0' then {
        return Option.none
    }
    let mutable value = 0
    let mutable i = 0
    while i < length {
        let code = text[i] as integer
        if code < 48 or code > 57 then {
            return Option.none
        }
        let digit = code - 48
        if value > (9223372036854775807 - digit) / 10 then {
            return Option.none
        }
        value = value * 10 + digit
        i += 1
    }
    return Option.some(value: value)
}

function stage1_cache_line_value(line: string, prefix: string) -> Option<string> {
    if not strings.starts_with(line, prefix) then {
        return Option.none
    }
    let start = prefix.length()
    return Option.some(value: line[from start until line.length()])
}

function stage1_cache_required_field(line: string, prefix: string, field_name: string) -> Result<string, Stage1CacheError> {
    when stage1_cache_line_value(line, prefix) is {
        Option.some(value: value) => { return Result.ok(value: value) }
        Option.none => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache metadata: missing `" + field_name + "` field"))
        }
    }
}

// Parses the canonical metadata text.  Missing/extra lines, malformed fields
// and out-of-range values report `cache_corrupt`; unknown versions report
// `cache_unsupported_format`.
function stage1_cache_entry_parse(text: string) -> Result<Stage1CacheEntry, Stage1CacheError> {
    let lines = strings.lines(text)
    if lines.length() != 5 then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "invalid cache metadata: expected 5 lines, got " + string(lines.length())))
    }
    let header_prefix = "x-stage1-cache-entry "
    if not strings.starts_with(lines[0], header_prefix) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "invalid cache metadata: missing `x-stage1-cache-entry` header"))
    }
    let version_text = lines[0][from header_prefix.length() until lines[0].length()]
    if version_text != string(STAGE1_CACHE_FORMAT_VERSION) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_unsupported_format,
            message: "unsupported cache entry format version `" + version_text
                + "` (expected `" + string(STAGE1_CACHE_FORMAT_VERSION) + "`)"))
    }
    let mutable kind = ""
    when stage1_cache_required_field(lines[1], "kind ", "kind") is {
        Result.ok(value: value) => { kind = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable key = ""
    when stage1_cache_required_field(lines[2], "key ", "key") is {
        Result.ok(value: value) => { key = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable content_hash = ""
    when stage1_cache_required_field(lines[3], "hash ", "hash") is {
        Result.ok(value: value) => { content_hash = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable size_text = ""
    when stage1_cache_required_field(lines[4], "size ", "size") is {
        Result.ok(value: value) => { size_text = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable size = 0
    when stage1_cache_parse_size(size_text) is {
        Option.some(value: parsed) => { size = parsed }
        Option.none => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache metadata: invalid `size` field `" + size_text + "`"))
        }
    }
    let entry = Stage1CacheEntry(
        format_version: STAGE1_CACHE_FORMAT_VERSION,
        kind: kind,
        key: key,
        content_hash: content_hash,
        size: size)
    when stage1_cache_entry_validate(entry) is {
        Result.ok(value: _) => { return Result.ok(value: entry) }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache metadata: " + e.message))
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_corrupt,
        message: "invalid cache metadata"))
}

// ---------------------------------------------------------------- filesystem layout

// Returns `<root>/<kind>/<key>` after validating the root, kind and key.
function stage1_cache_dir(root: string, kind: string, key: string) -> Result<string, Stage1CacheError> {
    if root == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "cache root must not be empty"))
    }
    when stage1_cache_validate_kind(kind) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_validate_key(key) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: path.join([root, kind, key]))
}

function stage1_cache_data_path(dir: string) -> string {
    return path.join([dir, "content.bin"])
}

function stage1_cache_metadata_path(dir: string) -> string {
    return path.join([dir, "entry.meta"])
}

// True only when both metadata and content files exist as regular files.
// This does not parse or verify the entry; use `stage1_cache_read_entry` or
// `stage1_cache_read_bytes` for verification.
function stage1_cache_has_entry(root: string, kind: string, key: string) -> boolean {
    when stage1_cache_dir(root, kind, key) is {
        Result.ok(value: dir) => {
            let meta_path = stage1_cache_metadata_path(dir)
            let data_path = stage1_cache_data_path(dir)
            return filesystem.is_file(meta_path) and filesystem.is_file(data_path)
        }
        Result.error(problem: _) => { return false }
    }
    return false
}

// ---------------------------------------------------------------- atomic-ish files

function stage1_cache_temp_path(dir: string, stem: string) -> string {
    return path.join([
        dir,
        ".tmp-" + stem + "-" + string(os.process_id()) + "-" + string(time.monotonic().nanoseconds)])
}

function stage1_cache_remove_quietly(file_path: string) {
    when filesystem.remove_file(file_path) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stage1_cache_publish(tmp_path: string, dest_path: string, label: string) -> Result<unit, Stage1CacheError> {
    when filesystem.rename(tmp_path, dest_path) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: first) => {
            let mutable destination_exists = false
            when first.kind is {
                ErrorKind.already_exists => { destination_exists = true }
                _ => { }
            }
            if not destination_exists then {
                stage1_cache_remove_quietly(tmp_path)
                return Result.error(problem: stage1_cache_io_error(
                    label + " rename `" + tmp_path + "` to `" + dest_path + "`", first))
            }
            when filesystem.remove_file(dest_path) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => {
                    stage1_cache_remove_quietly(tmp_path)
                    return Result.error(problem: stage1_cache_io_error(
                        label + " remove existing `" + dest_path + "`", e))
                }
            }
            when filesystem.rename(tmp_path, dest_path) is {
                Result.ok(value: _) => { return Result.ok(value: ()) }
                Result.error(problem: e) => {
                    stage1_cache_remove_quietly(tmp_path)
                    return Result.error(problem: stage1_cache_io_error(
                        label + " rename `" + tmp_path + "` to `" + dest_path + "`", e))
                }
            }
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_io_failure,
                message: label + " failed to publish `" + dest_path + "`"))
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_io_failure,
        message: label + " failed to publish `" + dest_path + "`"))
}

function stage1_cache_write_file_atomic(dest_path: string, data: Bytes, label: string) -> Result<unit, Stage1CacheError> {
    let dir = path.directory_name(dest_path)
    let stem = path.base_name(dest_path)
    let tmp_path = stage1_cache_temp_path(dir, stem)
    when filesystem.write_bytes(tmp_path, data) is {
        Result.error(problem: e) => {
            stage1_cache_remove_quietly(tmp_path)
            return Result.error(problem: stage1_cache_io_error(
                label + " write temporary file `" + tmp_path + "`", e))
        }
        Result.ok(value: _) => { }
    }
    return stage1_cache_publish(tmp_path, dest_path, label)
}

// ---------------------------------------------------------------- write

// Writes `data` and its metadata for `(kind, key)` under `root`.  The entry
// content hash is computed from `data` and returned in the resulting metadata.
function stage1_cache_write_bytes(root: string, kind: string, key: string, data: Bytes) -> Result<Stage1CacheEntry, Stage1CacheError> {
    let mutable dir = ""
    when stage1_cache_dir(root, kind, key) is {
        Result.ok(value: value) => { dir = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let content_hash = stage1_cache_hash_bytes(data)
    let size = bytes.length(data)
    let mutable entry = Stage1CacheEntry(
        format_version: STAGE1_CACHE_FORMAT_VERSION,
        kind: kind,
        key: key,
        content_hash: content_hash,
        size: size)
    when stage1_cache_entry_new(kind, key, content_hash, size) is {
        Result.ok(value: value) => { entry = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable meta_text = ""
    when stage1_cache_entry_serialize(entry) is {
        Result.ok(value: value) => { meta_text = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when filesystem.create_directories(dir) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "create cache directory `" + dir + "`", e))
        }
    }
    when stage1_cache_write_file_atomic(stage1_cache_data_path(dir), data, "cache content") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_write_file_atomic(stage1_cache_metadata_path(dir), bytes.from_string(meta_text), "cache metadata") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: entry)
}

// Writes UTF-8 text (byte-exact, no BOM or newline translation).
function stage1_cache_write_text(root: string, kind: string, key: string, text: string) -> Result<Stage1CacheEntry, Stage1CacheError> {
    return stage1_cache_write_bytes(root, kind, key, bytes.from_string(text))
}

// ---------------------------------------------------------------- read + verify

// Reads and validates only the entry metadata.  Missing metadata reports
// `cache_missing`; mismatched kind/key or malformed metadata reports
// `cache_corrupt`.
function stage1_cache_read_entry(root: string, kind: string, key: string) -> Result<Stage1CacheEntry, Stage1CacheError> {
    let mutable dir = ""
    when stage1_cache_dir(root, kind, key) is {
        Result.ok(value: value) => { dir = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let meta_path = stage1_cache_metadata_path(dir)
    if not filesystem.exists(meta_path) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_missing,
            message: "cache entry not found: kind `" + kind + "` key `" + key
                + "` (missing metadata `" + meta_path + "`)"))
    }
    let mutable text = ""
    when filesystem.read_text(meta_path) is {
        Result.ok(value: value) => { text = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "read cache metadata `" + meta_path + "`", e))
        }
    }
    let mutable entry = Stage1CacheEntry(
        format_version: STAGE1_CACHE_FORMAT_VERSION,
        kind: kind,
        key: key,
        content_hash: "",
        size: 0)
    when stage1_cache_entry_parse(text) is {
        Result.ok(value: value) => { entry = value }
        Result.error(problem: e) => {
            return Result.error(problem: Stage1CacheError(
                kind: e.kind,
                message: e.message + " in `" + meta_path + "`"))
        }
    }
    if entry.kind != kind or entry.key != key then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "cache metadata `" + meta_path + "` does not match requested entry: found kind `"
                + entry.kind + "` key `" + entry.key + "`, expected kind `" + kind + "` key `" + key + "`"))
    }
    return Result.ok(value: entry)
}

// Reads content and verifies it against the stored metadata and, when
// non-empty, `expected_hash`.  Detects missing entries (`cache_missing`),
// incomplete entries, truncated content (size mismatch), modified content
// (SHA-256 mismatch) and metadata hash disagreements (`cache_corrupt`).
// An empty `expected_hash` verifies against the metadata hash only.
function stage1_cache_read_bytes(root: string, kind: string, key: string, expected_hash: string = "") -> Result<Bytes, Stage1CacheError> {
    let mutable dir = ""
    when stage1_cache_dir(root, kind, key) is {
        Result.ok(value: value) => { dir = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if expected_hash != "" then {
        when stage1_cache_validate_hash(expected_hash) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let mutable entry = Stage1CacheEntry(
        format_version: STAGE1_CACHE_FORMAT_VERSION,
        kind: kind,
        key: key,
        content_hash: "",
        size: 0)
    when stage1_cache_read_entry(root, kind, key) is {
        Result.ok(value: value) => { entry = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if expected_hash != "" and entry.content_hash != expected_hash then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "cache entry hash mismatch for kind `" + kind + "` key `" + key
                + "`: metadata has `" + entry.content_hash + "`, expected `" + expected_hash + "`"))
    }
    let data_path = stage1_cache_data_path(dir)
    if not filesystem.exists(data_path) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "cache entry is incomplete: content file `" + data_path + "` does not exist"))
    }
    let mutable data = bytes.new()
    when filesystem.read_bytes(data_path) is {
        Result.ok(value: value) => { data = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "read cache content `" + data_path + "`", e))
        }
    }
    let actual_size = bytes.length(data)
    if actual_size != entry.size then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "cache entry size mismatch for `" + data_path + "`: metadata says "
                + string(entry.size) + " bytes, file has " + string(actual_size)
                + " bytes (truncated or corrupt content)"))
    }
    let actual_hash = stage1_cache_hash_bytes(data)
    if actual_hash != entry.content_hash then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "cache entry content hash mismatch for `" + data_path + "`: metadata has `"
                + entry.content_hash + "`, computed `" + actual_hash + "` (corrupt content)"))
    }
    if expected_hash != "" and actual_hash != expected_hash then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "cache entry content hash mismatch for `" + data_path + "`: expected `"
                + expected_hash + "`, computed `" + actual_hash + "`"))
    }
    return Result.ok(value: data)
}

// Reads verified content and decodes it as UTF-8 text.  Invalid UTF-8 stored
// in an entry is reported as `cache_corrupt`.
function stage1_cache_read_text(root: string, kind: string, key: string, expected_hash: string = "") -> Result<string, Stage1CacheError> {
    let mutable data = bytes.new()
    when stage1_cache_read_bytes(root, kind, key, expected_hash) is {
        Result.ok(value: value) => { data = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when bytes.to_string(data) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "cache entry is not valid UTF-8: " + e.message))
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_corrupt,
        message: "cache entry is not valid UTF-8"))
}

// ---------------------------------------------------------------- incremental compilation cache

constant STAGE1_CACHE_INCREMENTAL_DOMAIN = "stage1-incremental-v1"

choice Stage1IncrementalLookupStatus {
    lookup_hit,
    lookup_miss,
    lookup_corrupt,
}

// Inputs that fully determine an incremental compilation cache key.  `flags`
// is an ordered list of canonical flag strings; its count is encoded in the
// key so an empty list and a list containing an empty string (rejected by
// validation) cannot collide.
record Stage1IncrementalKeyInput {
    compiler_build_id: string,
    source_hash: string,
    profile: string,
    target: string,
    flags: [string],
}

// Caller-owned incremental cache handle.  The statistics fields are mutated
// by store/load operations that take `mutable cache`.
record Stage1IncrementalCache {
    root: string,
    kind: string,
    hits: integer,
    misses: integer,
    corruptions: integer,
    writes: integer,
}

record Stage1IncrementalCacheStats {
    hits: integer,
    misses: integer,
    corruptions: integer,
    writes: integer,
    lookups: integer,
}

record Stage1IncrementalDiagnostic {
    status: Stage1IncrementalLookupStatus,
    kind: string,
    key: string,
    entry_path: string,
    message: string,
}

record Stage1IncrementalLookupBytes {
    diagnostic: Stage1IncrementalDiagnostic,
    payload: Option<Bytes>,
}

record Stage1IncrementalLookupText {
    diagnostic: Stage1IncrementalDiagnostic,
    payload: Option<string>,
}

record Stage1IncrementalStoreResult {
    key: string,
    entry: Stage1CacheEntry,
    entry_path: string,
}

// ---------------------------------------------------------------- incremental validation

function stage1_cache_incremental_input_validate(input: Stage1IncrementalKeyInput) -> Result<unit, Stage1CacheError> {
    if input.compiler_build_id == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "incremental cache key: compiler build id must not be empty"))
    }
    when stage1_cache_validate_hash(input.source_hash) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_invalid_argument,
                message: "incremental cache key: source hash must be "
                    + string(STAGE1_CACHE_HASH_HEX_SIZE)
                    + " lowercase hexadecimal characters"))
        }
    }
    if input.profile == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "incremental cache key: profile must not be empty"))
    }
    if input.target == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "incremental cache key: target must not be empty"))
    }
    let mutable i = 0
    while i < input.flags.length() {
        if input.flags[i] == "" then {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_invalid_argument,
                message: "incremental cache key: flag at index " + string(i)
                    + " must not be empty"))
        }
        i += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- incremental keys

function stage1_cache_incremental_key_field_list(input: Stage1IncrementalKeyInput) -> [string] {
    let mutable fields: [string] = [
        input.compiler_build_id,
        input.source_hash,
        input.profile,
        input.target,
        string(input.flags.length())]
    let mutable i = 0
    while i < input.flags.length() {
        fields.push(input.flags[i])
        i += 1
    }
    return fields
}

// Deterministic 64-character lowercase hex cache key for `input`.
function stage1_cache_incremental_key_from(input: Stage1IncrementalKeyInput) -> string {
    return stage1_cache_key_from_fields(
        STAGE1_CACHE_INCREMENTAL_DOMAIN,
        stage1_cache_incremental_key_field_list(input))
}

// Tuple convenience wrapper for `incremental_key_from`; does not validate
// the inputs (use `incremental_key_checked` for validated keys).
function stage1_cache_incremental_key(compiler_build_id: string, source_hash: string, profile: string, target: string, flags: [string]) -> string {
    return stage1_cache_incremental_key_from(Stage1IncrementalKeyInput(
        compiler_build_id: compiler_build_id,
        source_hash: source_hash,
        profile: profile,
        target: target,
        flags: flags))
}

// Validates `input` and returns its key, or a clear invalid-argument error.
function stage1_cache_incremental_key_checked(input: Stage1IncrementalKeyInput) -> Result<string, Stage1CacheError> {
    when stage1_cache_incremental_input_validate(input) is {
        Result.ok(value: _) => {
            return Result.ok(value: stage1_cache_incremental_key_from(input))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_invalid_argument,
        message: "unreachable"))
}

// ---------------------------------------------------------------- incremental cache handle

// Creates a cache handle for caller-provided root and kind.  No directories
// are created until the first successful store.
function stage1_cache_incremental_cache_new(root: string, kind: string) -> Result<Stage1IncrementalCache, Stage1CacheError> {
    if root == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "incremental cache root must not be empty"))
    }
    when stage1_cache_validate_kind(kind) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: Stage1IncrementalCache(
        root: root,
        kind: kind,
        hits: 0,
        misses: 0,
        corruptions: 0,
        writes: 0))
}

function stage1_cache_incremental_status_text(status: Stage1IncrementalLookupStatus) -> string {
    when status is {
        Stage1IncrementalLookupStatus.lookup_hit => { return "hit" }
        Stage1IncrementalLookupStatus.lookup_miss => { return "miss" }
        Stage1IncrementalLookupStatus.lookup_corrupt => { return "corrupt" }
    }
    return "unknown"
}

// Single stable line describing a lookup result.
function stage1_cache_incremental_diagnostic_text(diag: Stage1IncrementalDiagnostic) -> string {
    return "lookup " + stage1_cache_incremental_status_text(diag.status) +
        " kind=" + diag.kind +
        " key=" + diag.key +
        " path=" + diag.entry_path +
        " message=" + diag.message
}

// Snapshot of the handle's hit/miss/corruption/write counters.
function stage1_cache_incremental_stats(cache: Stage1IncrementalCache) -> Stage1IncrementalCacheStats {
    return Stage1IncrementalCacheStats(
        hits: cache.hits,
        misses: cache.misses,
        corruptions: cache.corruptions,
        writes: cache.writes,
        lookups: cache.hits + cache.misses)
}

// Stable one-line stats summary:
// `hits <hits> misses <misses> corruptions <corruptions> writes <writes> lookups <lookups>`.
function stage1_cache_incremental_stats_text(stats: Stage1IncrementalCacheStats) -> string {
    return "hits " + string(stats.hits) +
        " misses " + string(stats.misses) +
        " corruptions " + string(stats.corruptions) +
        " writes " + string(stats.writes) +
        " lookups " + string(stats.lookups)
}

// Validated entry directory `<root>/<kind>/<key>` derived from `input`.
function stage1_cache_incremental_entry_dir(cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<string, Stage1CacheError> {
    let mutable key = ""
    when stage1_cache_incremental_key_checked(input) is {
        Result.ok(value: value) => { key = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_cache_dir(cache.root, cache.kind, key)
}

// ---------------------------------------------------------------- incremental store

// Stores raw bytes under the key derived from `input`.  Existing entries for
// the same key are overwritten atomically-ish via the generic write helpers.
function stage1_cache_incremental_store_bytes(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, data: Bytes) -> Result<Stage1IncrementalStoreResult, Stage1CacheError> {
    let mutable key = ""
    when stage1_cache_incremental_key_checked(input) is {
        Result.ok(value: value) => { key = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable entry_dir = ""
    when stage1_cache_dir(cache.root, cache.kind, key) is {
        Result.ok(value: value) => { entry_dir = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_write_bytes(cache.root, cache.kind, key, data) is {
        Result.ok(value: written) => {
            cache.writes += 1
            return Result.ok(value: Stage1IncrementalStoreResult(
                key: key,
                entry: written,
                entry_path: entry_dir))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_io_failure,
        message: "incremental store bytes: unreachable"))
}

// Stores UTF-8 text byte-exactly (no BOM or newline translation).
function stage1_cache_incremental_store_text(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, text: string) -> Result<Stage1IncrementalStoreResult, Stage1CacheError> {
    return stage1_cache_incremental_store_bytes(cache, input, bytes.from_string(text))
}

// ---------------------------------------------------------------- incremental load

// Builds a corrupt-miss diagnostic, counts a miss and a corruption, and
// best-effort removes the corrupt entry directory so the next store starts
// from a clean state.
function stage1_cache_incremental_corrupt_diagnostic(mutable cache: Stage1IncrementalCache, key: string, entry_dir: string, base_message: string) -> Stage1IncrementalDiagnostic {
    cache.misses += 1
    cache.corruptions += 1
    let mutable message = base_message
    if filesystem.exists(entry_dir) then {
        when filesystem.remove_all(entry_dir) is {
            Result.ok(value: _) => {
                message = message + " (corrupt entry removed)"
            }
            Result.error(problem: cleanup) => {
                message = message + " (corrupt entry cleanup failed: " + cleanup.message + ")"
            }
        }
    }
    return Stage1IncrementalDiagnostic(
        status: Stage1IncrementalLookupStatus.lookup_corrupt,
        kind: cache.kind,
        key: key,
        entry_path: entry_dir,
        message: message)
}

// Loads raw bytes and verifies metadata, size and SHA-256.  Missing and
// corrupt entries are returned as `Result.ok` with `payload: Option.none` and
// a diagnostic (`lookup_miss` / `lookup_corrupt`); corrupt entries are purged.
// Invalid arguments and I/O failures return `Result.error`.
function stage1_cache_incremental_load_bytes(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<Stage1IncrementalLookupBytes, Stage1CacheError> {
    let mutable key = ""
    when stage1_cache_incremental_key_checked(input) is {
        Result.ok(value: value) => { key = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable entry_dir = ""
    when stage1_cache_dir(cache.root, cache.kind, key) is {
        Result.ok(value: value) => { entry_dir = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_read_bytes(cache.root, cache.kind, key) is {
        Result.ok(value: data) => {
            cache.hits += 1
            let diag = Stage1IncrementalDiagnostic(
                status: Stage1IncrementalLookupStatus.lookup_hit,
                kind: cache.kind,
                key: key,
                entry_path: entry_dir,
                message: "verified cache hit")
            return Result.ok(value: Stage1IncrementalLookupBytes(
                diagnostic: diag,
                payload: Option.some(value: data)))
        }
        Result.error(problem: e) => {
            when e.kind is {
                Stage1CacheErrorKind.cache_missing => {
                    cache.misses += 1
                    let diag = Stage1IncrementalDiagnostic(
                        status: Stage1IncrementalLookupStatus.lookup_miss,
                        kind: cache.kind,
                        key: key,
                        entry_path: entry_dir,
                        message: e.message)
                    return Result.ok(value: Stage1IncrementalLookupBytes(
                        diagnostic: diag,
                        payload: Option.none))
                }
                Stage1CacheErrorKind.cache_corrupt => {
                    let diag = stage1_cache_incremental_corrupt_diagnostic(
                        cache, key, entry_dir, e.message)
                    return Result.ok(value: Stage1IncrementalLookupBytes(
                        diagnostic: diag,
                        payload: Option.none))
                }
                Stage1CacheErrorKind.cache_unsupported_format => {
                    let diag = stage1_cache_incremental_corrupt_diagnostic(
                        cache, key, entry_dir, e.message)
                    return Result.ok(value: Stage1IncrementalLookupBytes(
                        diagnostic: diag,
                        payload: Option.none))
                }
                _ => { return Result.error(problem: e) }
            }
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_io_failure,
        message: "incremental load bytes: unreachable"))
}

// Loads verified content as UTF-8 text.  Invalid UTF-8 stored in an otherwise
// intact entry is treated and purged as a corrupt miss.
function stage1_cache_incremental_load_text(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<Stage1IncrementalLookupText, Stage1CacheError> {
    let mutable key = ""
    when stage1_cache_incremental_key_checked(input) is {
        Result.ok(value: value) => { key = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable entry_dir = ""
    when stage1_cache_dir(cache.root, cache.kind, key) is {
        Result.ok(value: value) => { entry_dir = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_read_text(cache.root, cache.kind, key) is {
        Result.ok(value: text) => {
            cache.hits += 1
            let diag = Stage1IncrementalDiagnostic(
                status: Stage1IncrementalLookupStatus.lookup_hit,
                kind: cache.kind,
                key: key,
                entry_path: entry_dir,
                message: "verified cache hit")
            return Result.ok(value: Stage1IncrementalLookupText(
                diagnostic: diag,
                payload: Option.some(value: text)))
        }
        Result.error(problem: e) => {
            when e.kind is {
                Stage1CacheErrorKind.cache_missing => {
                    cache.misses += 1
                    let diag = Stage1IncrementalDiagnostic(
                        status: Stage1IncrementalLookupStatus.lookup_miss,
                        kind: cache.kind,
                        key: key,
                        entry_path: entry_dir,
                        message: e.message)
                    return Result.ok(value: Stage1IncrementalLookupText(
                        diagnostic: diag,
                        payload: Option.none))
                }
                Stage1CacheErrorKind.cache_corrupt => {
                    let diag = stage1_cache_incremental_corrupt_diagnostic(
                        cache, key, entry_dir, e.message)
                    return Result.ok(value: Stage1IncrementalLookupText(
                        diagnostic: diag,
                        payload: Option.none))
                }
                Stage1CacheErrorKind.cache_unsupported_format => {
                    let diag = stage1_cache_incremental_corrupt_diagnostic(
                        cache, key, entry_dir, e.message)
                    return Result.ok(value: Stage1IncrementalLookupText(
                        diagnostic: diag,
                        payload: Option.none))
                }
                _ => { return Result.error(problem: e) }
            }
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_io_failure,
        message: "incremental load text: unreachable"))
}
