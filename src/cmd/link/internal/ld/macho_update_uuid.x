// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/macho_update_uuid.go
module ld

import cmd.internal.macho as imacho
import debug.macho
import io
import os

// uuid_from_hash converts a hash to a UUID
// suitable for use in the Macho LC_UUID load command.
function uuid_from_hash(hashed: [byte; 32]) -> [byte] {
    let mutable rv = ([byte])::with_length(16)
    rv.copy_from(hashed[..<16])
    rv[6] = (rv[6] & ~(0xF0 as byte)) | 0x30
    rv[8] = (rv[8] & ~(0xC0 as byte)) | 0x80
    return rv
}

// macho_rewrite_uuid copies over the contents of the Macho executable
// exef into the output file outexe, and in the process updates the
// LC_UUID command to a new value recomputed from the Go build id.
function macho_rewrite_uuid(ctxt: &Link, exef: &os::File, exem: &macho::File, outexe: string) -> Error {
    let (mutable outf, err) = os::open_file(outexe, os::O_RDWR | os::O_CREATE | os::O_TRUNC, 0o755)
    if err != nil {
        return err
    }
    defer outf.close()
    {
        let (_, err) = io::copy(outf, exef)
        if err != nil {
            return err
        }
    }
    let cmd_offset = imacho::file_header_size(exem)
    {
        let (_, err) = outf.seek(cmd_offset, 0)
        if err != nil {
            return err
        }
    }
    let mutable reader = imacho::new_load_cmd_updater(outf, exem.byte_order, cmd_offset)
    {
        let mutable i = 0 as uint32
        while i < exem.file_header.ncmd {
            let (cmd, err) = reader.load_cmd_reader.next()
            if err != nil {
                return err
            }
            if cmd.cmd == imacho::LC_UUID {
                let mutable u = UuidCmd {}
                {
                    let err = reader.load_cmd_reader.read_at(0, &u)
                    if err != nil {
                        return err
                    }
                }
                u.uuid[..].clear()
                u.uuid[..].copy_from(buildinfo)
                {
                    let err = reader.write_at(0, &u)
                    if err != nil {
                        return err
                    }
                }
                break
            }
            i += 1
        }
    }
    return nil
}
