// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file exercises the import parser but also checks that
// some low-level packages do not have new dependencies added.

// X 0.0.1 — src/go/build/deps_test.x
module build

import bytes
import fmt
import go.token
import internal.dag
import internal.testenv
import io.fs
import os
import path.filepath
import slices
import strings
import testing

// deps_rules defines the expected dependencies between packages in
// the Go source tree. It is a statement of policy.
// DO NOT CHANGE THIS DATA TO FIX BUILDS.
// Existing packages should not have their constraints relaxed
// without prior discussion.
// Negative assertions should almost never be removed.
// "a < b" means package b can import package a.
// See `go doc internal/dag` for the full syntax.
// All-caps names are pseudo-names for specific points
// in the dependency lattice.
let deps_rules = "\n\t# No dependencies allowed for any of these packages.\n\tNONE\n\t< unsafe\n\t< cmp,\n\t  container/list,\n\t  container/ring,\n\t  internal/byteorder,\n\t  internal/cfg,\n\t  internal/coverage,\n\t  internal/coverage/rtcov,\n\t  internal/coverage/uleb128,\n\t  internal/coverage/calloc,\n\t  internal/cpu,\n\t  internal/goarch,\n\t  internal/godebugs,\n\t  internal/goexperiment,\n\t  internal/goos,\n\t  internal/goversion,\n\t  internal/nettrace,\n\t  internal/platform,\n\t  internal/profilerecord,\n\t  internal/runtime/pprof/label,\n\t  internal/syslist,\n\t  internal/trace/tracev2,\n\t  internal/trace/traceviewer/format,\n\t  log/internal,\n\t  math/bits,\n\t  structs,\n\t  unicode,\n\t  unicode/utf8,\n\t  unicode/utf16;\n\n\tinternal/goarch < internal/abi;\n\tinternal/byteorder, internal/cpu, internal/goarch < internal/chacha8rand;\n\tinternal/goarch, math/bits < internal/strconv;\n\n\tinternal/cpu, internal/strconv < simd/archsimd;\n\n\t# RUNTIME is the core runtime group of packages, all of them very light-weight.\n\tinternal/abi,\n\tinternal/chacha8rand,\n\tinternal/coverage/rtcov,\n\tinternal/cpu,\n\tinternal/goarch,\n\tinternal/godebugs,\n\tinternal/goexperiment,\n\tinternal/goos,\n\tinternal/profilerecord,\n\tinternal/runtime/pprof/label,\n\tinternal/strconv,\n\tinternal/trace/tracev2,\n\tmath/bits,\n\tstructs,\n\tsimd/archsimd\n\t< internal/bytealg\n\t< internal/stringslite\n\t< internal/unsafeheader\n\t< internal/race\n\t< internal/msan\n\t< internal/asan\n\t< internal/runtime/sys\n\t< internal/runtime/syscall/linux\n\t< internal/runtime/syscall/windows\n\t< internal/runtime/atomic\n\t< internal/runtime/exithook\n\t< internal/runtime/gc\n\t< internal/runtime/math\n\t< internal/runtime/maps\n\t< internal/runtime/cgroup\n\t< internal/runtime/gc/scan\n\t< runtime\n\t< runtime/secret\n\t< sync/atomic\n\t< internal/sync\n\t< weak\n\t< internal/synctest\n\t< sync\n\t< internal/bisect\n\t< internal/godebug\n\t< internal/reflectlite\n\t< errors\n\t< internal/oserror;\n\n\tcmp, runtime, math/bits\n\t< iter\n\t< maps, slices;\n\n\tinternal/oserror, maps, slices\n\t< RUNTIME;\n\n\tRUNTIME\n\t< sort\n\t< container/heap\n\t< unique;\n\n\tRUNTIME\n\t< io;\n\n\tRUNTIME\n\t< arena;\n\n\tsyscall !< io;\n\treflect !< sort;\n\n\tRUNTIME, unicode/utf8\n\t< path;\n\n\tunicode !< path;\n\n\t# SYSCALL is RUNTIME plus the packages necessary for basic system calls.\n\tRUNTIME, unicode/utf8, unicode/utf16, internal/synctest\n\t< internal/syscall/windows/sysdll, syscall/js\n\t< syscall\n\t< internal/syscall/unix, internal/syscall/windows, internal/syscall/windows/registry\n\t< internal/syscall/execenv\n\t< SYSCALL;\n\n\t# TIME is SYSCALL plus the core packages about time, including context.\n\tSYSCALL\n\t< time/tzdata\n\t< time\n\t< context\n\t< TIME;\n\n\tTIME, io, path, slices\n\t< io/fs;\n\n\t# MATH is RUNTIME plus the basic math packages.\n\tRUNTIME\n\t< math\n\t< MATH;\n\n\tunicode !< math;\n\n\tMATH\n\t< math/cmplx;\n\n\tMATH\n\t< math/rand, math/rand/v2;\n\n\tMATH\n\t< runtime/metrics;\n\n\tMATH, unicode/utf8\n\t< strconv;\n\n\tunicode !< strconv;\n\n\t# STR is basic string and buffer manipulation.\n\tRUNTIME, io, unicode/utf8, unicode/utf16, unicode\n\t< bytes, strings\n\t< bufio;\n\n\tbufio, path, strconv\n\t< STR;\n\n\t# OS is basic OS access, including helpers (path/filepath, os/exec, etc).\n\t# OS includes string routines, but those must be layered above package os.\n\t# OS does not include reflection.\n\tio/fs\n\t< internal/testlog\n\t< internal/poll\n\t< internal/filepathlite\n\t< os\n\t< os/signal;\n\n\tio/fs\n\t< embed;\n\n\tunicode, fmt !< net, os, os/signal;\n\n\tos/signal, internal/filepathlite, STR\n\t< path/filepath\n\t< io/ioutil;\n\n\tpath/filepath, internal/godebug < os/exec;\n\n\tio/ioutil, os/exec, os/signal\n\t< OS;\n\n\treflect !< OS;\n\n\tOS\n\t< golang.org/x/sys/cpu;\n\n\t# FMT is OS (which includes string routines) plus reflect and fmt.\n\t# It does not include package log, which should be avoided in core packages.\n\tarena, strconv, unicode\n\t< reflect;\n\n\tos, reflect\n\t< internal/fmtsort\n\t< fmt;\n\n\tOS, fmt\n\t< FMT;\n\n\tlog !< FMT;\n\n\t# Misc packages needing only FMT.\n\tFMT\n\t< html,\n\t  internal/dag,\n\t  internal/goroot,\n\t  internal/types/errors,\n\t  mime/quotedprintable,\n\t  net/internal/socktest,\n\t  runtime/trace,\n\t  text/scanner,\n\t  text/tabwriter;\n\n\tio, reflect\n\t< internal/saferio;\n\n\t# encodings\n\t# core ones do not use fmt.\n\tio, strconv, slices\n\t< encoding, encoding/base32, encoding/base64;\n\n\tencoding, reflect\n\t< encoding/binary;\n\n\tFMT, encoding < flag;\n\n\tFMT, simd/archsimd < simd/internal/bridge;\n\n\tsimd/internal/bridge < simd;\n\n\tfmt !< encoding/base32, encoding/base64;\n\n\tSTR, errors\n\t< internal/mediatype;\n\n\tFMT, encoding, encoding/base32, encoding/base64, encoding/binary,\n\tinternal/mediatype, internal/saferio\n\t< encoding/ascii85, encoding/csv, encoding/gob, encoding/hex,\n\t  encoding/pem, encoding/xml, mime;\n\n\tSTR, errors\n\t< encoding/json/internal\n\t< encoding/json/internal/jsonflags\n\t< encoding/json/internal/jsonopts\n\t< encoding/json/internal/jsonwire\n\t< encoding/json/jsontext;\n\n\tFMT,\n\tencoding/hex,\n\tencoding/base32,\n\tencoding/base64,\n\tencoding/binary,\n\tencoding/json/jsontext,\n\tencoding/json/internal,\n\tencoding/json/internal/jsonflags,\n\tencoding/json/internal/jsonopts,\n\tencoding/json/internal/jsonwire\n\t< encoding/json/v2\n\t< encoding/json;\n\n\t# hashes\n\tio\n\t< hash\n\t< hash/adler32, hash/crc32, hash/crc64, hash/fnv, hash/maphash;\n\n\t# math/big\n\tFMT, math/rand\n\t< math/big;\n\n\t# compression\n\tFMT, encoding/binary, hash/adler32, hash/crc32, sort\n\t< compress/bzip2, compress/flate, compress/lzw, internal/zstd\n\t< archive/zip, compress/gzip, compress/zlib;\n\n\t# templates\n\tFMT\n\t< text/template/parse;\n\n\tinternal/bytealg, math/bits, slices, strconv, unique\n\t< net/netip;\n\n\tFMT, net/netip\n\t< net/url;\n\n\tnet/url, text/template/parse\n\t< text/template\n\t< internal/lazytemplate;\n\n\t# regexp\n\tFMT, sort\n\t< regexp/syntax\n\t< regexp\n\t< internal/lazyregexp;\n\n\tencoding/json, html, text/template, regexp\n\t< html/template;\n\n\t# suffix array\n\tencoding/binary, regexp\n\t< index/suffixarray;\n\n\t# executable parsing\n\tFMT, encoding/binary, compress/zlib, internal/saferio, internal/zstd, sort\n\t< runtime/debug\n\t< debug/dwarf\n\t< debug/elf, debug/gosym, debug/macho, debug/pe, debug/plan9obj, internal/xcoff\n\t< debug/buildinfo\n\t< DEBUG;\n\n\t# go parser and friends.\n\tFMT, sort\n\t< internal/gover\n\t< go/version\n\t< go/token\n\t< go/scanner\n\t< go/ast\n\t< go/internal/typeparams;\n\n\tFMT\n\t< go/build/constraint;\n\n\tFMT, sort\n\t< go/doc/comment;\n\n\tgo/internal/typeparams, go/build/constraint\n\t< go/parser;\n\n\tgo/doc/comment, go/parser, text/tabwriter\n\t< go/printer\n\t< go/format;\n\n\tmath/big, go/token\n\t< go/constant;\n\n\tFMT, internal/goexperiment\n\t< internal/buildcfg;\n\n\t# The vast majority of standard library packages should not be resorting to regexp.\n\t# go/types is a good chokepoint. It shouldn't use regexp, nor should anything\n\t# that is low-enough level to be used by go/types.\n\tregexp !< go/types;\n\n\tgo/doc/comment, go/parser, internal/lazyregexp, text/template\n\t< go/doc;\n\n\tgo/build/constraint, go/doc, go/parser, internal/buildcfg, internal/goroot, internal/goversion, internal/platform, internal/syslist\n\t< go/build;\n\n\t# images\n\tFMT, compress/lzw, compress/zlib\n\t< image/color\n\t< image, image/color/palette\n\t< image/internal/imageutil\n\t< image/draw\n\t< image/gif, image/jpeg, image/png;\n\n\t# cgo, delayed as long as possible.\n\t# If you add a dependency on CGO, you must add the package\n\t# to cgoPackages in cmd/dist/test.go as well.\n\tRUNTIME\n\t< C\n\t< runtime/cgo\n\t< CGO\n\t< runtime/msan, runtime/asan;\n\n\t# runtime/race\n\tNONE < runtime/race/internal/amd64v1;\n\tNONE < runtime/race/internal/amd64v3;\n\tCGO, runtime/race/internal/amd64v1, runtime/race/internal/amd64v3 < runtime/race;\n\n\t# Bulk of the standard library must not use cgo.\n\t# The prohibition stops at net and os/user.\n\tC !< fmt, go/types, CRYPTO-MATH, log/slog;\n\n\tCGO, OS\n\t< plugin;\n\n\tCGO, FMT\n\t< os/user\n\t< archive/tar;\n\n\tsync\n\t< internal/singleflight;\n\n\tos\n\t< golang.org/x/net/dns/dnsmessage,\n\t  golang.org/x/net/lif;\n\n\tos, net/netip\n\t< internal/routebsd;\n\n\t# net is unavoidable when doing any networking,\n\t# so large dependencies must be kept out.\n\t# This is a long-looking list but most of these\n\t# are small with few dependencies.\n\tCGO,\n\tgolang.org/x/net/dns/dnsmessage,\n\tgolang.org/x/net/lif,\n\tinternal/godebug,\n\tinternal/nettrace,\n\tinternal/poll,\n\tinternal/routebsd,\n\tinternal/singleflight,\n\tnet/netip,\n\tos,\n\tsort\n\t< net;\n\n\tfmt, unicode !< net;\n\tmath/rand !< net; # net uses runtime instead\n\n\t# NET is net plus net-helper packages.\n\tFMT, net\n\t< net/textproto;\n\n\tmime, net/textproto, net/url\n\t< NET;\n\n\t# logging - most packages should not import; http and up is allowed\n\tFMT, log/internal\n\t< log;\n\n\tlog, log/slog !< crypto/tls, database/sql, go/importer, testing;\n\n\tFMT, log, net\n\t< log/syslog;\n\n\tRUNTIME\n\t< log/slog/internal, log/slog/internal/buffer;\n\n\tFMT,\n\tencoding, encoding/json,\n\tlog, log/internal,\n\tlog/slog/internal, log/slog/internal/buffer,\n\tslices\n\t< log/slog\n\t< log/slog/internal/slogtest, log/slog/internal/benchmarks;\n\n\tNET, log\n\t< net/mail;\n\n\t# FIPS is the FIPS 140 module.\n\t# It must not depend on external crypto packages.\n\t# Package hash is ok as it's only the interface.\n\t# See also fips140deps.AllowedInternalPackages.\n\n\tio, math/rand/v2 < crypto/internal/randutil;\n\n\tNONE < crypto/internal/constanttime;\n\n\tSTR < crypto/internal/impl;\n\n\tOS < crypto/internal/sysrand\n\t< crypto/internal/entropy;\n\n\tinternal/byteorder < crypto/internal/fips140deps/byteorder;\n\tinternal/cpu, internal/goarch < crypto/internal/fips140deps/cpu;\n\tinternal/godebug < crypto/internal/fips140deps/godebug;\n\ttime, internal/syscall/windows < crypto/internal/fips140deps/time;\n\n\tcrypto/internal/fips140deps/time, errors, math/bits, sync/atomic, unsafe\n\t< crypto/internal/entropy/v1.0.0;\n\n\tSTR, hash,\n\tcrypto/internal/impl,\n\tcrypto/internal/entropy,\n\tcrypto/internal/randutil,\n\tcrypto/internal/constanttime,\n\tcrypto/internal/entropy/v1.0.0,\n\tcrypto/internal/fips140deps/byteorder,\n\tcrypto/internal/fips140deps/cpu,\n\tcrypto/internal/fips140deps/godebug\n\t< crypto/internal/fips140\n\t< crypto/internal/fips140/alias\n\t< crypto/internal/fips140/subtle\n\t< crypto/internal/fips140/sha256\n\t< crypto/internal/fips140/sha512\n\t< crypto/internal/fips140/sha3\n\t< crypto/internal/fips140/hmac\n\t< crypto/internal/fips140/check\n\t< crypto/internal/fips140/pbkdf2\n\t< crypto/internal/fips140/aes\n\t< crypto/internal/fips140/drbg\n\t< crypto/internal/fips140/aes/gcm\n\t< crypto/internal/fips140/hkdf\n\t< crypto/internal/fips140/mlkem\n\t< crypto/internal/fips140/mldsa\n\t< crypto/internal/fips140/ssh\n\t< crypto/internal/fips140/tls12\n\t< crypto/internal/fips140/tls13\n\t< crypto/internal/fips140/bigmod\n\t< crypto/internal/fips140/nistec/fiat\n\t< crypto/internal/fips140/nistec\n\t< crypto/internal/fips140/ecdh\n\t< crypto/internal/fips140/ecdsa\n\t< crypto/internal/fips140/edwards25519/field\n\t< crypto/internal/fips140/edwards25519\n\t< crypto/internal/fips140/ed25519\n\t< crypto/internal/fips140/rsa\n\t< crypto/fips140 < FIPS;\n\n\tcrypto !< FIPS;\n\n\t# CRYPTO is core crypto algorithms - no cgo, fmt, net.\n\t# Mostly wrappers around the FIPS module.\n\n\tNONE < crypto/internal/boring/sig, crypto/internal/boring/syso;\n\tsync/atomic < crypto/internal/boring/bcache;\n\n\tFIPS, internal/godebug, embed,\n\tcrypto/internal/boring/sig,\n\tcrypto/internal/boring/syso,\n\tcrypto/internal/boring/bcache\n\t< crypto/internal/fips140only\n\t< crypto\n\t< crypto/subtle\n\t< crypto/sha3\n\t< crypto/internal/fips140hash\n\t< crypto/cipher\n\t< crypto/internal/boring\n\t< crypto/boring\n\t< crypto/internal/rand\n\t< crypto/aes,\n\t  crypto/des,\n\t  crypto/rc4,\n\t  crypto/md5,\n\t  crypto/sha1,\n\t  crypto/sha256,\n\t  crypto/sha512,\n\t  crypto/hmac,\n\t  crypto/hkdf,\n\t  crypto/pbkdf2,\n\t  crypto/ecdh,\n\t  crypto/mlkem,\n\t  crypto/mldsa\n\t< CRYPTO;\n\n\tCRYPTO\n\t< golang.org/x/crypto/hkdf;\n\n\tCGO, fmt, net !< CRYPTO;\n\n\t# CRYPTO-MATH is crypto that exposes math/big APIs - no cgo, net; fmt now ok.\n\n\tCRYPTO, FMT, math/big, internal/saferio\n\t< crypto/internal/boring/bbig\n\t< crypto/internal/fips140cache\n\t< crypto/rand\n\t< crypto/ed25519 # depends on crypto/rand.Reader\n\t< encoding/asn1\n\t< golang.org/x/crypto/cryptobyte/asn1\n\t< golang.org/x/crypto/cryptobyte\n\t< crypto/dsa, crypto/elliptic, crypto/rsa\n\t< crypto/ecdsa\n\t< CRYPTO-MATH;\n\n\tCGO, net !< CRYPTO-MATH;\n\n\t# uuids\n\tcrypto/rand, errors, encoding/binary, encoding/hex\n\t< uuid;\n\n\t# databases\n\tFMT, uuid\n\t< database/sql/internal\n\t< database/sql/driver;\n\n\tdatabase/sql/driver, math/rand/v2 < database/sql;\n\n\t# TLS, Prince of Dependencies.\n\n\tcrypto/fips140, sync/atomic < crypto/tls/internal/fips140tls;\n\n\tcrypto/internal/boring/sig, crypto/tls/internal/fips140tls < crypto/tls/fipsonly;\n\n\tCRYPTO, golang.org/x/sys/cpu, encoding/binary, reflect\n\t< golang.org/x/crypto/internal/alias\n\t< golang.org/x/crypto/internal/subtle\n\t< golang.org/x/crypto/chacha20\n\t< golang.org/x/crypto/internal/poly1305\n\t< golang.org/x/crypto/chacha20poly1305;\n\n\tCRYPTO-MATH, golang.org/x/crypto/chacha20poly1305\n\t< crypto/hpke;\n\n\tCRYPTO-MATH, NET, container/list, encoding/hex, encoding/pem, crypto/hpke,\n\tgolang.org/x/crypto/chacha20poly1305, crypto/tls/internal/fips140tls\n\t< crypto/x509/internal/macos\n\t< crypto/x509/pkix\n\t< crypto/x509\n\t< crypto/tls;\n\n\t# crypto-aware packages\n\n\tFMT, hash/maphash\n\t< container/hash;\n\n\thash/maphash, container/heap, go/constant, go/parser, internal/buildcfg, internal/goversion, internal/types/errors\n\t< go/types;\n\n\tDEBUG, go/build, go/types, text/scanner, crypto/sha256\n\t< internal/pkgbits, internal/exportdata\n\t< go/internal/gcimporter, go/internal/gccgoimporter, go/internal/srcimporter\n\t< go/importer;\n\n\tNET, crypto/rand, mime/quotedprintable\n\t< mime/multipart;\n\n\tcrypto/tls\n\t< net/smtp;\n\n\t# HTTP, King of Dependencies.\n\n\tcontext\n\t< internal/gate;\n\n\tFMT, encoding/binary\n\t< golang.org/x/net/http2/hpack\n\t< net/http/internal, net/http/internal/ascii, net/http/internal/testcert;\n\n\tFMT, NET, container/list, encoding/binary, log\n\t< golang.org/x/text/transform\n\t< golang.org/x/text/unicode/norm\n\t< golang.org/x/text/unicode/bidi\n\t< golang.org/x/text/secure/bidirule\n\t< golang.org/x/net/idna\n\t< golang.org/x/net/http/httpguts, golang.org/x/net/http/httpproxy;\n\n\tNET, crypto/tls\n\t< net/http/httptrace;\n\n\tcompress/gzip,\n\tgolang.org/x/net/http/httpguts,\n\tgolang.org/x/net/http/httpproxy,\n\tgolang.org/x/net/http2/hpack,\n\tnet/http/internal,\n\tnet/http/internal/ascii,\n\tnet/http/internal/testcert,\n\tnet/http/httptrace,\n\tmime/multipart,\n\tlog\n\t< net/http/internal/httpcommon, net/http/internal/httpsfv\n\t< net/http/internal/http2\n\t< net/http;\n\n\tnet/http, golang.org/x/crypto/hkdf, log/slog\n\t< golang.org/x/net/internal/quic/quicwire\n\t< golang.org/x/net/quic, golang.org/x/net/internal/httpcommon\n\t< golang.org/x/net/internal/http3\n\t< golang.org/x/net/http3;\n\n\t# HTTP-aware packages\n\n\tencoding/json, net/http\n\t< expvar;\n\n\tnet/http, net/http/internal/ascii\n\t< net/http/cookiejar, net/http/httputil;\n\n\tnet/http, regexp\n\t< net/http/cgi\n\t< net/http/fcgi;\n\n\t# Profiling\n\tinternal/runtime/pprof/label, runtime, context < internal/runtime/pprof;\n\tFMT, compress/gzip, encoding/binary, sort, text/tabwriter, internal/runtime/pprof, internal/runtime/pprof/label\n\t< runtime/pprof;\n\n\tOS, compress/gzip, internal/lazyregexp\n\t< internal/profile;\n\n\thtml, internal/profile, net/http, runtime/pprof, runtime/trace\n\t< net/http/pprof;\n\n\t# RPC\n\tencoding/gob, encoding/json, go/token, html/template, net/http\n\t< net/rpc\n\t< net/rpc/jsonrpc;\n\n\t# System Information\n\tbufio, bytes, internal/cpu, io, os, strings, sync\n\t< internal/sysinfo;\n\n\t# Test-only\n\tlog\n\t< testing/iotest\n\t< testing/fstest;\n\n\tFMT, flag, math/rand\n\t< testing/quick;\n\n\tFMT, DEBUG, flag, runtime/trace, internal/sysinfo, math/rand\n\t< testing;\n\n\ttesting, math\n\t< simd/archsimd/internal/test_helpers;\n\n\tlog/slog, testing\n\t< testing/slogtest;\n\n\ttesting, crypto/rand\n\t< testing/cryptotest;\n\n\tNET, internal/gate\n\t< internal/nettest;\n\n\tnet/http, flag, internal/nettest, testing\n\t< net/http/httptest;\n\n\tFMT, crypto/sha256, encoding/binary, encoding/json,\n\tgo/ast, go/parser, go/token,\n\tinternal/godebug, math/rand, encoding/hex\n\t< internal/fuzz;\n\n\tOS, flag, testing, internal/cfg, internal/platform, internal/goroot\n\t< internal/testenv;\n\n\tOS, encoding/base64\n\t< internal/obscuretestdata;\n\n\tCGO, OS, fmt\n\t< internal/testpty;\n\n\tNET, testing, math/rand\n\t< golang.org/x/net/nettest;\n\n\tsyscall\n\t< os/exec/internal/fdtest;\n\n\tFMT, sort\n\t< internal/diff;\n\n\tFMT\n\t< internal/txtar;\n\n\tinternal/synctest, testing\n\t< testing/synctest;\n\n\ttesting\n\t< internal/testhash;\n\n\tCRYPTO-MATH\n\t< crypto/mlkem/mlkemtest;\n\n\tCRYPTO-MATH, testing, internal/testenv, internal/testhash, encoding/json, regexp\n\t< crypto/internal/cryptotest;\n\n\tcrypto/internal/cryptotest, encoding/hex\n\t< crypto/internal/cryptotest/wycheproof;\n\n\tFMT, encoding/json, time, regexp\n\t< crypto/internal/cryptotest/x509limbo;\n\n\tCGO, FMT\n\t< crypto/internal/sysrand/internal/seccomp;\n\n\tFIPS\n\t< crypto/internal/fips140/check/checktest;\n\n\t# v2 execution trace parser.\n\tFMT, io, internal/trace/tracev2\n\t< internal/trace/version;\n\n\tFMT, encoding/binary, internal/trace/version\n\t< internal/trace/raw;\n\n\tFMT, internal/trace/version, io, sort, encoding/binary\n\t< internal/trace/internal/tracev1;\n\n\tFMT, encoding/binary, internal/trace/version, internal/trace/internal/tracev1, container/heap, math/rand, regexp\n\t< internal/trace;\n\n\t# cmd/trace dependencies.\n\tFMT,\n\tembed,\n\tencoding/json,\n\thtml/template,\n\tinternal/profile,\n\tinternal/trace,\n\tinternal/trace/traceviewer/format,\n\tnet/http\n\t< internal/trace/traceviewer;\n\n\t# Coverage.\n\tFMT, hash/fnv, encoding/binary, regexp, sort, text/tabwriter,\n\tinternal/coverage, internal/coverage/uleb128\n\t< internal/coverage/cmerge,\n\t  internal/coverage/pods,\n\t  internal/coverage/slicereader,\n\t  internal/coverage/slicewriter;\n\n\tinternal/coverage/slicereader, internal/coverage/slicewriter\n\t< internal/coverage/stringtab\n\t< internal/coverage/decodecounter, internal/coverage/decodemeta,\n\t  internal/coverage/encodecounter, internal/coverage/encodemeta;\n\n\tinternal/coverage/cmerge\n\t< internal/coverage/cformat;\n\n\tinternal/coverage, crypto/sha256, FMT\n\t< cmd/internal/cov/covcmd;\n\n\tencoding/json,\n\truntime/debug,\n\tinternal/coverage/calloc,\n\tinternal/coverage/cformat,\n\tinternal/coverage/decodecounter, internal/coverage/decodemeta,\n\tinternal/coverage/encodecounter, internal/coverage/encodemeta,\n\tinternal/coverage/pods\n\t< internal/coverage/cfile\n\t< runtime/coverage;\n\n\tinternal/coverage/cfile, internal/fuzz, internal/testlog, runtime/pprof, regexp\n\t< testing/internal/testdeps;\n\n\t# Test-only packages can have anything they want\n\n\tFMT, compress/gzip, embed, encoding/binary\n\t< encoding/json/internal/jsontest;\n\n\tCGO, internal/syscall/unix\n\t< net/internal/cgotest;\n\n\tFMT, testing\n\t< internal/cgrouptest;\n\n\tregexp, internal/testenv, internal/trace, internal/trace/raw, internal/txtar, testing\n\t< internal/trace/testtrace;\n\n\tC, CGO\n\t< internal/runtime/cgobench;\n\n\t# Generate-only packages can have anything they want.\n\n\tcontainer/heap,\n\tencoding/binary,\n\tfmt,\n\thash/maphash,\n\tio,\n\tlog,\n\tmath/bits,\n\tos,\n\treflect,\n\tstrings,\n\tsync\n\t< internal/runtime/gc/internal/gen;\n\n\tregexp, internal/txtar, internal/trace, internal/trace/raw\n\t< internal/trace/internal/testgen;\n\n\tFMT\n\t< math/big/internal/asmgen;\n"

// list_std_pkgs returns the same list of packages as "go list std".
function list_std_pkgs(goroot: string) -> ([string], Error) {
    let mutable pkgs: [string] = nil
    let src = filepath::join(goroot, "src") + (filepath::SEPARATOR as string)
    let walk_fn = function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if err != nil or not d.is_dir() or path == src {
            return nil
        }
        let base = filepath::base(path)
        if strings::has_prefix(base, ".") or strings::has_prefix(base, "_") or base == "testdata" {
            return filepath::skip_dir
        }
        let name = filepath::to_slash(path[src.length()..])
        if name == "builtin" or name == "cmd" {
            return filepath::skip_dir
        }
        pkgs = pkgs.appending(strings::trim_prefix(name, "vendor/"))
        return nil
    }
    {
        let err = filepath::walk_dir(src, walk_fn)
        if err != nil {
            return (nil, err)
        }
    }
    return (pkgs, nil)
}

export function test_dependencies(mutable t: &testing::T) {
    testenv::must_have_source(t)
    let ctxt = default
    let (all, err) = list_std_pkgs(ctxt.goroot)
    if err != nil {
        t.fatal(err)
    }
    slices::sort(all)
    let mutable saw_import = ({string: {string: boolean}})::new()
    let mutable policy = deps_policy(t)
    for pkg in all {
        let (imports, err) = find_imports(pkg)
        if err != nil {
            t.error(err)
            continue
        }
        if saw_import[pkg] == nil {
            saw_import[pkg] = ({string: boolean})::new()
        }
        let mutable bad: [string] = nil
        for imp in imports {
            saw_import[pkg][imp] = true
            if not policy.has_edge(pkg, imp) {
                bad = bad.appending(imp)
            }
        }
        if bad != nil {
            t.errorf("unexpected dependency: %s imports %v", pkg, bad)
        }
    }
}

let build_ignore = "\n//go:build ignore" as [byte]

function find_imports(pkg: string) -> ([string], Error) {
    let mutable vpkg = pkg
    if strings::has_prefix(pkg, "golang.org") {
        vpkg = "vendor/" + pkg
    }
    let dir = filepath::join(default.goroot, "src", vpkg)
    let (files, err) = os::read_dir(dir)
    if err != nil {
        return (nil, err)
    }
    let mutable imports: [string] = nil
    let mutable have_import = ({string: boolean})::new()
    if pkg == "crypto/internal/boring" {
        have_import["C"] = true
    }
    let fset = token::new_file_set()
    for file in files {
        let name = file.name()
        if name == "slice_go14.go" or name == "slice_go18.go" {
            continue
        }
        if not (strings::has_suffix(name, ".go") or strings::has_suffix(name, ".x")) or strings::has_suffix(name, "_test.go") or strings::has_suffix(name, "_test.x") {
            continue
        }
        let mutable info = FileInfo { name: filepath::join(dir, name), fset: fset }
        let (mutable f, mutable err) = os::open(info.name)
        if err != nil {
            return (nil, err)
        }
        err = read_go_info(f, &info)
        f.close()
        if err != nil {
            return (nil, fmt::errorf("reading %v: %v", name, err))
        }
        if info.parsed.name.name == "main" {
            continue
        }
        if bytes::contains(info.header, build_ignore) or bytes::contains(info.header, "//x:build ignore" as [byte]) {
            continue
        }
        for imp in info.imports {
            let path = imp.path
            if path == "unsafe" and bytes::contains(info.header, "import _ \"unsafe\"" as [byte]) {
                continue
            }
            if not have_import[path] {
                have_import[path] = true
                imports = imports.appending(path)
            }
        }
    }
    slices::sort(imports)
    return (imports, nil)
}

// deps_policy returns a map m such that m[p][d] == true when p can import d.
function deps_policy(mutable t: &testing::T) -> &dag::Graph {
    let (g, err) = dag::parse(deps_rules)
    if err != nil {
        t.fatal(err)
    }
    return g
}

// test_stdlib_lowercase tests that all standard library package names are
// lowercase. See Issue 40065.
export function test_stdlib_lowercase(mutable t: &testing::T) {
    testenv::must_have_source(t)
    let ctxt = default
    let (all, err) = list_std_pkgs(ctxt.goroot)
    if err != nil {
        t.fatal(err)
    }
    for pkgname in all {
        if strings::to_lower(pkgname) != pkgname {
            t.errorf("package %q should not use upper-case path", pkgname)
        }
    }
}

// test_find_imports tests that findImports works.  See #43249.
export function test_find_imports(mutable t: &testing::T) {
    let (imports, err) = find_imports("go/build")
    if err != nil {
        t.fatal(err)
    }
    t.logf("go/build imports %q", imports)
    let want = ["bytes", "os", "path/filepath", "strings"]
    label 'want_loop:
    for w in want {
        for imp in imports {
            if imp == w {
                continue 'want_loop
            }
        }
        t.errorf("expected to find %q in import list", w)
    }
}
