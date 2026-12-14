// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/mod/sumdb/client.go
module sumdb

import bytes
import errors
import fmt
import strings
import sync
import sync.atomic
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/sumdb/note"
import "golang.org/x/mod/sumdb/tlog"

// A ClientOps provides the external operations
// (file caching, HTTP fetches, and so on) needed by the `Client`.
// The methods must be safe for concurrent use by multiple tasks.
export interface ClientOps {
    function read_remote(path: string) -> ([byte], Error)
    function read_config(file: string) -> ([byte], Error)
    function write_config(file: string, old: [byte], new: [byte]) -> Error
    function read_cache(file: string) -> ([byte], Error)
    function write_cache(file: string, data: [byte])
    function log(msg: string)
    function security_error(msg: string)
}

// err_write_conflict signals a write conflict during Client.WriteConfig.
export let err_write_conflict = errors::new("write conflict")

// err_security is returned by `Client` operations that invoke Client.SecurityError.
export let err_security = errors::new("security error: misbehaving server")

// A Client is a client connection to a checksum database.
// All the methods are safe for simultaneous use by multiple tasks.
export struct Client {
    ops: ClientOps,
    did_lookup: uint32,
    init_once: sync::Once,
    init_err: Error,
    name: string,
    verifiers: note::Verifiers,
    tile_reader: TileReader,
    tile_height: integer,
    nosumdb: string,
    record: ParCache,
    tile_cache: ParCache,
    latest_mu: sync::Mutex,
    latest: tlog::Tree,
    latest_msg: [byte],
    tile_saved_mu: sync::Mutex,
    tile_saved: {tlog::Tile: boolean},
}

// new_client returns a new `Client` using the given `ClientOps`.
export function new_client(ops: ClientOps) -> &Client {
    return &Client { ops: ops }
}

// Client.init initializes the client (if not already initialized)
// and returns any initialization error.
function (mutable c: &Client).init() -> Error {
    c.init_once.do(c.init_work)
    return c.init_err
}

// Client.init_work does the actual initialization work.
function (mutable c: &Client).init_work() {
    defer function() {
        if c.init_err != nil {
            c.init_err = fmt::errorf("initializing sumdb.Client: %v", c.init_err)
        }
    }()
    c.tile_reader.c = c
    if c.tile_height == 0 {
        c.tile_height = 8
    }
    c.tile_saved = ({tlog::Tile: boolean})::new()
    let (vkey, mutable err) = c.ops.read_config("key")
    if err != nil {
        c.init_err = err
        return
    }
    let mutable verifier: note::Verifier = nil
    (verifier, err) = note::new_verifier(strings::trim_space(vkey as string))
    if err != nil {
        c.init_err = err
        return
    }
    c.verifiers = note::verifier_list(verifier)
    c.name = verifier.name()
    if c.latest.n == 0 {
        (c.latest.hash, err) = tlog::tree_hash(0, nil)
        if err != nil {
            c.init_err = err
            return
        }
    }
    let mutable data: [byte] = nil
    (data, err) = c.ops.read_config(c.name + "/latest")
    if err != nil {
        c.init_err = err
        return
    }
    {
        let err = c.merge_latest(data)
        if err != nil {
            c.init_err = err
            return
        }
    }
}

// Client.set_tile_height sets the tile height for the Client.
// Any call to SetTileHeight must happen before the first call to `Client.lookup`.
// If SetTileHeight is not called, the Client defaults to tile height 8.
// SetTileHeight can be called at most once,
// and if so it must be called before the first call to Lookup.
export function (mutable c: &Client).set_tile_height(height: integer) {
    if atomic::load_uint32(&c.did_lookup) != 0 {
        panic("SetTileHeight used after Lookup")
    }
    if height <= 0 {
        panic("invalid call to SetTileHeight")
    }
    if c.tile_height != 0 {
        panic("multiple calls to SetTileHeight")
    }
    c.tile_height = height
}

// Client.set_gonosumdb sets the list of comma-separated GONOSUMDB patterns for the Client.
// For any module path matching one of the patterns,
// `Client.lookup` will return ErrGONOSUMDB.
// SetGONOSUMDB can be called at most once,
// and if so it must be called before the first call to Lookup.
export function (mutable c: &Client).set_gonosumdb(list: string) {
    if atomic::load_uint32(&c.did_lookup) != 0 {
        panic("SetGONOSUMDB used after Lookup")
    }
    if c.nosumdb != "" {
        panic("multiple calls to SetGONOSUMDB")
    }
    c.nosumdb = list
}

// err_gonosumdb is returned by `Client.lookup` for paths that match
// a pattern listed in the GONOSUMDB list (set by `Client.set_gonosumdb`,
// usually from the environment variable).
export let err_gonosumdb = errors::new("skipped (listed in GONOSUMDB)")

function (c: &Client).skip(target: string) -> boolean {
    return module_val::match_prefix_patterns(c.nosumdb, target)
}

// Client.lookup returns the go.sum lines for the given module path and version.
// The version may end in a /go.mod suffix, in which case Lookup returns
// the go.sum lines for the module's go.mod-only hash.
export function (mutable c: &Client).lookup(path: string, vers: string) -> ([string], Error) {
    let mutable err: Error = nil
    atomic::store_uint32(&c.did_lookup, 1)
    if c.skip(path) {
        return (nil, err_gonosumdb)
    }
    defer function() {
        if err != nil {
            err = fmt::errorf("%s@%s: %v", path, vers, err)
        }
    }()
    {
        let err = c.init()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable epath: string = ""
    (epath, err) = module_val::escape_path(path)
    if err != nil {
        return (nil, err)
    }
    let mutable evers: string = ""
    (evers, err) = module_val::escape_version(strings::trim_suffix(vers, "/go.mod"))
    if err != nil {
        return (nil, err)
    }
    let remote_path = "/lookup/" + epath + "@" + evers
    let file = c.name + remote_path
    // Fetch the data.
    // The lookupCache avoids redundant ReadCache/GetURL operations
    // (especially since go.sum lines tend to come in pairs for a given
    // path and version) and also avoids having multiple of the same
    // request in flight at once.
    struct Cached {
        data: [byte],
        err: Error,
    }
    let result = assert_as<Cached>(c.record.do(file, function() -> any {
        let mutable write_cache = false
        let (mutable data, mutable err) = c.ops.read_cache(file)
        if err != nil {
            (data, err) = c.ops.read_remote(remote_path)
            if err != nil {
                return Cached { data: nil, err: err }
            }
            write_cache = true
        }
        let mutable id: int64 = 0
        let mutable text: [byte] = nil
        let mutable tree_msg: [byte] = nil
        (id, text, tree_msg, err) = tlog::parse_record(data)
        if err != nil {
            return Cached { data: nil, err: err }
        }
        {
            let err = c.merge_latest(tree_msg)
            if err != nil {
                return Cached { data: nil, err: err }
            }
        }
        {
            let err = c.check_record(id, text)
            if err != nil {
                return Cached { data: nil, err: err }
            }
        }
        if write_cache {
            c.ops.write_cache(file, data)
        }
        return Cached { data: text, err: nil }
    }))
    if result.err != nil {
        return (nil, result.err)
    }
    let prefix = path + " " + vers + " "
    let mutable hashes: [string] = nil
    for line in strings::split_seq(result.data as string, "\n") {
        if strings::has_prefix(line, prefix) {
            hashes = hashes.appending(line)
        }
    }
    return (hashes, nil)
}

// Client.merge_latest merges the tree head in msg
// with the Client's current latest tree head,
// ensuring the result is a consistent timeline.
// If the result is inconsistent, mergeLatest calls c.ops.SecurityError
// with a detailed security error message and then
// (only if c.ops.SecurityError does not exit the program) returns ErrSecurity.
// If the Client's current latest tree head moves forward,
// mergeLatest updates the underlying configuration file as well,
// taking care to merge any independent updates to that configuration.
function (mutable c: &Client).merge_latest(msg: [byte]) -> Error {
    let (when_val, err) = c.merge_latest_mem(msg)
    if err != nil {
        return err
    }
    if when_val != MSG_FUTURE {
        return nil
    }
    loop {
        let (msg, mutable err) = c.ops.read_config(c.name + "/latest")
        if err != nil {
            return err
        }
        let mutable when_val: integer = 0
        (when_val, err) = c.merge_latest_mem(msg)
        if err != nil {
            return err
        }
        if when_val != MSG_PAST {
            return nil
        }
        c.latest_mu.lock()
        let latest_msg = c.latest_msg
        c.latest_mu.unlock()
        {
            let err = c.ops.write_config(c.name + "/latest", msg, latest_msg)
            if err != err_write_conflict {
                return err
            }
        }
    }
}

const MSG_PAST = 1

const MSG_NOW = 2

const MSG_FUTURE = 3

// Client.merge_latest_mem is like mergeLatest but is only concerned with
// updating the in-memory copy of the latest tree head (c.latest)
// not the configuration file.
// The when result explains when msg happened relative to our
// previous idea of c.latest:
// msgPast means msg was from before c.latest,
// msgNow means msg was exactly c.latest, and
// msgFuture means msg was from after c.latest, which has now been updated.
function (mutable c: &Client).merge_latest_mem(msg: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    if msg.length() == 0 {
        c.latest_mu.lock()
        let latest = c.latest
        c.latest_mu.unlock()
        if latest.n == 0 {
            return (MSG_NOW, nil)
        }
        return (MSG_PAST, nil)
    }
    let mutable note: &note::Note = nil
    (note, err) = note::open(msg, c.verifiers)
    if err != nil {
        return (0, fmt::errorf("reading tree note: %v\nnote:\n%s", err, msg))
    }
    let mutable tree = tlog::Tree {}
    (tree, err) = tlog::parse_tree(note.text as [byte])
    if err != nil {
        return (0, fmt::errorf("reading tree: %v\ntree:\n%s", err, note.text))
    }
    c.latest_mu.lock()
    let mutable latest = c.latest
    let mutable latest_msg = c.latest_msg
    c.latest_mu.unlock()
    loop {
        if tree.n <= latest.n {
            {
                let err = c.check_trees(tree, msg, latest, latest_msg)
                if err != nil {
                    return (0, err)
                }
            }
            if tree.n < latest.n {
                return (MSG_PAST, nil)
            }
            return (MSG_NOW, nil)
        }
        {
            let err = c.check_trees(latest, latest_msg, tree, msg)
            if err != nil {
                return (0, err)
            }
        }
        c.latest_mu.lock()
        let mutable installed = false
        if c.latest == latest {
            installed = true
            c.latest = tree
            c.latest_msg = msg
        } else {
            latest = c.latest
            latest_msg = c.latest_msg
        }
        c.latest_mu.unlock()
        if installed {
            return (MSG_FUTURE, nil)
        }
    }
}

// Client.check_trees checks that older (from olderNote) is contained in newer (from newerNote).
// If an error occurs, such as malformed data or a network problem, checkTrees returns that error.
// If on the other hand checkTrees finds evidence of misbehavior, it prepares a detailed
// message and calls log.Fatal.
function (mutable c: &Client).check_trees(older: tlog::Tree, older_note: [byte], newer: tlog::Tree, newer_note: [byte]) -> Error {
    let thr = tlog::tile_hash_reader(newer, &c.tile_reader)
    let (h, err) = tlog::tree_hash(older.n, thr)
    if err != nil {
        if older.n == newer.n {
            return fmt::errorf("checking tree#%d: %v", older.n, err)
        }
        return fmt::errorf("checking tree#%d against tree#%d: %v", older.n, newer.n, err)
    }
    if h == older.hash {
        return nil
    }
    let mutable buf = bytes::Buffer {}
    fmt::fprintf(&buf, "SECURITY ERROR\n")
    fmt::fprintf(&buf, "go.sum database server misbehavior detected!\n\n")
    let indent = function(b: [byte]) -> [byte] {
        return bytes::replace(b, "\n" as [byte], "\n\t" as [byte], -1)
    }
    fmt::fprintf(&buf, "old database:\n\t%s\n", indent(older_note))
    fmt::fprintf(&buf, "new database:\n\t%s\n", indent(newer_note))
    fmt::fprintf(&buf, "proof of misbehavior:\n\t%v", h)
    {
        let (p, err) = tlog::prove_tree(newer.n, older.n, thr)
        if err != nil {
            fmt::fprintf(&buf, "\tinternal error: %v\n", err)
        } else {
            {
                let err = tlog::check_tree(p, newer.n, newer.hash, older.n, h)
                if err != nil {
                    fmt::fprintf(&buf, "\tinternal error: generated inconsistent proof\n")
                } else {
                    for h in p {
                        fmt::fprintf(&buf, "\n\t%v", h)
                    }
                }
            }
        }
    }
    c.ops.security_error(buf.string())
    return err_security
}

// Client.check_record checks that record #id's hash matches data.
function (mutable c: &Client).check_record(id: int64, data: [byte]) -> Error {
    c.latest_mu.lock()
    let latest = c.latest
    c.latest_mu.unlock()
    if id >= latest.n {
        return fmt::errorf("cannot validate record %d in tree of size %d", id, latest.n)
    }
    let (hashes, err) = tlog::tile_hash_reader(latest, &c.tile_reader).read_hashes([tlog::stored_hash_index(0, id)])
    if err != nil {
        return err
    }
    if hashes[0] == tlog::record_hash(data) {
        return nil
    }
    return fmt::errorf("cannot authenticate record data in server response")
}

// TileReader is a *Client wrapper that implements tlog.TileReader.
// The separate type avoids exposing the ReadTiles and SaveTiles
// methods on Client itself.
struct TileReader {
    c: &Client,
}

export function (r: &TileReader).height() -> integer {
    return r.c.tile_height
}

// TileReader.read_tiles reads and returns the requested tiles,
// either from the on-disk cache or the server.
export function (mutable r: &TileReader).read_tiles(tiles: [tlog::Tile]) -> ([[byte]], Error) {
    let mutable data = ([[byte]])::with_length(tiles.length())
    let mutable errs = ([Error])::with_length(tiles.length())
    let mutable wg = sync::WaitGroup {}
    for (i, tile) in tiles {
        wg.add(1)
        concurrently { function(i: integer, tile: tlog::Tile) {
            defer wg.done()
            defer function() {
                {
                    let e = recover()
                    if e != nil {
                        errs[i] = fmt::errorf("panic: %v", e)
                    }
                }
            }()
            (data[i], errs[i]) = r.c.read_tile(tile)
        }(i, tile) }
    }
    wg.wait()
    for err in errs {
        if err != nil {
            return (nil, err)
        }
    }
    return (data, nil)
}

// Client.tile_cache_key returns the cache key for the tile.
function (c: &Client).tile_cache_key(tile: tlog::Tile) -> string {
    return c.name + "/" + tile.path()
}

// Client.tile_remote_path returns the remote path for the tile.
function (c: &Client).tile_remote_path(tile: tlog::Tile) -> string {
    return "/" + tile.path()
}

// Client.read_tile reads a single tile, either from the on-disk cache or the server.
function (mutable c: &Client).read_tile(tile: tlog::Tile) -> ([byte], Error) {
    struct Cached {
        data: [byte],
        err: Error,
    }
    let result = assert_as<Cached>(c.tile_cache.do(tile, function() -> any {
        let (mutable data, mutable err) = c.ops.read_cache(c.tile_cache_key(tile))
        if err == nil {
            c.mark_tile_saved(tile)
            return Cached { data: data, err: nil }
        }
        let mutable full = tile
        full.w = 1 << (tile.h as uint)
        if tile != full {
            let (data, err) = c.ops.read_cache(c.tile_cache_key(full))
            if err == nil {
                c.mark_tile_saved(tile)
                return Cached { data: data[..<data.length() / full.w * tile.w], err: nil }
            }
        }
        (data, err) = c.ops.read_remote(c.tile_remote_path(tile))
        if err == nil {
            return Cached { data: data, err: nil }
        }
        if tile != full {
            let (data, err) = c.ops.read_remote(c.tile_remote_path(full))
            if err == nil {
                return Cached { data: data[..<data.length() / full.w * tile.w], err: nil }
            }
        }
        return Cached { data: nil, err: err }
    }))
    return (result.data, result.err)
}

// Client.mark_tile_saved records that tile is already present in the on-disk cache,
// so that a future SaveTiles for that tile can be ignored.
function (mutable c: &Client).mark_tile_saved(tile: tlog::Tile) {
    c.tile_saved_mu.lock()
    c.tile_saved[tile] = true
    c.tile_saved_mu.unlock()
}

// TileReader.save_tiles saves the now validated tiles.
export function (r: &TileReader).save_tiles(tiles: [tlog::Tile], data: [[byte]]) {
    let mutable c = r.c
    let mutable save = ([boolean])::with_length(tiles.length())
    c.tile_saved_mu.lock()
    for (i, tile) in tiles {
        if not c.tile_saved[tile] {
            save[i] = true
            c.tile_saved[tile] = true
        }
    }
    c.tile_saved_mu.unlock()
    for (i, tile) in tiles {
        if save[i] {
            c.ops.write_cache(c.name + "/" + tile.path(), data[i])
        }
    }
}
