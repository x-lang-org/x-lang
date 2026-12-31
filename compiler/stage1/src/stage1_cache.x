// X stage1 self-hosting compiler: content-addressed cache helpers and
// incremental compilation cache layer (module stage1_cache)
//
// A small, deterministic cache layer for stage1 build artifacts.  It has no
// third-party dependencies and uses the pure-X SHA-256 implementation in
// `stdlib/core/data/sha256.x`.
//
// STATUS: LIBRARY ONLY (not imported by `stage1_main.x`).  The module is
// wired into `stage1_driver.x`, which exposes the pure-X driver API
// (`stage1_driver_cache_lookup` / `stage1_driver_cache_store` /
// `stage1_driver_cache_key`) for the `--cache` option; the CLI in
// `stage1_main.x` does not consume it yet.  No runtime-object, program-C or
// program-artifact cache is wired into the CLI, and `--no-cache`,
// `--incremental` and `--affected` are not implemented by this module.
//
// The incremental API below is generic: callers supply a
// `Stage1IncrementalKeyInput` (compiler build id, source hash, profile,
// target, flags) and store/load text or bytes under
// `<root>/<kind>/<key>/`.  Entries are verified against a SHA-256 metadata
// file on load; corrupt entries are reported as `lookup_corrupt` and can be
// purged with `stage1_cache_incremental_purge`.  The module has no
// third-party dependencies and uses the pure-X SHA-256 implementation in
// `stdlib/core/data/sha256.x`.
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
//                   later load/store; also raised when `input.meta` is
//                   missing, unparsable or disagrees with the requested key
//   lookup_invalidated  a recorded dependency hash no longer matches the
//                   dependency file on disk; payload none; misses += 1 and
//                   the stale entry directory is removed
//
// Persistent input metadata (`input.meta`, written beside `entry.meta` and
// `content.bin` on every incremental store) records the serialized
// `Stage1IncrementalInputMeta`: header `x-stage1-cache-input 1`, key, build
// id, source hash, profile, target, flags, and dependency `(name, hash)`
// pairs.  `incremental_store_*_with_deps` / `incremental_load_*_with_deps`
// extend the key domain with the sorted dependency list (`stage1-incremental-
// deps-v1`) and verify each dependency file hash on load;
// `incremental_invalidate` removes one entry, `incremental_purge` removes all
// key-shaped entries under `<root>/<kind>`, `incremental_has_entry` checks
// entry.meta + content.bin + input.meta consistency without loading the
// payload, and `incremental_read_input_meta` returns the persisted metadata.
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
import hex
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
    lookup_invalidated,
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

// One content dependency of an incremental cache entry.  `dep_name` is a
// file path (or logical dependency name) and `dep_hash` is its 64-character
// lowercase SHA-256 hex digest at store time.
record Stage1IncrementalDependency {
    dep_name: string,
    dep_hash: string,
}

// Persisted metadata for an incremental entry (`input.meta`): the key inputs
// that produced the entry key plus the dependency digests recorded at store
// time.  Stored alongside `entry.meta` and `content.bin`; verified on every
// load so stale or mismatched metadata is detected as corruption/invalidation.
record Stage1IncrementalInputMeta {
    im_key: string,
    im_build_id: string,
    im_source_hash: string,
    im_profile: string,
    im_target: string,
    im_flags: [string],
    im_deps: [Stage1IncrementalDependency],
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
        Stage1IncrementalLookupStatus.lookup_invalidated => { return "invalidated" }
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
// ---------------------------------------------------------------- incremental metadata

function stage1_cache_incremental_input_meta_path(dir: string) -> string {
    return path.join([dir, "input.meta"])
}

function stage1_cache_incremental_hex_field(text: string) -> string {
    return hex.encode(bytes.from_string(text))
}

function stage1_cache_incremental_unhex_field(text: string) -> Result<string, Stage1CacheError> {
    when hex.decode(text) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: decoded) => { return Result.ok(value: decoded) }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_cache_error(
                        kind: Stage1CacheErrorKind.cache_corrupt,
                        message: "invalid cache input metadata: " + e.message))
                }
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache input metadata hex field: " + e.message))
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_corrupt,
        message: "invalid cache input metadata"))
}

function stage1_cache_incremental_deps_validate(deps: [Stage1IncrementalDependency]) -> Result<unit, Stage1CacheError> {
    let mutable i = 0
    while i < deps.length() {
        let dep = deps[i]
        if dep.dep_name == "" then {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_invalid_argument,
                message: "incremental cache dependency at index " + string(i) + " must have a non-empty name"))
        }
        when stage1_cache_validate_hash(dep.dep_hash) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => {
                return Result.error(problem: stage1_cache_error(
                    kind: Stage1CacheErrorKind.cache_invalid_argument,
                    message: "incremental cache dependency `" + dep.dep_name
                        + "` hash must be " + string(STAGE1_CACHE_HASH_HEX_SIZE)
                        + " lowercase hexadecimal characters"))
            }
        }
        i += 1
    }
    return Result.ok(value: ())
}

// Key for an incremental entry with content dependencies.  With no
// dependencies this is exactly `incremental_key_from(input)`; otherwise the
// dependency list is folded into the length-prefixed key fields under the
// domain `stage1-incremental-deps-v1`.
function stage1_cache_incremental_key_with_deps(input: Stage1IncrementalKeyInput, deps: [Stage1IncrementalDependency]) -> string {
    if deps.length() == 0 then {
        return stage1_cache_incremental_key_from(input)
    }
    let mutable fields = stage1_cache_incremental_key_field_list(input)
    fields.push("deps")
    fields.push(string(deps.length()))
    let mutable i = 0
    while i < deps.length() {
        fields.push(deps[i].dep_name)
        fields.push(deps[i].dep_hash)
        i += 1
    }
    return stage1_cache_key_from_fields("stage1-incremental-deps-v1", fields)
}

function stage1_cache_incremental_key_with_deps_checked(input: Stage1IncrementalKeyInput, deps: [Stage1IncrementalDependency]) -> Result<string, Stage1CacheError> {
    when stage1_cache_incremental_input_validate(input) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_incremental_deps_validate(deps) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: stage1_cache_incremental_key_with_deps(input, deps))
}

function stage1_cache_incremental_input_meta_from(input: Stage1IncrementalKeyInput, key: string, deps: [Stage1IncrementalDependency]) -> Stage1IncrementalInputMeta {
    return Stage1IncrementalInputMeta(
        im_key: key,
        im_build_id: input.compiler_build_id,
        im_source_hash: input.source_hash,
        im_profile: input.profile,
        im_target: input.target,
        im_flags: input.flags,
        im_deps: deps)
}

function stage1_cache_incremental_input_meta_serialize(meta: Stage1IncrementalInputMeta) -> Result<string, Stage1CacheError> {
    when stage1_cache_validate_key(meta.im_key) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_validate_hash(meta.im_source_hash) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable out = new_string_builder()
    out.append("x-stage1-cache-input 1\n")
    out.append("key ")
    out.append(meta.im_key)
    out.append("\nbuild ")
    out.append(stage1_cache_incremental_hex_field(meta.im_build_id))
    out.append("\nsource ")
    out.append(meta.im_source_hash)
    out.append("\nprofile ")
    out.append(stage1_cache_incremental_hex_field(meta.im_profile))
    out.append("\ntarget ")
    out.append(stage1_cache_incremental_hex_field(meta.im_target))
    out.append("\nflags ")
    out.append(string(meta.im_flags.length()))
    out.append("\n")
    let mutable i = 0
    while i < meta.im_flags.length() {
        out.append("flag ")
        out.append(stage1_cache_incremental_hex_field(meta.im_flags[i]))
        out.append("\n")
        i += 1
    }
    out.append("deps ")
    out.append(string(meta.im_deps.length()))
    out.append("\n")
    i = 0
    while i < meta.im_deps.length() {
        out.append("dep ")
        out.append(stage1_cache_incremental_hex_field(meta.im_deps[i].dep_name))
        out.append(" ")
        out.append(meta.im_deps[i].dep_hash)
        out.append("\n")
        i += 1
    }
    return Result.ok(value: out.to_string())
}

function stage1_cache_incremental_input_meta_field(lines: [string], index: integer, prefix: string, field_name: string) -> Result<string, Stage1CacheError> {
    if index < 0 or index >= lines.length() then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "invalid cache input metadata: missing `" + field_name + "` field"))
    }
    when stage1_cache_line_value(lines[index], prefix) is {
        Option.some(value: value) => { return Result.ok(value: value) }
        Option.none => { }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_corrupt,
        message: "invalid cache input metadata: missing `" + field_name + "` field"))
}

function stage1_cache_incremental_input_meta_parse(text: string) -> Result<Stage1IncrementalInputMeta, Stage1CacheError> {
    let lines = strings.lines(text)
    if lines.length() < 8 then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "invalid cache input metadata: expected at least 8 lines, got " + string(lines.length())))
    }
    let header_prefix = "x-stage1-cache-input "
    if not strings.starts_with(lines[0], header_prefix) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "invalid cache input metadata: missing `x-stage1-cache-input` header"))
    }
    let version_text = lines[0][from header_prefix.length() until lines[0].length()]
    if version_text != "1" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_unsupported_format,
            message: "unsupported cache input metadata version `" + version_text + "` (expected `1`)"))
    }
    let mutable key = ""
    when stage1_cache_incremental_input_meta_field(lines, 1, "key ", "key") is {
        Result.ok(value: value) => { key = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable build_hex = ""
    when stage1_cache_incremental_input_meta_field(lines, 2, "build ", "build") is {
        Result.ok(value: value) => { build_hex = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable source_hash = ""
    when stage1_cache_incremental_input_meta_field(lines, 3, "source ", "source") is {
        Result.ok(value: value) => { source_hash = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable profile_hex = ""
    when stage1_cache_incremental_input_meta_field(lines, 4, "profile ", "profile") is {
        Result.ok(value: value) => { profile_hex = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable target_hex = ""
    when stage1_cache_incremental_input_meta_field(lines, 5, "target ", "target") is {
        Result.ok(value: value) => { target_hex = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable flags_text = ""
    when stage1_cache_incremental_input_meta_field(lines, 6, "flags ", "flags") is {
        Result.ok(value: value) => { flags_text = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable flag_count = 0
    when stage1_cache_parse_size(flags_text) is {
        Option.some(value: parsed) => { flag_count = parsed }
        Option.none => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache input metadata: invalid `flags` count `" + flags_text + "`"))
        }
    }
    let deps_index = 7 + flag_count
    if deps_index >= lines.length() then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "invalid cache input metadata: truncated flag list"))
    }
    let mutable deps_text = ""
    when stage1_cache_incremental_input_meta_field(lines, deps_index, "deps ", "deps") is {
        Result.ok(value: value) => { deps_text = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable dep_count = 0
    when stage1_cache_parse_size(deps_text) is {
        Option.some(value: parsed) => { dep_count = parsed }
        Option.none => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache input metadata: invalid `deps` count `" + deps_text + "`"))
        }
    }
    if lines.length() != deps_index + 1 + dep_count then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_corrupt,
            message: "invalid cache input metadata: expected " + string(deps_index + 1 + dep_count)
                + " lines, got " + string(lines.length())))
    }
    let mutable flags: [string] = []
    let mutable fi = 0
    while fi < flag_count {
        let mutable flag_hex = ""
        when stage1_cache_incremental_input_meta_field(lines, 7 + fi, "flag ", "flag") is {
            Result.ok(value: value) => { flag_hex = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        when stage1_cache_incremental_unhex_field(flag_hex) is {
            Result.ok(value: decoded) => { flags.push(decoded) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        fi += 1
    }
    let mutable deps: [Stage1IncrementalDependency] = []
    let mutable di = 0
    while di < dep_count {
        let line = lines[deps_index + 1 + di]
        let parts = strings.split(line, " ")
        if parts.length() != 3 or parts[0] != "dep" then {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache input metadata: malformed dependency line `" + line + "`"))
        }
        let mutable dep_name = ""
        when stage1_cache_incremental_unhex_field(parts[1]) is {
            Result.ok(value: decoded) => { dep_name = decoded }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        when stage1_cache_validate_hash(parts[2]) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => {
                return Result.error(problem: stage1_cache_error(
                    kind: Stage1CacheErrorKind.cache_corrupt,
                    message: "invalid cache input metadata: malformed dependency hash `" + parts[2] + "`"))
            }
        }
        deps.push(Stage1IncrementalDependency(dep_name: dep_name, dep_hash: parts[2]))
        di += 1
    }
    let mutable build_id = ""
    when stage1_cache_incremental_unhex_field(build_hex) is {
        Result.ok(value: decoded) => { build_id = decoded }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable profile = ""
    when stage1_cache_incremental_unhex_field(profile_hex) is {
        Result.ok(value: decoded) => { profile = decoded }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable target = ""
    when stage1_cache_incremental_unhex_field(target_hex) is {
        Result.ok(value: decoded) => { target = decoded }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_validate_key(key) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache input metadata: " + e.message))
        }
    }
    when stage1_cache_validate_hash(source_hash) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_corrupt,
                message: "invalid cache input metadata: " + e.message))
        }
    }
    return Result.ok(value: Stage1IncrementalInputMeta(
        im_key: key,
        im_build_id: build_id,
        im_source_hash: source_hash,
        im_profile: profile,
        im_target: target,
        im_flags: flags,
        im_deps: deps))
}

function stage1_cache_incremental_string_lists_equal(a: [string], b: [string]) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if a[i] != b[i] then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_cache_incremental_deps_equal(a: [Stage1IncrementalDependency], b: [Stage1IncrementalDependency]) -> boolean {
    if a.length() != b.length() then {
        return false
    }
    let mutable i = 0
    while i < a.length() {
        if a[i].dep_name != b[i].dep_name or a[i].dep_hash != b[i].dep_hash then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_cache_incremental_input_meta_matches(meta: Stage1IncrementalInputMeta, input: Stage1IncrementalKeyInput, key: string, deps: [Stage1IncrementalDependency]) -> boolean {
    if meta.im_key != key then {
        return false
    }
    if meta.im_build_id != input.compiler_build_id then {
        return false
    }
    if meta.im_source_hash != input.source_hash then {
        return false
    }
    if meta.im_profile != input.profile then {
        return false
    }
    if meta.im_target != input.target then {
        return false
    }
    if not stage1_cache_incremental_string_lists_equal(meta.im_flags, input.flags) then {
        return false
    }
    return stage1_cache_incremental_deps_equal(meta.im_deps, deps)
}

function stage1_cache_incremental_write_input_meta(entry_dir: string, meta: Stage1IncrementalInputMeta) -> Result<unit, Stage1CacheError> {
    let mutable meta_text = ""
    when stage1_cache_incremental_input_meta_serialize(meta) is {
        Result.ok(value: value) => { meta_text = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_cache_write_file_atomic(
        stage1_cache_incremental_input_meta_path(entry_dir),
        bytes.from_string(meta_text),
        "cache input metadata")
}

// ---------------------------------------------------------------- incremental store

// Stores raw bytes under the key derived from `input` and `deps`, and
// persists `input.meta` (key inputs + dependency digests) next to the entry
// metadata and content.
function stage1_cache_incremental_store_bytes_with_deps(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, deps: [Stage1IncrementalDependency], data: Bytes) -> Result<Stage1IncrementalStoreResult, Stage1CacheError> {
    let mutable key = ""
    when stage1_cache_incremental_key_with_deps_checked(input, deps) is {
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
            let meta = stage1_cache_incremental_input_meta_from(input, key, deps)
            when stage1_cache_incremental_write_input_meta(entry_dir, meta) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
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

function stage1_cache_incremental_store_bytes(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, data: Bytes) -> Result<Stage1IncrementalStoreResult, Stage1CacheError> {
    let mutable no_deps: [Stage1IncrementalDependency] = []
    return stage1_cache_incremental_store_bytes_with_deps(cache, input, no_deps, data)
}

// Stores UTF-8 text byte-exactly (no BOM or newline translation).
function stage1_cache_incremental_store_text_with_deps(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, deps: [Stage1IncrementalDependency], text: string) -> Result<Stage1IncrementalStoreResult, Stage1CacheError> {
    return stage1_cache_incremental_store_bytes_with_deps(cache, input, deps, bytes.from_string(text))
}

function stage1_cache_incremental_store_text(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, text: string) -> Result<Stage1IncrementalStoreResult, Stage1CacheError> {
    let mutable no_deps: [Stage1IncrementalDependency] = []
    return stage1_cache_incremental_store_text_with_deps(cache, input, no_deps, text)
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

// Verifies `input.meta` for an entry whose content already passed the
// entry.meta/content SHA-256 checks, then checks dependency freshness.
// Returns Ok(Some(diag)) when the entry must be treated as corrupt or
// invalidated (the entry directory has already been removed and counters
// updated), Ok(None) when the entry is valid, or Error for I/O failures.
function stage1_cache_incremental_verify_entry(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, deps: [Stage1IncrementalDependency], key: string, entry_dir: string) -> Result<Option<Stage1IncrementalDiagnostic>, Stage1CacheError> {
    let meta_path = stage1_cache_incremental_input_meta_path(entry_dir)
    if not filesystem.exists(meta_path) then {
        let diag = stage1_cache_incremental_corrupt_diagnostic(
            cache, key, entry_dir, "missing cache input metadata `" + meta_path + "`")
        return Result.ok(value: Option.some(value: diag))
    }
    let mutable text = ""
    when filesystem.read_text(meta_path) is {
        Result.ok(value: value) => { text = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "read cache input metadata `" + meta_path + "`", e))
        }
    }
    let mutable meta = Stage1IncrementalInputMeta(
        im_key: "", im_build_id: "", im_source_hash: "", im_profile: "",
        im_target: "", im_flags: [], im_deps: [])
    when stage1_cache_incremental_input_meta_parse(text) is {
        Result.ok(value: parsed) => { meta = parsed }
        Result.error(problem: e) => {
            let diag = stage1_cache_incremental_corrupt_diagnostic(
                cache, key, entry_dir, e.message + " in `" + meta_path + "`")
            return Result.ok(value: Option.some(value: diag))
        }
    }
    if not stage1_cache_incremental_input_meta_matches(meta, input, key, deps) then {
        let diag = stage1_cache_incremental_corrupt_diagnostic(
            cache, key, entry_dir, "cache input metadata mismatch in `" + meta_path + "`")
        return Result.ok(value: Option.some(value: diag))
    }
    let mutable di = 0
    while di < deps.length() {
        let dep = deps[di]
        if not stage1_cache_file_matches_hash(dep.dep_name, dep.dep_hash) then {
            let mutable message = "dependency `" + dep.dep_name + "` changed (expected " + dep.dep_hash + ")"
            if filesystem.exists(entry_dir) then {
                when filesystem.remove_all(entry_dir) is {
                    Result.ok(value: _) => {
                        message = message + " (stale entry removed)"
                    }
                    Result.error(problem: cleanup) => {
                        message = message + " (stale entry cleanup failed: " + cleanup.message + ")"
                    }
                }
            }
            cache.misses += 1
            let diag = Stage1IncrementalDiagnostic(
                status: Stage1IncrementalLookupStatus.lookup_invalidated,
                kind: cache.kind,
                key: key,
                entry_path: entry_dir,
                message: message)
            return Result.ok(value: Option.some(value: diag))
        }
        di += 1
    }
    return Result.ok(value: Option.none)
}

// Loads raw bytes and verifies metadata, size, SHA-256, persisted input
// metadata and dependency freshness.  Missing and corrupt entries are
// returned as `Result.ok` with `payload: Option.none` and a diagnostic
// (`lookup_miss` / `lookup_corrupt` / `lookup_invalidated`); corrupt and
// stale entries are purged.  Invalid arguments and I/O failures return
// `Result.error`.
function stage1_cache_incremental_load_bytes_with_deps(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, deps: [Stage1IncrementalDependency]) -> Result<Stage1IncrementalLookupBytes, Stage1CacheError> {
    let mutable key = ""
    when stage1_cache_incremental_key_with_deps_checked(input, deps) is {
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
            when stage1_cache_incremental_verify_entry(cache, input, deps, key, entry_dir) is {
                Result.ok(value: maybe_diag) => {
                    when maybe_diag is {
                        Option.some(value: diag) => {
                            return Result.ok(value: Stage1IncrementalLookupBytes(
                                diagnostic: diag,
                                payload: Option.none))
                        }
                        Option.none => { }
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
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

function stage1_cache_incremental_load_bytes(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<Stage1IncrementalLookupBytes, Stage1CacheError> {
    let mutable no_deps: [Stage1IncrementalDependency] = []
    return stage1_cache_incremental_load_bytes_with_deps(cache, input, no_deps)
}

// Loads verified content as UTF-8 text.  Invalid UTF-8 stored in an otherwise
// intact entry is treated and purged as a corrupt miss.
function stage1_cache_incremental_load_text_with_deps(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput, deps: [Stage1IncrementalDependency]) -> Result<Stage1IncrementalLookupText, Stage1CacheError> {
    let mutable key = ""
    when stage1_cache_incremental_key_with_deps_checked(input, deps) is {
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
            when stage1_cache_incremental_verify_entry(cache, input, deps, key, entry_dir) is {
                Result.ok(value: maybe_diag) => {
                    when maybe_diag is {
                        Option.some(value: diag) => {
                            return Result.ok(value: Stage1IncrementalLookupText(
                                diagnostic: diag,
                                payload: Option.none))
                        }
                        Option.none => { }
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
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

function stage1_cache_incremental_load_text(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<Stage1IncrementalLookupText, Stage1CacheError> {
    let mutable no_deps: [Stage1IncrementalDependency] = []
    return stage1_cache_incremental_load_text_with_deps(cache, input, no_deps)
}

// ---------------------------------------------------------------- invalidation / purge

// Removes the entry for `input` (no dependencies) if present.  Returns true
// when an entry directory was removed, false when there was nothing to remove.
function stage1_cache_incremental_invalidate(mutable cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<boolean, Stage1CacheError> {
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
    if not filesystem.exists(entry_dir) then {
        return Result.ok(value: false)
    }
    when filesystem.remove_all(entry_dir) is {
        Result.ok(value: _) => { return Result.ok(value: true) }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "remove cache entry `" + entry_dir + "`", e))
        }
    }
    return Result.ok(value: false)
}

// Removes every key-shaped entry directory under `<root>/<kind>` and returns
// the number of removed entries.
function stage1_cache_incremental_purge(mutable cache: Stage1IncrementalCache) -> Result<integer, Stage1CacheError> {
    if cache.root == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "incremental cache root must not be empty"))
    }
    when stage1_cache_validate_kind(cache.kind) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let kind_dir = path.join([cache.root, cache.kind])
    if not filesystem.exists(kind_dir) then {
        return Result.ok(value: 0)
    }
    let mutable entries: [DirEntry] = []
    when filesystem.list_directory(kind_dir) is {
        Result.ok(value: listed) => { entries = listed }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "list cache directory `" + kind_dir + "`", e))
        }
    }
    let mutable removed = 0
    let mutable i = 0
    while i < entries.length() {
        let entry = entries[i]
        if entry.is_directory and stage1_cache_is_lower_hex(entry.name, STAGE1_CACHE_KEY_HEX_SIZE) then {
            let entry_dir = path.join([kind_dir, entry.name])
            when filesystem.remove_all(entry_dir) is {
                Result.ok(value: _) => { removed += 1 }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_cache_io_error(
                        "remove cache entry `" + entry_dir + "`", e))
                }
            }
        }
        i += 1
    }
    return Result.ok(value: removed)
}

// True when a complete, metadata-consistent entry exists for `input` (no
// dependencies).  Corrupt or mismatched metadata reports false.
function stage1_cache_incremental_has_entry(cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<boolean, Stage1CacheError> {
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
    if not filesystem.is_file(stage1_cache_metadata_path(entry_dir)) then {
        return Result.ok(value: false)
    }
    if not filesystem.is_file(stage1_cache_data_path(entry_dir)) then {
        return Result.ok(value: false)
    }
    let meta_path = stage1_cache_incremental_input_meta_path(entry_dir)
    if not filesystem.is_file(meta_path) then {
        return Result.ok(value: false)
    }
    let mutable text = ""
    when filesystem.read_text(meta_path) is {
        Result.ok(value: value) => { text = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "read cache input metadata `" + meta_path + "`", e))
        }
    }
    when stage1_cache_incremental_input_meta_parse(text) is {
        Result.ok(value: meta) => {
            let mutable no_deps: [Stage1IncrementalDependency] = []
            return Result.ok(value: stage1_cache_incremental_input_meta_matches(meta, input, key, no_deps))
        }
        Result.error(problem: _) => { return Result.ok(value: false) }
    }
    return Result.ok(value: false)
}

// Reads and parses the persisted `input.meta` for `input` (no dependencies).
function stage1_cache_incremental_read_input_meta(cache: Stage1IncrementalCache, input: Stage1IncrementalKeyInput) -> Result<Stage1IncrementalInputMeta, Stage1CacheError> {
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
    let meta_path = stage1_cache_incremental_input_meta_path(entry_dir)
    if not filesystem.exists(meta_path) then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_missing,
            message: "cache input metadata not found: `" + meta_path + "`"))
    }
    let mutable text = ""
    when filesystem.read_text(meta_path) is {
        Result.ok(value: value) => { text = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_cache_io_error(
                "read cache input metadata `" + meta_path + "`", e))
        }
    }
    return stage1_cache_incremental_input_meta_parse(text)
}

// ---------------------------------------------------------------- backend-aware cache
//
// Backend artifact cache helpers used by the stage1 driver when `--cache` is
// enabled.  Keys isolate every semantic input of the cached artifact:
// compiler build id, source hash, canonical pipeline, profile, target,
// backend tag ("native" | "llvm" | "xir" | "legacy-c"), release flag and GC
// kind, plus an ordered flag list.  `force_rebuild` (`-a`) is a policy switch
// rather than a key field: a forced rebuild skips the lookup and overwrites
// the same entry so the next normal build observes the refreshed artifact.
// Content is stored as raw bytes (`content.bin`) so binary native images and
// text artifacts (LLVM IR, XIR, C23) share the same verified storage layer
// without injecting any C23 header.

constant STAGE1_CACHE_BACKEND_DOMAIN = "stage1-backend-v1"

function stage1_cache_normalize_backend_tag(raw: string) -> Option<string> {
    let tag = strings.to_ascii_lower(strings.trim(raw))
    if tag == "native" then {
        return Option.some(value: "native")
    }
    if tag == "llvm" or tag == "llvm-ir" or tag == "llvm_ir" then {
        return Option.some(value: "llvm")
    }
    if tag == "xir" then {
        return Option.some(value: "xir")
    }
    if tag == "legacy-c" or tag == "legacy_c" or tag == "c" or tag == "c23" then {
        return Option.some(value: "legacy-c")
    }
    return Option.none
}

function stage1_cache_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

// Canonical 64-character lowercase hex key for a backend artifact.  Every
// dimension is a separate length-prefixed field (backend tag, release flag,
// GC kind, build id, canonical pipeline, profile, target, source hash, flag
// count, then each flag), so changing any of them (including flag order or
// boundaries) changes the key.
function stage1_cache_compute_backend_key(
    compiler_build_id: string,
    source_hash: string,
    pipeline: string,
    profile: string,
    target: string,
    backend_tag: string,
    release: boolean,
    gc_kind: string,
    flags: [string]) -> Result<string, Stage1CacheError> {
    if compiler_build_id == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "backend cache key: compiler build id must not be empty"))
    }
    when stage1_cache_validate_hash(source_hash) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_invalid_argument,
                message: "backend cache key: source hash must be "
                    + string(STAGE1_CACHE_HASH_HEX_SIZE)
                    + " lowercase hexadecimal characters"))
        }
    }
    if pipeline == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "backend cache key: pipeline must not be empty"))
    }
    if profile == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "backend cache key: profile must not be empty"))
    }
    if target == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "backend cache key: target must not be empty"))
    }
    let mutable normalized = ""
    when stage1_cache_normalize_backend_tag(backend_tag) is {
        Option.some(value: tag) => { normalized = tag }
        Option.none => {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_invalid_argument,
                message: "backend cache key: backend tag `" + backend_tag
                    + "` must be one of native, llvm, xir, legacy-c"))
        }
    }
    if gc_kind == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "backend cache key: gc kind must not be empty"))
    }
    let mutable i = 0
    while i < flags.length() {
        if flags[i] == "" then {
            return Result.error(problem: stage1_cache_error(
                kind: Stage1CacheErrorKind.cache_invalid_argument,
                message: "backend cache key: flag at index " + string(i)
                    + " must not be empty"))
        }
        i += 1
    }
    let mutable fields: [string] = [
        "backend=" + normalized,
        "release=" + stage1_cache_bool_text(release),
        "gc=" + gc_kind,
        "build=" + compiler_build_id,
        "pipeline=" + pipeline,
        "profile=" + profile,
        "target=" + target,
        "source=" + source_hash,
        "flags=" + string(flags.length())]
    i = 0
    while i < flags.length() {
        fields.push("flag=" + flags[i])
        i += 1
    }
    return Result.ok(value: stage1_cache_key_from_fields(STAGE1_CACHE_BACKEND_DOMAIN, fields))
}

record Stage1CacheBytesLookup {
    bl_key: string,
    bl_status: string,
    bl_message: string,
    bl_payload: Option<Bytes>,
    bl_entry_path: string,
    bl_forced: boolean,
}

function stage1_cache_backend_entry_dir(root: string, kind: string, key: string) -> string {
    when stage1_cache_dir(root, kind, key) is {
        Result.ok(value: dir) => { return dir }
        Result.error(problem: _) => { return "" }
    }
    return ""
}

// Looks up a raw backend artifact.  Status is one of:
//   "hit"           verified entry, payload present
//   "miss"          no entry on disk
//   "corrupt"       metadata/content/hash verification failed (treated as a
//                   miss by callers, which then overwrite the entry)
//   "miss (forced)" `force_rebuild` was set: the lookup is skipped entirely and
//                   any existing entry is left for the following store to
//                   overwrite (never reports a hit).
// Invalid arguments and I/O failures are returned as `Result.error`.
function stage1_cache_lookup_bytes(
    root: string,
    kind: string,
    key: string,
    force_rebuild: boolean) -> Result<Stage1CacheBytesLookup, Stage1CacheError> {
    if root == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "backend cache lookup: root must not be empty"))
    }
    when stage1_cache_validate_kind(kind) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_cache_validate_key(key) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let entry_path = stage1_cache_backend_entry_dir(root, kind, key)
    if force_rebuild then {
        return Result.ok(value: Stage1CacheBytesLookup(
            bl_key: key,
            bl_status: "miss (forced)",
            bl_message: "forced rebuild: cache lookup skipped",
            bl_payload: Option.none,
            bl_entry_path: entry_path,
            bl_forced: true))
    }
    when stage1_cache_read_bytes(root, kind, key) is {
        Result.ok(value: data) => {
            return Result.ok(value: Stage1CacheBytesLookup(
                bl_key: key,
                bl_status: "hit",
                bl_message: "cache hit",
                bl_payload: Option.some(value: data),
                bl_entry_path: entry_path,
                bl_forced: false))
        }
        Result.error(problem: e) => {
            when e.kind is {
                Stage1CacheErrorKind.cache_invalid_argument => {
                    return Result.error(problem: e)
                }
                Stage1CacheErrorKind.cache_missing => {
                    return Result.ok(value: Stage1CacheBytesLookup(
                        bl_key: key,
                        bl_status: "miss",
                        bl_message: e.message,
                        bl_payload: Option.none,
                        bl_entry_path: entry_path,
                        bl_forced: false))
                }
                Stage1CacheErrorKind.cache_corrupt => {
                    return Result.ok(value: Stage1CacheBytesLookup(
                        bl_key: key,
                        bl_status: "corrupt",
                        bl_message: e.message,
                        bl_payload: Option.none,
                        bl_entry_path: entry_path,
                        bl_forced: false))
                }
                Stage1CacheErrorKind.cache_unsupported_format => {
                    return Result.ok(value: Stage1CacheBytesLookup(
                        bl_key: key,
                        bl_status: "corrupt",
                        bl_message: e.message,
                        bl_payload: Option.none,
                        bl_entry_path: entry_path,
                        bl_forced: false))
                }
                Stage1CacheErrorKind.cache_io_failure => {
                    return Result.error(problem: e)
                }
            }
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: stage1_cache_error(
        kind: Stage1CacheErrorKind.cache_io_failure,
        message: "backend cache lookup: unreachable"))
}

// Stores raw bytes for a backend artifact, overwriting any existing entry
// (refresh path for `force_rebuild`).  The entry metadata hash/size are
// recomputed and published with the content.
function stage1_cache_store_bytes(
    root: string,
    kind: string,
    key: string,
    data: Bytes) -> Result<Stage1CacheEntry, Stage1CacheError> {
    if root == "" then {
        return Result.error(problem: stage1_cache_error(
            kind: Stage1CacheErrorKind.cache_invalid_argument,
            message: "backend cache store: root must not be empty"))
    }
    return stage1_cache_write_bytes(root, kind, key, data)
}

function stage1_cache_store_text(
    root: string,
    kind: string,
    key: string,
    text: string) -> Result<Stage1CacheEntry, Stage1CacheError> {
    return stage1_cache_store_bytes(root, kind, key, bytes.from_string(text))
}
