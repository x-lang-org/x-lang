// X stage1 runtime-core pure-X lexical path manipulation (module stage1_xrt_path)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X companion to
// `compiler/stage1/src/stage1_xrt.x` for a future X-implemented runtime's
// lexical path surface.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_path_smoke.x`.
//
// Design constraints:
//   - Pure X source only, no third-party dependencies.  The only import is
//     `stage1_xrt`, used for the shared `Stage1XrtError` type, string
//     concat/join/compare/equal helpers, and the growable UTF-8 buffer used by
//     `normalize_separators`.  No `_runtime_*` calls, no OS or filesystem
//     calls, and no built-in `path`/`filesystem` stdlib imports are used.
//   - Paths are plain X strings (valid UTF-8, immutable, scalar-indexed).
//     Operations never normalize Unicode, fold case, read the environment or
//     current directory, touch the filesystem, resolve symlinks, consult a
//     clock/timezone/locale, or use randomness.  Every result is a pure
//     function of its arguments.
//   - Separator policy is explicit via `Stage1XrtPathStyle`:
//       * `Stage1XrtPathStyle.style_posix` (default): only `/` (U+002F) is a
//         separator.  `\` is an ordinary filename character.  Roots are `/`
//         or none; repeated leading `/` collapse to a single `/`.
//       * `Stage1XrtPathStyle.style_windows`: both `/` and `\` are separators
//         on input; output always uses `\`.  Roots: UNC `\\host\share` (or
//         `\\host`), drive-absolute `C:\`, drive-relative `C:` (volume only,
//         not absolute), root-relative `\`, or none.  Forward slashes in
//         roots and components are canonicalized to `\`.
//   - Deterministic typed errors: invalid input returns `Result.error` with a
//     `Stage1XrtError` whose message starts with `stage1_xrt_path: ` and is
//     stable across runs.  No panics.  Empty input is rejected by every
//     single-path canonical operation (`clean`, `dirname`, `base`,
//     `basename`, `ext`, `stem`, `split`, `components`,
//     `normalize_separators`, `relative`, `equal`, `has_prefix`, `is_clean`);
//     `is_absolute("")` returns `false` and `split_list("")` returns `[]`.
//     NUL (U+0000) is rejected everywhere, including predicates and
//     `split_list`.  Malformed Windows UNC prefixes (missing host, or host
//     `.`, `..`, `?` such as `\\`, `\\.\pipe`, `\\?\C:\x`) are rejected by
//     every root-parsing operation (`clean`, `join`, `relative`, `dirname`,
//     `base`, `basename`, `ext`, `stem`, `split`, `components`, `is_clean`,
//     `equal`, `has_prefix`, `is_absolute`); `normalize_separators` is the
//     sole exception because it only rewrites separator characters and does
//     not parse roots (so `//` becomes `\\` on Windows style).
//
// Public API (qualified as stage1_xrt_path.<name>; declarations carry the
// `stage1_xrt_path_` prefix and can also be called by their full names):
//
//   Types:
//     choice Stage1XrtPathStyle { style_posix, style_windows }
//     record Stage1XrtPathSplit {
//         dir: string, file: string, ext: string, stem: string
//     }
//
//   Predicates (Result carries a typed error only for invalid input):
//     is_absolute(path, style = style_posix) -> Result<boolean, Stage1XrtError>
//       // POSIX: starts with `/`.  Windows: UNC, drive-absolute `X:\`, or
//       // leading separator; drive-relative `X:` / `X:foo` is NOT absolute.
//       // Empty path is not absolute (Result.ok(false)); NUL is an error.
//     is_clean(path, style = style_posix) -> Result<boolean, Stage1XrtError>
//       // True iff clean(path) == path exactly (same separators and text).
//     equal(left, right, style = style_posix) -> Result<boolean, Stage1XrtError>
//       // Cleaned content equality: clean(left) == clean(right).  Case-sensitive.
//     has_prefix(path, prefix, style = style_posix)
//       -> Result<boolean, Stage1XrtError>
//       // Component-wise prefix test on cleaned paths; the root prefix is a
//       // component.  "a/bc" does NOT have prefix "a/b".  A prefix with no
//       // components (e.g. ".") matches every valid path.
//
//   Normalization and composition:
//     clean(path, style = style_posix) -> Result<string, Stage1XrtError>
//       // Collapse repeated separators, drop ".", resolve ".." lexically
//       // (pop a non-".." component), preserve the root, clamp ".." at an
//       // absolute/rooted root, keep leading ".." for relative paths, and
//       // return "." when nothing remains.  Idempotent.
//     join(parts: [string], style = style_posix)
//       -> Result<string, Stage1XrtError>
//       // List join.  Empty parts are ignored; a later absolute or
//       // volume-qualified part resets the accumulated result (POSIX leading
//       // `/`; Windows drive/UNC prefix; Windows root-relative `\x` preserves
//       // an existing volume and resets the rest); the combined path is
//       // cleaned.  Empty list, all-empty parts, and NUL are errors.
//     join_two(first, second, style = style_posix)
//       -> Result<string, Stage1XrtError>
//       // Two-argument convenience wrapper over join([first, second]).
//     normalize_separators(path, style = style_posix)
//       -> Result<string, Stage1XrtError>
//       // POSIX: identity (backslash is a filename character).  Windows:
//       // rewrite every `/` to `\`.  No collapsing, cleaning, or root/UNC
//       // validation is performed.
//     relative(base, target, style = style_posix)
//       -> Result<string, Stage1XrtError>
//       // Lexical relative path from cleaned base to cleaned target, using
//       // ".." components; "." when equal.  Errors when the cleaned roots
//       // differ (absolute vs relative, different drive/UNC root, or drive
//       // letter case mismatch).
//
//   Decomposition:
//     dirname(path, style = style_posix) -> Result<string, Stage1XrtError>
//       // Lexical parent: ignore trailing separators, drop the final
//       // component, clean the remaining prefix.  Root-only paths return the
//       // canonical root; a single relative component returns ".".
//     base(path, style = style_posix) -> Result<string, Stage1XrtError>
//       // Final component after ignoring trailing separators.  Root-only
//       // paths return the canonical root string ("/", "\", "C:\", "C:",
//       // "\\host\share", ...).  "." and ".." are ordinary components.
//     basename(path, style = style_posix) -> Result<string, Stage1XrtError>
//       // Alias of base.
//     ext(path, style = style_posix) -> Result<string, Stage1XrtError>
//       // Extension including its leading dot, taken from the last '.' in the
//       // final component: "a.tar.gz" -> ".gz", "a." -> ".", ".bashrc" ->
//       // ".bashrc", "file" -> "".  Root-only paths and "." / ".." yield "".
//     stem(path, style = style_posix) -> Result<string, Stage1XrtError>
//       // Final component without its extension (base minus ext).  Root-only
//       // paths yield ""; "." and ".." are returned unchanged; ".bashrc" -> "".
//     split(path, style = style_posix) -> Result<Stage1XrtPathSplit, Stage1XrtError>
//       // { dir, file, ext, stem } for a path.  For root-only paths returns
//       // dir = canonical root and file = ext = stem = "".  Otherwise
//       // dir = dirname(path), file = base(path), ext = ext(path),
//       // stem = stem(path).  Trailing separators are ignored when finding
//       // the file component.
//     components(path, style = style_posix) -> Result<[string], Stage1XrtError>
//       // Components of clean(path): canonical root first when present, then
//       // cleaned components.  components(".") -> []; components("/a/../b")
//       // -> ["/", "b"]; components("C:\a\b") -> ["C:\", "a", "b"].
//     split_list(text, style = style_posix) -> Result<[string], Stage1XrtError>
//       // Splits a PATH-style list string on `:` (POSIX) or `;` (Windows),
//       // preserving empty entries: "" -> [], "a::b" -> ["a", "", "b"],
//       // "a:" -> ["a", ""].  NUL is an error.  Naive split: separators
//       // inside a path component cannot be escaped.
//
// Style and root semantics in detail:
//   POSIX:
//     - Only `/` separates components; `\` is never a separator.
//     - Root is `/` (one or more leading `/` collapse to `/`); absolute.
//     - Relative paths have no root; canonical empty relative result is ".".
//     - "//a" is treated like "/a" (the POSIX two-leading-slash
//       implementation-defined case is collapsed; this module has no host
//       network semantics).
//   Windows:
//     - Both `/` and `\` separate components on input; output uses `\`.
//     - UNC: a path starting with two separators parses `\\host` or
//       `\\host\share` as the root (extra leading separators are skipped;
//       `//host/share` is accepted and output as `\\host\share`).  The host
//       must be non-empty and must not be `.`, `..`, or `?`; a share, when
//       present, must not be `.` or `..`.  UNC roots are absolute and `..`
//       clamps at the root.  Device namespaces (`\\.\`, `\\?\`) are not
//       supported and are rejected as invalid UNC prefixes.
//     - Drive-absolute: ASCII letter + ':' + separator -> root `X:\`,
//       absolute; extra separators after the colon are collapsed.
//     - Drive-relative: ASCII letter + ':' not followed by a separator ->
//       volume root `X:`, NOT absolute.  `clean` keeps the volume with no
//       separator before the first component ("C:foo"), resolves `..` by
//       popping components after the volume, and retains leading `..`
//       ("C:..\x").  `join` appends a relative component directly after a
//       bare volume ("C:" + "foo" -> "C:foo"), and a rooted component
//       preserves the volume ("C:" + "\foo" -> "C:\foo").
//     - Root-relative: a single leading separator -> root `\`, absolute
//       (current drive).
//     - Relative: no root; canonical empty relative result is ".".
//     - Drive letters and all comparisons are case-sensitive; no case
//       folding is performed, even on Windows style.
//
// Error contract:
//   - Error messages are deterministic and prefixed `stage1_xrt_path: `.
//     Examples: `stage1_xrt_path: clean: path must not be empty`,
//     `stage1_xrt_path: join: path component must not contain NUL`,
//     `stage1_xrt_path: invalid UNC path: missing host`,
//     `stage1_xrt_path: relative: paths have different roots`.
//   - `join` errors on an empty parts list, a list whose parts are all empty,
//     NUL in any part, and malformed Windows UNC parts.
//   - `relative` errors when the cleaned roots differ (including a drive
//     letter case difference and drive-relative vs drive-absolute).
//
// Explicit limitations (prototype):
//   - Purely lexical: no filesystem access, existence or permission checks,
//     symlink resolution, realpath/canonicalization against the OS, current
//     directory or environment lookup, volume existence checks, Windows
//     reserved device names (CON, NUL, ...), `\\?\` extended-length paths,
//     `\\.\` device paths, ADS (`file:stream`), or trailing-dot/space rules.
//   - No case-insensitive matching or case folding on any style; Windows
//     paths are compared and cleaned case-sensitively.
//   - No Unicode normalization, locale collation, or grapheme clustering.
//     Separators are ASCII scalars; all other scalars pass through unchanged
//     and are compared by scalar value.
//   - `clean` is lexical only.  "a/../../b" cleans to "../b" for relative
//     paths and clamps at the root for absolute paths; it never consults the
//     filesystem to resolve symlinks or mount points.
//   - `split_list` performs a naive separator split and cannot represent a
//     path containing the list separator.
//   - Strings are immutable; each operation scans and allocates O(n) scalars
//     with list-backed helpers.  Memory exhaustion is not recoverable.
//     Single-threaded; no shared-growth alias concerns.
//   - The module is wired into the pure-X runtime assembly (Round 3) but not the compiler, stage1 self-hosting
//     compiler, or stdlib; internal helper declarations are private by
//     convention and may change without notice.

module stage1_xrt_path

import stage1_xrt

// ---------------------------------------------------------------- types

// Explicit separator policy.  `style_posix` is the default for every public
// function; `style_windows` enables drive/UNC/backslash handling.
choice Stage1XrtPathStyle {
    style_posix,
    style_windows,
}

// Decomposition of a path into directory, final file name, extension, and
// stem.  See `split` for root-only and trailing-separator rules.
record Stage1XrtPathSplit {
    dir: string,
    file: string,
    ext: string,
    stem: string,
}

// Internal parsed root prefix of a path.
//   prefix:        canonical output root ("/", "\", "C:\", "C:", "\\host\share",
//                  "\\host", or "")
//   absolute:      true for rooted/absolute paths (not drive-relative "C:")
//   rooted:        true when prefix ends in a separator or is a UNC root
//                  (false for drive-relative "C:" and relative paths)
//   prefix_end:    scalar index in the input immediately after the root prefix
//   content_start: scalar index of the first component (after separators)
record Stage1XrtPathRoot {
    prefix: string,
    absolute: boolean,
    rooted: boolean,
    prefix_end: integer,
    content_start: integer,
}

// Internal cleaned-path analysis used by equal/is_clean/components/relative/
// has_prefix.
record Stage1XrtPathAnalysis {
    cleaned: string,
    root: Stage1XrtPathRoot,
    components: [string],
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_path_internal_syntax_error(detail: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_path: " + detail)
}

function stage1_xrt_path_internal_error(operation: string, detail: string) -> Stage1XrtError {
    return stage1_xrt_path_internal_syntax_error(operation + ": " + detail)
}

function stage1_xrt_path_internal_is_windows(style: Stage1XrtPathStyle) -> boolean {
    when style is {
        Stage1XrtPathStyle.style_windows => { return true }
        Stage1XrtPathStyle.style_posix => { return false }
    }
    return false
}

function stage1_xrt_path_internal_separator(windows: boolean) -> string {
    if windows then {
        return "\\"
    }
    return "/"
}

function stage1_xrt_path_internal_is_sep(ch: character, windows: boolean) -> boolean {
    let code = ch as integer
    if code == 47 then {
        return true
    }
    if windows and code == 92 then {
        return true
    }
    return false
}

function stage1_xrt_path_internal_is_ascii_letter(ch: character) -> boolean {
    let code = ch as integer
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
}

function stage1_xrt_path_internal_has_nul(text: string) -> boolean {
    let length = text.length()
    let mutable index = 0
    while index < length {
        if (text[index] as integer) == 0 then {
            return true
        }
        index += 1
    }
    return false
}

function stage1_xrt_path_internal_check_no_nul(text: string, operation: string) -> Result<unit, Stage1XrtError> {
    if stage1_xrt_path_internal_has_nul(text) then {
        return Result.error(problem: stage1_xrt_path_internal_error(operation, "path must not contain NUL"))
    }
    return Result.ok(value: ())
}

function stage1_xrt_path_internal_check_path(path: string, operation: string) -> Result<unit, Stage1XrtError> {
    if path.length() == 0 then {
        return Result.error(problem: stage1_xrt_path_internal_error(operation, "path must not be empty"))
    }
    return stage1_xrt_path_internal_check_no_nul(path, operation)
}

// Parses the root/volume prefix of a validated non-empty, NUL-free path.
// Returns a typed error only for malformed Windows UNC prefixes.
function stage1_xrt_path_internal_parse_root(path: string, windows: boolean) -> Result<Stage1XrtPathRoot, Stage1XrtError> {
    let length = path.length()
    if length == 0 then {
        return Result.ok(value: Stage1XrtPathRoot(
            prefix: "", absolute: false, rooted: false, prefix_end: 0, content_start: 0))
    }
    if not windows then {
        if path[0] == '/' then {
            let mutable pos = 1
            while pos < length and path[pos] == '/' {
                pos += 1
            }
            return Result.ok(value: Stage1XrtPathRoot(
                prefix: "/", absolute: true, rooted: true, prefix_end: 1, content_start: pos))
        }
        return Result.ok(value: Stage1XrtPathRoot(
            prefix: "", absolute: false, rooted: false, prefix_end: 0, content_start: 0))
    }
    // Windows UNC: two leading separators, then a required host and optional
    // share.
    if length >= 2 and stage1_xrt_path_internal_is_sep(path[0], true) and stage1_xrt_path_internal_is_sep(path[1], true) then {
        let mutable pos = 2
        while pos < length and stage1_xrt_path_internal_is_sep(path[pos], true) {
            pos += 1
        }
        let host_start = pos
        while pos < length and not stage1_xrt_path_internal_is_sep(path[pos], true) {
            pos += 1
        }
        if pos == host_start then {
            return Result.error(problem: stage1_xrt_path_internal_syntax_error("invalid UNC path: missing host"))
        }
        let host = path[from host_start until pos]
        if host == "." or host == ".." or host == "?" then {
            return Result.error(problem: stage1_xrt_path_internal_syntax_error(
                "invalid UNC path: unsupported host '" + host + "'"))
        }
        let host_end = pos
        let mutable prefix = "\\\\" + host
        let mutable prefix_end = host_end
        let mutable content_start = length
        if pos < length then {
            let mutable after_host = pos
            while after_host < length and stage1_xrt_path_internal_is_sep(path[after_host], true) {
                after_host += 1
            }
            if after_host < length then {
                let share_start = after_host
                let mutable share_end = after_host
                while share_end < length and not stage1_xrt_path_internal_is_sep(path[share_end], true) {
                    share_end += 1
                }
                let share = path[from share_start until share_end]
                if share == "." or share == ".." then {
                    return Result.error(problem: stage1_xrt_path_internal_syntax_error(
                        "invalid UNC path: unsupported share '" + share + "'"))
                }
                prefix = prefix + "\\" + share
                prefix_end = share_end
                let mutable after_share = share_end
                while after_share < length and stage1_xrt_path_internal_is_sep(path[after_share], true) {
                    after_share += 1
                }
                content_start = after_share
            }
        }
        return Result.ok(value: Stage1XrtPathRoot(
            prefix: prefix, absolute: true, rooted: true,
            prefix_end: prefix_end, content_start: content_start))
    }
    // Windows drive: ASCII letter + ':'.
    if length >= 2 and stage1_xrt_path_internal_is_ascii_letter(path[0]) and path[1] == ':' then {
        let volume = path[from 0 until 2]
        if length >= 3 and stage1_xrt_path_internal_is_sep(path[2], true) then {
            let mutable pos = 3
            while pos < length and stage1_xrt_path_internal_is_sep(path[pos], true) {
                pos += 1
            }
            return Result.ok(value: Stage1XrtPathRoot(
                prefix: volume + "\\", absolute: true, rooted: true,
                prefix_end: 3, content_start: pos))
        }
        return Result.ok(value: Stage1XrtPathRoot(
            prefix: volume, absolute: false, rooted: false,
            prefix_end: 2, content_start: 2))
    }
    // Windows root-relative: single leading separator.
    if stage1_xrt_path_internal_is_sep(path[0], true) then {
        let mutable pos = 1
        while pos < length and stage1_xrt_path_internal_is_sep(path[pos], true) {
            pos += 1
        }
        return Result.ok(value: Stage1XrtPathRoot(
            prefix: "\\", absolute: true, rooted: true, prefix_end: 1, content_start: pos))
    }
    return Result.ok(value: Stage1XrtPathRoot(
        prefix: "", absolute: false, rooted: false, prefix_end: 0, content_start: 0))
}

// Raw component split from `start` to end of path; empty components are
// skipped, while "." and ".." are returned as ordinary components.
function stage1_xrt_path_internal_parse_components(path: string, start: integer, windows: boolean) -> [string] {
    let length = path.length()
    let mutable out: [string] = []
    let mutable pos = start
    while pos < length {
        while pos < length and stage1_xrt_path_internal_is_sep(path[pos], windows) {
            pos += 1
        }
        let component_start = pos
        while pos < length and not stage1_xrt_path_internal_is_sep(path[pos], windows) {
            pos += 1
        }
        if pos > component_start then {
            out.push(path[from component_start until pos])
        }
    }
    return out
}

// Resolves "." and ".." components.  ".." pops a non-".." component when
// possible, is dropped for absolute/rooted paths, and is retained for
// relative paths (including drive-relative Windows volumes).
function stage1_xrt_path_internal_resolve(components: [string], absolute: boolean) -> [string] {
    let mutable stack: [string] = []
    let count = components.length()
    let mutable index = 0
    while index < count {
        let component = components[index]
        if component == "." then {
            // skip
        } else if component == ".." then {
            if stack.length() > 0 and stack[stack.length() - 1] != ".." then {
                stack.pop()
            } else if not absolute then {
                stack.push(component)
            }
        } else {
            stack.push(component)
        }
        index += 1
    }
    return stack
}

function stage1_xrt_path_internal_format(root: Stage1XrtPathRoot, components: [string], windows: boolean) -> string {
    let separator = stage1_xrt_path_internal_separator(windows)
    let joined = stage1_xrt.string_join(components, separator)
    if root.prefix.length() == 0 then {
        if joined.length() == 0 then {
            return "."
        }
        return joined
    }
    if not root.rooted then {
        // Windows drive-relative volume such as "C:"; no separator follows it.
        return root.prefix + joined
    }
    if joined.length() == 0 then {
        return root.prefix
    }
    if stage1_xrt_path_internal_is_sep(root.prefix[root.prefix.length() - 1], windows) then {
        return root.prefix + joined
    }
    return root.prefix + separator + joined
}

// Validated non-empty, NUL-free clean implementation.
function stage1_xrt_path_internal_clean(path: string, windows: boolean) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_parse_root(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let raw = stage1_xrt_path_internal_parse_components(path, root.content_start, windows)
            let stack = stage1_xrt_path_internal_resolve(raw, root.absolute)
            return Result.ok(value: stage1_xrt_path_internal_format(root, stack, windows))
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("clean", "internal parse failure"))
}

function stage1_xrt_path_internal_root_only(path: string, root: Stage1XrtPathRoot, windows: boolean) -> boolean {
    let length = path.length()
    let mutable end = length
    while end > root.prefix_end and stage1_xrt_path_internal_is_sep(path[end - 1], windows) {
        end -= 1
    }
    return end <= root.prefix_end
}

function stage1_xrt_path_internal_base_value(path: string, root: Stage1XrtPathRoot, windows: boolean) -> string {
    let length = path.length()
    let mutable end = length
    while end > root.prefix_end and stage1_xrt_path_internal_is_sep(path[end - 1], windows) {
        end -= 1
    }
    if end <= root.prefix_end then {
        return root.prefix
    }
    let mutable index = end - 1
    while index >= root.prefix_end and not stage1_xrt_path_internal_is_sep(path[index], windows) {
        index -= 1
    }
    return path[from index + 1 until end]
}

function stage1_xrt_path_internal_dirname_value(path: string, root: Stage1XrtPathRoot, windows: boolean) -> Result<string, Stage1XrtError> {
    let length = path.length()
    let mutable end = length
    while end > root.prefix_end and stage1_xrt_path_internal_is_sep(path[end - 1], windows) {
        end -= 1
    }
    if end <= root.prefix_end then {
        return Result.ok(value: root.prefix)
    }
    let mutable index = end - 1
    while index >= root.prefix_end and not stage1_xrt_path_internal_is_sep(path[index], windows) {
        index -= 1
    }
    if index < root.prefix_end then {
        if root.prefix.length() > 0 then {
            return Result.ok(value: root.prefix)
        }
        return Result.ok(value: ".")
    }
    let prefix = path[from 0 until index]
    return stage1_xrt_path_internal_clean(prefix, windows)
}

function stage1_xrt_path_internal_ext_from_base(base: string, root_only: boolean) -> string {
    if root_only then {
        return ""
    }
    if base == "." or base == ".." then {
        return ""
    }
    let mutable index = base.length() - 1
    while index >= 0 {
        if base[index] == '.' then {
            return base[from index until base.length()]
        }
        index -= 1
    }
    return ""
}

function stage1_xrt_path_internal_stem_from_base(base: string, root_only: boolean) -> string {
    if root_only then {
        return ""
    }
    if base == "." or base == ".." then {
        return base
    }
    let mutable index = base.length() - 1
    while index >= 0 {
        if base[index] == '.' then {
            return base[from 0 until index]
        }
        index -= 1
    }
    return base
}

function stage1_xrt_path_internal_components_with_root(path: string, root: Stage1XrtPathRoot, windows: boolean) -> [string] {
    let raw = stage1_xrt_path_internal_parse_components(path, root.content_start, windows)
    let stack = stage1_xrt_path_internal_resolve(raw, root.absolute)
    let mutable out: [string] = []
    if root.prefix.length() > 0 then {
        out.push(root.prefix)
    }
    let mutable index = 0
    while index < stack.length() {
        out.push(stack[index])
        index += 1
    }
    return out
}

// Cleans `path` and parses its canonical root and component list.
function stage1_xrt_path_internal_analyze(path: string, windows: boolean) -> Result<Stage1XrtPathAnalysis, Stage1XrtError> {
    when stage1_xrt_path_internal_clean(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: cleaned) => {
            when stage1_xrt_path_internal_parse_root(cleaned, windows) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: root) => {
                    let components = stage1_xrt_path_internal_components_with_root(cleaned, root, windows)
                    return Result.ok(value: Stage1XrtPathAnalysis(cleaned: cleaned, root: root, components: components))
                }
            }
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("path", "internal analysis failure"))
}

// True when `root.prefix` carries a Windows volume (drive or UNC).
function stage1_xrt_path_internal_has_volume(root: Stage1XrtPathRoot) -> boolean {
    let prefix = root.prefix
    if prefix.length() < 2 then {
        return false
    }
    if (prefix[0] as integer) == 92 and (prefix[1] as integer) == 92 then {
        return true
    }
    if prefix[1] == ':' then {
        return true
    }
    return false
}

// Volume portion of a Windows root: "C:" for drive roots, or the full UNC
// root ("\\host\share" / "\\host") for UNC roots; "" otherwise.
function stage1_xrt_path_internal_volume(root: Stage1XrtPathRoot) -> string {
    let prefix = root.prefix
    if prefix.length() >= 2 and (prefix[0] as integer) == 92 and (prefix[1] as integer) == 92 then {
        return prefix
    }
    if prefix.length() >= 2 and prefix[1] == ':' then {
        return prefix[from 0 until 2]
    }
    return ""
}

function stage1_xrt_path_internal_is_bare_drive(text: string) -> boolean {
    if text.length() != 2 then {
        return false
    }
    if text[1] != ':' then {
        return false
    }
    return stage1_xrt_path_internal_is_ascii_letter(text[0])
}

// ---------------------------------------------------------------- predicates

// Reports whether path is absolute under the given style.  The empty path is
// not absolute (Result.ok(false)); NUL and malformed Windows UNC prefixes are
// errors.  Windows drive-relative "C:" / "C:foo" is not absolute.
function stage1_xrt_path_is_absolute(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<boolean, Stage1XrtError> {
    when stage1_xrt_path_internal_check_no_nul(path, "is_absolute") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if path.length() == 0 then {
        return Result.ok(value: false)
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_parse_root(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => { return Result.ok(value: root.absolute) }
    }
    return Result.ok(value: false)
}

// True iff clean(path) equals path exactly (same text and separators).
function stage1_xrt_path_is_clean(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<boolean, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "is_clean") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_analyze(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: analysis) => {
            return Result.ok(value: stage1_xrt.string_equal(analysis.cleaned, path))
        }
    }
    return Result.ok(value: false)
}

// Cleaned content equality: clean(left) == clean(right), case-sensitive.
function stage1_xrt_path_equal(left: string, right: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<boolean, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(left, "equal left") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when stage1_xrt_path_internal_check_path(right, "equal right") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_analyze(left, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: left_analysis) => {
            when stage1_xrt_path_internal_analyze(right, windows) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: right_analysis) => {
                    return Result.ok(value: stage1_xrt.string_equal(left_analysis.cleaned, right_analysis.cleaned))
                }
            }
        }
    }
    return Result.ok(value: false)
}

// Component-wise prefix test on cleaned paths.  The root prefix is a
// component; an empty component list (prefix ".") matches every valid path.
function stage1_xrt_path_has_prefix(path: string, prefix: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<boolean, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "has_prefix path") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when stage1_xrt_path_internal_check_path(prefix, "has_prefix prefix") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_analyze(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: path_analysis) => {
            when stage1_xrt_path_internal_analyze(prefix, windows) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: prefix_analysis) => {
                    if prefix_analysis.components.length() > path_analysis.components.length() then {
                        return Result.ok(value: false)
                    }
                    let mutable index = 0
                    while index < prefix_analysis.components.length() {
                        if not stage1_xrt.string_equal(prefix_analysis.components[index], path_analysis.components[index]) then {
                            return Result.ok(value: false)
                        }
                        index += 1
                    }
                    return Result.ok(value: true)
                }
            }
        }
    }
    return Result.ok(value: false)
}

// ---------------------------------------------------------------- normalization and composition

// Lexically cleans a path.  See the header for the full contract.
function stage1_xrt_path_clean(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "clean") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    return stage1_xrt_path_internal_clean(path, stage1_xrt_path_internal_is_windows(style))
}

// Joins a list of path parts.  Empty parts are ignored; a later absolute or
// volume-qualified part resets the accumulated result; the result is cleaned.
function stage1_xrt_path_join(parts: [string], style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    let count = parts.length()
    if count == 0 then {
        return Result.error(problem: stage1_xrt_path_internal_error("join", "requires at least one path component"))
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    let separator = stage1_xrt_path_internal_separator(windows)
    let mutable out = ""
    let mutable has_part = false
    let mutable index = 0
    while index < count {
        let part = parts[index]
        if stage1_xrt_path_internal_has_nul(part) then {
            return Result.error(problem: stage1_xrt_path_internal_error("join", "path component must not contain NUL"))
        }
        if part.length() > 0 then {
            has_part = true
            when stage1_xrt_path_internal_parse_root(part, windows) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: part_root) => {
                    if windows then {
                        if stage1_xrt_path_internal_has_volume(part_root) then {
                            out = part
                        } else if stage1_xrt_path_internal_is_sep(part[0], true) then {
                            let mutable volume = ""
                            if out.length() > 0 then {
                                when stage1_xrt_path_internal_parse_root(out, true) is {
                                    Result.error(problem: _) => { volume = "" }
                                    Result.ok(value: out_root) => {
                                        if stage1_xrt_path_internal_has_volume(out_root) then {
                                            volume = stage1_xrt_path_internal_volume(out_root)
                                        }
                                    }
                                }
                            }
                            if volume.length() > 0 then {
                                out = volume + part
                            } else {
                                out = part
                            }
                        } else if out.length() == 0 then {
                            out = part
                        } else if stage1_xrt_path_internal_is_sep(out[out.length() - 1], true) then {
                            out = out + part
                        } else if stage1_xrt_path_internal_is_bare_drive(out) then {
                            out = out + part
                        } else {
                            out = out + separator + part
                        }
                    } else {
                        if stage1_xrt_path_internal_is_sep(part[0], false) then {
                            out = part
                        } else if out.length() == 0 then {
                            out = part
                        } else if stage1_xrt_path_internal_is_sep(out[out.length() - 1], false) then {
                            out = out + part
                        } else {
                            out = out + separator + part
                        }
                    }
                }
            }
        }
        index += 1
    }
    if not has_part then {
        return Result.error(problem: stage1_xrt_path_internal_error("join", "requires at least one non-empty path component"))
    }
    return stage1_xrt_path_internal_clean(out, windows)
}

// Two-argument convenience wrapper over join([first, second]).
function stage1_xrt_path_join_two(first: string, second: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    let mutable parts: [string] = []
    parts.push(first)
    parts.push(second)
    return stage1_xrt_path_join(parts, style)
}

// Rewrites separators to the style's canonical separator without cleaning or
// collapsing.  POSIX is the identity; Windows rewrites `/` to `\`.
function stage1_xrt_path_normalize_separators(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "normalize_separators") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    if not windows then {
        return Result.ok(value: path)
    }
    let length = path.length()
    let mutable out = stage1_xrt.buf_new(length)
    let mutable index = 0
    while index < length {
        let code = path[index] as integer
        if code == 47 then {
            stage1_xrt.utf8_encode_into(out, 92)
        } else {
            stage1_xrt.utf8_encode_into(out, code)
        }
        index += 1
    }
    return stage1_xrt.buf_to_string(out)
}

// Lexical relative path from cleaned base to cleaned target.  Errors when the
// cleaned roots differ.  Returns "." when both paths are equal.
function stage1_xrt_path_relative(base: string, target: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(base, "relative base") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    when stage1_xrt_path_internal_check_path(target, "relative target") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_analyze(base, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: base_analysis) => {
            when stage1_xrt_path_internal_analyze(target, windows) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: target_analysis) => {
                    if not stage1_xrt.string_equal(base_analysis.root.prefix, target_analysis.root.prefix) then {
                        return Result.error(problem: stage1_xrt_path_internal_error("relative", "paths have different roots"))
                    }
                    let base_components = base_analysis.components
                    let target_components = target_analysis.components
                    let mutable common = 0
                    while common < base_components.length() and common < target_components.length() {
                        if not stage1_xrt.string_equal(base_components[common], target_components[common]) then {
                            break
                        }
                        common += 1
                    }
                    let mutable out: [string] = []
                    let mutable index = common
                    while index < base_components.length() {
                        out.push("..")
                        index += 1
                    }
                    index = common
                    while index < target_components.length() {
                        out.push(target_components[index])
                        index += 1
                    }
                    if out.length() == 0 then {
                        return Result.ok(value: ".")
                    }
                    return Result.ok(value: stage1_xrt.string_join(out, stage1_xrt_path_internal_separator(windows)))
                }
            }
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("relative", "internal analysis failure"))
}

// ---------------------------------------------------------------- decomposition

// Lexical parent directory: ignore trailing separators, drop the final
// component, and clean the remaining prefix.
function stage1_xrt_path_dirname(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "dirname") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_parse_root(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            return stage1_xrt_path_internal_dirname_value(path, root, windows)
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("dirname", "internal parse failure"))
}

// Final component after ignoring trailing separators.  Root-only paths return
// the canonical root string.
function stage1_xrt_path_base(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "base") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_parse_root(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            return Result.ok(value: stage1_xrt_path_internal_base_value(path, root, windows))
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("base", "internal parse failure"))
}

// Alias of base.
function stage1_xrt_path_basename(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    return stage1_xrt_path_base(path, style)
}

// Extension including its leading dot, from the last '.' in the final
// component.  Root-only paths and "." / ".." yield "".
function stage1_xrt_path_ext(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "ext") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_parse_root(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let root_only = stage1_xrt_path_internal_root_only(path, root, windows)
            let base = stage1_xrt_path_internal_base_value(path, root, windows)
            return Result.ok(value: stage1_xrt_path_internal_ext_from_base(base, root_only))
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("ext", "internal parse failure"))
}

// Final component without its extension.  Root-only paths yield ""; "."
// and ".." are returned unchanged.
function stage1_xrt_path_stem(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<string, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "stem") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_parse_root(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            let root_only = stage1_xrt_path_internal_root_only(path, root, windows)
            let base = stage1_xrt_path_internal_base_value(path, root, windows)
            return Result.ok(value: stage1_xrt_path_internal_stem_from_base(base, root_only))
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("stem", "internal parse failure"))
}

// Splits a path into dir, file, ext, and stem.  Root-only paths return
// dir = canonical root and empty file/ext/stem.
function stage1_xrt_path_split(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<Stage1XrtPathSplit, Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "split") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_parse_root(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: root) => {
            if stage1_xrt_path_internal_root_only(path, root, windows) then {
                return Result.ok(value: Stage1XrtPathSplit(dir: root.prefix, file: "", ext: "", stem: ""))
            }
            let base = stage1_xrt_path_internal_base_value(path, root, windows)
            let extension = stage1_xrt_path_internal_ext_from_base(base, false)
            let stem_value = stage1_xrt_path_internal_stem_from_base(base, false)
            when stage1_xrt_path_internal_dirname_value(path, root, windows) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: dir) => {
                    return Result.ok(value: Stage1XrtPathSplit(
                        dir: dir, file: base, ext: extension, stem: stem_value))
                }
            }
        }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("split", "internal parse failure"))
}

// Components of clean(path): canonical root first when present, then cleaned
// components.  components(".") -> [].
function stage1_xrt_path_components(path: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<[string], Stage1XrtError> {
    when stage1_xrt_path_internal_check_path(path, "components") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    when stage1_xrt_path_internal_analyze(path, windows) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: analysis) => { return Result.ok(value: analysis.components) }
    }
    return Result.error(problem: stage1_xrt_path_internal_error("components", "internal analysis failure"))
}

// Splits a PATH-style list on ':' (POSIX) or ';' (Windows), preserving empty
// entries.  Empty text yields []; NUL is an error.
function stage1_xrt_path_split_list(text: string, style: Stage1XrtPathStyle = Stage1XrtPathStyle.style_posix) -> Result<[string], Stage1XrtError> {
    when stage1_xrt_path_internal_check_no_nul(text, "split_list") is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    let mutable out: [string] = []
    let length = text.length()
    if length == 0 then {
        return Result.ok(value: out)
    }
    let windows = stage1_xrt_path_internal_is_windows(style)
    let mutable separator_code = 58
    if windows then {
        separator_code = 59
    }
    let mutable start = 0
    let mutable index = 0
    while index < length {
        if (text[index] as integer) == separator_code then {
            out.push(text[from start until index])
            start = index + 1
        }
        index += 1
    }
    out.push(text[from start until length])
    return Result.ok(value: out)
}
