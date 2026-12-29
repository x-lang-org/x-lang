// X stage1 runtime-core pure-X in-memory filesystem model (module stage1_xrt_fs)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X model
// of the `_runtime_fs_*` filesystem primitive family plus the stdlib
// `filesystem` module surface.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_fs_smoke.x`.  It performs NO real OS filesystem
// I/O, does not replace any C symbol, and does not change the compiler,
// runtime, or stdlib.
//
// Design constraints:
//   - Pure X source only; imports `bytes` (the stdlib Bytes boundary type),
//     `stage1_xrt` (shared byte/string/UTF-8 helpers and FNV-1a), and
//     `stage1_xrt_path` (lexical path normalization, decomposition, and
//     joining).  No `_runtime_*` calls, no C, no third-party dependencies.
//   - Deterministic: no clocks, randomness, hash-map iteration, locale, host
//     files, environment variables, process ids, or thread state.  Paths,
//     handles, timestamps, directory listings, snapshots, and error messages
//     depend only on the call sequence.
//   - No panics on invalid input: invalid arguments, invalid paths, bad
//     handles, read-only targets, missing parents, loops, and modeled size
//     limits return Result.error with a typed Stage1XrtFsError.  The C runtime
//     panics for some type/argument errors or returns host strerror text.
//   - Single-threaded; callers must mutate tables only through this API.
//
// Runtime / stdlib mapping table (all entries wired through the pure-X runtime assembly, Round 3):
//
//   C runtime primitive                          pure-X function
//   -------------------------------------------  -------------------------------------------
//   _runtime_fs_open(path, mode)                 stage1_xrt_fs.open / open_mode(table, path, ...)
//   _runtime_fs_read_all(path)                   stage1_xrt_fs.read_all(table, path)
//   _runtime_fs_write_all(path, bytes, append)   stage1_xrt_fs.write_all(table, path, data, append)
//   _runtime_fs_exists(path)                     stage1_xrt_fs.exists(table, path)
//   _runtime_fs_metadata(path)                   stage1_xrt_fs.metadata(table, path)
//   _runtime_fs_list_directory(path)             stage1_xrt_fs.list_directory(table, path)
//   _runtime_fs_create_directory(path)           stage1_xrt_fs.create_directory(table, path)
//   _runtime_fs_create_directories(path)         stage1_xrt_fs.create_directories(table, path)
//   _runtime_fs_remove_file(path)                stage1_xrt_fs.remove_file(table, path)
//   _runtime_fs_remove_directory(path)           stage1_xrt_fs.remove_directory(table, path)
//   _runtime_fs_rename(old, new)                 stage1_xrt_fs.rename(table, old, new)
//   _runtime_fs_temp_directory()                 stage1_xrt_fs.temp_directory(table)
//   _runtime_fs_symlink(target, link)            stage1_xrt_fs.symlink(table, target, link)
//   _runtime_fs_readlink(path)                   stage1_xrt_fs.readlink(table, path)
//   _runtime_fs_lstat(path)                      stage1_xrt_fs.lstat(table, path)
//   _runtime_fs_chmod(path, mode)                stage1_xrt_fs.chmod(table, path, mode)
//   _runtime_fs_truncate(path, size)             stage1_xrt_fs.truncate(table, path, size)
//   _runtime_fs_canonicalize(path)               stage1_xrt_fs.canonicalize(table, path)
//   _runtime_fs_absolute(path)                   stage1_xrt_fs.absolute(table, path)
//   _runtime_io_read/write/seek/tell/close on    stage1_xrt_fs.read/write/seek/tell/close
//     handles returned by _runtime_fs_open        (plus read_to_end/truncate_handle/flush/eof)
//   (stdlib filesystem.copy / remove_all)        stage1_xrt_fs.copy (single-file copy)
//   (stdlib temporary file/dir allocation)       stage1_xrt_fs.temporary_file / temporary_directory
//
// Model-only helpers (no C runtime counterpart):
//   table_new()                                  fresh filesystem with root "/" and "/tmp"
//   current_directory / set_current_directory    modeled working directory (default "/")
//   temp_directory / set_temp_directory          modeled temporary root (default "/tmp")
//   clock_ns(table)                              deterministic logical clock value
//   handle_info(table, handle)                   diagnostic snapshot of one handle slot
//   table_stats(table)                           lifetime counters and node/handle totals
//   verify(table)                                check all model invariants
//   snapshot(table) / snapshot_text / fingerprint deterministic sorted state dumps
//
// Error model and runtime status mapping:
//   Stage1XrtFsError carries `kind`, `status`, and `message`.  `status` uses
//   the runtime result status convention (`errors.from_runtime` expects
//   kind_code + 1), so it can be fed to `errors.from_runtime(status, message)`
//   directly:
//     kind                  status  runtime category
//     fs_not_found          1       not_found (ENOENT)
//     fs_permission_denied  2       permission_denied (EACCES/EPERM)
//     fs_already_exists     3       already_exists (EEXIST)
//     fs_invalid_input      4       invalid_input (EINVAL, invalid mode, NUL)
//     fs_invalid_data       5       invalid_data (non-UTF-8 read_text)
//     fs_out_of_range       6       out_of_range (ERANGE, path/size too large)
//     fs_io_failure         10      io_failure (ENOTDIR, EISDIR, ENOTEMPTY, ELOOP)
//     fs_invalid_state      11      invalid_state (closed/invalid handle, verify)
//   Messages are prefixed `stage1_xrt_fs: ` and use runtime-shaped operation
//   prefixes such as `filesystem.open: ...`, `filesystem.metadata: ...`,
//   `filesystem.truncate: ...`.  Runtime errno `strerror` text is replaced by
//   stable deterministic descriptions (for example `no such file or
//   directory`, `not a directory`, `file is read-only`).
//
// Path model:
//   - All node paths are normalized absolute POSIX-style paths (`/` separator,
//     no trailing slash except `/`, no `.`/`..`, no repeated separators, no
//     NUL).  Input paths are absolutized against the table's modeled working
//     directory and cleaned with `stage1_xrt_path` (style_posix), matching the
//     stdlib `filesystem.absolute_path` rule (`path.clean(path.join(...))`).
//   - Paths longer than MAX_PATH_BYTES (4096 UTF-8 bytes) return
//     `fs_out_of_range` (`path is too long`), mirroring the runtime status 6
//     path-too-long category.
//   - The root directory `/` always exists.  `/tmp` exists initially and is
//     the default modeled temporary root; it may be removed like any directory.
//   - Symbolic links store their target text verbatim (`readlink` returns it).
//     Relative targets are resolved against the link's parent directory;
//     intermediate and final components are followed where the operation
//     follows links (`metadata`, `exists`, `open`, `read_all`, `canonicalize`,
//     directory listings, etc.).  `lstat`, `readlink`, `rename` source, and
//     `remove_file` do not follow the final symlink.  Symlink chains are
//     bounded by MAX_SYMLINK_DEPTH (40); exceeding it returns `fs_io_failure`
//     (`too many symbolic links`).  Dangling symlinks are permitted and
//     resolve to a missing target path; `exists` is false and `metadata` /
//     `canonicalize` return `fs_not_found`.
//   - Node metadata is `{ path, kind, data, target, readonly, modified_ns }`.
//     File size is `data.length()`; directory size is 0; symlink size is the
//     UTF-8 byte length of its target.  `readonly` is modeled as a single
//     attribute (see `chmod`: bit 0200 = 128 clears it, matching the runtime's
//     `(mode & 0200) != 0` rule).
//
// Deterministic timestamps:
//   The table owns a logical clock starting at EPOCH_NS (1_000_000_000 ns) and
//   advancing by CLOCK_STEP_NS (1_000_000 ns) on every node mutation (node
//   creation, content write, truncate, rename of the moved node).  The clock
//   saturates at INT64_MAX instead of overflowing.  `modified_ns` is the clock
//   value at the node's last mutation; there is no wall clock or callback.
//
// Node, handle, and bounds model:
//   - Node ids are positive sequential integers starting at 1 (root = 1) and
//     are never reused.  Nodes live in a dense list; lookups are linear scans
//     (O(nodes)), suitable for a prototype, not a hot path.
//   - Handles are dense slots numbered FIRST_HANDLE..MAX_HANDLES (4..512),
//     mirroring the runtime's X_MAX_FILES slots with 1..3 reserved for stdio.
//     Closed slots are never reused; at most MAX_DYNAMIC_HANDLES (509)
//     handles can be opened over a table's lifetime.  A 510th open returns
//     `filesystem.open: too many open files` (status 10).
//   - A handle stores the node id (not the path), its own cursor `position`,
//     and read/write/append flags.  Renaming an open file therefore keeps the
//     handle valid; removing a node that has an open handle is refused with
//     `fs_permission_denied` (`file is open`), keeping every open handle
//     pointing at an existing file node.  Closed handles may refer to removed
//     nodes (their diagnostic path becomes empty).
//   - Cursor positions range 0..MAX_FILE_BYTES (1 GiB).  Seeking past the end
//     is allowed; writing at a position beyond the end zero-fills the gap;
//     reading at/past the end returns empty Bytes.  Writes, truncate growth,
//     and file creation larger than MAX_FILE_BYTES return `fs_out_of_range`.
//     Growing/zero-filling materializes ordinary list elements (no sparse
//     storage), so very large extensions are expensive.
//   - Nodes are capped at MAX_NODES (100000); exceeding the cap returns
//     `fs_out_of_range` (`too many nodes`).
//   - Append handles always write at the current end of file (ignoring the
//     cursor), then set the cursor to the new end.  An append handle starts
//     with its cursor at the end of the existing file.
//
// Error and operation semantics summary (runtime alignment and deviations):
//   open / open_mode
//     `open(table, path, read=true, write=false, append=false, create=false,
//     truncate=false, exclusive=false)` mirrors the stdlib
//     `filesystem.open` flag validation messages and mode selection:
//     append -> "a"/"a+", write+truncate -> "w"/"w+", write+create when the
//     file is missing -> "w"/"w+", otherwise write -> "r+".  Append takes
//     precedence over truncate.  Opening an existing read-only file for
//     writing (including append/truncate) returns `fs_permission_denied`.
//     `open_mode` accepts runtime-style mode strings made of `r`, `w`, `a`,
//     `+`, `b` (ignored, binary is the default), and `x` (exclusive create,
//     only with `w`); exactly one of `r`/`w`/`a` is required, length must be
//     below 14 bytes, and malformed combinations return `fs_invalid_input`
//     (`filesystem.open: invalid open mode`).  This is stricter than the C
//     runtime, which forwards any allowed character combination to fopen.
//     Handle capacity is checked before any create/truncate mutation, so a
//     full handle table leaves the filesystem unchanged (the C runtime may
//     truncate before failing slot allocation).
//   read / read_to_end / write / seek / tell / truncate_handle / flush /
//   close / eof / is_closed
//     Handle-based operations mirror `stage1_xrt_io` semantics: closed or
//     unused handles return status 11 (`filesystem.<op>: handle is closed or
//     invalid`); `close` distinguishes invalid range (status 11 `invalid
//     handle`) from unused/already-closed slots (`handle is already closed`);
//     `seek` treats whence 0 as SET, 1 as CUR, and any other value as END;
//     failed seeks leave the cursor unchanged; `eof` is true for invalid or
//     closed handles and for open files whose cursor is at/past the end.
//     Wrong access mode (write on a read-only handle, read on a write-only
//     handle) returns status 11 (`handle is not open for writing/reading`).
//     `read` validates max_bytes (1..MAX_READ_BYTES) before the handle check.
//     `truncate_handle` does not move the cursor.
//   read_all / write_all / truncate / copy / read_text / write_text
//     `write_all` creates the file (and parent-permitting) when missing,
//     truncates when append is false, appends when true.  `copy` copies the
//     target bytes of a regular file (following symlinks) to the destination
//     via the same write path; copying a directory is rejected.  `read_text`
//     returns `fs_invalid_data` (status 5) with `bytes.to_string: bytes are
//     not valid UTF-8` for non-UTF-8 file bytes; `write_text` encodes UTF-8.
//   create_directory / create_directories
//     `create_directory` requires an existing directory parent and fails with
//     `fs_already_exists` if any node (including a symlink) already occupies
//     the final path.  `create_directories` creates missing prefixes and
//     accepts an existing directory; an existing file at the final path gives
//     `fs_already_exists` and at an intermediate prefix gives `fs_io_failure`
//     (`not a directory`).  This is stricter than the C runtime's
//     create_directories loop, which ignores EEXIST even for files.
//   remove_file / remove_directory
//     `remove_file` removes files and symlinks (the link itself), rejects
//     directories, read-only nodes, and files with open handles.  Root cannot
//     be removed.  `remove_directory` removes only empty non-root
//     directories, rejects symlinks (no final follow), read-only directories,
//     and non-empty directories.
//   rename
//     Moves files, directories, and symlinks (source final symlink not
//     followed); descendant paths of a renamed directory are rewritten.
//     Existing destinations fail with `fs_already_exists` (Windows `_wrename`
//     behavior; POSIX rename overwrites).  Renaming root, renaming to root,
//     or moving a directory into its own subtree fails with `fs_invalid_input`.
//     Same-path rename is a successful no-op.
//   list_directory
//     Returns entries sorted by name (lexicographic scalar comparison) with
//     `{ name, is_file, is_directory, is_symlink }`; symlink entries have
//     is_file = is_directory = false and is_symlink = true.  The runtime order
//     is OS-dependent; this model sorts for determinism.
//   symlink / readlink / chmod / set_readonly
//     `symlink` rejects empty/NUL/too-long targets and existing link paths;
//     target existence is not required.  `readlink` returns the stored target
//     and fails `fs_invalid_input` (`path is not a symbolic link`) for
//     non-symlinks.  `chmod`/`set_readonly` follow symlinks and update the
//     `readonly` flag without changing mtime.
//   temporary_file / temporary_directory
//     Allocate unique paths under `temp_directory(table)` (default `/tmp`)
//     using the shared sequential counter `next_temp_id`:
//     `/tmp/x-tmp-<n>` (empty file) and `/tmp/x-tmpdir-<n>` (directory).
//     Unlike the stdlib, which embeds process id and monotonic time, the model
//     is purely sequential and deterministic.
//
// Modeled invariants (checked by verify):
//   - nodes is non-empty, node 0 is root "/" with id 1 and kind directory;
//     node count <= MAX_NODES; node ids are positive, unique, and below
//     next_node_id; paths are normalized absolute paths <= MAX_PATH_BYTES,
//     unique, and every non-root node's parent is an existing directory node.
//   - file nodes have empty target, data bytes in 0..255, and length <=
//     MAX_FILE_BYTES; directory nodes have empty data and target; symlink
//     nodes have empty data and a non-empty, NUL-free target <= MAX_PATH_BYTES.
//   - cwd and temp_root are normalized absolute paths that name existing
//     directory nodes.  clock_ns >= 0, next_node_id > 0, next_temp_id >= 1,
//     and every node modified_ns >= 0.
//   - handles length <= MAX_DYNAMIC_HANDLES; each handle has a positive node
//     id below next_node_id, position in 0..MAX_FILE_BYTES, at least one
//     access flag, append implies writable, and every open handle references
//     an existing file node.  Closed handles may reference removed nodes.
//   - Lifetime counters are non-negative and
//     files_created + directories_created + symlinks_created == creates.
//
// Explicit deviations and honest limits:
//   - Simulation only; wired into the pure-X runtime assembly (Round 3).  No host files are read or written and
//     handles cannot be passed to native code or `_runtime_*` builtins.
//     Backing X lists consume far more host memory than the modeled byte
//     counts.
//   - The model is POSIX-path shaped (one namespace, `/` root); it does not
//     model Windows drive letters, UNC roots, case-insensitive lookup, or
//     reserved device names.  Path cleaning uses `stage1_xrt_path` POSIX
//     rules; `\` is an ordinary filename character.
//   - There are no permission bits beyond a single read-only attribute, no
//     ownership, no hard links, no timestamps other than mtime, no file
//     locking, no concurrent mutation, and no durability/fsync semantics
//     (flush is a successful no-op).
//   - `open` cannot open directories, and handles are not inherited by copy
//     or rename (rename preserves the node id, so existing handles keep
//     working; copy creates an independent file).  Removing an open file is
//     refused instead of modeling POSIX unlink-while-open or Windows sharing
//     modes.
//   - `list_directory`, `snapshot`, and `verify` are linear in node count (and
//     verify is linear in total file bytes); intended for tests/debugging, not
//     performance-sensitive use.  `verify` detects direct record corruption
//     but does not prevent it.  Host memory exhaustion is not recoverable.

module stage1_xrt_fs

import bytes
import stage1_xrt
import stage1_xrt_path

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_FS_MAX_HANDLES = 512
constant STAGE1_XRT_FS_FIRST_HANDLE = 4
constant STAGE1_XRT_FS_MAX_DYNAMIC_HANDLES = 509
constant STAGE1_XRT_FS_MAX_READ_BYTES = 1073741824
constant STAGE1_XRT_FS_MAX_FILE_BYTES = 1073741824
constant STAGE1_XRT_FS_MAX_PATH_BYTES = 4096
constant STAGE1_XRT_FS_MAX_SYMLINK_DEPTH = 40
constant STAGE1_XRT_FS_MAX_NODES = 100000
constant STAGE1_XRT_FS_SEEK_SET = 0
constant STAGE1_XRT_FS_SEEK_CUR = 1
constant STAGE1_XRT_FS_SEEK_END = 2
constant STAGE1_XRT_FS_EPOCH_NS = 1000000000
constant STAGE1_XRT_FS_CLOCK_STEP_NS = 1000000
constant STAGE1_XRT_FS_INT64_MAX = 9223372036854775807
constant STAGE1_XRT_FS_INT64_MIN = -9223372036854775807 - 1

// ---------------------------------------------------------------- types

choice Stage1XrtFsKind {
    kind_file,
    kind_directory,
    kind_symlink,
}

choice Stage1XrtFsErrorKind {
    fs_not_found,
    fs_permission_denied,
    fs_already_exists,
    fs_invalid_input,
    fs_invalid_data,
    fs_out_of_range,
    fs_io_failure,
    fs_invalid_state,
}

record Stage1XrtFsError {
    kind: Stage1XrtFsErrorKind,
    status: integer,
    message: string,
}

// One filesystem node.  Fields are maintained by this module's API; treat
// them as read-only observers and mutate only through the public functions.
record Stage1XrtFsNode {
    id: integer,
    path: string,
    kind: Stage1XrtFsKind,
    data: [integer],
    target: string,
    readonly: boolean,
    modified_ns: integer,
}

// One handle slot (handle = index + FIRST_HANDLE).  `node_id` is the target
// file node; `position` is this handle's byte cursor.
record Stage1XrtFsHandle {
    node_id: integer,
    readable: boolean,
    writable: boolean,
    append: boolean,
    position: integer,
    closed: boolean,
}

// Filesystem table: dense node list (root first), dense handle slots, modeled
// working/temporary directories, logical clock, id allocators, and lifetime
// counters.
record Stage1XrtFsTable {
    nodes: [Stage1XrtFsNode],
    handles: [Stage1XrtFsHandle],
    cwd: string,
    temp_root: string,
    clock_ns: integer,
    next_node_id: integer,
    next_temp_id: integer,
    opens: integer,
    reads: integer,
    writes: integer,
    seeks: integer,
    tells: integer,
    closes: integer,
    read_alls: integer,
    write_alls: integer,
    truncates: integer,
    creates: integer,
    files_created: integer,
    directories_created: integer,
    symlinks_created: integer,
    removals: integer,
    renames: integer,
    copies: integer,
    bytes_read: integer,
    bytes_written: integer,
}

record Stage1XrtFsMetadata {
    path: string,
    size: integer,
    is_file: boolean,
    is_directory: boolean,
    is_symlink: boolean,
    readonly: boolean,
    modified_ns: integer,
    kind: Stage1XrtFsKind,
}

record Stage1XrtFsDirEntry {
    name: string,
    is_file: boolean,
    is_directory: boolean,
    is_symlink: boolean,
}

record Stage1XrtFsHandleInfo {
    handle: integer,
    node_id: integer,
    path: string,
    readable: boolean,
    writable: boolean,
    append: boolean,
    position: integer,
    closed: boolean,
}

record Stage1XrtFsStats {
    nodes: integer,
    files: integer,
    directories: integer,
    symlinks: integer,
    total_file_bytes: integer,
    handles_used: integer,
    handles_open: integer,
    handles_closed: integer,
    handles_available: integer,
    opens: integer,
    reads: integer,
    writes: integer,
    seeks: integer,
    tells: integer,
    closes: integer,
    read_alls: integer,
    write_alls: integer,
    truncates: integer,
    creates: integer,
    files_created: integer,
    directories_created: integer,
    symlinks_created: integer,
    removals: integer,
    renames: integer,
    copies: integer,
    bytes_read: integer,
    bytes_written: integer,
    clock_ns: integer,
    next_node_id: integer,
    next_temp_id: integer,
}

record Stage1XrtFsSnapshotEntry {
    path: string,
    kind: Stage1XrtFsKind,
    size: integer,
    readonly: boolean,
    modified_ns: integer,
    target: string,
}

// Internal resolution result: `path` is the normalized absolute path after
// following symlink components as requested; `index` is the node index or -1
// when missing; `existed` mirrors index >= 0.
record Stage1XrtFsResolution {
    path: string,
    index: integer,
    existed: boolean,
}

// Internal parent lookup result for a not-yet-existing child path.
record Stage1XrtFsParent {
    path: string,
    parent_path: string,
    parent_index: integer,
    name: string,
}

// ---------------------------------------------------------------- error helpers

function stage1_xrt_fs_internal_status_for_kind(kind: Stage1XrtFsErrorKind) -> integer {
    when kind is {
        Stage1XrtFsErrorKind.fs_not_found => { return 1 }
        Stage1XrtFsErrorKind.fs_permission_denied => { return 2 }
        Stage1XrtFsErrorKind.fs_already_exists => { return 3 }
        Stage1XrtFsErrorKind.fs_invalid_input => { return 4 }
        Stage1XrtFsErrorKind.fs_invalid_data => { return 5 }
        Stage1XrtFsErrorKind.fs_out_of_range => { return 6 }
        Stage1XrtFsErrorKind.fs_io_failure => { return 10 }
        Stage1XrtFsErrorKind.fs_invalid_state => { return 11 }
    }
    return 10
}

function stage1_xrt_fs_internal_error(kind: Stage1XrtFsErrorKind, detail: string) -> Stage1XrtFsError {
    return Stage1XrtFsError(
        kind: kind,
        status: stage1_xrt_fs_internal_status_for_kind(kind),
        message: "stage1_xrt_fs: " + detail)
}

function stage1_xrt_fs_internal_verify_fail(detail: string) -> Stage1XrtFsError {
    return stage1_xrt_fs_internal_error(
        Stage1XrtFsErrorKind.fs_invalid_state, "verify: " + detail)
}

// ---------------------------------------------------------------- kind helpers

function stage1_xrt_fs_internal_is_file(kind: Stage1XrtFsKind) -> boolean {
    when kind is {
        Stage1XrtFsKind.kind_file => { return true }
        Stage1XrtFsKind.kind_directory => { return false }
        Stage1XrtFsKind.kind_symlink => { return false }
    }
    return false
}

function stage1_xrt_fs_internal_is_directory(kind: Stage1XrtFsKind) -> boolean {
    when kind is {
        Stage1XrtFsKind.kind_file => { return false }
        Stage1XrtFsKind.kind_directory => { return true }
        Stage1XrtFsKind.kind_symlink => { return false }
    }
    return false
}

function stage1_xrt_fs_internal_is_symlink(kind: Stage1XrtFsKind) -> boolean {
    when kind is {
        Stage1XrtFsKind.kind_file => { return false }
        Stage1XrtFsKind.kind_directory => { return false }
        Stage1XrtFsKind.kind_symlink => { return true }
    }
    return false
}

function stage1_xrt_fs_internal_kind_char(kind: Stage1XrtFsKind) -> string {
    when kind is {
        Stage1XrtFsKind.kind_file => { return "f" }
        Stage1XrtFsKind.kind_directory => { return "d" }
        Stage1XrtFsKind.kind_symlink => { return "l" }
    }
    return "?"
}

// ---------------------------------------------------------------- generic helpers

function stage1_xrt_fs_internal_contains_nul(text: string) -> boolean {
    let count = text.length()
    let mutable index = 0
    while index < count {
        if (text[index] as integer) == 0 then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_fs_internal_node_size(node: Stage1XrtFsNode) -> integer {
    when node.kind is {
        Stage1XrtFsKind.kind_file => { return node.data.length() }
        Stage1XrtFsKind.kind_directory => { return 0 }
        Stage1XrtFsKind.kind_symlink => { return stage1_xrt.string_byte_length(node.target) }
    }
    return 0
}

function stage1_xrt_fs_internal_list_copy(values: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable index = 0
    while index < values.length() {
        out.push(values[index])
        index += 1
    }
    return out
}

function stage1_xrt_fs_internal_list_from_bytes(data: Bytes) -> [integer] {
    let count = bytes.length(data)
    let mutable out: [integer] = []
    let mutable index = 0
    while index < count {
        out.push(stage1_xrt.byte_at(data, index) & 255)
        index += 1
    }
    return out
}

function stage1_xrt_fs_internal_bytes_from_list(values: [integer], start: integer, count: integer) -> Bytes {
    let out = bytes.new(count)
    let mutable index = 0
    while index < count {
        bytes.append(out, values[start + index] & 255)
        index += 1
    }
    return out
}

// Returns a fresh list of `size` bytes: the existing prefix when shrinking,
// zero bytes appended when growing.  Caller enforces 0 <= size <=
// MAX_FILE_BYTES.
function stage1_xrt_fs_internal_resized_data(values: [integer], size: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable index = 0
    while index < size {
        if index < values.length() then {
            out.push(values[index] & 255)
        } else {
            out.push(0)
        }
        index += 1
    }
    return out
}

function stage1_xrt_fs_internal_tick(mutable table: Stage1XrtFsTable) -> integer {
    if table.clock_ns <= STAGE1_XRT_FS_INT64_MAX - STAGE1_XRT_FS_CLOCK_STEP_NS then {
        table.clock_ns += STAGE1_XRT_FS_CLOCK_STEP_NS
    } else {
        table.clock_ns = STAGE1_XRT_FS_INT64_MAX
    }
    return table.clock_ns
}

function stage1_xrt_fs_internal_find_node_index(table: Stage1XrtFsTable, path: string) -> integer {
    let mutable index = 0
    while index < table.nodes.length() {
        if table.nodes[index].path == path then {
            return index
        }
        index += 1
    }
    return -1
}

function stage1_xrt_fs_internal_find_node_by_id(table: Stage1XrtFsTable, node_id: integer) -> integer {
    let mutable index = 0
    while index < table.nodes.length() {
        if table.nodes[index].id == node_id then {
            return index
        }
        index += 1
    }
    return -1
}

function stage1_xrt_fs_internal_node_has_open_handle(table: Stage1XrtFsTable, node_id: integer) -> boolean {
    let mutable index = 0
    while index < table.handles.length() {
        let handle = table.handles[index]
        if not handle.closed and handle.node_id == node_id then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_fs_internal_handle_index(table: Stage1XrtFsTable, handle: integer) -> integer {
    if handle < STAGE1_XRT_FS_FIRST_HANDLE or handle > STAGE1_XRT_FS_MAX_HANDLES then {
        return -1
    }
    let index = handle - STAGE1_XRT_FS_FIRST_HANDLE
    if index < 0 or index >= table.handles.length() then {
        return -1
    }
    return index
}

function stage1_xrt_fs_internal_require_open_handle(table: Stage1XrtFsTable, handle: integer, op: string) -> Result<integer, Stage1XrtFsError> {
    let index = stage1_xrt_fs_internal_handle_index(table, handle)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is closed or invalid"))
    }
    if table.handles[index].closed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is closed or invalid"))
    }
    return Result.ok(value: index)
}

// Adds a node at a normalized absolute path whose parent directory already
// exists (callers validate the parent).  Ticks the logical clock.
function stage1_xrt_fs_internal_add_node(mutable table: Stage1XrtFsTable, path: string, kind: Stage1XrtFsKind, data: [integer], target: string, readonly: boolean) -> Result<integer, Stage1XrtFsError> {
    if table.nodes.length() >= STAGE1_XRT_FS_MAX_NODES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, "filesystem: too many nodes"))
    }
    if table.next_node_id <= 0 or table.next_node_id >= STAGE1_XRT_FS_INT64_MAX then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, "filesystem: node id space exhausted"))
    }
    let node_id = table.next_node_id
    let stamp = stage1_xrt_fs_internal_tick(table)
    let node = Stage1XrtFsNode(
        id: node_id,
        path: path,
        kind: kind,
        data: data,
        target: target,
        readonly: readonly,
        modified_ns: stamp)
    table.nodes.push(node)
    table.next_node_id = node_id + 1
    return Result.ok(value: table.nodes.length() - 1)
}

function stage1_xrt_fs_internal_remove_node_at(mutable table: Stage1XrtFsTable, index: integer) {
    let mutable kept: [Stage1XrtFsNode] = []
    let mutable cursor = 0
    while cursor < table.nodes.length() {
        if cursor != index then {
            kept.push(table.nodes[cursor])
        }
        cursor += 1
    }
    table.nodes.clear()
    cursor = 0
    while cursor < kept.length() {
        table.nodes.push(kept[cursor])
        cursor += 1
    }
}

// ---------------------------------------------------------------- path normalization

function stage1_xrt_fs_internal_normalize(table: Stage1XrtFsTable, path: string, op: string) -> Result<string, Stage1XrtFsError> {
    if path.length() == 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": path must not be empty"))
    }
    if stage1_xrt_fs_internal_contains_nul(path) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": path must not contain NUL"))
    }
    if stage1_xrt.string_byte_length(path) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": path is too long"))
    }
    let mutable absolute = false
    when stage1_xrt_path.is_absolute(path, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: value) => { absolute = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    let mutable combined = path
    if not absolute then {
        when stage1_xrt_path.join_two(table.cwd, path, Stage1XrtPathStyle.style_posix) is {
            Result.ok(value: value) => { combined = value }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
            }
        }
    }
    let mutable cleaned = ""
    when stage1_xrt_path.clean(combined, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: value) => { cleaned = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    if stage1_xrt.string_byte_length(cleaned) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": path is too long"))
    }
    return Result.ok(value: cleaned)
}

// Resolves a normalized absolute path component by component, expanding
// symlinks (bounded by MAX_SYMLINK_DEPTH).  `follow_final` controls whether a
// symlink in the final component is followed.  A missing component returns
// existed = false with `path` set to the fully resolved missing path (existing
// symlink components expanded, remaining components appended).
function stage1_xrt_fs_internal_resolve(table: Stage1XrtFsTable, path: string, follow_final: boolean, op: string) -> Result<Stage1XrtFsResolution, Stage1XrtFsError> {
    let mutable comps: [string] = []
    when stage1_xrt_path.components(path, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: parts) => {
            let mutable index = 0
            while index < parts.length() {
                if parts[index] != "/" then {
                    comps.push(parts[index])
                }
                index += 1
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    let mutable pending: [string] = []
    let mutable cursor = comps.length() - 1
    while cursor >= 0 {
        pending.push(comps[cursor])
        cursor -= 1
    }
    let mutable current = "/"
    let mutable depth = 0
    while pending.length() > 0 {
        let name = pending.pop()
        let mutable candidate = name
        if current == "/" then {
            candidate = "/" + name
        } else {
            candidate = current + "/" + name
        }
        if stage1_xrt.string_byte_length(candidate) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_out_of_range, op + ": path is too long"))
        }
        let index = stage1_xrt_fs_internal_find_node_index(table, candidate)
        if index < 0 then {
            let mutable missing_path = candidate
            let mutable remaining = pending.length() - 1
            while remaining >= 0 {
                missing_path = missing_path + "/" + pending[remaining]
                remaining -= 1
            }
            return Result.ok(value: Stage1XrtFsResolution(
                path: missing_path, index: -1, existed: false))
        }
        let node = table.nodes[index]
        let is_last = pending.length() == 0
        let mutable expand = false
        if stage1_xrt_fs_internal_is_symlink(node.kind) then {
            if not is_last or follow_final then {
                expand = true
            }
        }
        if expand then {
            depth += 1
            if depth > STAGE1_XRT_FS_MAX_SYMLINK_DEPTH then {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_io_failure, op + ": too many symbolic links"))
            }
            let target = node.target
            if target.length() == 0 then {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_invalid_input, op + ": symbolic link has empty target"))
            }
            if stage1_xrt_fs_internal_contains_nul(target) then {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_invalid_input, op + ": symbolic link target contains NUL"))
            }
            if stage1_xrt.string_byte_length(target) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_out_of_range, op + ": path is too long"))
            }
            let mutable target_absolute = false
            when stage1_xrt_path.is_absolute(target, Stage1XrtPathStyle.style_posix) is {
                Result.ok(value: value) => { target_absolute = value }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_xrt_fs_internal_error(
                        Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid symbolic link target: " + e.message))
                }
            }
            let mutable target_raw = target
            if not target_absolute then {
                let mutable parent = "/"
                when stage1_xrt_path.dirname(candidate, Stage1XrtPathStyle.style_posix) is {
                    Result.ok(value: value) => { parent = value }
                    Result.error(problem: e) => {
                        return Result.error(problem: stage1_xrt_fs_internal_error(
                            Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid symbolic link target: " + e.message))
                    }
                }
                when stage1_xrt_path.join_two(parent, target, Stage1XrtPathStyle.style_posix) is {
                    Result.ok(value: value) => { target_raw = value }
                    Result.error(problem: e) => {
                        return Result.error(problem: stage1_xrt_fs_internal_error(
                            Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid symbolic link target: " + e.message))
                    }
                }
            }
            let mutable cleaned_target = ""
            when stage1_xrt_path.clean(target_raw, Stage1XrtPathStyle.style_posix) is {
                Result.ok(value: value) => { cleaned_target = value }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_xrt_fs_internal_error(
                        Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid symbolic link target: " + e.message))
                }
            }
            if stage1_xrt.string_byte_length(cleaned_target) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_out_of_range, op + ": path is too long"))
            }
            let mutable target_comps: [string] = []
            when stage1_xrt_path.components(cleaned_target, Stage1XrtPathStyle.style_posix) is {
                Result.ok(value: parts) => {
                    let mutable index = 0
                    while index < parts.length() {
                        if parts[index] != "/" then {
                            target_comps.push(parts[index])
                        }
                        index += 1
                    }
                }
                Result.error(problem: e) => {
                    return Result.error(problem: stage1_xrt_fs_internal_error(
                        Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid symbolic link target: " + e.message))
                }
            }
            let mutable target_cursor = target_comps.length() - 1
            while target_cursor >= 0 {
                pending.push(target_comps[target_cursor])
                target_cursor -= 1
            }
            current = "/"
        } else {
            if not is_last and not stage1_xrt_fs_internal_is_directory(node.kind) then {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_io_failure, op + ": not a directory"))
            }
            current = candidate
        }
    }
    let final_index = stage1_xrt_fs_internal_find_node_index(table, current)
    if final_index >= 0 then {
        return Result.ok(value: Stage1XrtFsResolution(
            path: current, index: final_index, existed: true))
    }
    return Result.ok(value: Stage1XrtFsResolution(
        path: current, index: -1, existed: false))
}

// Resolves the parent directory of a normalized absolute path (following
// symlinks) and returns the resolved child path plus its base name.  The
// child itself is NOT resolved and need not exist.
function stage1_xrt_fs_internal_prepare_new_path(table: Stage1XrtFsTable, normalized: string, op: string) -> Result<Stage1XrtFsParent, Stage1XrtFsError> {
    let mutable parent_norm = "/"
    when stage1_xrt_path.dirname(normalized, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: value) => { parent_norm = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    let mutable name = ""
    when stage1_xrt_path.base(normalized, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: value) => { name = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    let mutable parent_res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, parent_norm, true, op) is {
        Result.ok(value: value) => { parent_res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not parent_res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": parent directory does not exist"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[parent_res.index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": parent path is not a directory"))
    }
    let mutable child_path = name
    when stage1_xrt_path.join_two(parent_res.path, name, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: value) => { child_path = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    if stage1_xrt.string_byte_length(child_path) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": path is too long"))
    }
    return Result.ok(value: Stage1XrtFsParent(
        path: child_path,
        parent_path: parent_res.path,
        parent_index: parent_res.index,
        name: name))
}

// Requires the direct parent node of a normalized/resolved path to exist and
// be a directory (no symlink in the parent path remains after resolution).
function stage1_xrt_fs_internal_require_parent_dir(table: Stage1XrtFsTable, path: string, op: string) -> Result<integer, Stage1XrtFsError> {
    let mutable parent = "/"
    when stage1_xrt_path.dirname(path, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: value) => { parent = value }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    let index = stage1_xrt_fs_internal_find_node_index(table, parent)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": parent directory does not exist"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": parent path is not a directory"))
    }
    return Result.ok(value: index)
}

function stage1_xrt_fs_internal_metadata_for(node: Stage1XrtFsNode, path: string) -> Stage1XrtFsMetadata {
    return Stage1XrtFsMetadata(
        path: path,
        size: stage1_xrt_fs_internal_node_size(node),
        is_file: stage1_xrt_fs_internal_is_file(node.kind),
        is_directory: stage1_xrt_fs_internal_is_directory(node.kind),
        is_symlink: stage1_xrt_fs_internal_is_symlink(node.kind),
        readonly: node.readonly,
        modified_ns: node.modified_ns,
        kind: node.kind)
}

// ---------------------------------------------------------------- table lifecycle

function stage1_xrt_fs_table_new() -> Stage1XrtFsTable {
    let mutable nodes: [Stage1XrtFsNode] = []
    let mutable root_data: [integer] = []
    let mutable tmp_data: [integer] = []
    nodes.push(Stage1XrtFsNode(
        id: 1,
        path: "/",
        kind: Stage1XrtFsKind.kind_directory,
        data: root_data,
        target: "",
        readonly: false,
        modified_ns: STAGE1_XRT_FS_EPOCH_NS))
    nodes.push(Stage1XrtFsNode(
        id: 2,
        path: "/tmp",
        kind: Stage1XrtFsKind.kind_directory,
        data: tmp_data,
        target: "",
        readonly: false,
        modified_ns: STAGE1_XRT_FS_EPOCH_NS))
    let mutable handles: [Stage1XrtFsHandle] = []
    return Stage1XrtFsTable(
        nodes: nodes,
        handles: handles,
        cwd: "/",
        temp_root: "/tmp",
        clock_ns: STAGE1_XRT_FS_EPOCH_NS,
        next_node_id: 3,
        next_temp_id: 1,
        opens: 0,
        reads: 0,
        writes: 0,
        seeks: 0,
        tells: 0,
        closes: 0,
        read_alls: 0,
        write_alls: 0,
        truncates: 0,
        creates: 0,
        files_created: 0,
        directories_created: 0,
        symlinks_created: 0,
        removals: 0,
        renames: 0,
        copies: 0,
        bytes_read: 0,
        bytes_written: 0)
}

function stage1_xrt_fs_current_directory(table: Stage1XrtFsTable) -> string {
    return table.cwd
}

function stage1_xrt_fs_set_current_directory(mutable table: Stage1XrtFsTable, path: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.set_current_directory"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[res.index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": not a directory"))
    }
    table.cwd = res.path
    return Result.ok(value: ())
}

function stage1_xrt_fs_temp_directory(table: Stage1XrtFsTable) -> string {
    return table.temp_root
}

function stage1_xrt_fs_set_temp_directory(mutable table: Stage1XrtFsTable, path: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.set_temp_directory"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[res.index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": not a directory"))
    }
    table.temp_root = res.path
    return Result.ok(value: ())
}

function stage1_xrt_fs_clock_ns(table: Stage1XrtFsTable) -> integer {
    return table.clock_ns
}

// ---------------------------------------------------------------- path queries

function stage1_xrt_fs_absolute(table: Stage1XrtFsTable, path: string) -> Result<string, Stage1XrtFsError> {
    return stage1_xrt_fs_internal_normalize(table, path, "filesystem.absolute")
}

function stage1_xrt_fs_canonicalize(table: Stage1XrtFsTable, path: string) -> Result<string, Stage1XrtFsError> {
    let op = "filesystem.canonicalize"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    return Result.ok(value: res.path)
}

function stage1_xrt_fs_exists(table: Stage1XrtFsTable, path: string) -> boolean {
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, "filesystem.exists") is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: _) => { return false }
    }
    when stage1_xrt_fs_internal_resolve(table, normalized, true, "filesystem.exists") is {
        Result.ok(value: res) => { return res.existed }
        Result.error(problem: _) => { return false }
    }
    return false
}

function stage1_xrt_fs_metadata(table: Stage1XrtFsTable, path: string) -> Result<Stage1XrtFsMetadata, Stage1XrtFsError> {
    let op = "filesystem.metadata"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    return Result.ok(value: stage1_xrt_fs_internal_metadata_for(table.nodes[res.index], res.path))
}

function stage1_xrt_fs_lstat(table: Stage1XrtFsTable, path: string) -> Result<Stage1XrtFsMetadata, Stage1XrtFsError> {
    let op = "filesystem.lstat"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, false, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    return Result.ok(value: stage1_xrt_fs_internal_metadata_for(table.nodes[res.index], res.path))
}

// ---------------------------------------------------------------- read / write path-based

function stage1_xrt_fs_internal_read_all_normalized(table: Stage1XrtFsTable, normalized: string, op: string) -> Result<Bytes, Stage1XrtFsError> {
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    let node = table.nodes[res.index]
    if not stage1_xrt_fs_internal_is_file(node.kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": path is a directory"))
    }
    return Result.ok(value: stage1_xrt_fs_internal_bytes_from_list(
        node.data, 0, node.data.length()))
}

function stage1_xrt_fs_read_all(mutable table: Stage1XrtFsTable, path: string) -> Result<Bytes, Stage1XrtFsError> {
    let op = "filesystem.read_all"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable result = bytes.new(0)
    when stage1_xrt_fs_internal_read_all_normalized(table, normalized, op) is {
        Result.ok(value: value) => { result = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    table.read_alls += 1
    return Result.ok(value: result)
}

function stage1_xrt_fs_internal_write_all_normalized(mutable table: Stage1XrtFsTable, normalized: string, data: Bytes, append: boolean, op: string) -> Result<unit, Stage1XrtFsError> {
    let count = bytes.length(data)
    if count > STAGE1_XRT_FS_MAX_FILE_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": data exceeds maximum file size"))
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if res.existed then {
        let mutable node = table.nodes[res.index]
        if not stage1_xrt_fs_internal_is_file(node.kind) then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_io_failure, op + ": path is a directory"))
        }
        if node.readonly then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_permission_denied, op + ": file is read-only"))
        }
        if append then {
            if count > STAGE1_XRT_FS_MAX_FILE_BYTES - node.data.length() then {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_out_of_range, op + ": file exceeds maximum file size"))
            }
            let mutable index = 0
            while index < count {
                node.data.push(stage1_xrt.byte_at(data, index) & 255)
                index += 1
            }
        } else {
            node.data = stage1_xrt_fs_internal_list_from_bytes(data)
        }
        node.modified_ns = stage1_xrt_fs_internal_tick(table)
        table.nodes[res.index] = node
        table.write_alls += 1
        return Result.ok(value: ())
    }
    // Missing file: create it when the parent directory exists.
    let mutable parent_index = -1
    when stage1_xrt_fs_internal_require_parent_dir(table, res.path, op) is {
        Result.ok(value: value) => { parent_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let fresh = stage1_xrt_fs_internal_list_from_bytes(data)
    when stage1_xrt_fs_internal_add_node(table, res.path, Stage1XrtFsKind.kind_file, fresh, "", false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    table.creates += 1
    table.files_created += 1
    table.write_alls += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_write_all(mutable table: Stage1XrtFsTable, path: string, data: Bytes, append: boolean = false) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.write_all"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_xrt_fs_internal_write_all_normalized(table, normalized, data, append, op)
}

function stage1_xrt_fs_append_all(mutable table: Stage1XrtFsTable, path: string, data: Bytes) -> Result<unit, Stage1XrtFsError> {
    return stage1_xrt_fs_write_all(table, path, data, true)
}

function stage1_xrt_fs_create_empty_file(mutable table: Stage1XrtFsTable, path: string) -> Result<unit, Stage1XrtFsError> {
    let empty = bytes.new(0)
    return stage1_xrt_fs_write_all(table, path, empty, false)
}

// Strict UTF-8 conversion of Bytes to string, matching bytes.to_string's
// invalid_data error message on failure.
function stage1_xrt_fs_internal_bytes_to_string(data: Bytes) -> Result<string, Stage1XrtFsError> {
    when stage1_xrt.utf8_validate(data) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_data,
                "bytes.to_string: bytes are not valid UTF-8"))
        }
    }
    let count = bytes.length(data)
    let mutable out = new_string_builder()
    let mutable offset = 0
    while offset < count {
        let mutable scalar = Stage1XrtUtf8Scalar(codepoint: 0, width: 0)
        when stage1_xrt.utf8_decode_strict_at(data, offset) is {
            Result.ok(value: value) => { scalar = value }
            Result.error(problem: _) => {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_invalid_data,
                    "bytes.to_string: bytes are not valid UTF-8"))
            }
        }
        if scalar.width <= 0 then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_data,
                "bytes.to_string: bytes are not valid UTF-8"))
        }
        out.append_char(scalar.codepoint as character)
        offset += scalar.width
    }
    return Result.ok(value: out.to_string())
}

function stage1_xrt_fs_read_text(mutable table: Stage1XrtFsTable, path: string) -> Result<string, Stage1XrtFsError> {
    let mutable data = bytes.new(0)
    when stage1_xrt_fs_read_all(table, path) is {
        Result.ok(value: value) => { data = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return stage1_xrt_fs_internal_bytes_to_string(data)
}

function stage1_xrt_fs_write_text(mutable table: Stage1XrtFsTable, path: string, text: string, append: boolean = false) -> Result<unit, Stage1XrtFsError> {
    let data = stage1_xrt.string_to_bytes(text)
    return stage1_xrt_fs_write_all(table, path, data, append)
}

function stage1_xrt_fs_append_text(mutable table: Stage1XrtFsTable, path: string, text: string) -> Result<unit, Stage1XrtFsError> {
    return stage1_xrt_fs_write_text(table, path, text, true)
}

function stage1_xrt_fs_truncate(mutable table: Stage1XrtFsTable, path: string, size: integer) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.truncate"
    if size < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": size must not be negative"))
    }
    if size > STAGE1_XRT_FS_MAX_FILE_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": size exceeds maximum file size"))
    }
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    let mutable node = table.nodes[res.index]
    if not stage1_xrt_fs_internal_is_file(node.kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": path is a directory"))
    }
    if node.readonly then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_permission_denied, op + ": file is read-only"))
    }
    node.data = stage1_xrt_fs_internal_resized_data(node.data, size)
    node.modified_ns = stage1_xrt_fs_internal_tick(table)
    table.nodes[res.index] = node
    table.truncates += 1
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- directory operations

function stage1_xrt_fs_list_directory(table: Stage1XrtFsTable, path: string) -> Result<[Stage1XrtFsDirEntry], Stage1XrtFsError> {
    let op = "filesystem.list_directory"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[res.index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": not a directory"))
    }
    let dir_path = res.path
    let mutable prefix = dir_path
    if dir_path != "/" then {
        prefix = dir_path + "/"
    }
    let prefix_length = prefix.length()
    let mutable entries: [Stage1XrtFsDirEntry] = []
    let mutable index = 0
    while index < table.nodes.length() {
        let node = table.nodes[index]
        if node.path != dir_path and stage1_xrt.string_starts_with(node.path, prefix) then {
            let name = node.path[from prefix_length until node.path.length()]
            if not stage1_xrt.string_contains(name, "/") then {
                entries.push(Stage1XrtFsDirEntry(
                    name: name,
                    is_file: stage1_xrt_fs_internal_is_file(node.kind),
                    is_directory: stage1_xrt_fs_internal_is_directory(node.kind),
                    is_symlink: stage1_xrt_fs_internal_is_symlink(node.kind)))
            }
        }
        index += 1
    }
    // Insertion sort by name (scalar lexicographic order).
    let mutable sort_index = 1
    while sort_index < entries.length() {
        let value = entries[sort_index]
        let mutable cursor = sort_index
        while cursor > 0 and stage1_xrt.string_compare(value.name, entries[cursor - 1].name) < 0 {
            entries[cursor] = entries[cursor - 1]
            cursor -= 1
        }
        entries[cursor] = value
        sort_index += 1
    }
    return Result.ok(value: entries)
}

function stage1_xrt_fs_create_directory(mutable table: Stage1XrtFsTable, path: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.create_directory"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable parent = Stage1XrtFsParent(path: "/", parent_path: "/", parent_index: 0, name: "/")
    when stage1_xrt_fs_internal_prepare_new_path(table, normalized, op) is {
        Result.ok(value: value) => { parent = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if stage1_xrt_fs_internal_find_node_index(table, parent.path) >= 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_already_exists, op + ": file exists"))
    }
    let mutable empty: [integer] = []
    when stage1_xrt_fs_internal_add_node(table, parent.path, Stage1XrtFsKind.kind_directory, empty, "", false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    table.creates += 1
    table.directories_created += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_create_directories(mutable table: Stage1XrtFsTable, path: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.create_directories"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable comps: [string] = []
    when stage1_xrt_path.components(normalized, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: parts) => {
            let mutable index = 0
            while index < parts.length() {
                if parts[index] != "/" then {
                    comps.push(parts[index])
                }
                index += 1
            }
        }
        Result.error(problem: e) => {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
        }
    }
    let mutable prefix = "/"
    let mutable index = 0
    while index < comps.length() {
        if prefix == "/" then {
            prefix = "/" + comps[index]
        } else {
            prefix = prefix + "/" + comps[index]
        }
        let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
        when stage1_xrt_fs_internal_resolve(table, prefix, true, op) is {
            Result.ok(value: value) => { res = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let is_final = index == comps.length() - 1
        if res.existed then {
            if not stage1_xrt_fs_internal_is_directory(table.nodes[res.index].kind) then {
                if is_final then {
                    return Result.error(problem: stage1_xrt_fs_internal_error(
                        Stage1XrtFsErrorKind.fs_already_exists, op + ": file exists"))
                }
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_io_failure, op + ": not a directory"))
            }
        } else {
            let mutable parent_index = -1
            when stage1_xrt_fs_internal_require_parent_dir(table, res.path, op) is {
                Result.ok(value: value) => { parent_index = value }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            let mutable empty: [integer] = []
            when stage1_xrt_fs_internal_add_node(table, res.path, Stage1XrtFsKind.kind_directory, empty, "", false) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            table.creates += 1
            table.directories_created += 1
        }
        index += 1
    }
    return Result.ok(value: ())
}

function stage1_xrt_fs_remove_file(mutable table: Stage1XrtFsTable, path: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.remove_file"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if normalized == "/" then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": cannot remove root directory"))
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, false, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    let node = table.nodes[res.index]
    if stage1_xrt_fs_internal_is_directory(node.kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": path is a directory"))
    }
    if node.readonly then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_permission_denied, op + ": file is read-only"))
    }
    if stage1_xrt_fs_internal_is_file(node.kind) and stage1_xrt_fs_internal_node_has_open_handle(table, node.id) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_permission_denied, op + ": file is open"))
    }
    stage1_xrt_fs_internal_remove_node_at(table, res.index)
    table.removals += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_remove_directory(mutable table: Stage1XrtFsTable, path: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.remove_directory"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if normalized == "/" then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": cannot remove root directory"))
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, false, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    let node = table.nodes[res.index]
    if not stage1_xrt_fs_internal_is_directory(node.kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": not a directory"))
    }
    if node.readonly then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_permission_denied, op + ": directory is read-only"))
    }
    let prefix = res.path + "/"
    let mutable index = 0
    while index < table.nodes.length() {
        let child = table.nodes[index]
        if child.path != res.path and stage1_xrt.string_starts_with(child.path, prefix) then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_io_failure, op + ": directory not empty"))
        }
        index += 1
    }
    stage1_xrt_fs_internal_remove_node_at(table, res.index)
    table.removals += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_rename(mutable table: Stage1XrtFsTable, old_path: string, new_path: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.rename"
    let mutable old_norm = ""
    when stage1_xrt_fs_internal_normalize(table, old_path, op) is {
        Result.ok(value: value) => { old_norm = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable new_norm = ""
    when stage1_xrt_fs_internal_normalize(table, new_path, op) is {
        Result.ok(value: value) => { new_norm = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if old_norm == "/" then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": cannot rename root directory"))
    }
    if new_norm == "/" then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": cannot rename to root directory"))
    }
    let mutable old_res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, old_norm, false, op) is {
        Result.ok(value: value) => { old_res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not old_res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    if old_res.path == "/" then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": cannot rename root directory"))
    }
    let old_node = table.nodes[old_res.index]
    let mutable new_parent = Stage1XrtFsParent(path: "/", parent_path: "/", parent_index: 0, name: "/")
    when stage1_xrt_fs_internal_prepare_new_path(table, new_norm, op) is {
        Result.ok(value: value) => { new_parent = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let new_resolved_path = new_parent.path
    if new_resolved_path == old_res.path then {
        return Result.ok(value: ())
    }
    if stage1_xrt_fs_internal_is_directory(old_node.kind) then {
        let old_prefix = old_res.path + "/"
        if stage1_xrt.string_starts_with(new_resolved_path, old_prefix) then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": cannot move a directory into itself"))
        }
    }
    if stage1_xrt_fs_internal_find_node_index(table, new_resolved_path) >= 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_already_exists, op + ": destination already exists"))
    }
    let old_prefix = old_res.path + "/"
    let old_length = old_res.path.length()
    let mutable index = 0
    while index < table.nodes.length() {
        let mutable node = table.nodes[index]
        let mutable changed = false
        if node.path == old_res.path then {
            node.path = new_resolved_path
            changed = true
        } else if stage1_xrt.string_starts_with(node.path, old_prefix) then {
            let suffix = node.path[from old_length until node.path.length()]
            node.path = new_resolved_path + suffix
            changed = true
        }
        if changed then {
            if node.id == old_node.id then {
                node.modified_ns = stage1_xrt_fs_internal_tick(table)
            }
            table.nodes[index] = node
        }
        index += 1
    }
    table.renames += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_copy(mutable table: Stage1XrtFsTable, source: string, destination: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.copy"
    let mutable source_norm = ""
    when stage1_xrt_fs_internal_normalize(table, source, op) is {
        Result.ok(value: value) => { source_norm = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable dest_norm = ""
    when stage1_xrt_fs_internal_normalize(table, destination, op) is {
        Result.ok(value: value) => { dest_norm = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable source_res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, source_norm, true, op) is {
        Result.ok(value: value) => { source_res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not source_res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": source does not exist"))
    }
    let source_node = table.nodes[source_res.index]
    if not stage1_xrt_fs_internal_is_file(source_node.kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": source is not a regular file"))
    }
    let data = stage1_xrt_fs_internal_bytes_from_list(
        source_node.data, 0, source_node.data.length())
    when stage1_xrt_fs_internal_write_all_normalized(table, dest_norm, data, false, op) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    table.copies += 1
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- links / permissions

function stage1_xrt_fs_symlink(mutable table: Stage1XrtFsTable, target: string, link: string) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.symlink"
    if target.length() == 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": target must not be empty"))
    }
    if stage1_xrt_fs_internal_contains_nul(target) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": target must not contain NUL"))
    }
    if stage1_xrt.string_byte_length(target) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": path is too long"))
    }
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, link, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable parent = Stage1XrtFsParent(path: "/", parent_path: "/", parent_index: 0, name: "/")
    when stage1_xrt_fs_internal_prepare_new_path(table, normalized, op) is {
        Result.ok(value: value) => { parent = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if stage1_xrt_fs_internal_find_node_index(table, parent.path) >= 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_already_exists, op + ": file exists"))
    }
    let mutable empty: [integer] = []
    when stage1_xrt_fs_internal_add_node(table, parent.path, Stage1XrtFsKind.kind_symlink, empty, target, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    table.creates += 1
    table.symlinks_created += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_readlink(table: Stage1XrtFsTable, path: string) -> Result<string, Stage1XrtFsError> {
    let op = "filesystem.readlink"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, false, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    let node = table.nodes[res.index]
    if not stage1_xrt_fs_internal_is_symlink(node.kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": path is not a symbolic link"))
    }
    return Result.ok(value: node.target)
}

function stage1_xrt_fs_set_readonly(mutable table: Stage1XrtFsTable, path: string, readonly: boolean) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.set_readonly"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    let mutable node = table.nodes[res.index]
    node.readonly = readonly
    table.nodes[res.index] = node
    return Result.ok(value: ())
}

function stage1_xrt_fs_chmod(mutable table: Stage1XrtFsTable, path: string, mode: integer) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.chmod"
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if not res.existed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
    }
    let mutable node = table.nodes[res.index]
    // Runtime rule: (mode & 0200) != 0 clears the read-only attribute.
    node.readonly = ((mode & 128) == 0)
    table.nodes[res.index] = node
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- temporary paths

function stage1_xrt_fs_temporary_file(mutable table: Stage1XrtFsTable) -> Result<string, Stage1XrtFsError> {
    let op = "filesystem.temporary_file"
    let root_index = stage1_xrt_fs_internal_find_node_index(table, table.temp_root)
    if root_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": temporary directory does not exist"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[root_index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": temporary directory is not a directory"))
    }
    let mutable attempts = 0
    while attempts < 1000000 {
        if table.next_temp_id <= 0 or table.next_temp_id >= STAGE1_XRT_FS_INT64_MAX then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_out_of_range, op + ": temporary identifier space exhausted"))
        }
        let identifier = "x-tmp-" + string(table.next_temp_id)
        table.next_temp_id += 1
        let mutable candidate = ""
        when stage1_xrt_path.join_two(table.temp_root, identifier, Stage1XrtPathStyle.style_posix) is {
            Result.ok(value: value) => { candidate = value }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
            }
        }
        if stage1_xrt_fs_internal_find_node_index(table, candidate) < 0 then {
            let mutable fresh: [integer] = []
            when stage1_xrt_fs_internal_add_node(table, candidate, Stage1XrtFsKind.kind_file, fresh, "", false) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            table.creates += 1
            table.files_created += 1
            return Result.ok(value: candidate)
        }
        attempts += 1
    }
    return Result.error(problem: stage1_xrt_fs_internal_error(
        Stage1XrtFsErrorKind.fs_io_failure, op + ": unable to allocate temporary path"))
}

function stage1_xrt_fs_temporary_directory(mutable table: Stage1XrtFsTable) -> Result<string, Stage1XrtFsError> {
    let op = "filesystem.temporary_directory"
    let root_index = stage1_xrt_fs_internal_find_node_index(table, table.temp_root)
    if root_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_not_found, op + ": temporary directory does not exist"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[root_index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": temporary directory is not a directory"))
    }
    let mutable attempts = 0
    while attempts < 1000000 {
        if table.next_temp_id <= 0 or table.next_temp_id >= STAGE1_XRT_FS_INT64_MAX then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_out_of_range, op + ": temporary identifier space exhausted"))
        }
        let identifier = "x-tmpdir-" + string(table.next_temp_id)
        table.next_temp_id += 1
        let mutable candidate = ""
        when stage1_xrt_path.join_two(table.temp_root, identifier, Stage1XrtPathStyle.style_posix) is {
            Result.ok(value: value) => { candidate = value }
            Result.error(problem: e) => {
                return Result.error(problem: stage1_xrt_fs_internal_error(
                    Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid path: " + e.message))
            }
        }
        if stage1_xrt_fs_internal_find_node_index(table, candidate) < 0 then {
            let mutable empty: [integer] = []
            when stage1_xrt_fs_internal_add_node(table, candidate, Stage1XrtFsKind.kind_directory, empty, "", false) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            table.creates += 1
            table.directories_created += 1
            return Result.ok(value: candidate)
        }
        attempts += 1
    }
    return Result.error(problem: stage1_xrt_fs_internal_error(
        Stage1XrtFsErrorKind.fs_io_failure, op + ": unable to allocate temporary path"))
}

// ---------------------------------------------------------------- handles: open / mode

function stage1_xrt_fs_open_mode(mutable table: Stage1XrtFsTable, path: string, mode: string) -> Result<integer, Stage1XrtFsError> {
    let op = "filesystem.open"
    if stage1_xrt.string_byte_length(mode) >= 14 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid open mode"))
    }
    let mutable has_r = false
    let mutable has_w = false
    let mutable has_a = false
    let mutable has_plus = false
    let mutable has_x = false
    let mutable mode_count = 0
    let mutable index = 0
    while index < mode.length() {
        let ch = mode[index]
        if ch == 'b' then {
        } else if ch == 'r' then {
            has_r = true
            mode_count += 1
        } else if ch == 'w' then {
            has_w = true
            mode_count += 1
        } else if ch == 'a' then {
            has_a = true
            mode_count += 1
        } else if ch == '+' then {
            has_plus = true
        } else if ch == 'x' then {
            has_x = true
        } else {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid open mode"))
        }
        index += 1
    }
    if mode_count != 1 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid open mode"))
    }
    if has_x and not has_w then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid open mode"))
    }
    if has_r then {
        return stage1_xrt_fs_open(table, path, true, has_plus, false, false, false, false)
    }
    if has_w then {
        return stage1_xrt_fs_open(table, path, has_plus, true, false, true, true, has_x)
    }
    // has_a is necessarily true here (mode_count == 1).
    if has_a then {
        return stage1_xrt_fs_open(table, path, has_plus, true, true, true, false, false)
    }
    return Result.error(problem: stage1_xrt_fs_internal_error(
        Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid open mode"))
}

function stage1_xrt_fs_open(mutable table: Stage1XrtFsTable, path: string, read: boolean = true, write: boolean = false, append: boolean = false, create: boolean = false, truncate: boolean = false, exclusive: boolean = false) -> Result<integer, Stage1XrtFsError> {
    let op = "filesystem.open"
    if not read and not write and not append and not truncate and not create then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": specify read or write access"))
    }
    if create and not write and not append and not truncate then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": create requires write, append or truncate"))
    }
    if truncate and not write then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": truncate requires write access"))
    }
    if exclusive and not (write or append) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": exclusive requires write access"))
    }
    if exclusive and not (create or truncate or append) then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": exclusive requires create or truncate"))
    }
    let mutable normalized = ""
    when stage1_xrt_fs_internal_normalize(table, path, op) is {
        Result.ok(value: value) => { normalized = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    if table.handles.length() >= STAGE1_XRT_FS_MAX_DYNAMIC_HANDLES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_io_failure, op + ": too many open files"))
    }
    let writable = write or append
    let do_truncate = truncate and not append
    let can_create = create or append or (write and truncate)
    let mutable res = Stage1XrtFsResolution(path: "/", index: -1, existed: false)
    when stage1_xrt_fs_internal_resolve(table, normalized, true, op) is {
        Result.ok(value: value) => { res = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable node_id = 0
    let mutable position = 0
    if res.existed then {
        let mutable node = table.nodes[res.index]
        if not stage1_xrt_fs_internal_is_file(node.kind) then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_io_failure, op + ": path is a directory"))
        }
        if exclusive then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_already_exists, op + ": file exists"))
        }
        if writable and node.readonly then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_permission_denied, op + ": file is read-only"))
        }
        if do_truncate then {
            let mutable empty: [integer] = []
            node.data = empty
            node.modified_ns = stage1_xrt_fs_internal_tick(table)
            table.nodes[res.index] = node
        }
        node_id = node.id
        if append then {
            position = node.data.length()
        }
    } else {
        if not can_create then {
            return Result.error(problem: stage1_xrt_fs_internal_error(
                Stage1XrtFsErrorKind.fs_not_found, op + ": no such file or directory"))
        }
        let mutable parent_index = -1
        when stage1_xrt_fs_internal_require_parent_dir(table, res.path, op) is {
            Result.ok(value: value) => { parent_index = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        let mutable fresh: [integer] = []
        let mutable created_index = -1
        when stage1_xrt_fs_internal_add_node(table, res.path, Stage1XrtFsKind.kind_file, fresh, "", false) is {
            Result.ok(value: value) => { created_index = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        table.creates += 1
        table.files_created += 1
        node_id = table.nodes[created_index].id
        position = 0
    }
    let handle_index = table.handles.length()
    let handle = Stage1XrtFsHandle(
        node_id: node_id,
        readable: read,
        writable: writable,
        append: append,
        position: position,
        closed: false)
    table.handles.push(handle)
    table.opens += 1
    return Result.ok(value: STAGE1_XRT_FS_FIRST_HANDLE + handle_index)
}

// ---------------------------------------------------------------- handle operations

function stage1_xrt_fs_read(mutable table: Stage1XrtFsTable, handle: integer, max_bytes: integer) -> Result<Bytes, Stage1XrtFsError> {
    let op = "filesystem.read"
    if max_bytes <= 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": max_bytes must be positive"))
    }
    if max_bytes > STAGE1_XRT_FS_MAX_READ_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": max_bytes is too large"))
    }
    let mutable handle_index = -1
    when stage1_xrt_fs_internal_require_open_handle(table, handle, op) is {
        Result.ok(value: value) => { handle_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable handle_rec = table.handles[handle_index]
    if not handle_rec.readable then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is not open for reading"))
    }
    let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
    if node_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle target no longer exists"))
    }
    let node = table.nodes[node_index]
    let mutable available = 0
    if handle_rec.position < node.data.length() then {
        available = node.data.length() - handle_rec.position
    }
    let mutable take = max_bytes
    if take > available then {
        take = available
    }
    let out = stage1_xrt_fs_internal_bytes_from_list(node.data, handle_rec.position, take)
    handle_rec.position += take
    table.handles[handle_index] = handle_rec
    table.reads += 1
    table.bytes_read += take
    return Result.ok(value: out)
}

function stage1_xrt_fs_read_to_end(mutable table: Stage1XrtFsTable, handle: integer) -> Result<Bytes, Stage1XrtFsError> {
    let op = "filesystem.read"
    let mutable handle_index = -1
    when stage1_xrt_fs_internal_require_open_handle(table, handle, op) is {
        Result.ok(value: value) => { handle_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let handle_rec = table.handles[handle_index]
    if not handle_rec.readable then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is not open for reading"))
    }
    let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
    if node_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle target no longer exists"))
    }
    let node = table.nodes[node_index]
    let mutable max_bytes = node.data.length() - handle_rec.position
    if max_bytes < 1 then {
        max_bytes = 1
    }
    return stage1_xrt_fs_read(table, handle, max_bytes)
}

function stage1_xrt_fs_write(mutable table: Stage1XrtFsTable, handle: integer, data: Bytes) -> Result<integer, Stage1XrtFsError> {
    let op = "filesystem.write"
    let mutable handle_index = -1
    when stage1_xrt_fs_internal_require_open_handle(table, handle, op) is {
        Result.ok(value: value) => { handle_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable handle_rec = table.handles[handle_index]
    if not handle_rec.writable then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is not open for writing"))
    }
    let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
    if node_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle target no longer exists"))
    }
    let mutable node = table.nodes[node_index]
    if node.readonly then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_permission_denied, op + ": file is read-only"))
    }
    let count = bytes.length(data)
    if count == 0 then {
        table.writes += 1
        return Result.ok(value: 0)
    }
    let mutable base = handle_rec.position
    if handle_rec.append then {
        base = node.data.length()
    }
    if base < 0 or base > STAGE1_XRT_FS_MAX_FILE_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": write position exceeds maximum file size"))
    }
    if count > STAGE1_XRT_FS_MAX_FILE_BYTES - base then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": file exceeds maximum file size"))
    }
    let end_position = base + count
    while node.data.length() < base {
        node.data.push(0)
    }
    let mutable index = 0
    while index < count {
        let value = stage1_xrt.byte_at(data, index) & 255
        let target_index = base + index
        if target_index < node.data.length() then {
            node.data[target_index] = value
        } else {
            node.data.push(value)
        }
        index += 1
    }
    node.modified_ns = stage1_xrt_fs_internal_tick(table)
    table.nodes[node_index] = node
    handle_rec.position = end_position
    table.handles[handle_index] = handle_rec
    table.writes += 1
    table.bytes_written += count
    return Result.ok(value: count)
}

function stage1_xrt_fs_seek(mutable table: Stage1XrtFsTable, handle: integer, offset: integer, whence: integer) -> Result<integer, Stage1XrtFsError> {
    let op = "filesystem.seek"
    let mutable handle_index = -1
    when stage1_xrt_fs_internal_require_open_handle(table, handle, op) is {
        Result.ok(value: value) => { handle_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable handle_rec = table.handles[handle_index]
    let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
    if node_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle target no longer exists"))
    }
    let node = table.nodes[node_index]
    let mutable base = 0
    if whence == STAGE1_XRT_FS_SEEK_CUR then {
        base = handle_rec.position
    } else if whence != STAGE1_XRT_FS_SEEK_SET then {
        base = node.data.length()
    }
    let mutable target = 0
    let mutable overflow = false
    if offset > 0 and base > STAGE1_XRT_FS_INT64_MAX - offset then {
        overflow = true
    } else if offset < 0 and base < STAGE1_XRT_FS_INT64_MIN - offset then {
        overflow = true
    } else {
        target = base + offset
    }
    if overflow then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": offset out of range"))
    }
    if target < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": invalid seek position " + string(target)))
    }
    if target > STAGE1_XRT_FS_MAX_FILE_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range,
            op + ": position " + string(target) + " exceeds maximum file size "
                + string(STAGE1_XRT_FS_MAX_FILE_BYTES)))
    }
    handle_rec.position = target
    table.handles[handle_index] = handle_rec
    table.seeks += 1
    return Result.ok(value: target)
}

function stage1_xrt_fs_tell(mutable table: Stage1XrtFsTable, handle: integer) -> Result<integer, Stage1XrtFsError> {
    let op = "filesystem.tell"
    let mutable handle_index = -1
    when stage1_xrt_fs_internal_require_open_handle(table, handle, op) is {
        Result.ok(value: value) => { handle_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let handle_rec = table.handles[handle_index]
    table.tells += 1
    return Result.ok(value: handle_rec.position)
}

function stage1_xrt_fs_truncate_handle(mutable table: Stage1XrtFsTable, handle: integer, size: integer) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.truncate"
    if size < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_input, op + ": size must not be negative"))
    }
    if size > STAGE1_XRT_FS_MAX_FILE_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_out_of_range, op + ": size exceeds maximum file size"))
    }
    let mutable handle_index = -1
    when stage1_xrt_fs_internal_require_open_handle(table, handle, op) is {
        Result.ok(value: value) => { handle_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let handle_rec = table.handles[handle_index]
    if not handle_rec.writable then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is not open for writing"))
    }
    let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
    if node_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle target no longer exists"))
    }
    let mutable node = table.nodes[node_index]
    if node.readonly then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_permission_denied, op + ": file is read-only"))
    }
    node.data = stage1_xrt_fs_internal_resized_data(node.data, size)
    node.modified_ns = stage1_xrt_fs_internal_tick(table)
    table.nodes[node_index] = node
    table.truncates += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_flush(mutable table: Stage1XrtFsTable, handle: integer) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.flush"
    let mutable handle_index = -1
    when stage1_xrt_fs_internal_require_open_handle(table, handle, op) is {
        Result.ok(value: value) => { handle_index = value }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.ok(value: ())
}

function stage1_xrt_fs_close(mutable table: Stage1XrtFsTable, handle: integer) -> Result<unit, Stage1XrtFsError> {
    let op = "filesystem.close"
    if handle < STAGE1_XRT_FS_FIRST_HANDLE or handle > STAGE1_XRT_FS_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": invalid handle"))
    }
    let handle_index = handle - STAGE1_XRT_FS_FIRST_HANDLE
    if handle_index < 0 or handle_index >= table.handles.length() then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is already closed"))
    }
    let mutable handle_rec = table.handles[handle_index]
    if handle_rec.closed then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": handle is already closed"))
    }
    handle_rec.closed = true
    table.handles[handle_index] = handle_rec
    table.closes += 1
    return Result.ok(value: ())
}

function stage1_xrt_fs_is_closed(table: Stage1XrtFsTable, handle: integer) -> boolean {
    let handle_index = stage1_xrt_fs_internal_handle_index(table, handle)
    if handle_index < 0 then {
        return true
    }
    return table.handles[handle_index].closed
}

function stage1_xrt_fs_eof(table: Stage1XrtFsTable, handle: integer) -> boolean {
    let handle_index = stage1_xrt_fs_internal_handle_index(table, handle)
    if handle_index < 0 then {
        return true
    }
    let handle_rec = table.handles[handle_index]
    if handle_rec.closed then {
        return true
    }
    let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
    if node_index < 0 then {
        return true
    }
    return handle_rec.position >= table.nodes[node_index].data.length()
}

function stage1_xrt_fs_handle_info(table: Stage1XrtFsTable, handle: integer) -> Result<Stage1XrtFsHandleInfo, Stage1XrtFsError> {
    let op = "filesystem.handle_info"
    let handle_index = stage1_xrt_fs_internal_handle_index(table, handle)
    if handle_index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_error(
            Stage1XrtFsErrorKind.fs_invalid_state, op + ": invalid handle"))
    }
    let handle_rec = table.handles[handle_index]
    let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
    let mutable path = ""
    if node_index >= 0 then {
        path = table.nodes[node_index].path
    }
    return Result.ok(value: Stage1XrtFsHandleInfo(
        handle: handle,
        node_id: handle_rec.node_id,
        path: path,
        readable: handle_rec.readable,
        writable: handle_rec.writable,
        append: handle_rec.append,
        position: handle_rec.position,
        closed: handle_rec.closed))
}

// ---------------------------------------------------------------- stats / verify / snapshot

function stage1_xrt_fs_table_stats(table: Stage1XrtFsTable) -> Stage1XrtFsStats {
    let mutable files = 0
    let mutable directories = 0
    let mutable symlinks = 0
    let mutable total_file_bytes = 0
    let mutable index = 0
    while index < table.nodes.length() {
        let node = table.nodes[index]
        if stage1_xrt_fs_internal_is_file(node.kind) then {
            files += 1
            total_file_bytes += node.data.length()
        } else if stage1_xrt_fs_internal_is_directory(node.kind) then {
            directories += 1
        } else {
            symlinks += 1
        }
        index += 1
    }
    let mutable handles_open = 0
    let mutable handles_closed = 0
    index = 0
    while index < table.handles.length() {
        if table.handles[index].closed then {
            handles_closed += 1
        } else {
            handles_open += 1
        }
        index += 1
    }
    return Stage1XrtFsStats(
        nodes: table.nodes.length(),
        files: files,
        directories: directories,
        symlinks: symlinks,
        total_file_bytes: total_file_bytes,
        handles_used: table.handles.length(),
        handles_open: handles_open,
        handles_closed: handles_closed,
        handles_available: STAGE1_XRT_FS_MAX_DYNAMIC_HANDLES - table.handles.length(),
        opens: table.opens,
        reads: table.reads,
        writes: table.writes,
        seeks: table.seeks,
        tells: table.tells,
        closes: table.closes,
        read_alls: table.read_alls,
        write_alls: table.write_alls,
        truncates: table.truncates,
        creates: table.creates,
        files_created: table.files_created,
        directories_created: table.directories_created,
        symlinks_created: table.symlinks_created,
        removals: table.removals,
        renames: table.renames,
        copies: table.copies,
        bytes_read: table.bytes_read,
        bytes_written: table.bytes_written,
        clock_ns: table.clock_ns,
        next_node_id: table.next_node_id,
        next_temp_id: table.next_temp_id)
}

function stage1_xrt_fs_internal_verify_absolute_dir(table: Stage1XrtFsTable, path: string, label: string) -> Result<unit, Stage1XrtFsError> {
    if path.length() == 0 or path[0] != '/' then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail(label + " is not absolute"))
    }
    let mutable cleaned = ""
    when stage1_xrt_path.clean(path, Stage1XrtPathStyle.style_posix) is {
        Result.ok(value: value) => { cleaned = value }
        Result.error(problem: _) => {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(label + " is not normalized"))
        }
    }
    if cleaned != path then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail(label + " is not normalized"))
    }
    if stage1_xrt.string_byte_length(path) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail(label + " exceeds maximum path length"))
    }
    let index = stage1_xrt_fs_internal_find_node_index(table, path)
    if index < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail(label + " does not exist"))
    }
    if not stage1_xrt_fs_internal_is_directory(table.nodes[index].kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail(label + " is not a directory"))
    }
    return Result.ok(value: ())
}

function stage1_xrt_fs_verify(table: Stage1XrtFsTable) -> Result<unit, Stage1XrtFsError> {
    if table.nodes.length() == 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("node table is empty"))
    }
    if table.nodes.length() > STAGE1_XRT_FS_MAX_NODES then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("node count exceeds maximum"))
    }
    let root = table.nodes[0]
    if root.path != "/" then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("node 0 is not the root directory"))
    }
    if root.id != 1 then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("root node id is not 1"))
    }
    if not stage1_xrt_fs_internal_is_directory(root.kind) then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("root node is not a directory"))
    }
    if root.data.length() != 0 or root.target != "" then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("root node has data or target"))
    }
    if table.clock_ns < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("clock is negative"))
    }
    if table.next_node_id <= 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("next node id is not positive"))
    }
    if table.next_temp_id < 1 then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("next temp id is not positive"))
    }
    if table.handles.length() > STAGE1_XRT_FS_MAX_DYNAMIC_HANDLES then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("handle count exceeds maximum"))
    }
    when stage1_xrt_fs_internal_verify_absolute_dir(table, table.cwd, "cwd") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    when stage1_xrt_fs_internal_verify_absolute_dir(table, table.temp_root, "temp root") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable index = 0
    while index < table.nodes.length() {
        let node = table.nodes[index]
        if node.id <= 0 then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                "node " + string(index) + " has non-positive id " + string(node.id)))
        }
        if node.id >= table.next_node_id then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                "node " + string(index) + " id " + string(node.id) + " is not below next node id"))
        }
        if node.modified_ns < 0 then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                "node " + string(index) + " has negative modified_ns"))
        }
        if node.path.length() == 0 or node.path[0] != '/' then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                "node " + string(index) + " path is not absolute"))
        }
        let mutable cleaned = ""
        when stage1_xrt_path.clean(node.path, Stage1XrtPathStyle.style_posix) is {
            Result.ok(value: value) => { cleaned = value }
            Result.error(problem: _) => {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "node " + string(index) + " path is not normalized"))
            }
        }
        if cleaned != node.path then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                "node " + string(index) + " path is not normalized"))
        }
        if stage1_xrt.string_byte_length(node.path) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                "node " + string(index) + " path exceeds maximum path length"))
        }
        if index > 0 and node.path == "/" then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                "node " + string(index) + " duplicates the root path"))
        }
        let mutable earlier = 0
        while earlier < index {
            if table.nodes[earlier].id == node.id then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "duplicate node id " + string(node.id)))
            }
            if table.nodes[earlier].path == node.path then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "duplicate node path " + node.path))
            }
            earlier += 1
        }
        if stage1_xrt_fs_internal_is_file(node.kind) then {
            if node.target != "" then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "file node " + node.path + " has a symlink target"))
            }
            if node.data.length() > STAGE1_XRT_FS_MAX_FILE_BYTES then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "file node " + node.path + " exceeds maximum file size"))
            }
            let mutable byte_index = 0
            while byte_index < node.data.length() {
                let value = node.data[byte_index]
                if value < 0 or value > 255 then {
                    return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                        "file node " + node.path + " byte " + string(byte_index)
                            + " has value " + string(value)))
                }
                byte_index += 1
            }
        } else if stage1_xrt_fs_internal_is_directory(node.kind) then {
            if node.target != "" then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "directory node " + node.path + " has a symlink target"))
            }
            if node.data.length() != 0 then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "directory node " + node.path + " has file data"))
            }
        } else {
            if node.data.length() != 0 then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "symlink node " + node.path + " has file data"))
            }
            if node.target.length() == 0 then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "symlink node " + node.path + " has empty target"))
            }
            if stage1_xrt_fs_internal_contains_nul(node.target) then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "symlink node " + node.path + " target contains NUL"))
            }
            if stage1_xrt.string_byte_length(node.target) > STAGE1_XRT_FS_MAX_PATH_BYTES then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "symlink node " + node.path + " target exceeds maximum path length"))
            }
        }
        if node.path != "/" then {
            let mutable parent = ""
            when stage1_xrt_path.dirname(node.path, Stage1XrtPathStyle.style_posix) is {
                Result.ok(value: value) => { parent = value }
                Result.error(problem: _) => {
                    return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                        "node " + node.path + " parent path is invalid"))
                }
            }
            let parent_index = stage1_xrt_fs_internal_find_node_index(table, parent)
            if parent_index < 0 then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "node " + node.path + " parent " + parent + " is missing"))
            }
            if not stage1_xrt_fs_internal_is_directory(table.nodes[parent_index].kind) then {
                return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                    "node " + node.path + " parent " + parent + " is not a directory"))
            }
        }
        index += 1
    }
    let mutable handle_index = 0
    while handle_index < table.handles.length() {
        let handle_rec = table.handles[handle_index]
        let label = "handle " + string(STAGE1_XRT_FS_FIRST_HANDLE + handle_index)
        if handle_rec.node_id <= 0 then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                label + " node id is not positive"))
        }
        if handle_rec.node_id >= table.next_node_id then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                label + " node id is not below next node id"))
        }
        if handle_rec.position < 0 or handle_rec.position > STAGE1_XRT_FS_MAX_FILE_BYTES then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                label + " position " + string(handle_rec.position) + " is out of range"))
        }
        if handle_rec.append and not handle_rec.writable then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                label + " is append but not writable"))
        }
        if not handle_rec.readable and not handle_rec.writable then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                label + " has no access mode"))
        }
        let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
        if node_index >= 0 and not stage1_xrt_fs_internal_is_file(table.nodes[node_index].kind) then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                label + " does not reference a file node"))
        }
        if not handle_rec.closed and node_index < 0 then {
            return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
                label + " is open but references a missing node"))
        }
        handle_index += 1
    }
    if table.opens < 0 or table.reads < 0 or table.writes < 0 or table.seeks < 0 or table.tells < 0 or table.closes < 0 or table.read_alls < 0 or table.write_alls < 0 or table.truncates < 0 or table.creates < 0 or table.files_created < 0 or table.directories_created < 0 or table.symlinks_created < 0 or table.removals < 0 or table.renames < 0 or table.copies < 0 or table.bytes_read < 0 or table.bytes_written < 0 then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail("counter is negative"))
    }
    if table.files_created + table.directories_created + table.symlinks_created != table.creates then {
        return Result.error(problem: stage1_xrt_fs_internal_verify_fail(
            "creation counters are inconsistent"))
    }
    return Result.ok(value: ())
}

function stage1_xrt_fs_snapshot(table: Stage1XrtFsTable) -> [Stage1XrtFsSnapshotEntry] {
    let mutable entries: [Stage1XrtFsSnapshotEntry] = []
    let mutable index = 0
    while index < table.nodes.length() {
        let node = table.nodes[index]
        entries.push(Stage1XrtFsSnapshotEntry(
            path: node.path,
            kind: node.kind,
            size: stage1_xrt_fs_internal_node_size(node),
            readonly: node.readonly,
            modified_ns: node.modified_ns,
            target: node.target))
        index += 1
    }
    let mutable sort_index = 1
    while sort_index < entries.length() {
        let value = entries[sort_index]
        let mutable cursor = sort_index
        while cursor > 0 and stage1_xrt.string_compare(value.path, entries[cursor - 1].path) < 0 {
            entries[cursor] = entries[cursor - 1]
            cursor -= 1
        }
        entries[cursor] = value
        sort_index += 1
    }
    return entries
}

function stage1_xrt_fs_snapshot_text(table: Stage1XrtFsTable) -> string {
    let mutable out = new_string_builder()
    let entries = stage1_xrt_fs_snapshot(table)
    let mutable index = 0
    while index < entries.length() {
        let entry = entries[index]
        out.append("N ")
        out.append(stage1_xrt_fs_internal_kind_char(entry.kind))
        out.append(" ")
        out.append(entry.path)
        out.append(" size=")
        out.append(string(entry.size))
        out.append(" ro=")
        if entry.readonly then {
            out.append("1")
        } else {
            out.append("0")
        }
        out.append(" mtime=")
        out.append(string(entry.modified_ns))
        if stage1_xrt_fs_internal_is_symlink(entry.kind) then {
            out.append(" -> ")
            out.append(entry.target)
        }
        out.append("\n")
        index += 1
    }
    let mutable handle_index = 0
    while handle_index < table.handles.length() {
        let handle_rec = table.handles[handle_index]
        out.append("H ")
        out.append(string(STAGE1_XRT_FS_FIRST_HANDLE + handle_index))
        out.append(" ")
        if handle_rec.closed then {
            out.append("closed")
        } else {
            out.append("open")
        }
        out.append(" r=")
        if handle_rec.readable then { out.append("1") } else { out.append("0") }
        out.append(" w=")
        if handle_rec.writable then { out.append("1") } else { out.append("0") }
        out.append(" a=")
        if handle_rec.append then { out.append("1") } else { out.append("0") }
        out.append(" pos=")
        out.append(string(handle_rec.position))
        out.append(" path=")
        let node_index = stage1_xrt_fs_internal_find_node_by_id(table, handle_rec.node_id)
        if node_index >= 0 then {
            out.append(table.nodes[node_index].path)
        } else {
            out.append("<none>")
        }
        out.append("\n")
        handle_index += 1
    }
    return out.to_string()
}

function stage1_xrt_fs_snapshot_fingerprint(table: Stage1XrtFsTable) -> integer {
    return stage1_xrt.fnv1a32_string(stage1_xrt_fs_snapshot_text(table))
}
