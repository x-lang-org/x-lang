// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/batch.go
module trace

import fmt
import internal.trace.tracev2
import unsafe as _

// Timestamp is an unprocessed timestamp.
type Timestamp = uint64

struct Batch {
    time: Timestamp,
    gen: uint64,
    data: [byte],
}

//go:linkname read_batch runtime/trace.readBatch
// read_batch copies b and parses the trace batch header inside.
// Returns the batch, bytes read, and an error.
function read_batch(mutable b: [byte]) -> (Batch, uint64, Error) {
    if b.length() == 0 {
        return (Batch {}, 0, fmt::errorf("batch is empty"))
    }
    let mutable data = ([byte])::with_length(b.length())
    data.copy_from(b)
    {
        let typ = b[0] as tracev2::EventType
        if typ == tracev2::EV_END_OF_GENERATION {
            if b.length() != 1 {
                return (Batch {}, 1, fmt::errorf("unexpected end of generation in batch of size >1"))
            }
            return (Batch { data: data }, 1, nil)
        }
    }
    {
        let typ = b[0] as tracev2::EventType
        if typ != tracev2::EV_EVENT_BATCH and typ != tracev2::EV_EXPERIMENTAL_BATCH {
            return (Batch {}, 1, fmt::errorf("expected batch event, got event %d", typ))
        }
    }
    let mutable total = 1
    b = b[1..]
    let (gen, mutable n, mutable err) = read_uvarint(b)
    if err != nil {
        return (Batch {}, (total + n) as uint64, fmt::errorf("error reading batch gen: %w", err))
    }
    total += n
    b = b[n..]
    (_, n, err) = read_uvarint(b)
    if err != nil {
        return (Batch {}, (total + n) as uint64, fmt::errorf("error reading batch M ID: %w", err))
    }
    total += n
    b = b[n..]
    let mutable ts: uint64 = 0
    (ts, n, err) = read_uvarint(b)
    if err != nil {
        return (Batch {}, (total + n) as uint64, fmt::errorf("error reading batch timestamp: %w", err))
    }
    total += n
    b = b[n..]
    let mutable size: uint64 = 0
    (size, n, err) = read_uvarint(b)
    if err != nil {
        return (Batch {}, (total + n) as uint64, fmt::errorf("error reading batch size: %w", err))
    }
    if size > tracev2::MAX_BATCH_SIZE {
        return (Batch {}, (total + n) as uint64, fmt::errorf("invalid batch size %d, maximum is %d", size, tracev2::MAX_BATCH_SIZE))
    }
    total += n
    total += size as integer
    if total != data.length() {
        return (Batch {}, total as uint64, fmt::errorf("expected complete batch"))
    }
    data = data[..<total]
    return (Batch { gen: gen, time: ts as Timestamp, data: data }, total as uint64, nil)
}
