// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parse "zoneinfo" time zone file.
// This is a fairly standard file format used on OS X, Linux, BSD, Sun, and others.
// See tzfile(5), https://en.wikipedia.org/wiki/Zoneinfo,
// and ftp://munnari.oz.au/pub/oldtz/

// X 0.0.3 — src/time/zoneinfo_read.x
module time

import errors
import internal.bytealg
import runtime
import syscall
import unsafe as _

// register_load_from_embedded_tz_data is called by the time/tzdata package,
// if it is imported.
//x:linkname register_load_from_embedded_tz_data time.registerLoadFromEmbeddedTZData
function register_load_from_embedded_tz_data(f: (string) -> (string, Error)) {
    load_from_embedded_tz_data_inner = f
}

//x:linkname load_from_embedded_tz_data_inner time.loadFromEmbeddedTZData
// load_from_embedded_tz_data_inner is used to load a specific tzdata file
// from tzdata information embedded in the binary itself.
// This is set when the time/tzdata package is imported,
// via registerLoadFromEmbeddedTzdata.
let mutable load_from_embedded_tz_data_inner: (string) -> (string, Error)

// MAX_FILE_SIZE is the max permitted size of files read by readFile.
// As reference, the zoneinfo.zip distributed by Go is ~350 KB,
// so 10MB is overkill.
const MAX_FILE_SIZE = 10 << 20

type FileSizeError = string

export function (f: FileSizeError).error() -> string {
    return "time: file " + (f as string) + " is too large"
}

const SEEK_START = 0

const SEEK_CURRENT = 1

const SEEK_END = 2

// Simple I/O interface to binary blob of data.
struct DataIO {
    p: [byte],
    error: boolean,
}

function (mutable d: &DataIO).read(n: integer) -> [byte] {
    if d.p.length() < n {
        d.p = nil
        d.error = true
        return nil
    }
    let p = d.p[0..<n]
    d.p = d.p[n..]
    return p
}

function (mutable d: &DataIO).big4() -> (uint32, boolean) {
    let p = d.read(4)
    if p.length() < 4 {
        d.error = true
        return (0, false)
    }
    return ((p[3] as uint32) | ((p[2] as uint32) << 8) | ((p[1] as uint32) << 16) | ((p[0] as uint32) << 24), true)
}

function (mutable d: &DataIO).big8() -> (uint64, boolean) {
    let (n1, ok1) = d.big4()
    let (n2, ok2) = d.big4()
    if not ok1 or not ok2 {
        d.error = true
        return (0, false)
    }
    return (((n1 as uint64) << 32) | (n2 as uint64), true)
}

function (mutable d: &DataIO).byte() -> (byte, boolean) {
    let p = d.read(1)
    if p.length() < 1 {
        d.error = true
        return (0, false)
    }
    return (p[0], true)
}

// DataIO.rest returns the rest of the data in the buffer.
function (mutable d: &DataIO).rest() -> [byte] {
    let r = d.p
    d.p = nil
    return r
}

//x:linkname byte_string time.byteString
// Make a string by stopping at the first NUL
function byte_string(mutable p: [byte]) -> string {
    {
        let i = bytealg::index_byte(p, 0)
        if i != -1 {
            p = p[..<i]
        }
    }
    return p as string
}

//x:linkname err_bad_data time.errBadData
let err_bad_data = errors::new("malformed time zone information")

//x:linkname load_location_from_tz_data time.LoadLocationFromTZData
// load_location_from_tz_data returns a new `Location` with the given name
// initialized from the IANA Time Zone database-formatted data.
// The data should be in the format of a standard IANA time zone file
// (for example, the content of /etc/localtime on Unix systems).
export function load_location_from_tz_data(name: string, data: [byte]) -> (&Location, Error) {
    let mutable d = DataIO { p: data, error: false }
    {
        let magic = d.read(4)
        if magic as string != "TZif" {
            return (nil, err_bad_data)
        }
    }
    let mutable version: integer = 0
    let mutable p: [byte] = nil
    {
        p = d.read(16)
        if p.length() != 16 {
            return (nil, err_bad_data)
        } else {
            when p[0] is {
                0 => {
                    version = 1
                }
                '2' => {
                    version = 2
                }
                '3' => {
                    version = 3
                }
                _ => {
                    return (nil, err_bad_data)
                }
            }
        }
    }
    const NUTC_LOCAL = 0
    const N_STD_WALL = 1
    const N_LEAP = 2
    const N_TIME = 3
    const N_ZONE = 4
    const N_CHAR = 5
    let mutable n: [integer; 6] = ([integer; 6])::zero()
    {
        let mutable i = 0
        while i < 6 {
            let (nn, ok) = d.big4()
            if not ok {
                return (nil, err_bad_data)
            }
            if nn as integer as uint32 != nn {
                return (nil, err_bad_data)
            }
            n[i] = nn as integer
            i += 1
        }
    }
    let mutable is64 = false
    if version > 1 {
        let mutable skip = n[N_TIME] * 4 + n[N_TIME] + n[N_ZONE] * 6 + n[N_CHAR] + n[N_LEAP] * 8 + n[N_STD_WALL] + n[NUTC_LOCAL]
        skip += 4 + 16
        d.read(skip)
        is64 = true
        {
            let mutable i = 0
            while i < 6 {
                let (nn, ok) = d.big4()
                if not ok {
                    return (nil, err_bad_data)
                }
                if nn as integer as uint32 != nn {
                    return (nil, err_bad_data)
                }
                n[i] = nn as integer
                i += 1
            }
        }
    }
    let mutable size = 4
    if is64 {
        size = 8
    }
    let mutable txtimes = DataIO { p: d.read(n[N_TIME] * size), error: false }
    let txzones = d.read(n[N_TIME])
    let mutable zonedata = DataIO { p: d.read(n[N_ZONE] * 6), error: false }
    let abbrev = d.read(n[N_CHAR])
    d.read(n[N_LEAP] * (size + 4))
    let isstd = d.read(n[N_STD_WALL])
    let isutc = d.read(n[NUTC_LOCAL])
    if d.error {
        return (nil, err_bad_data)
    }
    let mutable extend: string = ""
    let rest = d.rest()
    if rest.length() > 2 and rest[0] == '\n' and rest[rest.length() - 1] == '\n' {
        extend = rest[1..<rest.length() - 1] as string
    }
    let nzone = n[N_ZONE]
    if nzone == 0 {
        return (nil, err_bad_data)
    }
    let mutable zones = ([Zone])::with_length(nzone)
    for i in 0..<zones.length() {
        let mutable ok: boolean = false
        let mutable n: uint32 = 0
        {
            (n, ok) = zonedata.big4()
            if not ok {
                return (nil, err_bad_data)
            }
        }
        if n as integer as uint32 != n {
            return (nil, err_bad_data)
        }
        zones[i].offset = n as int32 as integer
        let mutable b: byte = 0
        {
            (b, ok) = zonedata.byte()
            if not ok {
                return (nil, err_bad_data)
            }
        }
        zones[i].is_dst = b != 0
        {
            (b, ok) = zonedata.byte()
            if not ok or b as integer >= abbrev.length() {
                return (nil, err_bad_data)
            }
        }
        zones[i].name = byte_string(abbrev[b..])
        if runtime::GOOS == "aix" and name.length() > 8 and (name[..<8] == "Etc/GMT+" or name[..<8] == "Etc/GMT-") {
            if name != "Etc/GMT+0" {
                zones[i].name = name[4..]
            }
        }
    }
    let mutable tx = ([ZoneTrans])::with_length(n[N_TIME])
    for i in 0..<tx.length() {
        let mutable n: int64 = 0
        if not is64 {
            {
                let (n4, ok) = txtimes.big4()
                if not ok {
                    return (nil, err_bad_data)
                } else {
                    n = n4 as int32 as int64
                }
            }
        } else {
            {
                let (n8, ok) = txtimes.big8()
                if not ok {
                    return (nil, err_bad_data)
                } else {
                    n = n8 as int64
                }
            }
        }
        tx[i].when = n
        if txzones[i] as integer >= zones.length() {
            return (nil, err_bad_data)
        }
        tx[i].index = txzones[i]
        if i < isstd.length() {
            tx[i].isstd = isstd[i] != 0
        }
        if i < isutc.length() {
            tx[i].isutc = isutc[i] != 0
        }
    }
    if tx.length() == 0 {
        tx = tx.appending(ZoneTrans { when: ALPHA, index: 0 })
    }
    let mutable l = &Location { zone: zones, tx: tx, name: name, extend: extend }
    let (sec, _, _) = runtime_now()
    for i in 0..<tx.length() {
        if tx[i].when <= sec and (i + 1 == tx.length() or sec < tx[i + 1].when) {
            l.cache_start = tx[i].when
            l.cache_end = OMEGA
            l.cache_zone = &l.zone[tx[i].index]
            if i + 1 < tx.length() {
                l.cache_end = tx[i + 1].when
            } else if l.extend != "" {
                {
                    let (name, offset, estart, eend, is_dst, ok) = tzset_inner(l.extend, l.cache_start, sec)
                    if ok {
                        l.cache_start = estart
                        l.cache_end = eend
                        {
                            let zone_idx = find_zone(l.zone, name, offset, is_dst)
                            if zone_idx != -1 {
                                l.cache_zone = &l.zone[zone_idx]
                            } else {
                                l.cache_zone = &Zone { name: name, offset: offset, is_dst: is_dst }
                            }
                        }
                    }
                }
            }
            break
        }
    }
    return (l, nil)
}

//x:linkname find_zone time.findZone
function find_zone(zones: [Zone], name: string, offset: integer, is_dst: boolean) -> integer {
    for (i, z) in zones {
        if z.name == name and z.offset == offset and z.is_dst == is_dst {
            return i
        }
    }
    return -1
}

//x:linkname load_tzinfo_from_dir_or_zip time.loadTzinfoFromDirOrZip
// load_tzinfo_from_dir_or_zip returns the contents of the file with the given name
// in dir. dir can either be an uncompressed zip file, or a directory.
function load_tzinfo_from_dir_or_zip(dir: string, mutable name: string) -> ([byte], Error) {
    if dir.length() > 4 and dir[dir.length() - 4..] == ".zip" {
        return load_tzinfo_from_zip(dir, name)
    }
    if dir != "" {
        name = dir + "/" + name
    }
    return read_file_inner(name)
}

// get4 returns the little-endian 32-bit value in b.
function get4(b: [byte]) -> integer {
    if b.length() < 4 {
        return 0
    }
    return (b[0] as integer) | ((b[1] as integer) << 8) | ((b[2] as integer) << 16) | ((b[3] as integer) << 24)
}

// get2 returns the little-endian 16-bit value in b.
function get2(b: [byte]) -> integer {
    if b.length() < 2 {
        return 0
    }
    return (b[0] as integer) | ((b[1] as integer) << 8)
}

//x:linkname load_tzinfo_from_zip time.loadTzinfoFromZip
// load_tzinfo_from_zip returns the contents of the file with the given name
// in the given uncompressed zip file.
function load_tzinfo_from_zip(zipfile: string, name: string) -> ([byte], Error) {
    let (fd, err) = open(zipfile)
    if err != nil {
        return (nil, err)
    }
    defer closefd(fd)
    const ZECHEADER = 0x06054b50
    const ZCHEADER = 0x02014b50
    const ZTAILSIZE = 22
    const ZHEADERSIZE = 30
    const ZHEADER = 0x04034b50
    let mutable buf = ([byte])::with_length(ZTAILSIZE)
    {
        let err = preadn(fd, buf, -ZTAILSIZE)
        if err != nil or get4(buf) != ZECHEADER {
            return (nil, errors::new("corrupt zip file " + zipfile))
        }
    }
    let n = get2(buf[10..])
    let size = get4(buf[12..])
    let off = get4(buf[16..])
    buf = ([byte])::with_length(size)
    {
        let err = preadn(fd, buf, off)
        if err != nil {
            return (nil, errors::new("corrupt zip file " + zipfile))
        }
    }
    {
        let mutable i = 0
        while i < n {
            if get4(buf) != ZCHEADER {
                break
            }
            let meth = get2(buf[10..])
            let size = get4(buf[24..])
            let namelen = get2(buf[28..])
            let mutable xlen = get2(buf[30..])
            let fclen = get2(buf[32..])
            let off = get4(buf[42..])
            let zname = buf[46..<46 + namelen]
            buf = buf[46 + namelen + xlen + fclen..]
            if zname as string != name {
                i += 1
                continue
            }
            if meth != 0 {
                return (nil, errors::new("unsupported compression for " + name + " in " + zipfile))
            }
            buf = ([byte])::with_length(ZHEADERSIZE + namelen)
            {
                let err = preadn(fd, buf, off)
                if err != nil or get4(buf) != ZHEADER or get2(buf[8..]) != meth or get2(buf[26..]) != namelen or buf[30..<30 + namelen] as string != name {
                    return (nil, errors::new("corrupt zip file " + zipfile))
                }
            }
            xlen = get2(buf[28..])
            buf = ([byte])::with_length(size)
            {
                let err = preadn(fd, buf, off + 30 + namelen + xlen)
                if err != nil {
                    return (nil, errors::new("corrupt zip file " + zipfile))
                }
            }
            return (buf, nil)
            i += 1
        }
    }
    return (nil, syscall::ENOENT)
}

//x:linkname load_tzinfo_from_tzdata time.loadTzinfoFromTzdata
// load_tzinfo_from_tzdata returns the time zone information of the time zone
// with the given name, from a tzdata database file as they are typically
// found on android.
let mutable load_tzinfo_from_tzdata: (string, string) -> ([byte], Error)

//x:linkname load_tzinfo_inner time.loadTzinfo
// load_tzinfo_inner returns the time zone information of the time zone
// with the given name, from a given source. A source may be a
// timezone database directory, tzdata database file or an uncompressed
// zip file, containing the contents of such a directory.
function load_tzinfo_inner(name: string, source: string) -> ([byte], Error) {
    if source.length() >= 6 and source[source.length() - 6..] == "tzdata" {
        return load_tzinfo_from_tzdata(source, name)
    }
    return load_tzinfo_from_dir_or_zip(source, name)
}

//x:linkname load_location_inner time.loadLocation
// load_location_inner returns the Location with the given name from one of
// the specified sources. See loadTzinfo for a list of supported sources.
// The first timezone data matching the given name that is successfully loaded
// and parsed is returned as a Location.
function load_location_inner(name: string, sources: [string]) -> (&Location, Error) {
    let mutable z: &Location = nil
    let mutable first_err: Error = nil
    for source in sources {
        let (zone_data, mutable err) = load_tzinfo_inner(name, source)
        if err == nil {
            {
                (z, err) = load_location_from_tz_data(name, zone_data)
                if err == nil {
                    return (z, nil)
                }
            }
        }
        if first_err == nil and err != syscall::ENOENT {
            first_err = err
        }
    }
    if load_from_embedded_tz_data_inner != nil {
        let (zone_data, mutable err) = load_from_embedded_tz_data_inner(name)
        if err == nil {
            {
                (z, err) = load_location_from_tz_data(name, zone_data as [byte])
                if err == nil {
                    return (z, nil)
                }
            }
        }
        if first_err == nil and err != syscall::ENOENT {
            first_err = err
        }
    }
    {
        let (source, ok) = goroot_zone_source_inner(runtime::goroot())
        if ok {
            let (zone_data, mutable err) = load_tzinfo_inner(name, source)
            if err == nil {
                {
                    (z, err) = load_location_from_tz_data(name, zone_data)
                    if err == nil {
                        return (z, nil)
                    }
                }
            }
            if first_err == nil and err != syscall::ENOENT {
                first_err = err
            }
        }
    }
    if first_err != nil {
        return (nil, first_err)
    }
    return (nil, errors::new("unknown time zone " + name))
}

//x:linkname read_file_inner time.readFile
// read_file_inner reads and returns the content of the named file.
// It is a trivial implementation of os.ReadFile, reimplemented
// here to avoid depending on io/ioutil or os.
// It returns an error if name exceeds maxFileSize bytes.
function read_file_inner(name: string) -> ([byte], Error) {
    let (f, mutable err) = open(name)
    if err != nil {
        return (nil, err)
    }
    defer closefd(f)
    let buf: [byte; 4096] = ([byte; 4096])::zero()
    let mutable ret: [byte] = nil
    let mutable n: integer = 0
    loop {
        (n, err) = read(f, buf[..])
        if n > 0 {
            ret = ret.extend(buf[..<n])
        }
        if n == 0 or err != nil {
            break
        }
        if ret.length() > MAX_FILE_SIZE {
            return (nil, name as FileSizeError)
        }
    }
    return (ret, err)
}
