// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package module defines the module.Version type along with support code.
//
// The [module.Version] type is a simple Path, Version pair:
//
//	type Version struct {
//		Path string
//		Version string
//	}
//
// There are no restrictions imposed directly by use of this structure,
// but additional checking functions, most notably [Check], verify that
// a particular path, version pair is valid.
//
// # Escaped Paths
//
// Module paths appear as substrings of file system paths
// (in the download cache) and of web server URLs in the proxy protocol.
// In general we cannot rely on file systems to be case-sensitive,
// nor can we rely on web servers, since they read from file systems.
// That is, we cannot rely on the file system to keep rsc.io/QUOTE
// and rsc.io/quote separate. Windows and macOS don't.
// Instead, we must never require two different casings of a file path.
// Because we want the download cache to match the proxy protocol,
// and because we want the proxy protocol to be possible to serve
// from a tree of static files (which might be stored on a case-insensitive
// file system), the proxy protocol must never require two different casings
// of a URL path either.
//
// One possibility would be to make the escaped form be the lowercase
// hexadecimal encoding of the actual path bytes. This would avoid ever
// needing different casings of a file path, but it would be fairly illegible
// to most programmers when those paths appeared in the file system
// (including in file paths in compiler errors and stack traces)
// in web server logs, and so on. Instead, we want a safe escaped form that
// leaves most paths unaltered.
//
// The safe escaped form is to replace every uppercase letter
// with an exclamation mark followed by the letter's lowercase equivalent.
//
// For example,
//
//	github.com/Azure/azure-sdk-for-go ->  github.com/!azure/azure-sdk-for-go.
//	github.com/GoogleCloudPlatform/cloudsql-proxy -> github.com/!google!cloud!platform/cloudsql-proxy
//	github.com/Sirupsen/logrus -> github.com/!sirupsen/logrus.
//
// Import paths that avoid upper-case letters are left unchanged.
// Note that because import paths are ASCII-only and avoid various
// problematic punctuation (like : < and >), the escaped form is also ASCII-only
// and avoids the same problematic punctuation.
//
// Import paths have never allowed exclamation marks, so there is no
// need to define how to escape a literal !.
//
// # Unicode Restrictions
//
// Today, paths are disallowed from using Unicode.
//
// Although paths are currently disallowed from using Unicode,
// we would like at some point to allow Unicode letters as well, to assume that
// file systems and URLs are Unicode-safe (storing UTF-8), and apply
// the !-for-uppercase convention for escaping them in the file system.
// But there are at least two subtle considerations.
//
// First, note that not all case-fold equivalent distinct runes
// form an upper/lower pair.
// For example, U+004B ('K'), U+006B ('k'), and U+212A ('K' for Kelvin)
// are three distinct runes that case-fold to each other.
// When we do add Unicode letters, we must not assume that upper/lower
// are the only case-equivalent pairs.
// Perhaps the Kelvin symbol would be disallowed entirely, for example.
// Or perhaps it would escape as "!!k", or perhaps as "(212A)".
//
// Second, it would be nice to allow Unicode marks as well as letters,
// but marks include combining marks, and then we must deal not
// only with case folding but also normalization: both U+00E9 ('é')
// and U+0065 U+0301 ('e' followed by combining acute accent)
// look the same on the page and are treated by some file systems
// as the same path. If we do allow Unicode marks in paths, there
// must be some kind of normalization to allow only one canonical
// encoding of any character used in an import path.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/mod/module/module.go
module module

import cmp
import errors
import fmt
import path
import slices
import strings
import unicode
import unicode.utf8
import "golang.org/x/mod/semver"

// A Version (for clients, a module.Version) is defined by a module path and version pair.
// These are stored in their plain (unescaped) form.
export struct Version {
    export path: string,
    export version: string,
}

// Version.string returns a representation of the Version suitable for logging
// (Path@Version, or just Path if Version is empty).
export function (m: Version).string() -> string {
    if m.version == "" {
        return m.path
    }
    return m.path + "@" + m.version
}

// A ModuleError indicates an error specific to a module.
export struct ModuleError {
    export path: string,
    export version: string,
    export err: Error,
}

// version_error returns a `ModuleError` derived from a `Version` and error,
// or err itself if it is already such an error.
export function version_error(v: Version, err: Error) -> Error {
    let mutable m_err: &ModuleError = nil
    if errors::as(err, &m_err) and m_err.path == v.path and m_err.version == v.version {
        return err
    }
    return &ModuleError { path: v.path, version: v.version, err: err }
}

export function (e: &ModuleError).error() -> string {
    {
        let (mutable v, ok) = try_as<&InvalidVersionError>(e.err)
        if ok {
            return fmt::sprintf("%s@%s: invalid %s: %v", e.path, v.version, v.noun(), v.err)
        }
    }
    if e.version != "" {
        return fmt::sprintf("%s@%s: %v", e.path, e.version, e.err)
    }
    return fmt::sprintf("module %s: %v", e.path, e.err)
}

export function (e: &ModuleError).unwrap() -> Error {
    return e.err
}

// An InvalidVersionError indicates an error specific to a version, with the
// module path unknown or specified externally.
// A `ModuleError` may wrap an InvalidVersionError, but an InvalidVersionError
// must not wrap a ModuleError.
export struct InvalidVersionError {
    export version: string,
    export pseudo: boolean,
    export err: Error,
}

// InvalidVersionError.noun returns either "version" or "pseudo-version", depending on whether
// e.Version is a pseudo-version.
function (e: &InvalidVersionError).noun() -> string {
    if e.pseudo {
        return "pseudo-version"
    }
    return "version"
}

export function (mutable e: &InvalidVersionError).error() -> string {
    return fmt::sprintf("%s %q invalid: %s", e.noun(), e.version, e.err)
}

export function (e: &InvalidVersionError).unwrap() -> Error {
    return e.err
}

// An InvalidPathError indicates a module, import, or file path doesn't
// satisfy all naming constraints. See `check_path`, `check_import_path`,
// and `check_file_path` for specific restrictions.
export struct InvalidPathError {
    export kind: string,
    export path: string,
    export err: Error,
}

export function (e: &InvalidPathError).error() -> string {
    return fmt::sprintf("malformed %s path %q: %v", e.kind, e.path, e.err)
}

export function (e: &InvalidPathError).unwrap() -> Error {
    return e.err
}

// check checks that a given module path, version pair is valid.
// In addition to the path being a valid module path
// and the version being a valid semantic version,
// the two must correspond.
// For example, the path "yaml/v2" only corresponds to
// semantic versions beginning with "v2.".
export function check(path: string, version: string) -> Error {
    {
        let err = check_path(path)
        if err != nil {
            return err
        }
    }
    if not semver::is_valid(version) {
        return &ModuleError { path: path, err: &InvalidVersionError { version: version, err: errors::new("not a semantic version") } }
    }
    let (_, path_major, _) = split_path_version(path)
    {
        let err = check_path_major(version, path_major)
        if err != nil {
            return &ModuleError { path: path, err: err }
        }
    }
    return nil
}

// first_path_ok reports whether r can appear in the first element of a module path.
// The first element of the path must be an LDH domain name, at least for now.
// To avoid case ambiguity, the domain name must be entirely lower case.
function first_path_ok(r: character) -> boolean {
    return r == '-' or r == '.' or ('0' <= r and r <= '9') or ('a' <= r and r <= 'z')
}

// mod_path_ok reports whether r can appear in a module path element.
// Paths can be ASCII letters, ASCII digits, and limited ASCII punctuation: - . _ and ~.
// This matches what "go get" has historically recognized in import paths,
// and avoids confusing sequences like '%20' or '+' that would change meaning
// if used in a URL.
// TODO(rsc): We would like to allow Unicode letters, but that requires additional
// care in the safe encoding (see "escaped paths" above).
function mod_path_ok(r: character) -> boolean {
    if r < utf8::RUNE_SELF {
        return r == '-' or r == '.' or r == '_' or r == '~' or ('0' <= r and r <= '9') or ('A' <= r and r <= 'Z') or ('a' <= r and r <= 'z')
    }
    return false
}

// import_path_ok reports whether r can appear in a package import path element.
// Import paths are intermediate between module paths and file paths: we
// disallow characters that would be confusing or ambiguous as arguments to
// 'go get' (such as '@' and ' ' ), but allow certain characters that are
// otherwise-unambiguous on the command line and historically used for some
// binary names (such as '++' as a suffix for compiler binaries and wrappers).
function import_path_ok(r: character) -> boolean {
    return mod_path_ok(r) or r == '+'
}

// file_name_ok reports whether r can appear in a file name.
// For now we allow all Unicode letters but otherwise limit to pathOK plus a few more punctuation characters.
// If we expand the set of allowed characters here, we have to
// work harder at detecting potential case-folding and normalization collisions.
// See note about "escaped paths" above.
function file_name_ok(r: character) -> boolean {
    if r < utf8::RUNE_SELF {
        // Entire set of ASCII punctuation, from which we remove characters:
        // ! " # $ % & ' ( ) * + , - . / : ; < = > ? @ [ \ ] ^ _ ` { | } ~
        // We disallow some shell special characters: " ' * < > ? ` |
        // (Note that some of those are disallowed by the Windows file system as well.)
        // We also disallow path separators / : and \ (fileNameOK is only called on path element characters).
        // We allow spaces (U+0020) in file names.
        const ALLOWED = "!#$%&()+,-.=@[]^_{}~ "
        if ('0' <= r and r <= '9') or ('A' <= r and r <= 'Z') or ('a' <= r and r <= 'z') {
            return true
        }
        return strings::contains_rune(ALLOWED, r)
    }
    return unicode::is_letter(r)
}

// check_path checks that a module path is valid.
// A valid module path is a valid import path, as checked by `check_import_path`,
// with three additional constraints.
// First, the leading path element (up to the first slash, if any),
// by convention a domain name, must contain only lower-case ASCII letters,
// ASCII digits, dots (U+002E), and dashes (U+002D);
// it must contain at least one dot and cannot start with a dash.
// Second, for a final path element of the form /vN, where N looks numeric
// (ASCII digits and dots) must not begin with a leading zero, must not be /v1,
// and must not contain any dots. For paths beginning with "gopkg.in/",
// this second requirement is replaced by a requirement that the path
// follow the gopkg.in server's conventions.
// Third, no path element may begin with a dot.
export function check_path(path: string) -> Error {
    let mutable err: Error = nil
    defer function() {
        if err != nil {
            err = &InvalidPathError { kind: "module", path: path, err: err }
        }
    }()
    {
        let err = check_path_inner(path, MODULE_PATH)
        if err != nil {
            return err
        }
    }
    let mutable i = strings::index(path, "/")
    if i < 0 {
        i = path.length()
    }
    if i == 0 {
        return fmt::errorf("leading slash")
    }
    if not strings::contains(path[..<i], ".") {
        return fmt::errorf("missing dot in first path element")
    }
    if path[0] == '-' {
        return fmt::errorf("leading dash in first path element")
    }
    for r in path[..<i] {
        if not first_path_ok(r) {
            return fmt::errorf("invalid char %q in first path element", r)
        }
    }
    {
        let (_, _, ok) = split_path_version(path)
        if not ok {
            return fmt::errorf("invalid version")
        }
    }
    return nil
}

// check_import_path checks that an import path is valid.
// A valid import path consists of one or more valid path elements
// separated by slashes (U+002F). (It must not begin with nor end in a slash.)
// A valid path element is a non-empty string made up of
// ASCII letters, ASCII digits, and limited ASCII punctuation: - . _ and ~.
// It must not end with a dot (U+002E), nor contain two dots in a row.
// The element prefix up to the first dot must not be a reserved file name
// on Windows, regardless of case (CON, com1, NuL, and so on). The element
// must not have a suffix of a tilde followed by one or more ASCII digits
// (to exclude paths elements that look like Windows short-names).
// CheckImportPath may be less restrictive in the future, but see the
// top-level package documentation for additional information about
// subtleties of Unicode.
export function check_import_path(path: string) -> Error {
    {
        let err = check_path_inner(path, IMPORT_PATH)
        if err != nil {
            return &InvalidPathError { kind: "import", path: path, err: err }
        }
    }
    return nil
}

// PathKind indicates what kind of path we're checking. Module paths,
// import paths, and file paths have different restrictions.
type PathKind = integer

const MODULE_PATH: PathKind = 0

const IMPORT_PATH: PathKind = 1

const FILE_PATH: PathKind = 2

// check_path_inner checks that a general path is valid. kind indicates what
// specific constraints should be applied.
// checkPath returns an error describing why the path is not valid.
// Because these checks apply to module, import, and file paths,
// and because other checks may be applied, the caller is expected to wrap
// this error with `InvalidPathError`.
function check_path_inner(path: string, kind: PathKind) -> Error {
    if not utf8::valid_string(path) {
        return fmt::errorf("invalid UTF-8")
    }
    if path == "" {
        return fmt::errorf("empty string")
    }
    if path[0] == '-' and kind != FILE_PATH {
        return fmt::errorf("leading dash")
    }
    if strings::contains(path, "//") {
        return fmt::errorf("double slash")
    }
    if path[path.length() - 1] == '/' {
        return fmt::errorf("trailing slash")
    }
    let mutable elem_start = 0
    for (i, r) in path {
        if r == '/' {
            {
                let err = check_elem(path[elem_start..<i], kind)
                if err != nil {
                    return err
                }
            }
            elem_start = i + 1
        }
    }
    {
        let err = check_elem(path[elem_start..], kind)
        if err != nil {
            return err
        }
    }
    return nil
}

// check_elem checks whether an individual path element is valid.
function check_elem(elem: string, kind: PathKind) -> Error {
    if elem == "" {
        return fmt::errorf("empty path element")
    }
    if strings::count(elem, ".") == elem.length() {
        return fmt::errorf("invalid path element %q", elem)
    }
    if elem[0] == '.' and kind == MODULE_PATH {
        return fmt::errorf("leading dot in path element")
    }
    if elem[elem.length() - 1] == '.' {
        return fmt::errorf("trailing dot in path element")
    }
    for r in elem {
        let mutable ok = false
        when kind is {
            MODULE_PATH => {
                ok = mod_path_ok(r)
            }
            IMPORT_PATH => {
                ok = import_path_ok(r)
            }
            FILE_PATH => {
                ok = file_name_ok(r)
            }
            _ => {
                panic(fmt::sprintf("internal error: invalid kind %v", kind))
            }
        }
        if not ok {
            return fmt::errorf("invalid char %q", r)
        }
    }
    let mutable short = elem
    {
        let i = strings::index(short, ".")
        if i >= 0 {
            short = short[..<i]
        }
    }
    for bad in bad_windows_names {
        if strings::equal_fold(bad, short) {
            return fmt::errorf("%q disallowed as path element component on Windows", short)
        }
    }
    if kind == FILE_PATH {
        return nil
    }
    {
        let tilde = strings::last_index_byte(short, '~')
        if tilde >= 0 and tilde < short.length() - 1 {
            let suffix = short[tilde + 1..]
            let mutable suffix_is_digits = true
            for r in suffix {
                if r < '0' or r > '9' {
                    suffix_is_digits = false
                    break
                }
            }
            if suffix_is_digits {
                return fmt::errorf("trailing tilde and digits in path element")
            }
        }
    }
    return nil
}

// check_file_path checks that a slash-separated file path is valid.
// The definition of a valid file path is the same as the definition
// of a valid import path except that the set of allowed characters is larger:
// all Unicode letters, ASCII digits, the ASCII space character (U+0020),
// and the ASCII punctuation characters
// “!#$%&()+,-.=@[]^_{}~”.
// (The excluded punctuation characters, " * < > ? ` ' | / \ and :,
// have special meanings in certain shells or operating systems.)
// CheckFilePath may be less restrictive in the future, but see the
// top-level package documentation for additional information about
// subtleties of Unicode.
export function check_file_path(path: string) -> Error {
    {
        let err = check_path_inner(path, FILE_PATH)
        if err != nil {
            return &InvalidPathError { kind: "file", path: path, err: err }
        }
    }
    return nil
}

// bad_windows_names are the reserved file path elements on Windows.
// See https://docs.microsoft.com/en-us/windows/desktop/fileio/naming-a-file
let bad_windows_names = [
    "CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8",
    "COM9", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9"
]

// split_path_version returns prefix and major version such that prefix+pathMajor == path
// and version is either empty or "/vN" for N >= 2.
// As a special case, gopkg.in paths are recognized directly;
// they require ".vN" instead of "/vN", and for all N, not just N >= 2.
// SplitPathVersion returns with ok = false when presented with
// a path whose last path element does not satisfy the constraints
// applied by `check_path`, such as "example.com/pkg/v1" or "example.com/pkg/v1.2".
export function split_path_version(path: string) -> (string, string, boolean) {
    let mutable prefix: string = ""
    let mutable path_major: string = ""
    if strings::has_prefix(path, "gopkg.in/") {
        return split_gopkg_in(path)
    }
    let mutable i = path.length()
    let mutable dot = false
    while i > 0 and (('0' <= path[i - 1] and path[i - 1] <= '9') or path[i - 1] == '.') {
        if path[i - 1] == '.' {
            dot = true
        }
        i -= 1
    }
    if i <= 1 or i == path.length() or path[i - 1] != 'v' or path[i - 2] != '/' {
        return (path, "", true)
    }
    (prefix, path_major) = (path[..<i - 2], path[i - 2..])
    if dot or path_major.length() <= 2 or path_major[2] == '0' or path_major == "/v1" {
        return (path, "", false)
    }
    return (prefix, path_major, true)
}

// split_gopkg_in is like SplitPathVersion but only for gopkg.in paths.
function split_gopkg_in(path: string) -> (string, string, boolean) {
    let mutable prefix: string = ""
    let mutable path_major: string = ""
    if not strings::has_prefix(path, "gopkg.in/") {
        return (path, "", false)
    }
    let mutable i = path.length()
    if strings::has_suffix(path, "-unstable") {
        i -= "-unstable".length()
    }
    while i > 0 and '0' <= path[i - 1] and path[i - 1] <= '9' {
        i -= 1
    }
    if i <= 1 or path[i - 1] != 'v' or path[i - 2] != '.' {
        return (path, "", false)
    }
    (prefix, path_major) = (path[..<i - 2], path[i - 2..])
    if path_major.length() <= 2 or (path_major[2] == '0' and path_major != ".v0") {
        return (path, "", false)
    }
    return (prefix, path_major, true)
}

// match_path_major reports whether the semantic version v
// matches the path major version pathMajor.
// MatchPathMajor returns true if and only if `check_path_major` returns nil.
export function match_path_major(v: string, path_major: string) -> boolean {
    return check_path_major(v, path_major) == nil
}

// check_path_major returns a non-nil error if the semantic version v
// does not match the path major version pathMajor.
export function check_path_major(v: string, mutable path_major: string) -> Error {
    if strings::has_prefix(path_major, ".v") and strings::has_suffix(path_major, "-unstable") {
        path_major = strings::trim_suffix(path_major, "-unstable")
    }
    if strings::has_prefix(v, "v0.0.0-") and path_major == ".v1" {
        return nil
    }
    let m = semver::major(v)
    if path_major == "" {
        if m == "v0" or m == "v1" or semver::build(v) == "+incompatible" {
            return nil
        }
        path_major = "v0 or v1"
    } else if path_major[0] == '/' or path_major[0] == '.' {
        if m == path_major[1..] {
            return nil
        }
        path_major = path_major[1..]
    }
    return &InvalidVersionError { version: v, err: fmt::errorf("should be %s, not %s", path_major, semver::major(v)) }
}

// path_major_prefix returns the major-version tag prefix implied by pathMajor.
// An empty PathMajorPrefix allows either v0 or v1.
// Note that `match_path_major` may accept some versions that do not actually begin
// with this prefix: namely, it accepts a 'v0.0.0-' prefix for a '.v1'
// pathMajor, even though that pathMajor implies 'v1' tagging.
export function path_major_prefix(mutable path_major: string) -> string {
    if path_major == "" {
        return ""
    }
    if path_major[0] != '/' and path_major[0] != '.' {
        panic("pathMajor suffix " + path_major + " passed to PathMajorPrefix lacks separator")
    }
    if strings::has_prefix(path_major, ".v") and strings::has_suffix(path_major, "-unstable") {
        path_major = strings::trim_suffix(path_major, "-unstable")
    }
    let m = path_major[1..]
    if m != semver::major(m) {
        panic("pathMajor suffix " + path_major + "passed to PathMajorPrefix is not a valid major version")
    }
    return m
}

// canonical_version returns the canonical form of the version string v.
// It is the same as `semver::canonical` except that it preserves the special build suffix "+incompatible".
export function canonical_version(v: string) -> string {
    let mutable cv = semver::canonical(v)
    if semver::build(v) == "+incompatible" {
        cv += "+incompatible"
    }
    return cv
}

// sort sorts the list by Path, breaking ties by comparing `Version` fields.
// The Version fields are interpreted as semantic versions (using `semver::compare`)
// optionally followed by a tie-breaking suffix introduced by a slash character,
// like in "v0.0.1/go.mod".
export function sort(list: [Version]) {
    slices::sort_func(list, function(i: Version, j: Version) -> integer {
        if i.path != j.path {
            return strings::compare(i.path, j.path)
        }
        let mutable vi = i.version
        let mutable vj = j.version
        let mutable fi: string = ""
        let mutable fj: string = ""
        {
            let k = strings::index(vi, "/")
            if k >= 0 {
                (vi, fi) = (vi[..<k], vi[k..])
            }
        }
        {
            let k = strings::index(vj, "/")
            if k >= 0 {
                (vj, fj) = (vj[..<k], vj[k..])
            }
        }
        if vi != vj {
            return semver::compare(vi, vj)
        }
        return cmp::compare(fi, fj)
    })
}

// escape_path returns the escaped form of the given module path.
// It fails if the module path is invalid.
export function escape_path(path: string) -> (string, Error) {
    {
        let err = check_path(path)
        if err != nil {
            return ("", err)
        }
    }
    return escape_string(path)
}

// escape_version returns the escaped form of the given module version.
// Versions are allowed to be in non-semver form but must be valid file names
// and not contain exclamation marks.
export function escape_version(v: string) -> (string, Error) {
    {
        let err = check_elem(v, FILE_PATH)
        if err != nil or strings::contains(v, "!") {
            return ("", &InvalidVersionError { version: v, err: fmt::errorf("disallowed version string") })
        }
    }
    return escape_string(v)
}

function escape_string(s: string) -> (string, Error) {
    let mutable have_upper = false
    for r in s {
        if r == '!' or r >= utf8::RUNE_SELF {
            return ("", fmt::errorf("internal error: inconsistency in EscapePath"))
        }
        if 'A' <= r and r <= 'Z' {
            have_upper = true
        }
    }
    if not have_upper {
        return (s, nil)
    }
    let mutable buf: [byte] = nil
    for r in s {
        if 'A' <= r and r <= 'Z' {
            buf = buf.appending_all(['!', (r + 'a' - 'A') as byte])
        } else {
            buf = buf.appending(r as byte)
        }
    }
    return (buf as string, nil)
}

// unescape_path returns the module path for the given escaped path.
// It fails if the escaped path is invalid or describes an invalid path.
export function unescape_path(escaped: string) -> (string, Error) {
    let mutable path: string = ""
    let mutable ok: boolean = false
    (path, ok) = unescape_string(escaped)
    if not ok {
        return ("", fmt::errorf("invalid escaped module path %q", escaped))
    }
    {
        let err = check_path(path)
        if err != nil {
            return ("", fmt::errorf("invalid escaped module path %q: %v", escaped, err))
        }
    }
    return (path, nil)
}

// unescape_version returns the version string for the given escaped version.
// It fails if the escaped form is invalid or describes an invalid version.
// Versions are allowed to be in non-semver form but must be valid file names
// and not contain exclamation marks.
export function unescape_version(escaped: string) -> (string, Error) {
    let mutable v: string = ""
    let mutable ok: boolean = false
    (v, ok) = unescape_string(escaped)
    if not ok {
        return ("", fmt::errorf("invalid escaped version %q", escaped))
    }
    {
        let err = check_elem(v, FILE_PATH)
        if err != nil {
            return ("", fmt::errorf("invalid escaped version %q: %v", v, err))
        }
    }
    return (v, nil)
}

function unescape_string(escaped: string) -> (string, boolean) {
    let mutable buf: [byte] = nil
    let mutable bang = false
    for r in escaped {
        if r >= utf8::RUNE_SELF {
            return ("", false)
        }
        if bang {
            bang = false
            if r < 'a' or 'z' < r {
                return ("", false)
            }
            buf = buf.appending((r + 'A' - 'a') as byte)
            continue
        }
        if r == '!' {
            bang = true
            continue
        }
        if 'A' <= r and r <= 'Z' {
            return ("", false)
        }
        buf = buf.appending(r as byte)
    }
    if bang {
        return ("", false)
    }
    return (buf as string, true)
}

// match_prefix_patterns reports whether any path prefix of target matches one of
// the glob patterns (as defined by `path::match`) in the comma-separated globs
// list. This implements the algorithm used when matching a module path to the
// GOPRIVATE environment variable, as described by 'go help module-private'.
// It ignores any empty or malformed patterns in the list.
// Trailing slashes on patterns are ignored.
export function match_prefix_patterns(mutable globs: string, target: string) -> boolean {
    while globs != "" {
        let mutable glob: string = ""
        {
            let (before, after, ok) = strings::cut(globs, ",")
            if ok {
                (glob, globs) = (before, after)
            } else {
                (glob, globs) = (globs, "")
            }
        }
        glob = strings::trim_suffix(glob, "/")
        if glob == "" {
            continue
        }
        let mutable n = strings::count(glob, "/")
        let mutable prefix = target
        {
            let mutable i = 0
            while i < target.length() {
                if target[i] == '/' {
                    if n == 0 {
                        prefix = target[..<i]
                        break
                    }
                    n -= 1
                }
                i += 1
            }
        }
        if n > 0 {
            continue
        }
        let (matched, _) = path::match(glob, prefix)
        if matched {
            return true
        }
    }
    return false
}
