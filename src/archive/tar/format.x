// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/archive/tar/format.x
module tar

import strings

// Format represents the tar archive format.
// The original tar format was introduced in Unix V7.
// Since then, there have been multiple competing formats attempting to
// standardize or extend the V7 format to overcome its limitations.
// The most common formats are the USTAR, PAX, and GNU formats,
// each with their own advantages and limitations.
// The following table captures the capabilities of each format:
// |  USTAR |       PAX |       GNU
// ------------------+--------+-----------+----------
// Name              |   256B | unlimited | unlimited
// Linkname          |   100B | unlimited | unlimited
// Size              | uint33 | unlimited |    uint89
// Mode              | uint21 |    uint21 |    uint57
// Uid/Gid           | uint21 | unlimited |    uint57
// Uname/Gname       |    32B | unlimited |       32B
// ModTime           | uint33 | unlimited |     int89
// AccessTime        |    n/a | unlimited |     int89
// ChangeTime        |    n/a | unlimited |     int89
// Devmajor/Devminor | uint21 |    uint21 |    uint57
// ------------------+--------+-----------+----------
// string encoding   |  ASCII |     UTF-8 |    binary
// sub-second times  |     no |       yes |        no
// sparse files      |     no |       yes |       yes
// The table's upper portion shows the `Header` fields, where each format reports
// the maximum number of bytes allowed for each string field and
// the integer type used to store each numeric field
// (where timestamps are stored as the number of seconds since the Unix epoch).
// The table's lower portion shows specialized features of each format,
// such as supported string encodings, support for sub-second timestamps,
// or support for sparse files.
// The Writer currently provides no support for sparse files.
export type Format = integer

// FORMAT_UNKNOWN indicates that the format is unknown.
export const FORMAT_UNKNOWN: Format = 0

// The format of the original Unix V7 tar tool prior to standardization.
const FORMAT_V7: Format = 1

// FORMAT_USTAR represents the USTAR header format defined in POSIX.1-1988.
// While this format is compatible with most tar readers,
// the format has several limitations making it unsuitable for some usages.
// Most notably, it cannot support sparse files, files larger than 8GiB,
// filenames larger than 256 characters, and non-ASCII filenames.
// Reference:
// http://pubs.opengroup.org/onlinepubs/9699919799/utilities/pax.html#tag_20_92_13_06
export const FORMAT_USTAR: Format = 2

// FORMAT_PAX represents the PAX header format defined in POSIX.1-2001.
// PAX extends USTAR by writing a special file with Typeflag TypeXHeader
// preceding the original header. This file contains a set of key-value
// records, which are used to overcome USTAR's shortcomings, in addition to
// providing the ability to have sub-second resolution for timestamps.
// Some newer formats add their own extensions to PAX by defining their
// own keys and assigning certain semantic meaning to the associated values.
// For example, sparse file support in PAX is implemented using keys
// defined by the GNU manual (e.g., "GNU.sparse.map").
// Reference:
// http://pubs.opengroup.org/onlinepubs/009695399/utilities/pax.html
export const FORMAT_PAX: Format = 4

// FORMAT_GNU represents the GNU header format.
// The GNU header format is older than the USTAR and PAX standards and
// is not compatible with them. The GNU format supports
// arbitrary file sizes, filenames of arbitrary encoding and length,
// sparse files, and other features.
// It is recommended that PAX be chosen over GNU unless the target
// application can only parse GNU formatted archives.
// Reference:
// https://www.gnu.org/software/tar/manual/html_node/Standard.html
export const FORMAT_GNU: Format = 8

// Schily's tar format, which is incompatible with USTAR.
// This does not cover STAR extensions to the PAX format; these fall under
// the PAX format.
const FORMAT_STAR: Format = 16

const FORMAT_MAX: Format = 32

function (f: Format).has(f2: Format) -> boolean {
    return f & f2 != 0
}

function (mutable f: &Format).may_be(f2: Format) {
    *f |= f2
}

function (mutable f: &Format).may_only_be(f2: Format) {
    *f &= f2
}

function (mutable f: &Format).must_not_be(f2: Format) {
    *f &= ~f2
}

let format_names: {Format: string} = {
    FORMAT_V7: "V7",
    FORMAT_USTAR: "USTAR",
    FORMAT_PAX: "PAX",
    FORMAT_GNU: "GNU",
    FORMAT_STAR: "STAR",
}

export function (f: Format).string() -> string {
    let mutable ss: [string] = nil
    {
        let mutable f2 = 1 as Format
        while f2 < FORMAT_MAX {
            if f.has(f2) {
                ss = ss.appending(format_names[f2])
            }
            f2 <<= 1
        }
    }
    when ss.length() is {
        0 => {
            return "<unknown>"
        }
        1 => {
            return ss[0]
        }
        _ => {
            return "(" + strings::join(ss, " | ") + ")"
        }
    }
}

const MAGIC_GNU = "ustar "

const VERSION_GNU = " \x00"

const MAGIC_USTAR = "ustar\x00"

const VERSION_USTAR = "00"

const TRAILER_STAR = "tar\x00"

const BLOCK_SIZE = 512

const NAME_SIZE = 100

const PREFIX_SIZE = 155

// Max length of a special file (PAX header, GNU long name or link).
// This matches the limit used by libarchive.
const MAX_SPECIAL_FILE_SIZE = 1 << 20

// Maximum number of sparse file entries.
// We should never actually hit this limit
// (every sparse encoding will first be limited by maxSpecialFileSize),
// but this adds an additional layer of defense.
const MAX_SPARSE_FILE_ENTRIES = 1 << 20

// block_padding computes the number of bytes needed to pad offset up to the
// nearest block edge where 0 <= n < blockSize.
function block_padding(offset: int64) -> int64 {
    return -offset & (BLOCK_SIZE - 1)
}

let mutable zero_block: Block

type Block = [byte; BLOCK_SIZE]

// Convert block to any number of formats.
function (b: &Block).to_v7() -> &HeaderV7 {
    return b as &HeaderV7
}

function (b: &Block).to_gnu() -> &HeaderGNU {
    return b as &HeaderGNU
}

function (b: &Block).to_star() -> &HeaderSTAR {
    return b as &HeaderSTAR
}

function (b: &Block).to_ustar() -> &HeaderUSTAR {
    return b as &HeaderUSTAR
}

function (b: &Block).to_sparse() -> SparseArray {
    return b[..] as SparseArray
}

// Block.get_format checks that the block is a valid tar header based on the checksum.
// It then attempts to guess the specific format based on magic values.
// If the checksum fails, then FormatUnknown is returned.
function (mutable b: &Block).get_format() -> Format {
    let mutable p = Parser {}
    let value = p.parse_octal(b.to_v7().chksum())
    let (chksum1, chksum2) = b.compute_checksum()
    if p.err != nil or (value != chksum1 and value != chksum2) {
        return FORMAT_UNKNOWN
    }
    let magic = b.to_ustar().magic() as string
    let version = b.to_ustar().version() as string
    let trailer = b.to_star().trailer() as string
    when {
        magic == MAGIC_USTAR and trailer == TRAILER_STAR => {
            return FORMAT_STAR
        }
        magic == MAGIC_USTAR => {
            return FORMAT_USTAR | FORMAT_PAX
        }
        magic == MAGIC_GNU and version == VERSION_GNU => {
            return FORMAT_GNU
        }
        _ => {
            return FORMAT_V7
        }
    }
}

// Block.set_format writes the magic values necessary for specified format
// and then updates the checksum accordingly.
function (mutable b: &Block).set_format(format: Format) {
    when {
        format.has(FORMAT_V7) => {
        }
        format.has(FORMAT_GNU) => {
            b.to_gnu().magic().copy_from(MAGIC_GNU)
            b.to_gnu().version().copy_from(VERSION_GNU)
        }
        format.has(FORMAT_STAR) => {
            b.to_star().magic().copy_from(MAGIC_USTAR)
            b.to_star().version().copy_from(VERSION_USTAR)
            b.to_star().trailer().copy_from(TRAILER_STAR)
        }
        format.has(FORMAT_USTAR | FORMAT_PAX) => {
            b.to_ustar().magic().copy_from(MAGIC_USTAR)
            b.to_ustar().version().copy_from(VERSION_USTAR)
        }
        _ => {
            panic("invalid format")
        }
    }
    let mutable f = Formatter {}
    let mutable field = b.to_v7().chksum()
    let (chksum, _) = b.compute_checksum()
    f.format_octal(field[..<7], chksum)
    field[7] = ' '
}

// Block.compute_checksum computes the checksum for the header block.
// POSIX specifies a sum of the unsigned byte values, but the Sun tar used
// signed byte values.
// We compute and return both.
function (b: &Block).compute_checksum() -> (int64, int64) {
    let mutable unsigned: int64 = 0
    let mutable signed: int64 = 0
    for (i, c) in b {
        if 148 <= i and i < 156 {
            c = ' '
        }
        unsigned += c as int64
        signed += c as int8 as int64
    }
    return (unsigned, signed)
}

// Block.reset clears the block with all zeros.
function (mutable b: &Block).reset() {
    *b = Block::zero()
}

type HeaderV7 = [byte; BLOCK_SIZE]

function (h: &HeaderV7).name() -> [byte] {
    return h[0o00..][..<100]
}

function (h: &HeaderV7).mode() -> [byte] {
    return h[100..][..<8]
}

function (h: &HeaderV7).uid() -> [byte] {
    return h[108..][..<8]
}

function (h: &HeaderV7).gid() -> [byte] {
    return h[116..][..<8]
}

function (h: &HeaderV7).size() -> [byte] {
    return h[124..][..<12]
}

function (h: &HeaderV7).mod_time() -> [byte] {
    return h[136..][..<12]
}

function (h: &HeaderV7).chksum() -> [byte] {
    return h[148..][..<8]
}

function (h: &HeaderV7).type_flag() -> [byte] {
    return h[156..][..<1]
}

function (h: &HeaderV7).link_name() -> [byte] {
    return h[157..][..<100]
}

type HeaderGNU = [byte; BLOCK_SIZE]

function (h: &HeaderGNU).v7() -> &HeaderV7 {
    return h as &HeaderV7
}

function (h: &HeaderGNU).magic() -> [byte] {
    return h[257..][..<6]
}

function (h: &HeaderGNU).version() -> [byte] {
    return h[263..][..<2]
}

function (h: &HeaderGNU).user_name() -> [byte] {
    return h[265..][..<32]
}

function (h: &HeaderGNU).group_name() -> [byte] {
    return h[297..][..<32]
}

function (h: &HeaderGNU).dev_major() -> [byte] {
    return h[329..][..<8]
}

function (h: &HeaderGNU).dev_minor() -> [byte] {
    return h[337..][..<8]
}

function (h: &HeaderGNU).access_time() -> [byte] {
    return h[345..][..<12]
}

function (h: &HeaderGNU).change_time() -> [byte] {
    return h[357..][..<12]
}

function (h: &HeaderGNU).sparse() -> SparseArray {
    return h[386..][..<24 * 4 + 1] as SparseArray
}

function (h: &HeaderGNU).real_size() -> [byte] {
    return h[483..][..<12]
}

type HeaderSTAR = [byte; BLOCK_SIZE]

function (h: &HeaderSTAR).v7() -> &HeaderV7 {
    return h as &HeaderV7
}

function (h: &HeaderSTAR).magic() -> [byte] {
    return h[257..][..<6]
}

function (h: &HeaderSTAR).version() -> [byte] {
    return h[263..][..<2]
}

function (h: &HeaderSTAR).user_name() -> [byte] {
    return h[265..][..<32]
}

function (h: &HeaderSTAR).group_name() -> [byte] {
    return h[297..][..<32]
}

function (h: &HeaderSTAR).dev_major() -> [byte] {
    return h[329..][..<8]
}

function (h: &HeaderSTAR).dev_minor() -> [byte] {
    return h[337..][..<8]
}

function (h: &HeaderSTAR).prefix() -> [byte] {
    return h[345..][..<131]
}

function (h: &HeaderSTAR).access_time() -> [byte] {
    return h[476..][..<12]
}

function (h: &HeaderSTAR).change_time() -> [byte] {
    return h[488..][..<12]
}

function (h: &HeaderSTAR).trailer() -> [byte] {
    return h[508..][..<4]
}

type HeaderUSTAR = [byte; BLOCK_SIZE]

function (h: &HeaderUSTAR).v7() -> &HeaderV7 {
    return h as &HeaderV7
}

function (h: &HeaderUSTAR).magic() -> [byte] {
    return h[257..][..<6]
}

function (h: &HeaderUSTAR).version() -> [byte] {
    return h[263..][..<2]
}

function (h: &HeaderUSTAR).user_name() -> [byte] {
    return h[265..][..<32]
}

function (h: &HeaderUSTAR).group_name() -> [byte] {
    return h[297..][..<32]
}

function (h: &HeaderUSTAR).dev_major() -> [byte] {
    return h[329..][..<8]
}

function (h: &HeaderUSTAR).dev_minor() -> [byte] {
    return h[337..][..<8]
}

function (h: &HeaderUSTAR).prefix() -> [byte] {
    return h[345..][..<155]
}

type SparseArray = [byte]

function (s: SparseArray).entry(i: integer) -> SparseElem {
    return s[i * 24..] as SparseElem
}

function (s: SparseArray).is_extended() -> [byte] {
    return s[24 * s.max_entries()..][..<1]
}

function (s: SparseArray).max_entries() -> integer {
    return s.length() / 24
}

type SparseElem = [byte]

function (s: SparseElem).offset() -> [byte] {
    return s[0o0..][..<12]
}

function (s: SparseElem).length() -> [byte] {
    return s[12..][..<12]
}
