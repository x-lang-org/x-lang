# Proof Ledger: StdlibHTTP2

**File:** `formal/XDesign/StdlibHTTP2.lean`
**Namespace:** `XDesign.Stdlib.HTTP2`
**Toolchain:** Lean 4.37.1, core/Init only (no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibHTTP2.lean
```
**Build result:** exit 0. Only linter/deprecation warnings (unused variables/simp
arguments, deprecated `if_neg`/`if_false`), no errors.

## Theorem count

471 `theorem` declarations, all machine-checked, with no `sorry`, `admit`,
`native_decide`, or custom `axiom`. The later sections add 203 theorems to the
original 268: 77 for HPACK Huffman classes / HTTP/2 wire headers and control
payloads / padded slicing / the HPACK literal header-block codec, 48 for the
HTTP/1.1 chunked prefix scanner and pipelining, 50 for multiplex lifecycle
drain/shutdown routing, and 28 for flag bits, PING acknowledgement, and
HEADERS/CONTINUATION fragment reassembly. A full temporary `#print axioms`
sweep over all 471 theorems (deleted after the check) reported:

| Axiom set | Count |
| --- | ---: |
| none | 72 |
| `[propext]` | 152 |
| `[propext, Classical.choice]` | 39 |
| `[propext, Quot.sound]` | 25 |
| `[propext, Classical.choice, Quot.sound]` | 183 |

No `sorryAx` and no user-declared or unexpected axioms.

## Coverage

### 1. HPACK prefix integer (`nethttp_hpack_append_int` / `_decode_int`)

* `prefixMax`, `encodeCont`, `decodeCont`, `encodeInt`, `decodeIntPrefix`.
* `decodeCont_encodeCont`: continuation-byte decoder inverts the 7-bit
  little-endian continuation encoder for every `Nat`.
* `encodeCont_lt_256`, `encodeInt_bytes_lt_256`: every emitted byte is `< 256`
  whenever the first byte stays below 256.
* `add_mod_of_dvd_pow`, `prefixMax_lt_pow`,
  `decodeIntPrefix_encodeInt`: prefix decoder inverts `encodeInt` for arbitrary
  `value` when the representation flag bits are a multiple of `2^bits`
  (`first % 2^bits = 0`), matching the disjoint-bit use of `first_bits | value`
  in the X source.
* `encodeInt_of_lt`, `encodeInt_of_ge`: definitional split used by the proofs.

### 2. HPACK string / Huffman and embedded RFC 7541 Appendix B table

* `sumLens`, `huffmanByteLen`, `chooseHuffman`, `encodedStringLen`.
* `encodedStringLen_le`: the encoder never produces a longer string than the
  raw encoding (Huffman is used only when strictly shorter).
* `huffmanByteLen_ge_bits`: `(bits + 7) / 8` octets hold all `bits` bits.
* `padBits`, `padBits_tail_ones`: the final partial byte is padded with `1`
  bits, matching the decoder's all-ones padding check.
* `padBits_full_ones`: an all-ones accumulator pads to `255`.
* `padBits_lt_256`: a padding step from `acc < 2^nbits` (`nbits <= 7`) stays
  in one byte.
* Embedded full 256-entry `huffLengths` and `huffCodes` tables (matching
  `NETHTTP_H2_HUFF_LENS` / `NETHTTP_H2_HUFF_CODES`; the X source omits the EOS
  slot), with `huffLength` / `huffCode` lookup helpers.
* `huffLengths_length`, `huffCodes_length`: both tables have 256 entries.
* `getD_eq_getElem_of_lt`: in-range `getD` lookup equals list indexing.
* `huffLength_bounds`, `huffCode_fits`, `huffCodes_nodup`,
  `huffLengths_kraft_sum`: kernel-checked properties of the actual table
  (lengths 5..30, every code fits its length, codes are distinct, Kraft sum is
  `2^30 - 1` with the EOS slot omitted).
* `huff_known_vector_bits`, `huff_known_vector_byte_lengths`: actual-table bit
  totals and octet lengths for the RFC 7541 Appendix C vectors
  `www.example.com`, `no-cache`, `custom-key`, `custom-value`.
* `pushBits`, `pushBits_bound`, `pushSymbol`, `pushSymbol_bound`: appending an
  actual table code keeps the encoder bit accumulator below `2^(nbits+len)`.

### 3. HPACK dynamic table (`nethttp_hpack_add_dynamic` / `_evict`,
encoder insertion)

* `Entry.size`, `entriesSize`, `dropLast`, `evictFuel`, `evict`, `addEntry`.
* `dropLast_length_lt`, `entriesSize_dropLast_le`: removing the oldest entry
  strictly shortens the list and never increases its byte size.
* `evictFuel_size_le`, `evict_size_le`: after eviction the dynamic table size
  is at most `maxSize` (for any `maxSize >= 0`).
* `evict_of_le`: eviction is the identity when the table already fits.
* `addEntry_size_le`: insertion followed by FIFO eviction keeps the size bound.
* `addEntry_head_of_fits`, `evictFuel_head`: an entry that fits is inserted at
  the newest end (index 62) and is not dropped by eviction.
* `evict_mem_old` (with `mem_of_mem_dropLast`, `evictFuel_mem`): eviction only
  removes entries; every remaining entry was already present.
* `applyTableSizeUpdate_rejects` / `_fits`: dynamic-table size updates above
  the allowed maximum are rejected, and accepted updates leave the table
  fitting the new maximum.
* `DecoderBlock`, `stepField`, `stepSizeUpdate`:
  `stepSizeUpdate_after_field`, `stepSizeUpdate_after_stepField`,
  `stepSizeUpdate_over_limit`, `stepSizeUpdate_fits` model the decoder's
  enforcement that size updates occur only at the beginning of a header block
  and within the allowed limit.
* `staticTableSize`, `dynamicHeaderIndex`, `dynamicHeaderIndex_zero`,
  `dynamicHeaderIndex_gt_static`: the static table has 61 entries and the
  newest dynamic entry is index 62.

### 4. HPACK encoder size growth (`nethttp_hpack_encoder_*`)

* `EncoderState.wellFormed`, `newEncoderWithLimit`,
  `newEncoderWithLimit_max`, `_allowed`, `_wellFormed`,
  `_pending_of_ne`, `_pending_4096`, `_large`: encoder creation uses the peer
  ceiling (not hard-capped at 4096) and announces a non-default table size.
* `setMaxSize`, `setMaxSize_rejects`, `setMaxSize_accepts_fields`,
  `_accepts_fits`, `_accepts_mem_old`: updates above the allowed maximum are
  rejected; accepted updates evict to fit and only remove existing entries.
* `syncLimit`, `syncLimit_wellFormed`, `syncLimit_shrinks`,
  `syncLimit_shrink_mem_old`, `syncLimit_grows`,
  `syncLimit_grows_from_4096`, `syncLimit_not_capped_at_4096`,
  `syncLimit_idempotent`: shrinking evicts and records a pending size update;
  growing from the previous allowance expands up to the peer setting, proving
  concretely that a 4096-byte encoder grows to 16384 when allowed; repeated
  synchronization is idempotent.
* `takePending_emits`, `takePending_no_emit`, `takePending_idempotent`: a
  pending size update is emitted once before the next header block and cleared.
* `addEntry_oversized_clears`, `addEntry_large_fits_grown_table`: oversized
  entries clear the table; an entry larger than 4096 fits after growth to
  16384.

### 5. HTTP/2 flow-control windows (`nethttp_h2_client_send_body`,
`nethttp_h2_server_send_body`)

* `FlowState`, `sendChunk` (checks both connection and stream windows).
* `sendChunk_spec`, `sendChunk_le`: a successful send consumes exactly `n`
  bytes from both windows and never increases either window.
* `sendChunk_none_exceeds`, `sendChunk_blocked_conn`,
  `sendChunk_blocked_stream`: a zero or insufficient window blocks a positive
  chunk.
* `sendChunk_succeeds`: a chunk within both windows is accepted.
* `addConn`, `addStream`, `sendChunk_then_replenish`: WINDOW_UPDATE increments
  equal to the sent bytes restore the original windows.
* `updateConn`, `updateStream`, `updateConn_rejects_zero`,
  `updateStream_rejects_zero`, `updateConn_increases`,
  `updateStream_increases`: zero increments are rejected; accepted increments
  strictly increase only their own window.
* `applySettingsWindow`, `applySettingsWindow_stream`,
  `applySettingsWindow_ge`, `applySettingsWindow_equation`,
  `applySettingsWindow_conn`: SETTINGS_INITIAL_WINDOW_SIZE deltas (when
  `old <= new`) only increase the stream send window and preserve the window
  accounting equation.
* `sendChunk_after_stream_update`, `replenished_send_progress`,
  `send_then_settings_window`: replenished windows allow progress again and
  send-then-SETTINGS accounting is consistent.
* `syncInitialWindow`, `syncInitialWindow_idempotent`,
  `syncInitialWindow_increase`, `syncInitialWindow_increases`: per-stream
  window synchronization applies the initial-window delta once and is
  idempotent for repeated passes.
* `syncStreamList`, `syncStreamList_length`, `syncStreamList_all_updated`,
  `syncStreamList_idempotent`: synchronizing a queued stream list preserves its
  length, updates every stream marker, and is idempotent.

### 6. HTTP/2 connection pooling and eviction

* `ConnKey` (scheme, host, port, TLS flag, protocol) and `PoolSession`.
* `PoolSession.reusable`, `reusable_iff`: only open, non-GOAWAY, idle
  sessions with zero active streams are reusable.
* `not_reusable_of_closed`, `not_reusable_of_goawayReceived`,
  `not_reusable_of_goawaySent`, `not_reusable_of_activeStreams`.
* `takeSession`: first matching reusable session, preserving order of the
  remaining entries.
* `takeSession_some_props`, `_some_key`, `_some_reusable`,
  `_never_closed`, `_never_goawayReceived`, `_never_goawaySent`, `_idle`,
  `_protocol_isolated`, `_preserves_mem`: a taken session has the exact key
  (including protocol/TLS isolation), is open/non-GOAWAY/idle, and remaining
  entries come from the original pool.
* `takeSession_some_of_reusable`, `takeSession_none_no_reusable`: taking
  succeeds for any matching reusable entry and fails only when none exists.
* `evictUnusable`, `evictUnusable_mem_old`, `evictUnusable_reusable`,
  `evictUnusable_closed_false`, `evictUnusable_goaway_false`,
  `evictUnusable_idle`: cleanup drops only closed/GOAWAY/active sessions and
  keeps only reusable entries.

### 7. GOAWAY last-stream handling

* `applyGoAwayLast`, `applyGoAwayLast_none`, `applyGoAwayLast_some_le_last`,
  `applyGoAwayLast_le_prev`, `applyGoAwayLast_le_payload`: subsequent GOAWAY
  frames can only lower the remembered last-stream-id.
* `streamAccepted` (with no GOAWAY all streams accepted; with `some l` accepts
  `streamId <= l`), `streamAccepted_none`, `streamAccepted_some_eq`,
  `streamAccepted_some_true_iff`, `streamAccepted_of_le`,
  `streamAccepted_false_of_gt`.
* `streamAccepted_mono`, `streamAccepted_antitone`: raising the last-stream-id
  can only admit more streams; lowering it can only reject more.
* `goaway_session_not_reusable`: a session that received GOAWAY is evicted
  even when an in-flight accepted stream completes.

### 8. SETTINGS_MAX_CONCURRENT_STREAMS enforcement

* `canOpenStream`, `canOpenStream_true_iff`, `openStream`, `closeStream`.
* `openStream_none_of_ge`, `openStream_some_of_lt`,
  `openStream_some_props`, `openStream_increases`, `openStream_le_max`: a
  stream opens only when `active < max`, increments the active count, and
  never exceeds the advertised limit.
* `openStream_zero_max`, `openStream_at_limit`, `closeStream_le`,
  `closeStream_after_open`: zero limit rejects, reaching the limit rejects,
  and closing a completed stream restores capacity.

### 9. Frame stashing and server ready-stream dispatch queue

* `StreamFrame`, `isTargetFrame`, `isTargetFrame_true_iff`: connection-level
  (stream 0) and target-stream frames are handled; all other streams are
  deferred.
* `partitionFrames`, `partitionFrames_fst_target`, `partitionFrames_snd_other`,
  `partitionFrames_length`, `partitionFrames_mem`: partitioning never drops or
  duplicates a frame, preserves total count and membership, routes only
  stream-0/target frames to the immediate side, and routes every other stream
  frame to the deferred side.
* `QueuedStream`, `popFirstReady`: sequential server queue removes the first
  ready stream for handler dispatch.
* `popFirstReady_some_props`, `_some_ready`, `_some_mem`, `_some_rest_mem`,
  `_some_removes_one`, `_some_of_ready`, `_none_not_ready`: a dispatched stream
  is ready and present; every remaining queued stream is preserved; exactly one
  stream is removed; a ready stream can always be popped; an empty result means
  no queued stream is ready.
* `splitReady`, `splitReady_fst_ready`, `splitReady_snd_not_ready`,
  `splitReady_length`, `splitReady_mem`: batch extraction of all currently ready
  streams for concurrent server worker dispatch; every extracted stream is
  ready, every remaining stream is not ready, total count is preserved, and
  membership is partitioned.

### 10. Multiplexed stream tables and frame routing (sections 12-13)

* `MuxStream` models per-stream lifecycle (`active`, `done`, `sawByte`,
  `respEnded`, `errorCode`), `sendWindow`, `initialWindowUsed`, and accumulated
  response body length.
* `findStream`, `updateMuxStream`; `updateMuxStream_length`, `_map_id`,
  `_find_target`, `_find_other`, `_idem`: lookup/update over the stream table
  preserves table length and stream ids, updates only the matching stream,
  leaves other lookups unchanged, and supports idempotent overwrite composition.
* `applyFrame` models DATA accumulation, response HEADERS, RST_STREAM, and
  END_STREAM routing. `applyFrame_preserves_id`, `_inactive_noop`,
  `_data_active`, `_reset_active`, `_reset_inactive`, `_data_after_reset`: ids
  are stable; inactive streams ignore later frames; DATA accumulates bytes and
  sets `sawByte`; RST_STREAM deactivates, completes, and records the error code;
  DATA after reset is a no-op.
* `routeFrame` dispatches connection-level (stream 0) frames without touching
  the stream table, and stream frames to exactly one entry.
  `routeFrame_control`, `_length`, `_map_id`, `_find_target`, `_find_other`,
  `_data_after_reset`: control frames are no-ops on the table, table shape and
  ids are preserved, target/other lookup updates are isolated, and a reset
  stream stays reset under subsequent DATA.
* `syncMuxStream`, `syncMuxStreams`, `syncInitialWindow_used_eq`,
  `syncMuxStream_preserves_id`, `_sendWindow_ge`, `_idempotent`,
  `syncMuxStreams_length`, `_all_updated`, `_map_id`, `_idempotent`: per-stream
  SETTINGS initial-window synchronization preserves ids and length, only
  increases windows for `old <= new`, updates every `initialWindowUsed` marker,
  and is idempotent over the whole stream table.

### 11. Concurrent admission and shared-connection / per-stream flow accounting

* `openN`, `openN_some_eq`, `openN_complete_of_le`, `openN_none_of_exceeds`,
  `closeN`, `closeN_eq_of_le`, `openN_then_closeN`: opening `n` streams under a
  `MAX_CONCURRENT_STREAMS` limit either yields exactly `active + n` (bounded by
  `max`), succeeds whenever `active + n <= max`, fails when the limit would be
  exceeded, and closing `n` successfully opened streams restores the original
  active count.
* `StreamAdmission`, `admitOne`: `admitOne_some_props`, `_none_at_limit`,
  `admitTwo_some_props`: admission increments active by one without exceeding
  the max, preserves the max, assigns the current next stream id, advances the
  next id by two, rejects at the limit, and two sequential admissions emit
  distinct ids with active increased by two.
* `sendChunkMux`: `sendChunkMux_some_eq`, `_some_props`, `_find_other`,
  `_none_of_conn_lt`, `_none_of_stream_lt`, `_after_reset`: a successful send
  requires an active stream and consumes `n` from both the shared connection
  window and that stream's own window; other stream lookups are unchanged;
  insufficient connection or stream windows block; reset/inactive streams
  cannot send.
* `sendChunkMux_sequence`: two different streams sending chunks sequentially
  produce an exact shared connection-window deduction `c2 + n1 + n2 = conn`
  with `n1 + n2 <= conn`, preserve stream table length, debit only stream `a` by
  `n1`, and debit only stream `b` by `n2` (per-stream isolation).
* `chunkTotal`, `sendChunksMux`, `sendChunksMux_some_conn`: any number of
  per-stream chunks succeeds only while the aggregate `chunkTotal` fits in the
  initial shared connection window; the remaining window equals initial minus
  the aggregate sent amount.

### 12. GOAWAY/RST stream failure, shutdown streams, and lifecycle (sections 14, 16)

* `failAboveOne`, `failStreamsAbove`: `failAboveOne_accepted`, `_above`,
  `_preserves_id`, `_idempotent`, `failStreamsAbove_length`, `_map_id`,
  `_accepted_mem`, `_above_closed`, `_idempotent`: GOAWAY last-stream handling
  leaves streams `<= last` unchanged, marks every stream `> last` inactive,
  done, and failed with the GOAWAY error code, preserves length and stream ids,
  and is idempotent.
* `closeOneStream`, `closeAllStreams`: `closeOneStream_preserves_id`,
  `_idempotent`, `closeAllStreams_length`, `_map_id`, `_all_closed`,
  `_idempotent`: connection shutdown marks every stream inactive/done with an
  error, preserves ids/length, and is idempotent.
* `MuxLifecycle`, `shutdownMux`: `shutdownMux_idempotent`,
  `shutdownMux_final_of_not_done`, `shutdownMux_done_unchanged`: the guarded
  shutdown transition is idempotent, reports joined reader, zero unjoined
  workers, zero active streams, and zero live sync handles after shutdown, and
  leaves an already-shutdown state unchanged.

### 13. Lease-based pool reuse and deferred shutdown (section 15)

* `PoolEntry` (`entryId`, `leases`, `closeRequested`, `closed`),
  `entryReusable`: `entryReusable_true_iff`, `not_reusable_of_closed_entry`,
  `not_reusable_of_closeRequested_entry`, `not_reusable_of_leased_entry`: a
  pooled session is reusable only when open, not close-requested, and has zero
  leases.
* `findEntry`, `updateEntry`: `updateEntry_length`, `_map_id`, `_find_target`,
  `_find_other`: lease table updates preserve length and ids and isolate the
  matching entry.
* `acquireLease`: `acquireLease_some_props`, `_none_of_closed`,
  `_none_of_closeRequested`, `_length`, `_leases`, `_other_entry`: a lease can
  be acquired only by an open, non-closing entry; acquisition increments only
  that entry's lease count, preserves table length, and leaves other entries
  untouched.
* `decrementLease`, `settleRelease`: `decrementLease_fields`,
  `settleRelease_preserves_id`, `_leases`, `_active_keeps_closed`,
  `_last_closes`, `_last_open`, `_last_closes_not_reusable`,
  `_two_leases_still_leased`: releasing while another lease remains
  (leases >= 2) decrements the count but keeps the session open; releasing the
  final lease closes a close-requested session and makes it non-reusable, while
  releasing the final lease without a close request leaves it open/usable.
* `releaseLease`: `releaseLease_find`, `_length`, `_other_entry`: release is
  applied to the matching entry through `settleRelease`, preserving length and
  other entries. Busy leased connections are therefore shut down only when the
  last lease is returned and are not reused after close/GOAWAY/close request.

### 14. HPACK canonical Huffman classes and symbol matching (section 17)

* `HuffClass`, `huffClassTable`: the 21 canonical `(length, first-code, count)`
  classes implied by the embedded RFC 7541 Appendix B code table, plus
  `huffClassMaps` order/cover checks evaluated by kernel reduction.
* `huffClassCoverCheck_true`, `huffClassOrderCheck_true`, `huffClassCovered`,
  `huffClassOrdered`: every table code falls in exactly one canonical class,
  classes are ordered, and adjacent class intervals are disjoint.
* `huffCode_prefix_free`, `huffCode_unique`, `huffLength_ge5`: distinct octet
  symbols have distinct codes and no table code is a prefix of another;
  all codes are at least five bits.
* `allOnesMissingCheck_true`, `huffCode_not_allOnes_short`: no short all-ones
  word is a table code, supporting the RFC padding rule that an all-ones tail
  cannot be mistaken for a symbol.
* Bounded matcher `huffMatch?`: `find?_exists_of_mem_true` (membership/search
  bridge), `huffMatch?_sound` (returned symbol/code matches the input prefix),
  `huffMatch?_complete` (a matching symbol is found when its code fits the
  bounded window), `huffMatch?_unique` (the match is unique), and
  `huffMatch?_none_prefix`, `_none_allOnes`, `_none_zero` (failure for
  non-prefix, all-ones padding, or truncated zero input).

### 15. HTTP/2 frame wire header and frame roundtrip (section 18)

* `put16`, `put24`, `put32` with `put16_length`, `put24_length`, `put32_length`
  and reconstruction lemmas (`put16_id_of_lt`, `put24_id_of_lt`,
  `put32_id_of_lt`, `put32_low31_id_of_lt`) for big-endian network order.
* `FrameHeader`, `encodeFrameHeader`, `parseFrameHeader`: nine-octet header
  with 24-bit length, 8-bit type, 8-bit flags, 31-bit stream id (reserved high
  bit masked). `parseFrameHeader_none_of_short`,
  `parseFrameHeader_cons_rest`, `parseFrameHeader_encodeFrameHeader`, and
  `parseFrameHeader_encodeFrameHeader_append` prove short-input rejection and
  exact header roundtrip.
* `H2Frame`, `encodeFrame`, `splitFramePayload`, `parseFrameWire`:
  `splitFramePayload_eq` and `parseFrameWire_encodeFrame` prove that frame
  serialization followed by parsing recovers the frame and remaining bytes
  under 24-bit total length, byte-valued type/flags, and 31-bit stream id
  bounds.

### 16. HTTP/2 control payload codecs and pad/priority slicing (section 19)

* `hasBit`, `byteAt`, `getByte_append_left_eq`, `getByte_append_right_eq`:
  byte access over appended wire buffers.
* WINDOW_UPDATE: `encodeWindowUpdate` masks to a 31-bit increment;
  `parseWindowUpdate` requires four bytes, masks the reserved bit and rejects a
  zero increment. `encodeWindowUpdate_length`,
  `parseWindowUpdate_encodeWindowUpdate`, `_none_of_short`, `_none_of_zero`,
  `_some_props` prove length, roundtrip, rejection, and recovered bounds.
* RST_STREAM: `encodeRstStream`/`parseRstStream` with length-four roundtrip,
  short rejection, and 32-bit error-code bounds.
* GOAWAY: `encodeGoAway`/`parseGoAwayLast`/`parseGoAwayError`;
  `encodeGoAway_length`, `parseGoAway_encodeGoAway`, `parseGoAwayLast_lt`,
  `parseGoAwayLast_none_of_short` prove the eight-octet payload, preserved
  last-stream/error code, 31-bit last-stream bound, and short-input default.
* SETTINGS: `Setting`, `encodeSettings`, `parseSettingsAux`, `parseSettings`;
  six-octet `(key, value)` entries; suffix-shift and encode append lemmas,
  `encodeSettings_length`, `parseSettings_encodeSettings`,
  `parseSettings_encodeSettings_rest` prove ordered roundtrip and remainder
  preservation.
* `padStart`, `padEnd`, `padSlice`: padded/priority HEADERS/DATA slicing;
  `padSlice_unpadded`, `_none_when_short_priority`, `_padded_bounds`,
  `_unpadded_priority_ok`, `_never_increases_count`, `_padded_empty_none`,
  `_padded_exact` prove the slice bounds, length-5 priority rejection,
  zero-padding rejection, and exact body extraction.

### 17. HPACK literal header-block codec (section 20)

* `decodeContCursor`, `decodeIntCursor` and their encode-append roundtrips
  (`decodeContCursor_encodeCont_append`, `decodeIntCursor_encodeInt_append`,
  `decodeIntCursor_0`): cursor form of prefix-integer decoding over an input
  remainder.
* `encodeRawString`/`decodeRawString`: raw (non-Huffman) string length-prefix
  codec roundtrip with remainder.
* `encodeRawLiteral`/`decodeRawLiteral`: literal-without-indexing name/value
  fields roundtrip with remainder.
* `encodeRawFields`/`decodeRawFields`: `n`-field header block roundtrip
  (`decodeRawFields_encodeRawFields`, `_append`) and rejection of empty input
  for a positive field count (`decodeRawFields_succ_not_empty`).

### 18. HTTP/1.1 chunked-body prefix scanner and pipelined boundaries (section 21, 48 theorems)

* `findCRLFRec`: absolute-offset CRLF search; `findCRLFRec_append_some` proves
  a found CRLF is unaffected by appended bytes,
  `findCRLFRec_some_bounds`, `_some_end_le`, `_some_start_le` prove scan and
  buffer bounds.
* `hexVal`, `hexDigitChar`, `parseHexFold`, `parseHexSize`: 1..8 hex-digit chunk
  sizes with the X overflow guard; `parseHexSize_some_le`,
  `_some_length_le`, `_some_nonempty` prove 32-bit bounds, digit-count bounds,
  and nonempty acceptance; concrete vectors cover `25`, `ff`, `ffffffff`,
  nine-digit rejection, invalid digits, and empty input.
* `beforeSemicolon`, `chunkSizeFromLine`: chunk extensions are ignored
  (`beforeSemicolon_append_semicolon`, `chunkSizeFromLine_append_extension`);
  OWS trimming, semicolon extensions, zero size, and malformed vectors are
  checked by kernel reduction.
* `ChunkScan` (`incomplete`/`bad`/`complete endPos`), `scanTrailers`,
  `scanChunks`, `byteAt`, `lineBetween`: data-line CRLF checks, trailer lines,
  absolute end offset, and explicit bounds checks.
* `scanTrailers_complete_bounds`, `_never_bad`, `_complete_stable`: trailer
  scans end inside the buffer, never report `bad`, and are stable under
  appended bytes.
* `scanChunks_complete_stable`, `scanChunks_bad_stable`,
  `scanChunks_complete_bounds`, `scanChunks_bad_bounds`: a complete body end or
  a malformed decision is determined by the buffered prefix and is stable under
  pipelined appends; complete ends and bad scan starts lie inside the buffer.
* Concrete scanner vectors: `5\r\nhello\r\n0\r\n\r\n` complete at 15,
  truncated prefix incomplete, appended next message still complete at 15,
  chunk extension, trailer block, bad size line, bad data CRLF, and non-zero
  body start offset.
* Pipelining: `scanChunks_pipelined_remainder` proves consuming the body end
  from `buf ++ extra` leaves `buf.drop e ++ extra`;
  `scanChunks_pipelined_exact` proves that when the body ends at the buffer
  end, the next message is the entire reader remainder;
  `scanChunks_pipelined_boundary` combines unchanged body end with ordered
  remainder; `scanChunks_hello_pipelined_remainder` is the concrete hello
  example.

### 19. Multiplex active counts, frame no-ops, drain and shutdown (section 22, 50 theorems)

* `countActive`: `countActive_le_length` and `countActive_map_le`,
  `countActive_map_inactive`, `countActive_updateMuxStream_le` prove the active
  count is bounded by table length and cannot increase under non-activating
  maps/updates; `countActive_routeFrame_control`, `_routeFrame_le`,
  `_closeAllStreams`, `_failStreamsAbove_le` specialize this to control
  routing, arbitrary stream routing, shutdown, and GOAWAY failure.
* `findStream_some_id`, `findStream_map`, `findStream_failStreamsAbove`,
  `findStream_failStreamsAbove_of_le`: lookups preserve the requested id, map
  through updates, and accepted ids `<= last` are unchanged by GOAWAY failure.
* Frame-routing no-ops: `applyFrame_active_imp` (application cannot activate a
  stream), `applyFrame_reset_reset`, `routeFrame_reset_twice` (repeated
  RST_STREAM is idempotent), `updateMuxStream_noop_mem`,
  `routeFrame_all_inactive`, `routeFrame_after_closeAllStreams` (closed tables
  ignore further frames), `updateMuxStream_no_find`,
  `routeFrame_unknown_stream` (unknown stream id is ignored),
  `updateMuxStream_noop_of_find`, `routeFrame_inactive_target_eq` (inactive
  target ignored), and `routeFrame_reset_target_inactive` (after reset the
  target lookup is inactive).
* `MuxDrainSession`, `beginDrain`, `shutDownSession`, `admitNew`:
  `beginDrain_fields`, `_find_of_le` (accepted streams preserved),
  `_find_above_props` (above-last streams failed with the code),
  `_idempotent`, `_activeCount_le`; `shutDownSession_fields`, `_activeCount_zero`
  (no active streams), `_idempotent`, `_all_closed`,
  `routeFrame_after_shutDown` (table frozen); `admitNew_true_iff`,
  `_draining`, `_closed`, `_zero`, `_beginDrain_false`, `_shutDown_false`
  (new streams refused during drain/shutdown and for id zero).
* Concrete examples: active-count preservation/decrement under control, DATA,
  and RST frames; unknown-stream no-op; drain preserving an accepted active
  stream while failing an above-last stream; shutdown zero active count,
  frozen routing, and refused admission.

### 20. HTTP/2 flags, PING acknowledgement, HEADERS fragments (section 23, 28 theorems)

* `hasFlag`: bit extraction from an octet-valued flags field, with concrete
  checks for END_STREAM, END_HEADERS, absent bits, and bit 7; `setAck` and
  `setAck_ack` prove that setting the ACK bit yields an ACK-flagged byte.
* `parsePingPayload`: exactly eight opaque octets; `parsePingPayload_some`,
  `_eight`, `_short` prove recovered length/payload and rejection.
* `pingAckFrame`: ACK response only for a type-6, stream-zero, eight-octet,
  non-ACK PING. `pingAckFrame_some_props` proves type, stream zero, payload
  echo, ACK flag, and payload length; `pingAckFrame_none_of_ack` and
  `pingAckFrame_ack_none` prove ACK is never acknowledged twice.
* `sliceBounds`, `frameBody`: DATA/HEADERS body after padding/priority;
  `frameBody_unpadded` and `frameBody_padded_exact` recover the full payload or
  the original body bytes exactly.
* `HeaderFragState`, `feedFragment`, `feedFragments`, `feedHeaderFrames`:
  `feedFragments_block` proves ordered lossless reassembly,
  `feedFragments_collecting_snoc` proves the collecting bit is the negation of
  the last END_HEADERS flag, `feedFragments_append` proves sequence
  composition; `feedHeaderFrames_block`, `_empty`, `_complete`, `_continue`,
  `_headers_continuation`, `_three`, `_three_complete` cover
  HEADERS+CONTINUATION reassembly and END_HEADERS completion.

## Model conventions and honest gaps

* Byte sequences/strings are `List Nat`. Bitwise masking/shifting in the X
  source (`& 127`, `>> 7`, `1 << prefix`) is modelled with `% 2^k`, `/ 2^k`,
  and `2^k` on non-negative values. `first_bits | value` is modelled as
  `first + value` under the disjoint-bits premise `first % 2^bits = 0`.
* The RFC 7541 Appendix B code and length tables are embedded for all 256
  octet symbols. Lean checks their sizes, length/code bounds, code uniqueness,
  Kraft sum, known-vector bit totals, and bit-accumulator fit. Canonical class
  cover/order checks now prove the table codes are prefix-free and uniquely
  decodable, and a bounded symbol matcher is proved sound, complete, and
  unique. Full byte-vector Huffman decoder inversion (bitstream assembly,
  multi-byte symbol decoding, and padding/error handling) is **not** proved in
  Lean; encode/decode vectors and roundtrips are checked by
  `test/stdlib/nethttp_h2_ext_test.x` and `test/stdlib/own_nethttp_h2_test.x`.
* Dynamic table entries are modelled by name/value byte lengths, not the full
  header strings; the size rule `name + value + 32` matches the X source.
  Encoder size-set/sync/eviction and pending-update behavior are modelled; the
  full header-representation choice (indexed/incremental/without-indexing/
  never-indexed/sensitive) remains an X-level state machine tested in X.
* The decoder model covers header-block ordering and table-size-update limits;
  the literal header-block codec covers raw strings and literal-without-indexing
  fields. Full Huffman string decoding, indexed/incremental/never-indexed/
  sensitive header representations, and integration with the dynamic table are
  outside this model. HTTP/2 frame wire parsing is modelled for the nine-octet
  header, SETTINGS/WINDOW_UPDATE/RST_STREAM/GOAWAY payloads, pad/priority
  slicing, PING payload/ACK echo, and flag bits; complete per-type
  length/flag validation, CONTINUATION ordering enforcement, and HPACK block
  decode integration remain X-tested.
* The flag/PING/fragment model (`Http2WireExtra`) extracts flag bits and proves
  ACK-bit setting, but does not validate illegal flag combinations per frame
  type. PING ACK generation checks type-6/stream-zero/eight-octet/non-ACK
  preconditions and payload echo but does not model sending or scheduling. The
  HEADERS fragment state proves ordered reassembly and END_HEADERS collection
  but does not reject a CONTINUATION with no pending header block, enforce that
  END_HEADERS must precede non-CONTINUATION frames, or connect the reassembled
  block to the HPACK literal codec.
* Flow-control windows are `Nat`s. RFC 7541/9113 permit a stream send window to
  become negative after a SETTINGS reduction; `applySettingsWindow` and the
  new `syncInitialWindow` proofs assume the `old <= new` increase direction
  used for progress/synchronization proofs. Wire-level 31-bit WINDOW_UPDATE
  masking and the nine-octet frame header are now modelled; signed/negative
  stream-window reductions after a SETTINGS shrink remain outside the `Nat`
  model.
* Pooling is modelled both as pure keyed session lists (selection, isolation,
  unusable-entry eviction) and as lease-counted entries (acquire/release,
  reuse eligibility, deferred shutdown at the final lease). The X runtime's
  pool setup mutex, per-session state/write mutexes and condvar waits, socket
  handles, idle-time clocks, TLS/ALPN handshake mechanics, transport retry
  loops, and connection-close detection are exercised by X tests rather than
  modelled with operational concurrency semantics.
* GOAWAY last-stream monotonicity, acceptance, and pool eviction are modelled;
  wire payload last-stream masking and error-code decoding are also modelled
  (`encodeGoAway`/`parseGoAwayLast`/`parseGoAwayError`). GOAWAY debug data and
  the full connection-error state machine are outside the model.
* Concurrent multiplexing is implemented in X for both client and server and
  modelled as atomic state transitions under one session state lock
  (stream-table routing, request admission, shared/per-stream flow checks,
  timeout/RST/GOAWAY stream failure, and shutdown). The model proves those
  state transitions and accounting; it does not model lock ordering
  (`write_mutex -> state_mutex`), condvar wakeup fairness, thread scheduling,
  deadlock-freedom, or concurrent socket writes. All frame writes are
  serialized at frame granularity by the session write mutex (there are no
  simultaneous socket writes), and the reader/worker threads, join/destroy
  order, and leak absence are checked by X tests.
* The multiplex lifecycle model (`Http2MuxLifecycle`) proves atomic-state
  invariants: active counts never increase under frame routing, unknown/
  inactive/reset targets are no-ops, drain preserves accepted streams and fails
  above-GOAWAY streams, and shutdown zeroes active streams, freezes routing, is
  idempotent, and refuses new-stream admission. It does not prove exact
  per-frame active-count decrements, absence of duplicate stream ids, stream
  liveness/fairness, timeout/priority handling, or wire sending of
  GOAWAY/PING; error codes are uninterpreted `Nat` values. Lock ordering,
  condvar fairness, and thread scheduling remain outside the model as noted
  above.
* SETTINGS_MAX_CONCURRENT_STREAMS admission is modelled per session
  (`admitOne`/`openN`) and enforced by the X client under the state lock; the
  server keeps its configurable max-concurrent cap and dispatches all ready
  streams to per-stream workers (`splitReady` model). X's global interpreter
  lock still serializes CPU-bound handler code (blocking I/O and sleeps release
  it); handler/network interleaving and worker-thread scheduling are outside
  the pure model.
* Server response flow control shares the same modeled connection/stream send
  window rules, but server send-body waits do not carry a per-stream timeout;
  early client responses while a request body is still being sent, per-stream
  cancellation beyond request timeout/`RST_STREAM(CANCEL)`, HPACK dynamic-table
  synchronization across interleaved header blocks, and validation/rejection of
  an out-of-order CONTINUATION frame are exercised by X tests rather than
  proved here; the fragment accumulation and END_HEADERS order themselves are
  proved in the `Http2WireExtra` section.
* HTTP/1.1 keep-alive edge fixes (close-delimited responses marked
  `resp.close = true` and never pooled; HTTP/1.0 `Flush` avoids chunked framing
  and premature `Content-Length`) are implemented and tested in X.
* HTTP/1.1 persistent connections and pipelining in `http.x`
  (`HttpStreamReader`, `http_stream_reader_read_request`/
  `http_stream_reader_read_response`, `http_request_keep_alive`,
  `http_response_keep_alive`, `http_serialize_request(..., keep_alive)`,
  `http_serialize_response(..., keep_alive, omit_body)`, and
  `http_chunked_scan_prefix`) are modelled in `Http1Persistent` and
  `Http1Chunked`: remainder-after-consume prefix splitting and concatenation
  laws for pipelined message buffers, comma/OWS/case-insensitive `Connection`
  token parsing examples, version-aware request/response persistence
  predicates (close dominance, HTTP/1.0 explicit keep-alive, bodyless
  204/304/HEAD responses, framing-header requirement), interim 1xx status
  handling (101 excluded), bodyless predicates, and a `ReaderState` consume
  transition with single/two-message pipeline preservation and length bounds.
  The chunked scanner models CRLF search, 1..8-digit hex sizes with
  extensions/OWS and 32-bit bounds, data-following CRLF, trailer lines, and
  `incomplete`/`bad`/`complete endPos` outcomes. Complete and malformed
  decisions are proved stable under appended pipelined bytes; complete ends lie
  inside the buffer; and consuming a body end from `buf ++ extra` leaves the
  ordered remainder (`buf.drop e ++ extra`), with the exact-next-message
  corollary when the body ends at the buffered end. The scanner is
  fuel-bounded and scans framing only; it does not prove equivalence to the X
  scanner on every input, fuel sufficiency, chunk/trailer decoding, or trailer
  syntax validation. The actual socket read loop, blocking I/O and
  stream-level timing are exercised by `test/stdlib/http_keepalive_test.x`
  rather than modelled operationally.

## Related tests

* `test/stdlib/nethttp_h2_mux_test.x` (new) — end-to-end HTTP/2 multiplexing:
  raw-server slow/fast streams interleaving on one connection with the fast
  response completing first; two 70,000-byte request bodies sharing the
  connection flow-control window while each stream respects its own 65,535
  window; RST_STREAM isolation plus reuse of the same connection for a later
  request; GOAWAY last-stream rejection of a new stream and fallback to a fresh
  connection; 175 repeated close sessions (over 512 sync handles) verifying
  reader join/shutdown, zero active readers, and an empty pool; and
  `nethttptest` server concurrent slow/fast handlers plus two concurrent
  120,000-byte echo POSTs on one connection.
* `test/stdlib/nethttp_h2_more_test.x` — h2c/TLS connection reuse and
  per-origin/protocol isolation, graceful GOAWAY with accepted last-stream-id,
  stale closed idle-connection eviction/retry, stashing future-stream frames
  consumed on a reused stream, `MAX_CONCURRENT_STREAMS = 0` forcing a fresh
  connection, HPACK encoder dynamic-table growth/shrink/regrow with size
  updates, end-to-end `HEADER_TABLE_SIZE = 16384` growth across a reused
  connection, server multi-stream queueing, and server refusal of an extra
  stream above `max_concurrent_streams`.
* `test/stdlib/nethttp_h2_ext_test.x` — Huffman vectors/roundtrip, HPACK
  integer/string/encoder-decoder interop, dynamic table insertion/eviction and
  size-update enforcement, >65535 request body over h2c, and raw-server
  WINDOW_UPDATE flow-control interop.
* `test/stdlib/nethttp_server_keepalive_test.x` — client connection reuse,
  HTTP/1.1 default keep-alive, `Connection: close`, HTTP/1.0 close/keep-alive
  semantics, pipelined requests (including chunked request bodies),
  HEAD/204/304 body rules, chunked responses, server keep-alives disabled,
  HTTP/1.0 `Flush` close-delimited framing, and close-delimited response
  non-reuse.
* `test/stdlib/own_nethttp_h2_test.x` — updated to assert h2c request reuse on
  one connection and to close idle connections so the raw server observes the
  client GOAWAY; TLS ALPN, HPACK frames, GOAWAY/RST error handling remain
  covered.
* `test/stdlib/own_nethttp_pool_test.x`, `http_core_test.x`,
  `http_services_test.x`, `http_client_test.x`, and
  `own_gonet_http_server_test.x` remain passing.
