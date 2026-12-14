// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/compress/bzip2/huffman.go
module bzip2

import cmp
import slices

// A huffmanTree is a binary tree which is navigated, bit-by-bit to reach a
// symbol.
struct HuffmanTree {
    nodes: [HuffmanNode],
    next_node: integer,
}

// A huffmanNode is a node in the tree. left and right contain indexes into the
// nodes slice of the tree. If left or right is invalidNodeValue then the child
// is a left node and its value is in leftValue/rightValue.
// The symbols are uint16s because bzip2 encodes not only MTF indexes in the
// tree, but also two magic values for run-length encoding and an EOF symbol.
// Thus there are more than 256 possible symbols.
struct HuffmanNode {
    left: uint16,
    right: uint16,
    left_value: uint16,
    right_value: uint16,
}

// INVALID_NODE_VALUE is an invalid index which marks a leaf node in the tree.
const INVALID_NODE_VALUE = 0xffff

// HuffmanTree.decode reads bits from the given bitReader and navigates the tree until a
// symbol is found.
export function (mutable t: &HuffmanTree).decode(mutable br: &BitReader) -> uint16 {
    let mutable v: uint16 = 0
    let mutable node_index = 0 as uint16
    loop {
        let node = &t.nodes[node_index]
        let mutable bit: uint16 = 0
        if br.bits > 0 {
            br.bits -= 1
            bit = ((br.n >> (br.bits & 63)) as uint16) & 1
        } else {
            bit = br.read_bits(1) as uint16
        }
        let l = node.left
        let r = node.right
        if bit == 1 {
            node_index = l
        } else {
            node_index = r
        }
        if node_index == INVALID_NODE_VALUE {
            let l = node.left_value
            let r = node.right_value
            if bit == 1 {
                v = l
            } else {
                v = r
            }
            return v
        }
    }
}

// new_huffman_tree builds a Huffman tree from a slice containing the code
// lengths of each symbol. The maximum code length is 32 bits.
function new_huffman_tree(lengths: [uint8]) -> (HuffmanTree, Error) {
    if lengths.length() < 2 {
        panic("newHuffmanTree: too few symbols")
    }
    let mutable t = HuffmanTree {}
    let mutable pairs = ([HuffmanSymbolLengthPair])::with_length(lengths.length())
    for (i, length) in lengths {
        pairs[i].value = i as uint16
        pairs[i].length = length
    }
    slices::sort_func(pairs, function(a: HuffmanSymbolLengthPair, b: HuffmanSymbolLengthPair) -> integer {
        {
            let c = cmp::compare(a.length, b.length)
            if c != 0 {
                return c
            }
        }
        return cmp::compare(a.value, b.value)
    })
    let mutable code = 0 as uint32
    let mutable length = 32 as uint8
    let mutable codes = ([HuffmanCode])::with_length(lengths.length())
    {
        let mutable i = pairs.length() - 1
        while i >= 0 {
            if length > pairs[i].length {
                length = pairs[i].length
            }
            codes[i].code = code
            codes[i].code_len = length
            codes[i].value = pairs[i].value
            code += 1 << (32 - length)
            i -= 1
        }
    }
    slices::sort_func(codes, function(a: HuffmanCode, b: HuffmanCode) -> integer {
        return cmp::compare(a.code, b.code)
    })
    t.nodes = ([HuffmanNode])::with_length(codes.length())
    let (_, err) = build_huffman_node(&t, codes, 0)
    return (t, err)
}

// HuffmanSymbolLengthPair contains a symbol and its code length.
struct HuffmanSymbolLengthPair {
    value: uint16,
    length: uint8,
}

// HuffmanCode contains a symbol, its code and code length.
struct HuffmanCode {
    code: uint32,
    code_len: uint8,
    value: uint16,
}

// build_huffman_node takes a slice of sorted huffmanCodes and builds a node in
// the Huffman tree at the given level. It returns the index of the newly
// constructed node.
function build_huffman_node(mutable t: &HuffmanTree, codes: [HuffmanCode], level: uint32) -> (uint16, Error) {
    let mutable node_index: uint16 = 0
    let mutable err: Error = nil
    let test = (1 as uint32) << (31 - level)
    let mutable first_right_index = codes.length()
    for (i, code) in codes {
        if code.code & test != 0 {
            first_right_index = i
            break
        }
    }
    let left = codes[..<first_right_index]
    let right = codes[first_right_index..]
    if left.length() == 0 or right.length() == 0 {
        if codes.length() < 2 {
            return (0, "empty Huffman tree" as StructuralError)
        }
        if level == 31 {
            return (0, "equal symbols in Huffman tree" as StructuralError)
        }
        if left.length() == 0 {
            return build_huffman_node(t, right, level + 1)
        }
        return build_huffman_node(t, left, level + 1)
    }
    node_index = t.next_node as uint16
    let mutable node = &t.nodes[t.next_node]
    t.next_node += 1
    if left.length() == 1 {
        node.left = INVALID_NODE_VALUE
        node.left_value = left[0].value
    } else {
        (node.left, err) = build_huffman_node(t, left, level + 1)
    }
    if err != nil {
        return (node_index, err)
    }
    if right.length() == 1 {
        node.right = INVALID_NODE_VALUE
        node.right_value = right[0].value
    } else {
        (node.right, err) = build_huffman_node(t, right, level + 1)
    }
    return (node_index, err)
}
