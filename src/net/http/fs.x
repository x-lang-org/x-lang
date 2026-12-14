// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// HTTP file system request handler

// Translated from go1.27.5 src/net/http/fs.go
module http

import errors
import fmt
import internal.godebug
import io
import io.fs as fs_pkg
import math
import mime
import mime.multipart
import net.http.internal
import net.textproto
import net.url
import os
import path
import path.filepath
import sort
import strconv
import strings
import time

// A Dir implements `FileSystem` using the native file system restricted to a
// specific directory tree.
// While the `FileSystem.open` method takes '/'-separated paths, a Dir's string
// value is a directory path on the native file system, not a URL, so it is separated
// by `filepath::SEPARATOR`, which isn't necessarily '/'.
// Note that Dir could expose sensitive files and directories. Dir will follow
// symlinks pointing out of the directory tree, which can be especially dangerous
// if serving from a directory in which users are able to create arbitrary symlinks.
// Dir will also allow access to files and directories starting with a period,
// which could expose sensitive directories like .git or sensitive files like
// .htpasswd. To exclude files with a leading period, remove the files/directories
// from the server or create a custom FileSystem implementation.
// An empty Dir is treated as ".".
export type Dir = string

// map_open_error maps the provided non-nil error from opening name
// to a possibly better non-nil error. In particular, it turns OS-specific errors
// about opening files in non-directories into fs.ErrNotExist. See Issues 18984 and 49552.
function map_open_error(original_err: Error, name: string, sep: character, stat: (string) -> (fs_pkg::FileInfo, Error)) -> Error {
    if errors::is(original_err, fs_pkg::err_not_exist) or errors::is(original_err, fs_pkg::err_permission) {
        return original_err
    }
    let parts = strings::split(name, sep as string)
    for i in 0..<parts.length() {
        if parts[i] == "" {
            continue
        }
        let (fi, err) = stat(strings::join(parts[..<i + 1], sep as string))
        if err != nil {
            return original_err
        }
        if not fi.is_dir() {
            return fs_pkg::err_not_exist
        }
    }
    return original_err
}

// err_invalid_unsafe_path is returned by Dir.Open when the call to
// filepath.Localize fails. filepath.Localize returns an error if the path
// cannot be represented by the operating system.
let err_invalid_unsafe_path = errors::new("http: invalid or unsafe file path")

// Dir.open implements `FileSystem` using `os::open`, opening files for reading rooted
// and relative to the directory d.
export function (d: Dir).open(name: string) -> (File, Error) {
    let mutable path = path::clean("/" + name)[1..]
    if path == "" {
        path = "."
    }
    let mutable err: Error = nil
    (path, err) = filepath::localize(path)
    if err != nil {
        return (nil, err_invalid_unsafe_path)
    }
    let mutable dir = d as string
    if dir == "" {
        dir = "."
    }
    let full_name = filepath::join(dir, path)
    let mutable f: &os::File = nil
    (f, err) = os::open(full_name)
    if err != nil {
        return (nil, map_open_error(err, full_name, filepath::SEPARATOR, os::stat))
    }
    return (f, nil)
}

// A FileSystem implements access to a collection of named files.
// The elements in a file path are separated by slash ('/', U+002F)
// characters, regardless of host operating system convention.
// See the `file_server` function to convert a FileSystem to a `Handler`.
// This interface predates the `fs_pkg::FS` interface, which can be used instead:
// the `fs` adapter function converts an fs.FS to a FileSystem.
export interface FileSystem {
    function open(name: string) -> (File, Error)
}

// A File is returned by a `FileSystem`'s Open method and can be
// served by the `file_server` implementation.
// The methods should behave the same as those on an `&os::File`.
export interface File extends io::Closer, io::Reader, io::Seeker {
    function readdir(count: integer) -> ([fs_pkg::FileInfo], Error)
    function stat() -> (fs_pkg::FileInfo, Error)
}

interface AnyDirs {
    private function len() -> integer
    private function name(i: integer) -> string
    private function is_dir(i: integer) -> boolean
}

type FileInfoDirs = [fs_pkg::FileInfo]

function (d: FileInfoDirs).len() -> integer {
    return d.length()
}

function (d: FileInfoDirs).is_dir(i: integer) -> boolean {
    return d[i].is_dir()
}

function (d: FileInfoDirs).name(i: integer) -> string {
    return d[i].name()
}

type DirEntryDirs = [fs_pkg::DirEntry]

function (d: DirEntryDirs).len() -> integer {
    return d.length()
}

function (d: DirEntryDirs).is_dir(i: integer) -> boolean {
    return d[i].is_dir()
}

function (d: DirEntryDirs).name(i: integer) -> string {
    return d[i].name()
}

function dir_list(w: ResponseWriter, r: &Request, f: File) {
    let mutable dirs: AnyDirs = nil
    let mutable err: Error = nil
    {
        let (d, ok) = try_as<fs_pkg::ReadDirFile>(f)
        if ok {
            let mutable list: DirEntryDirs = nil
            (list, err) = d.read_dir(-1)
            dirs = list
        } else {
            let mutable list: FileInfoDirs = nil
            (list, err) = f.readdir(-1)
            dirs = list
        }
    }
    if err != nil {
        logf(r, "http: error reading directory: %v", err)
        error_val(w, "Error reading directory", STATUS_INTERNAL_SERVER_ERROR)
        return
    }
    sort::slice(dirs, function(i: integer, j: integer) -> boolean {
        return dirs.name(i) < dirs.name(j)
    })
    w.header().set("Content-Type", "text/html; charset=utf-8")
    fmt::fprintf(w, "<!doctype html>\n")
    fmt::fprintf(w, "<meta name=\"viewport\" content=\"width=device-width\">\n")
    fmt::fprintf(w, "<pre>\n")
    {
        let mutable i = 0
        let n = dirs.len()
        while i < n {
            let mutable name = dirs.name(i)
            if dirs.is_dir(i) {
                name += "/"
            }
            let mutable url = url::URL { path: name }
            fmt::fprintf(w, "<a href=\"%s\">%s</a>\n", url.string(), html_replacer.replace(name))
            i += 1
        }
    }
    fmt::fprintf(w, "</pre>\n")
}

// GODEBUG=httpservecontentkeepheaders=1 restores the pre-1.23 behavior of not deleting
// Cache-Control, Content-Encoding, Etag, or Last-Modified headers on ServeContent errors.
let mutable httpservecontentkeepheaders = godebug::new("httpservecontentkeepheaders")

// serve_error serves an error from ServeFile, ServeFileFS, and ServeContent.
// Because those can all be configured by the caller by setting headers like
// Etag, Last-Modified, and Cache-Control to send on a successful response,
// the error path needs to clear them, since they may not be meant for errors.
function serve_error(w: ResponseWriter, text: string, code: integer) {
    let h = w.header()
    let mutable non_default = false
    for k in ["Cache-Control", "Content-Encoding", "Etag", "Last-Modified"] {
        if not h.has(k) {
            continue
        }
        if httpservecontentkeepheaders.value() == "1" {
            non_default = true
        } else {
            h.del(k)
        }
    }
    if non_default {
        httpservecontentkeepheaders.inc_non_default()
    }
    error_val(w, text, code)
}

// serve_content replies to the request using the content in the
// provided ReadSeeker. The main benefit of ServeContent over `io::copy`
// is that it handles Range requests properly, sets the MIME type, and
// handles If-Match, If-Unmodified-Since, If-None-Match, If-Modified-Since,
// and If-Range requests.
// If the response's Content-Type header is not set, ServeContent
// first tries to deduce the type from name's file extension and,
// if that fails, falls back to reading the first block of the content
// and passing it to `detect_content_type`.
// The name is otherwise unused; in particular it can be empty and is
// never sent in the response.
// If modtime is not the zero time or Unix epoch, ServeContent
// includes it in a Last-Modified header in the response. If the
// request includes an If-Modified-Since header, ServeContent uses
// modtime to decide whether the content needs to be sent at all.
// The content's Seek method must work: ServeContent uses
// a seek to the end of the content to determine its size.
// Note that `&os::File` implements the `io::ReadSeeker` interface.
// If the caller has set w's ETag header formatted per RFC 7232, section 2.3,
// ServeContent uses it to handle requests using If-Match, If-None-Match, or If-Range.
// If an error occurs when serving the request (for example, when
// handling an invalid range request), ServeContent responds with an
// error message. By default, ServeContent strips the Cache-Control,
// Content-Encoding, ETag, and Last-Modified headers from error responses.
// The GODEBUG setting httpservecontentkeepheaders=1 causes ServeContent
// to preserve these headers.
export function serve_content(w: ResponseWriter, req: &Request, name: string, modtime: time::Time, content: io::ReadSeeker) {
    let size_func = function() -> (int64, Error) {
        let (size, mutable err) = content.seek(0, io::SEEK_END)
        if err != nil {
            return (0, err_seeker)
        }
        (_, err) = content.seek(0, io::SEEK_START)
        if err != nil {
            return (0, err_seeker)
        }
        return (size, nil)
    }
    serve_content_inner(w, req, name, modtime, size_func, content)
}

// err_seeker is returned by ServeContent's sizeFunc when the content
// doesn't seek properly. The underlying Seeker's error text isn't
// included in the sizeFunc reply so it's not sent over HTTP to end
// users.
let err_seeker = errors::new("seeker can't seek")

// err_no_overlap is returned by serveContent's parseRange if first-byte-pos of
// all of the byte-range-spec values is greater than the content size.
let err_no_overlap = errors::new("invalid range: failed to overlap")

// if name is empty, filename is unknown. (used for mime type, before sniffing)
// if modtime.IsZero(), modtime is unknown.
// content must be seeked to the beginning of the file.
// The sizeFunc is called at most once. Its error, if any, is sent in the HTTP response.
function serve_content_inner(w: ResponseWriter, r: &Request, name: string, modtime: time::Time, size_func: () -> (int64, Error), content: io::ReadSeeker) {
    set_last_modified(w, modtime)
    let (done, range_req) = check_preconditions(w, r, modtime)
    if done {
        return
    }
    let mutable code = STATUS_OK
    let (ctypes, have_type) = w.header()["Content-Type"]
    let mutable ctype: string = ""
    if not have_type {
        ctype = mime::type_by_extension(filepath::ext(name))
        if ctype == "" {
            let buf: [byte; internal::SNIFF_LEN] = ([byte; 512])::zero()
            let (n, _) = io::read_full(content, buf[..])
            ctype = detect_content_type(buf[..<n])
            let (_, err) = content.seek(0, io::SEEK_START)
            if err != nil {
                serve_error(w, "seeker can't seek", STATUS_INTERNAL_SERVER_ERROR)
                return
            }
        }
        w.header().set("Content-Type", ctype)
    } else if ctypes.length() > 0 {
        ctype = ctypes[0]
    }
    let (size, mutable err) = size_func()
    if err != nil {
        serve_error(w, err.error(), STATUS_INTERNAL_SERVER_ERROR)
        return
    }
    if size < 0 {
        serve_error(w, "negative content size computed", STATUS_INTERNAL_SERVER_ERROR)
        return
    }
    let mutable send_size = size
    let mutable send_content: io::Reader = content
    let mutable ranges: [HttpRange] = nil
    (ranges, err) = parse_range(range_req, size)
    when err is {
        nil => {
        }
        err_no_overlap => {
            if size == 0 {
                ranges = nil
                break
            }
            w.header().set("Content-Range", fmt::sprintf("bytes */%d", size))
            {
                serve_error(w, err.error(), STATUS_REQUESTED_RANGE_NOT_SATISFIABLE)
                return
            }
        }
        _ => {
            serve_error(w, err.error(), STATUS_REQUESTED_RANGE_NOT_SATISFIABLE)
            return
        }
    }
    if sum_ranges_size(ranges) > size {
        ranges = nil
    }
    when {
        ranges.length() == 1 => {
            let ra = ranges[0]
            {
                let (_, err) = content.seek(ra.start, io::SEEK_START)
                if err != nil {
                    serve_error(w, err.error(), STATUS_REQUESTED_RANGE_NOT_SATISFIABLE)
                    return
                }
            }
            send_size = ra.length
            code = STATUS_PARTIAL_CONTENT
            w.header().set("Content-Range", ra.content_range(size))
        }
        ranges.length() > 1 => {
            send_size = ranges_mime_size(ranges, ctype, size)
            code = STATUS_PARTIAL_CONTENT
            let (mutable pr, mutable pw) = io::pipe()
            let mutable mw = multipart::new_writer(pw)
            w.header().set("Content-Type", "multipart/byteranges; boundary=" + mw.boundary())
            send_content = pr
            defer pr.close()
            concurrently { function() {
                for ra in ranges {
                    let (part, err) = mw.create_part(ra.mime_header(ctype, size))
                    if err != nil {
                        pw.close_with_error(err)
                        return
                    }
                    {
                        let (_, err) = content.seek(ra.start, io::SEEK_START)
                        if err != nil {
                            pw.close_with_error(err)
                            return
                        }
                    }
                    {
                        let (_, err) = io::copy_n(part, content, ra.length)
                        if err != nil {
                            pw.close_with_error(err)
                            return
                        }
                    }
                }
                mw.close()
                pw.close()
            }() }
        }
    }
    w.header().set("Accept-Ranges", "bytes")
    if ranges.length() > 0 or w.header().get("Content-Encoding") == "" {
        w.header().set("Content-Length", strconv::format_int(send_size, 10))
    }
    w.write_header(code)
    if r.method != "HEAD" {
        io::copy_n(w, send_content, send_size)
    }
}

// scan_e_tag determines if a syntactically valid ETag is present at s. If so,
// the ETag and remaining text after consuming ETag is returned. Otherwise,
// it returns "", "".
function scan_e_tag(mutable s: string) -> (string, string) {
    s = textproto::trim_string(s)
    let mutable start = 0
    if strings::has_prefix(s, "W/") {
        start = 2
    }
    if s[start..].length() < 2 or s[start] != '"' {
        return ("", "")
    }
    {
        let mutable i = start + 1
        while i < s.length() {
            let c = s[i]
            when {
                c == 0x21 or (c >= 0x23 and c <= 0x7E) or c >= 0x80 => {
                }
                c == '"' => {
                    return (s[..<i + 1], s[i + 1..])
                }
                _ => {
                    return ("", "")
                }
            }
            i += 1
        }
    }
    return ("", "")
}

// etag_strong_match reports whether a and b match using strong ETag comparison.
// Assumes a and b are valid ETags.
function etag_strong_match(a: string, b: string) -> boolean {
    return a == b and a != "" and a[0] == '"'
}

// etag_weak_match reports whether a and b match using weak ETag comparison.
// Assumes a and b are valid ETags.
function etag_weak_match(a: string, b: string) -> boolean {
    return strings::trim_prefix(a, "W/") == strings::trim_prefix(b, "W/")
}

// CondResult is the result of an HTTP request precondition check.
// See https://tools.ietf.org/html/rfc7232 section 3.
type CondResult = integer

const COND_NONE: CondResult = 0

const COND_TRUE: CondResult = 1

const COND_FALSE: CondResult = 2

function check_if_match(w: ResponseWriter, r: &Request) -> CondResult {
    let mutable im = r.header.get("If-Match")
    if im == "" {
        return COND_NONE
    }
    loop {
        im = textproto::trim_string(im)
        if im.length() == 0 {
            break
        }
        if im[0] == ',' {
            im = im[1..]
            continue
        }
        if im[0] == '*' {
            return COND_TRUE
        }
        let (etag, remain) = scan_e_tag(im)
        if etag == "" {
            break
        }
        if etag_strong_match(etag, w.header().get_inner("Etag")) {
            return COND_TRUE
        }
        im = remain
    }
    return COND_FALSE
}

function check_if_unmodified_since(r: &Request, mutable modtime: time::Time) -> CondResult {
    let ius = r.header.get("If-Unmodified-Since")
    if ius == "" or is_zero_time(modtime) {
        return COND_NONE
    }
    let (t, err) = parse_time(ius)
    if err != nil {
        return COND_NONE
    }
    modtime = modtime.truncate(time::SECOND)
    {
        let ret = modtime.compare(t)
        if ret <= 0 {
            return COND_TRUE
        }
    }
    return COND_FALSE
}

function check_if_none_match(w: ResponseWriter, r: &Request) -> CondResult {
    let inm = r.header.get_inner("If-None-Match")
    if inm == "" {
        return COND_NONE
    }
    let mutable buf = inm
    loop {
        buf = textproto::trim_string(buf)
        if buf.length() == 0 {
            break
        }
        if buf[0] == ',' {
            buf = buf[1..]
            continue
        }
        if buf[0] == '*' {
            return COND_FALSE
        }
        let (etag, remain) = scan_e_tag(buf)
        if etag == "" {
            break
        }
        if etag_weak_match(etag, w.header().get_inner("Etag")) {
            return COND_FALSE
        }
        buf = remain
    }
    return COND_TRUE
}

function check_if_modified_since(r: &Request, mutable modtime: time::Time) -> CondResult {
    if r.method != "GET" and r.method != "HEAD" {
        return COND_NONE
    }
    let ims = r.header.get("If-Modified-Since")
    if ims == "" or is_zero_time(modtime) {
        return COND_NONE
    }
    let (t, err) = parse_time(ims)
    if err != nil {
        return COND_NONE
    }
    modtime = modtime.truncate(time::SECOND)
    {
        let ret = modtime.compare(t)
        if ret <= 0 {
            return COND_FALSE
        }
    }
    return COND_TRUE
}

function check_if_range(w: ResponseWriter, r: &Request, modtime: time::Time) -> CondResult {
    if r.method != "GET" and r.method != "HEAD" {
        return COND_NONE
    }
    let ir = r.header.get_inner("If-Range")
    if ir == "" {
        return COND_NONE
    }
    let (etag, _) = scan_e_tag(ir)
    if etag != "" {
        if etag_strong_match(etag, w.header().get("Etag")) {
            return COND_TRUE
        } else {
            return COND_FALSE
        }
    }
    if modtime.is_zero() {
        return COND_FALSE
    }
    let (t, err) = parse_time(ir)
    if err != nil {
        return COND_FALSE
    }
    if t.unix() == modtime.unix() {
        return COND_TRUE
    }
    return COND_FALSE
}

let unix_epoch_time = time::unix(0, 0)

// is_zero_time reports whether t is obviously unspecified (either zero or Unix()=0).
function is_zero_time(t: time::Time) -> boolean {
    return t.is_zero() or t.equal(unix_epoch_time)
}

function set_last_modified(w: ResponseWriter, modtime: time::Time) {
    if not is_zero_time(modtime) {
        w.header().set("Last-Modified", modtime.utc().format(TIME_FORMAT))
    }
}

function write_not_modified(w: ResponseWriter) {
    let h = w.header()
    h.remove("Content-Type")
    h.remove("Content-Length")
    h.remove("Content-Encoding")
    if h.get("Etag") != "" {
        h.remove("Last-Modified")
    }
    w.write_header(STATUS_NOT_MODIFIED)
}

// check_preconditions evaluates request preconditions and reports whether a precondition
// resulted in sending StatusNotModified or StatusPreconditionFailed.
function check_preconditions(w: ResponseWriter, r: &Request, modtime: time::Time) -> (boolean, string) {
    let mutable range_header: string = ""
    let mutable ch = check_if_match(w, r)
    if ch == COND_NONE {
        ch = check_if_unmodified_since(r, modtime)
    }
    if ch == COND_FALSE {
        w.write_header(STATUS_PRECONDITION_FAILED)
        return (true, "")
    }
    when check_if_none_match(w, r) is {
        COND_FALSE => {
            if r.method == "GET" or r.method == "HEAD" {
                write_not_modified(w)
                return (true, "")
            } else {
                w.write_header(STATUS_PRECONDITION_FAILED)
                return (true, "")
            }
        }
        COND_NONE => {
            if check_if_modified_since(r, modtime) == COND_FALSE {
                write_not_modified(w)
                return (true, "")
            }
        }
    }
    range_header = r.header.get_inner("Range")
    if range_header != "" and check_if_range(w, r, modtime) == COND_FALSE {
        range_header = ""
    }
    return (false, range_header)
}

// name is '/'-separated, not filepath.Separator.
function serve_file_inner(w: ResponseWriter, r: &Request, fs: FileSystem, name: string, redirect: boolean) {
    const INDEX_PAGE = "/index.html"
    if strings::has_suffix(r.url.path, INDEX_PAGE) {
        local_redirect(w, r, "./")
        return
    }
    let (mutable f, mutable err) = fs.open(name)
    if err != nil {
        let (msg, code) = to_http_error(err)
        serve_error(w, msg, code)
        return
    }
    defer f.close()
    let mutable d: fs_pkg::FileInfo = nil
    (d, err) = f.stat()
    if err != nil {
        let (msg, code) = to_http_error(err)
        serve_error(w, msg, code)
        return
    }
    if redirect {
        let url = r.url.path
        if d.is_dir() {
            if url[url.length() - 1] != '/' {
                local_redirect(w, r, path::base(url) + "/")
                return
            }
        } else if url[url.length() - 1] == '/' {
            let base = path::base(url)
            if base == "/" or base == "." {
                let msg = "http: attempting to traverse a non-directory"
                serve_error(w, msg, STATUS_INTERNAL_SERVER_ERROR)
                return
            }
            local_redirect(w, r, "../" + base)
            return
        }
    }
    if d.is_dir() {
        let url = r.url.path
        if url == "" or url[url.length() - 1] != '/' {
            local_redirect(w, r, path::base(url) + "/")
            return
        }
        let index = strings::trim_suffix(name, "/") + INDEX_PAGE
        let (ff, err) = fs.open(index)
        if err == nil {
            defer ff.close()
            let (dd, err) = ff.stat()
            if err == nil {
                d = dd
                f = ff
            }
        }
    }
    if d.is_dir() {
        if check_if_modified_since(r, d.mod_time()) == COND_FALSE {
            write_not_modified(w)
            return
        }
        set_last_modified(w, d.mod_time())
        dir_list(w, r, f)
        return
    }
    let size_func = function() -> (int64, Error) {
        return (d.size(), nil)
    }
    serve_content_inner(w, r, d.name(), d.mod_time(), size_func, f)
}

// to_http_error returns a non-specific HTTP error message and status code
// for a given non-nil error value. It's important that toHTTPError does not
// actually return err.Error(), since msg and httpStatus are returned to users,
// and historically Go's ServeContent always returned just "404 Not Found" for
// all errors. We don't want to start leaking information in error messages.
function to_http_error(err: Error) -> (string, integer) {
    if errors::is(err, fs_pkg::err_not_exist) {
        return ("404 page not found", STATUS_NOT_FOUND)
    }
    if errors::is(err, fs_pkg::err_permission) {
        return ("403 Forbidden", STATUS_FORBIDDEN)
    }
    if errors::is(err, err_invalid_unsafe_path) {
        return ("404 page not found", STATUS_NOT_FOUND)
    }
    return ("500 Internal Server Error", STATUS_INTERNAL_SERVER_ERROR)
}

// local_redirect gives a Moved Permanently response.
// It does not convert relative paths to absolute paths like Redirect does.
function local_redirect(w: ResponseWriter, mutable r: &Request, mutable new_path: string) {
    {
        let p = r.url.escaped_path()
        if strings::contains(p, "%2f") or strings::contains(p, "%2F") {
            not_found(w, r)
            return
        }
    }
    {
        let q = r.url.raw_query
        if q != "" {
            new_path += "?" + q
        }
    }
    w.header().set("Location", new_path)
    w.write_header(STATUS_MOVED_PERMANENTLY)
}

// serve_file replies to the request with the contents of the named
// file or directory.
// If the provided file or directory name is a relative path, it is
// interpreted relative to the current directory and may ascend to
// parent directories. If the provided name is constructed from user
// input, it should be sanitized before calling `serve_file`.
// As a precaution, ServeFile will reject requests where r.URL.Path
// contains a ".." path element; this protects against callers who
// might unsafely use `filepath::join` on r.URL.Path without sanitizing
// it and then use that filepath.Join result as the name argument.
// As another special case, ServeFile redirects any request where r.URL.Path
// ends in "/index.html" to the same path, without the final
// "index.html". To avoid such redirects either modify the path or
// use `serve_content`.
// Outside of those two special cases, ServeFile does not use
// r.URL.Path for selecting the file or directory to serve; only the
// file or directory provided in the name argument is used.
export function serve_file(w: ResponseWriter, r: &Request, name: string) {
    if contains_dot_dot(r.url.path) {
        serve_error(w, "invalid URL path", STATUS_BAD_REQUEST)
        return
    }
    let (dir, file) = filepath::split(name)
    serve_file_inner(w, r, dir as Dir, file, false)
}

// serve_file_fs replies to the request with the contents
// of the named file or directory from the file system fsys.
// The files provided by fsys must implement `io::Seeker`.
// If the provided name is constructed from user input, it should be
// sanitized before calling `serve_file_fs`.
// As a precaution, ServeFileFS will reject requests where r.URL.Path
// contains a ".." path element; this protects against callers who
// might unsafely use `filepath::join` on r.URL.Path without sanitizing
// it and then use that filepath.Join result as the name argument.
// As another special case, ServeFileFS redirects any request where r.URL.Path
// ends in "/index.html" to the same path, without the final
// "index.html". To avoid such redirects either modify the path or
// use `serve_content`.
// Outside of those two special cases, ServeFileFS does not use
// r.URL.Path for selecting the file or directory to serve; only the
// file or directory provided in the name argument is used.
export function serve_file_fs(w: ResponseWriter, r: &Request, fsys: fs_pkg::FS, name: string) {
    if contains_dot_dot(r.url.path) {
        serve_error(w, "invalid URL path", STATUS_BAD_REQUEST)
        return
    }
    serve_file_inner(w, r, fs(fsys), name, false)
}

function contains_dot_dot(v: string) -> boolean {
    if not strings::contains(v, "..") {
        return false
    }
    for ent in strings::fields_func_seq(v, is_slash_rune) {
        if ent == ".." {
            return true
        }
    }
    return false
}

function is_slash_rune(r: character) -> boolean {
    return r == '/' or r == '\\'
}

struct FileHandler {
    root: FileSystem,
}

struct IoFS {
    fsys: fs_pkg::FS,
}

struct IoFile {
    file: fs_pkg::File,
}

export function (f: IoFS).open(mutable name: string) -> (File, Error) {
    if name == "/" {
        name = "."
    } else {
        name = strings::trim_prefix(name, "/")
    }
    let (file, err) = f.fsys.open(name)
    if err != nil {
        return (nil, map_open_error(err, name, '/', function(path: string) -> (fs_pkg::FileInfo, Error) {
            return fs_pkg::stat(f.fsys, path)
        }))
    }
    return (IoFile { file: file }, nil)
}

export function (f: IoFile).close() -> Error {
    return f.file.close()
}

export function (f: IoFile).read(b: [byte]) -> (integer, Error) {
    return f.file.read(b)
}

export function (f: IoFile).stat() -> (fs_pkg::FileInfo, Error) {
    return f.file.stat()
}

let err_missing_seek = errors::new("io.File missing Seek method")

let err_missing_read_dir = errors::new("io.File directory missing ReadDir method")

export function (f: IoFile).seek(offset: int64, whence: integer) -> (int64, Error) {
    let (s, ok) = try_as<io::Seeker>(f.file)
    if not ok {
        return (0, err_missing_seek)
    }
    return s.seek(offset, whence)
}

export function (f: IoFile).read_dir(count: integer) -> ([fs_pkg::DirEntry], Error) {
    let (d, ok) = try_as<fs_pkg::ReadDirFile>(f.file)
    if not ok {
        return (nil, err_missing_read_dir)
    }
    return d.read_dir(count)
}

export function (f: IoFile).readdir(count: integer) -> ([fs_pkg::FileInfo], Error) {
    let (d, ok) = try_as<fs_pkg::ReadDirFile>(f.file)
    if not ok {
        return (nil, err_missing_read_dir)
    }
    let mutable list: [fs_pkg::FileInfo] = nil
    loop {
        let (dirs, err) = d.read_dir(count - list.length())
        for dir in dirs {
            let (info, err) = dir.info()
            if err != nil {
                continue
            }
            list = list.appending(info)
        }
        if err != nil {
            return (list, err)
        }
        if count < 0 or list.length() >= count {
            break
        }
    }
    return (list, nil)
}

// fs converts fsys to a `FileSystem` implementation,
// for use with `file_server` and `new_file_transport`.
// The files provided by fsys must implement `io::Seeker`.
export function fs(fsys: fs_pkg::FS) -> FileSystem {
    return IoFS { fsys: fsys }
}

// file_server returns a handler that serves HTTP requests
// with the contents of the file system rooted at root.
// As a special case, the returned file server redirects any request
// ending in "/index.html" to the same path, without the final
// "index.html".
// To use the operating system's file system implementation,
// use [http.Dir]:
// http.Handle("/", http.FileServer(http.Dir("/tmp")))
// To use an `fs_pkg::FS` implementation, use [http.FileServerFS] instead.
export function file_server(root: FileSystem) -> Handler {
    return &FileHandler { root: root }
}

// file_server_fs returns a handler that serves HTTP requests
// with the contents of the file system fsys.
// The files provided by fsys must implement `io::Seeker`.
// As a special case, the returned file server redirects any request
// ending in "/index.html" to the same path, without the final
// "index.html".
// http.Handle("/", http.FileServerFS(fsys))
export function file_server_fs(root: fs_pkg::FS) -> Handler {
    return file_server(fs(root))
}

export function (f: &FileHandler).serve_http(w: ResponseWriter, mutable r: &Request) {
    let mutable upath = r.url.path
    if not strings::has_prefix(upath, "/") {
        upath = "/" + upath
        r.url.path = upath
    }
    serve_file_inner(w, r, f.root, path::clean(upath), true)
}

// HttpRange specifies the byte range to be sent to the client.
struct HttpRange {
    start: int64,
    length: int64,
}

function (r: HttpRange).content_range(size: int64) -> string {
    return fmt::sprintf("bytes %d-%d/%d", r.start, r.start + r.length - 1, size)
}

function (r: HttpRange).mime_header(content_type: string, size: int64) -> textproto::MIMEHeader {
    return { "Content-Range": [r.content_range(size)], "Content-Type": [content_type] }
}

// GODEBUG=httpservecontentmaxranges=<limit> controls the maximum number of ranges that will
// be processed in a Range header. Setting httpservecontentmaxranges=0 disables the limit.
let mutable httpservecontentmaxranges = godebug::new("httpservecontentmaxranges")

const DEFAULT_MAX_CONTENT_RANGES = 200

function max_content_ranges() -> integer {
    let mutable max_ranges = DEFAULT_MAX_CONTENT_RANGES
    {
        let v = httpservecontentmaxranges.value()
        if v != "" {
            {
                let (n, err) = strconv::atoi(v)
                if err == nil and n >= 0 {
                    max_ranges = n
                    if max_ranges == 0 {
                        max_ranges = math::MAX_INT
                    }
                }
            }
        }
    }
    return max_ranges
}

// parse_range parses a Range header string as per RFC 7233.
// errNoOverlap is returned if none of the ranges overlap.
function parse_range(s: string, size: int64) -> ([HttpRange], Error) {
    if s == "" {
        return (nil, nil)
    }
    const B = "bytes="
    if not strings::has_prefix(s, B) {
        return (nil, errors::new("invalid range"))
    }
    let mutable ranges: [HttpRange] = nil
    let mutable no_overlap = false
    let num_ranges = strings::count(s[B.length()..], ",") + 1
    let max_ranges = max_content_ranges()
    if (num_ranges > max_ranges) != (num_ranges > DEFAULT_MAX_CONTENT_RANGES) {
        httpservecontentmaxranges.inc_non_default()
    }
    if num_ranges > max_ranges {
        return (nil, nil)
    }
    for ra in strings::split_seq(s[B.length()..], ",") {
        ra = textproto::trim_string(ra)
        if ra == "" {
            continue
        }
        let (mutable start, mutable end, ok) = strings::cut(ra, "-")
        if not ok {
            return (nil, errors::new("invalid range"))
        }
        (start, end) = (textproto::trim_string(start), textproto::trim_string(end))
        let mutable r = HttpRange {}
        if start == "" {
            if end == "" or end[0] == '-' {
                return (nil, errors::new("invalid range"))
            }
            let (mutable i, err) = strconv::parse_int(end, 10, 64)
            if i < 0 or err != nil {
                return (nil, errors::new("invalid range"))
            }
            if i > size {
                i = size
            }
            r.start = size - i
            r.length = size - r.start
        } else {
            let (i, err) = strconv::parse_int(start, 10, 64)
            if err != nil or i < 0 {
                return (nil, errors::new("invalid range"))
            }
            if i >= size {
                no_overlap = true
                continue
            }
            r.start = i
            if end == "" {
                r.length = size - r.start
            } else {
                let (mutable i, err) = strconv::parse_int(end, 10, 64)
                if err != nil or r.start > i {
                    return (nil, errors::new("invalid range"))
                }
                if i >= size {
                    i = size - 1
                }
                r.length = i - r.start + 1
            }
        }
        ranges = ranges.appending(r)
    }
    if no_overlap and ranges.length() == 0 {
        return (nil, err_no_overlap)
    }
    return (ranges, nil)
}

// CountingWriter counts how many bytes have been written to it.
type CountingWriter = int64

export function (mutable w: &CountingWriter).write(p: [byte]) -> (integer, Error) {
    *w += p.length() as CountingWriter
    return (p.length(), nil)
}

// ranges_mime_size returns the number of bytes it takes to encode the
// provided ranges as a multipart response.
function ranges_mime_size(ranges: [HttpRange], content_type: string, content_size: int64) -> int64 {
    let mutable enc_size: int64 = 0
    let mutable w: CountingWriter = 0
    let mutable mw = multipart::new_writer(&w)
    for ra in ranges {
        mw.create_part(ra.mime_header(content_type, content_size))
        enc_size += ra.length
    }
    mw.close()
    enc_size += w as int64
    return enc_size
}

function sum_ranges_size(ranges: [HttpRange]) -> int64 {
    let mutable size: int64 = 0
    for ra in ranges {
        size += ra.length
    }
    return size
}
