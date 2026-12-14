// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Suffix array construction by induced sorting (SAIS).
// See Ge Nong, Sen Zhang, and Wai Hong Chen,
// "Two Efficient Algorithms for Linear Time Suffix Array Construction",
// especially section 3 (https://ieeexplore.ieee.org/document/5582081).
// See also http://zork.net/~st/jottings/sais.html.
//
// With optimizations inspired by Yuta Mori's sais-lite
// (https://sites.google.com/site/yuta256/sais).
//
// And with other new optimizations.
// Many of these functions are parameterized by the sizes of
// the types they operate on. The generator gen.go makes
// copies of these functions for use with other sizes.
// Specifically:
//
// - A function with a name ending in _8_32 takes []byte and []int32 arguments
//   and is duplicated into _32_32, _8_64, and _64_64 forms.
//   The _32_32 and _64_64_ suffixes are shortened to plain _32 and _64.
//   Any lines in the function body that contain the text "byte-only" or "256"
//   are stripped when creating _32_32 and _64_64 forms.
//   (Those lines are typically 8-bit-specific optimizations.)
//
// - A function with a name ending only in _32 operates on []int32
//   and is duplicated into a _64 form. (Note that it may still take a []byte,
//   but there is no need for a version of the function in which the []byte
//   is widened to a full integer array.)
// The overall runtime of this code is linear in the input size:
// it runs a sequence of linear passes to reduce the problem to
// a subproblem at most half as big, invokes itself recursively,
// and then runs a sequence of linear passes to turn the answer
// for the subproblem into the answer for the original problem.
// This gives T(N) = O(N) + T(N/2) = O(N) + O(N/2) + O(N/4) + ... = O(N).
//
// The outline of the code, with the forward and backward scans
// through O(N)-sized arrays called out, is:
//
// sais_I_N
//	placeLMS_I_B
//		bucketMax_I_B
//			freq_I_B
//				<scan +text> (1)
//			<scan +freq> (2)
//		<scan -text, random bucket> (3)
//	induceSubL_I_B
//		bucketMin_I_B
//			freq_I_B
//				<scan +text, often optimized away> (4)
//			<scan +freq> (5)
//		<scan +sa, random text, random bucket> (6)
//	induceSubS_I_B
//		bucketMax_I_B
//			freq_I_B
//				<scan +text, often optimized away> (7)
//			<scan +freq> (8)
//		<scan -sa, random text, random bucket> (9)
//	assignID_I_B
//		<scan +sa, random text substrings> (10)
//	map_B
//		<scan -sa> (11)
//	recurse_B
//		(recursive call to sais_B_B for a subproblem of size at most 1/2 input, often much smaller)
//	unmap_I_B
//		<scan -text> (12)
//		<scan +sa> (13)
//	expand_I_B
//		bucketMax_I_B
//			freq_I_B
//				<scan +text, often optimized away> (14)
//			<scan +freq> (15)
//		<scan -sa, random text, random bucket> (16)
//	induceL_I_B
//		bucketMin_I_B
//			freq_I_B
//				<scan +text, often optimized away> (17)
//			<scan +freq> (18)
//		<scan +sa, random text, random bucket> (19)
//	induceS_I_B
//		bucketMax_I_B
//			freq_I_B
//				<scan +text, often optimized away> (20)
//			<scan +freq> (21)
//		<scan -sa, random text, random bucket> (22)
//
// Here, _B indicates the suffix array size (_32 or _64) and _I the input size (_8 or _B).
//
// The outline shows there are in general 22 scans through
// O(N)-sized arrays for a given level of the recursion.
// In the top level, operating on 8-bit input text,
// the six freq scans are fixed size (256) instead of potentially
// input-sized. Also, the frequency is counted once and cached
// whenever there is room to do so (there is nearly always room in general,
// and always room at the top level), which eliminates all but
// the first freq_I_B text scans (that is, 5 of the 6).
// So the top level of the recursion only does 22 - 6 - 5 = 11
// input-sized scans and a typical level does 16 scans.
//
// The linear scans do not cost anywhere near as much as
// the random accesses to the text made during a few of
// the scans (specifically #6, #9, #16, #19, #22 marked above).
// In real texts, there is not much but some locality to
// the accesses, due to the repetitive structure of the text
// (the same reason Burrows-Wheeler compression is so effective).
// For random inputs, there is no locality, which makes those
// accesses even more expensive, especially once the text
// no longer fits in cache.
// For example, running on 50 MB of Go source code, induceSubL_8_32
// (which runs only once, at the top level of the recursion)
// takes 0.44s, while on 50 MB of random input, it takes 2.55s.
// Nearly all the relative slowdown is explained by the text access:
//
//		c0, c1 := text[k-1], text[k]
//
// That line runs for 0.23s on the Go text and 2.02s on random text.
//go:generate go run gen.go

// Translated from go1.27.5 src/index/suffixarray/sais.go
module suffixarray

// text_32 returns the suffix array for the input text.
// It requires that text.length() fit in an int32
// and that the caller zero sa.
function text_32(text: [byte], sa: [int32]) {
    if text.length() as int32 as integer != text.length() or text.length() != sa.length() {
        panic("suffixarray: misuse of text_32")
    }
    sais_8_32(text, 256, sa, ([int32])::with_length(2 * 256))
}

// sais_8_32 computes the suffix array of text.
// The text must contain only values in [0, textMax).
// The suffix array is stored in sa, which the caller
// must ensure is already zeroed.
// The caller must also provide temporary space tmp
// with tmp.length() ≥ textMax. If tmp.length() ≥ 2*textMax
// then the algorithm runs a little faster.
// If sais_8_32 modifies tmp, it sets tmp[0] = -1 on return.
function sais_8_32(text: [byte], text_max: integer, mutable sa: [int32], mutable tmp: [int32]) {
    if sa.length() != text.length() or tmp.length() < text_max {
        panic("suffixarray: misuse of sais_8_32")
    }
    if text.length() == 0 {
        return
    }
    if text.length() == 1 {
        sa[0] = 0
        return
    }
    let mutable freq: [int32] = nil
    let mutable bucket: [int32] = nil
    if tmp.length() >= 2 * text_max {
        (freq, bucket) = (tmp[..<text_max], tmp[text_max..<2 * text_max])
        freq[0] = -1
    } else {
        (freq, bucket) = (nil, tmp[..<text_max])
    }
    let num_lms = place_lms_8_32(text, sa, freq, bucket)
    if num_lms <= 1 {
    } else {
        induce_sub_l_8_32(text, sa, freq, bucket)
        induce_sub_s_8_32(text, sa, freq, bucket)
        length_8_32(text, sa, num_lms)
        let max_id = assign_id_8_32(text, sa, num_lms)
        if max_id < num_lms {
            map_32(sa, num_lms)
            recurse_32(sa, tmp, num_lms, max_id)
            unmap_8_32(text, sa, num_lms)
        } else {
            sa.copy_from(sa[sa.length() - num_lms..])
        }
        expand_8_32(text, freq, bucket, sa, num_lms)
    }
    induce_l_8_32(text, sa, freq, bucket)
    induce_s_8_32(text, sa, freq, bucket)
    tmp[0] = -1
}

// freq_8_32 returns the character frequencies
// for text, as a slice indexed by character value.
// If freq is nil, freq_8_32 uses and returns bucket.
// If freq is non-nil, freq_8_32 assumes that freq[0] >= 0
// means the frequencies are already computed.
// If the frequency data is overwritten or uninitialized,
// the caller must set freq[0] = -1 to force recomputation
// the next time it is needed.
function freq_8_32(text: [byte], mutable freq: [int32], bucket: [int32]) -> [int32] {
    if freq != nil and freq[0] >= 0 {
        return freq
    }
    if freq == nil {
        freq = bucket
    }
    freq = freq[..<256]
    freq.clear()
    for c in text {
        freq[c] += 1
    }
    return freq
}

// bucket_min_8_32 stores into bucket[c] the minimum index
// in the bucket for character c in a bucket-sort of text.
function bucket_min_8_32(text: [byte], mutable freq: [int32], mutable bucket: [int32]) {
    freq = freq_8_32(text, freq, bucket)
    freq = freq[..<256]
    bucket = bucket[..<256]
    let mutable total = 0 as int32
    for (i, n) in freq {
        bucket[i] = total
        total += n
    }
}

// bucket_max_8_32 stores into bucket[c] the maximum index
// in the bucket for character c in a bucket-sort of text.
// The bucket indexes for c are [min, max).
// That is, max is one past the final index in that bucket.
function bucket_max_8_32(text: [byte], mutable freq: [int32], mutable bucket: [int32]) {
    freq = freq_8_32(text, freq, bucket)
    freq = freq[..<256]
    bucket = bucket[..<256]
    let mutable total = 0 as int32
    for (i, n) in freq {
        total += n
        bucket[i] = total
    }
}

// place_lms_8_32 places into sa the indexes of the
// final characters of the LMS substrings of text,
// sorted into the rightmost ends of their correct buckets
// in the suffix array.
// The imaginary sentinel character at the end of the text
// is the final character of the final LMS substring, but there
// is no bucket for the imaginary sentinel character,
// which has a smaller value than any real character.
// The caller must therefore pretend that sa[-1] == text.length().
// The text indexes of LMS-substring characters are always ≥ 1
// (the first LMS-substring must be preceded by one or more L-type
// characters that are not part of any LMS-substring),
// so using 0 as a “not present” suffix array entry is safe,
// both in this function and in most later functions
// (until induceL_8_32 below).
function place_lms_8_32(text: [byte], mutable sa: [int32], freq: [int32], mutable bucket: [int32]) -> integer {
    bucket_max_8_32(text, freq, bucket)
    let mutable num_lms = 0
    let mutable last_b = (-1) as int32
    bucket = bucket[..<256]
    let mutable c0 = 0 as byte
    let mutable c1 = 0 as byte
    let mutable is_type_s = false
    {
        let mutable i = text.length() - 1
        while i >= 0 {
            (c0, c1) = (text[i], c0)
            if c0 < c1 {
                is_type_s = true
            } else if c0 > c1 and is_type_s {
                is_type_s = false
                let b = bucket[c1] - 1
                bucket[c1] = b
                sa[b] = (i + 1) as int32
                last_b = b
                num_lms += 1
            }
            i -= 1
        }
    }
    if num_lms > 1 {
        sa[last_b] = 0
    }
    return num_lms
}

// induce_sub_l_8_32 inserts the L-type text indexes of LMS-substrings
// into sa, assuming that the final characters of the LMS-substrings
// are already inserted into sa, sorted by final character, and at the
// right (not left) end of the corresponding character bucket.
// Each LMS-substring has the form (as a regexp) /S+L+S/:
// one or more S-type, one or more L-type, final S-type.
// induceSubL_8_32 leaves behind only the leftmost L-type text
// index for each LMS-substring. That is, it removes the final S-type
// indexes that are present on entry, and it inserts but then removes
// the interior L-type indexes too.
// (Only the leftmost L-type index is needed by induceSubS_8_32.)
function induce_sub_l_8_32(text: [byte], mutable sa: [int32], freq: [int32], mutable bucket: [int32]) {
    bucket_min_8_32(text, freq, bucket)
    bucket = bucket[..<256]
    let mutable k = text.length() - 1
    let c0 = text[k - 1]
    let c1 = text[k]
    if c0 < c1 {
        k = -k
    }
    let mutable c_b = c1
    let mutable b = bucket[c_b]
    sa[b] = k as int32
    b += 1
    {
        let mutable i = 0
        while i < sa.length() {
            let j = sa[i] as integer
            if j == 0 {
                i += 1
                continue
            }
            if j < 0 {
                sa[i] = (-j) as int32
                i += 1
                continue
            }
            sa[i] = 0
            let mutable k = j - 1
            let c0 = text[k - 1]
            let c1 = text[k]
            if c0 < c1 {
                k = -k
            }
            if c_b != c1 {
                bucket[c_b] = b
                c_b = c1
                b = bucket[c_b]
            }
            sa[b] = k as int32
            b += 1
            i += 1
        }
    }
}

// induce_sub_s_8_32 inserts the S-type text indexes of LMS-substrings
// into sa, assuming that the leftmost L-type text indexes are already
// inserted into sa, sorted by LMS-substring suffix, and at the
// left end of the corresponding character bucket.
// Each LMS-substring has the form (as a regexp) /S+L+S/:
// one or more S-type, one or more L-type, final S-type.
// induceSubS_8_32 leaves behind only the leftmost S-type text
// index for each LMS-substring, in sorted order, at the right end of sa.
// That is, it removes the L-type indexes that are present on entry,
// and it inserts but then removes the interior S-type indexes too,
// leaving the LMS-substring start indexes packed into sa[sa.length()-numLMS:].
// (Only the LMS-substring start indexes are processed by the recursion.)
function induce_sub_s_8_32(text: [byte], mutable sa: [int32], freq: [int32], mutable bucket: [int32]) {
    bucket_max_8_32(text, freq, bucket)
    bucket = bucket[..<256]
    let mutable c_b = 0 as byte
    let mutable b = bucket[c_b]
    let mutable top = sa.length()
    {
        let mutable i = sa.length() - 1
        while i >= 0 {
            let j = sa[i] as integer
            if j == 0 {
                i -= 1
                continue
            }
            sa[i] = 0
            if j < 0 {
                top -= 1
                sa[top] = (-j) as int32
                i -= 1
                continue
            }
            let mutable k = j - 1
            let c1 = text[k]
            let c0 = text[k - 1]
            if c0 > c1 {
                k = -k
            }
            if c_b != c1 {
                bucket[c_b] = b
                c_b = c1
                b = bucket[c_b]
            }
            b -= 1
            sa[b] = k as int32
            i -= 1
        }
    }
}

// length_8_32 computes and records the length of each LMS-substring in text.
// The length of the LMS-substring at index j is stored at sa[j/2],
// avoiding the LMS-substring indexes already stored in the top half of sa.
// (If index j is an LMS-substring start, then index j-1 is type L and cannot be.)
// There are two exceptions, made for optimizations in name_8_32 below.
// First, the final LMS-substring is recorded as having length 0, which is otherwise
// impossible, instead of giving it a length that includes the implicit sentinel.
// This ensures the final LMS-substring has length unequal to all others
// and therefore can be detected as different without text comparison
// (it is unequal because it is the only one that ends in the implicit sentinel,
// and the text comparison would be problematic since the implicit sentinel
// is not actually present at text[text.length()]).
// Second, to avoid text comparison entirely, if an LMS-substring is very short,
// sa[j/2] records its actual text instead of its length, so that if two such
// substrings have matching “length,” the text need not be read at all.
// The definition of “very short” is that the text bytes must pack into a uint32,
// and the unsigned encoding e must be ≥ text.length(), so that it can be
// distinguished from a valid length.
function length_8_32(text: [byte], mutable sa: [int32], num_lms: integer) {
    let mutable end = 0
    let mutable cx = 0 as uint32
    let mutable c0 = 0 as byte
    let mutable c1 = 0 as byte
    let mutable is_type_s = false
    {
        let mutable i = text.length() - 1
        while i >= 0 {
            (c0, c1) = (text[i], c0)
            cx = (cx << 8) | ((c1 + 1) as uint32)
            if c0 < c1 {
                is_type_s = true
            } else if c0 > c1 and is_type_s {
                is_type_s = false
                let j = i + 1
                let mutable code: int32 = 0
                if end == 0 {
                    code = 0
                } else {
                    code = (end - j) as int32
                    if code <= 32 / 8 and ~cx >= text.length() as uint32 {
                        code = (~cx) as int32
                    }
                }
                sa[j >> 1] = code
                end = j + 1
                cx = (c1 + 1) as uint32
            }
            i -= 1
        }
    }
}

// assign_id_8_32 assigns a dense ID numbering to the
// set of LMS-substrings respecting string ordering and equality,
// returning the maximum assigned ID.
// For example given the input "ababab", the LMS-substrings
// are "aba", "aba", and "ab", renumbered as 2 2 1.
// sa[sa.length()-numLMS:] holds the LMS-substring indexes
// sorted in string order, so to assign numbers we can
// consider each in turn, removing adjacent duplicates.
// The new ID for the LMS-substring at index j is written to sa[j/2],
// overwriting the length previously stored there (by length_8_32 above).
function assign_id_8_32(text: [byte], mutable sa: [int32], num_lms: integer) -> integer {
    let mutable id = 0
    let mutable last_len = (-1) as int32
    let mutable last_pos = 0 as int32
    for j in sa[sa.length() - num_lms..] {
        let n = sa[j / 2]
        if n != last_len {
            jump 'new
        }
        if n as uint32 >= text.length() as uint32 {
            jump 'same
        }
        {
            let n = n as integer
            let this = text[j..][..<n]
            let last = text[last_pos..][..<n]
            {
                let mutable i = 0
                while i < n {
                    if this[i] != last[i] {
                        jump 'new
                    }
                    i += 1
                }
            }
            jump 'same
        }
        label 'new:
        id += 1
        last_pos = j
        last_len = n
        label 'same:
        sa[j / 2] = id as int32
    }
    return id
}

// map_32 maps the LMS-substrings in text to their new IDs,
// producing the subproblem for the recursion.
// The mapping itself was mostly applied by assignID_8_32:
// sa[i] is either 0, the ID for the LMS-substring at index 2*i,
// or the ID for the LMS-substring at index 2*i+1.
// To produce the subproblem we need only remove the zeros
// and change ID into ID-1 (our IDs start at 1, but text chars start at 0).
// map_32 packs the result, which is the input to the recursion,
// into the top of sa, so that the recursion result can be stored
// in the bottom of sa, which sets up for expand_8_32 well.
function map_32(mutable sa: [int32], num_lms: integer) {
    let mutable w = sa.length()
    {
        let mutable i = sa.length() / 2
        while i >= 0 {
            let j = sa[i]
            if j > 0 {
                w -= 1
                sa[w] = j - 1
            }
            i -= 1
        }
    }
}

// recurse_32 calls sais_32 recursively to solve the subproblem we've built.
// The subproblem is at the right end of sa, the suffix array result will be
// written at the left end of sa, and the middle of sa is available for use as
// temporary frequency and bucket storage.
function recurse_32(sa: [int32], old_tmp: [int32], num_lms: integer, max_id: integer) {
    let dst = sa[..<num_lms]
    let sa_tmp = sa[num_lms..<sa.length() - num_lms]
    let text = sa[sa.length() - num_lms..]
    let mutable tmp = old_tmp
    if tmp.length() < sa_tmp.length() {
        tmp = sa_tmp
    }
    if tmp.length() < num_lms {
        let mutable n = max_id
        if n < num_lms / 2 {
            n = num_lms / 2
        }
        tmp = ([int32])::with_length(n)
    }
    dst.clear()
    sais_32(text, max_id, dst, tmp)
}

// unmap_8_32 unmaps the subproblem back to the original.
// sa[:numLMS] is the LMS-substring numbers, which don't matter much anymore.
// sa[sa.length()-numLMS:] is the sorted list of those LMS-substring numbers.
// The key part is that if the list says K that means the K'th substring.
// We can replace sa[:numLMS] with the indexes of the LMS-substrings.
// Then if the list says K it really means sa[K].
// Having mapped the list back to LMS-substring indexes,
// we can place those into the right buckets.
function unmap_8_32(text: [byte], mutable sa: [int32], num_lms: integer) {
    let mutable unmap = sa[sa.length() - num_lms..]
    let mutable j = unmap.length()
    let mutable c0 = 0 as byte
    let mutable c1 = 0 as byte
    let mutable is_type_s = false
    {
        let mutable i = text.length() - 1
        while i >= 0 {
            (c0, c1) = (text[i], c0)
            if c0 < c1 {
                is_type_s = true
            } else if c0 > c1 and is_type_s {
                is_type_s = false
                j -= 1
                unmap[j] = (i + 1) as int32
            }
            i -= 1
        }
    }
    sa = sa[..<num_lms]
    {
        let mutable i = 0
        while i < sa.length() {
            sa[i] = unmap[sa[i]]
            i += 1
        }
    }
}

// expand_8_32 distributes the compacted, sorted LMS-suffix indexes
// from sa[:numLMS] into the tops of the appropriate buckets in sa,
// preserving the sorted order and making room for the L-type indexes
// to be slotted into the sorted sequence by induceL_8_32.
function expand_8_32(text: [byte], freq: [int32], mutable bucket: [int32], mutable sa: [int32], num_lms: integer) {
    bucket_max_8_32(text, freq, bucket)
    bucket = bucket[..<256]
    let mutable x = num_lms - 1
    let mutable sa_x = sa[x]
    let mutable c = text[sa_x]
    let mutable b = bucket[c] - 1
    bucket[c] = b
    {
        let mutable i = sa.length() - 1
        while i >= 0 {
            if i != b as integer {
                sa[i] = 0
                i -= 1
                continue
            }
            sa[i] = sa_x
            if x > 0 {
                x -= 1
                sa_x = sa[x]
                c = text[sa_x]
                b = bucket[c] - 1
                bucket[c] = b
            }
            i -= 1
        }
    }
}

// induce_l_8_32 inserts L-type text indexes into sa,
// assuming that the leftmost S-type indexes are inserted
// into sa, in sorted order, in the right bucket halves.
// It leaves all the L-type indexes in sa, but the
// leftmost L-type indexes are negated, to mark them
// for processing by induceS_8_32.
function induce_l_8_32(text: [byte], mutable sa: [int32], freq: [int32], mutable bucket: [int32]) {
    bucket_min_8_32(text, freq, bucket)
    bucket = bucket[..<256]
    let mutable k = text.length() - 1
    let c0 = text[k - 1]
    let c1 = text[k]
    if c0 < c1 {
        k = -k
    }
    let mutable c_b = c1
    let mutable b = bucket[c_b]
    sa[b] = k as int32
    b += 1
    {
        let mutable i = 0
        while i < sa.length() {
            let j = sa[i] as integer
            if j <= 0 {
                i += 1
                continue
            }
            let mutable k = j - 1
            let c1 = text[k]
            if k > 0 {
                {
                    let c0 = text[k - 1]
                    if c0 < c1 {
                        k = -k
                    }
                }
            }
            if c_b != c1 {
                bucket[c_b] = b
                c_b = c1
                b = bucket[c_b]
            }
            sa[b] = k as int32
            b += 1
            i += 1
        }
    }
}

function induce_s_8_32(text: [byte], mutable sa: [int32], freq: [int32], mutable bucket: [int32]) {
    bucket_max_8_32(text, freq, bucket)
    bucket = bucket[..<256]
    let mutable c_b = 0 as byte
    let mutable b = bucket[c_b]
    {
        let mutable i = sa.length() - 1
        while i >= 0 {
            let mutable j = sa[i] as integer
            if j >= 0 {
                i -= 1
                continue
            }
            j = -j
            sa[i] = j as int32
            let mutable k = j - 1
            let c1 = text[k]
            if k > 0 {
                {
                    let c0 = text[k - 1]
                    if c0 <= c1 {
                        k = -k
                    }
                }
            }
            if c_b != c1 {
                bucket[c_b] = b
                c_b = c1
                b = bucket[c_b]
            }
            b -= 1
            sa[b] = k as int32
            i -= 1
        }
    }
}
