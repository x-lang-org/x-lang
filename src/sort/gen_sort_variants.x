// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// This program is run via "go generate" (via a directive in sort.go)
// to generate implementation variants of the underlying sorting algorithm.
// When passed the -generic flag it generates generic variants of sorting;
// otherwise it generates the non-generic variants used by the sort package.

// Translated from go1.27.5 src/sort/gen_sort_variants.go
module main

import bytes
import flag
import fmt
import go.format
import log
import os
import text.template

export struct Variant {
    export name: string,
    export path: string,
    export package: string,
    export imports: string,
    export func_suffix: string,
    export data_type: string,
    export type_param: string,
    export extra_param: string,
    export extra_arg: string,
    export funcs: template::FuncMap,
}

let traditional_variants: [Variant] = [Variant {
    name: "interface",
    path: "zsortinterface.go",
    package: "sort",
    imports: "",
    func_suffix: "",
    type_param: "",
    extra_param: "",
    extra_arg: "",
    data_type: "Interface",
    funcs: { "Less": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s.Less(%s, %s)", name, i, j)
    }, "Swap": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s.Swap(%s, %s)", name, i, j)
    } },
}, Variant {
    name: "func",
    path: "zsortfunc.go",
    package: "sort",
    imports: "",
    func_suffix: "_func",
    type_param: "",
    extra_param: "",
    extra_arg: "",
    data_type: "lessSwap",
    funcs: { "Less": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s.Less(%s, %s)", name, i, j)
    }, "Swap": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s.Swap(%s, %s)", name, i, j)
    } },
}]

let generic_variants: [Variant] = [Variant {
    name: "generic_ordered",
    path: "zsortordered.go",
    package: "slices",
    imports: "import \"cmp\"\n",
    func_suffix: "Ordered",
    type_param: "[E cmp.Ordered]",
    extra_param: "",
    extra_arg: "",
    data_type: "[]E",
    funcs: { "Less": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("cmp.Less(%s[%s], %s[%s])", name, i, name, j)
    }, "Swap": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s[%s], %s[%s] = %s[%s], %s[%s]", name, i, name, j, name, j, name, i)
    } },
}, Variant {
    name: "generic_func",
    path: "zsortanyfunc.go",
    package: "slices",
    func_suffix: "CmpFunc",
    type_param: "[E any]",
    extra_param: ", cmp func(a, b E) int",
    extra_arg: ", cmp",
    data_type: "[]E",
    funcs: { "Less": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("(cmp(%s[%s], %s[%s]) < 0)", name, i, name, j)
    }, "Swap": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s[%s], %s[%s] = %s[%s], %s[%s]", name, i, name, j, name, j, name, i)
    } },
}]

let exp_variants: [Variant] = [Variant {
    name: "exp_ordered",
    path: "zsortordered.go",
    package: "slices",
    imports: "import \"golang.org/x/exp/constraints\"\n",
    func_suffix: "Ordered",
    type_param: "[E constraints.Ordered]",
    extra_param: "",
    extra_arg: "",
    data_type: "[]E",
    funcs: { "Less": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("cmpLess(%s[%s], %s[%s])", name, i, name, j)
    }, "Swap": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s[%s], %s[%s] = %s[%s], %s[%s]", name, i, name, j, name, j, name, i)
    } },
}, Variant {
    name: "exp_func",
    path: "zsortanyfunc.go",
    package: "slices",
    func_suffix: "CmpFunc",
    type_param: "[E any]",
    extra_param: ", cmp func(a, b E) int",
    extra_arg: ", cmp",
    data_type: "[]E",
    funcs: { "Less": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("(cmp(%s[%s], %s[%s]) < 0)", name, i, name, j)
    }, "Swap": function(name: string, i: string, j: string) -> string {
        return fmt::sprintf("%s[%s], %s[%s] = %s[%s], %s[%s]", name, i, name, j, name, j, name, i)
    } },
}]

function main() {
    let gen_generic = flag::bool_val("generic", false, "generate generic versions")
    let gen_exp = flag::bool_val("exp", false, "generate x/exp/slices versions")
    flag::parse()
    let mutable variants: [Variant] = nil
    if *gen_exp {
        variants = exp_variants
    } else if *gen_generic {
        variants = generic_variants
    } else {
        variants = traditional_variants
    }
    for i in 0..<variants.length() {
        generate(&variants[i])
    }
}

// generate generates the code for variant `v` into a file named by `v.Path`.
function generate(v: &Variant) {
    let (mutable tmpl, mutable err) = template::new("gen").funcs(v.funcs).parse(template_code)
    if err != nil {
        log::fatal("template Parse:", err)
    }
    let mutable out = bytes::Buffer {}
    err = tmpl.execute(&out, v)
    if err != nil {
        log::fatal("template Execute:", err)
    }
    let mutable formatted: [byte] = nil
    (formatted, err) = format::source(out.bytes())
    if err != nil {
        log::fatal("format:", err)
    }
    {
        let err = os::write_file(v.path, formatted, 0o644)
        if err != nil {
            log::fatal("WriteFile:", err)
        }
    }
}

let template_code = "// Code generated by gen_sort_variants.go; DO NOT EDIT.\n\n// Copyright 2022 The Go Authors. All rights reserved.\n// Use of this source code is governed by a BSD-style\n// license that can be found in the LICENSE file.\n\npackage {{.Package}}\n\n{{.Imports}}\n\n// insertionSort{{.FuncSuffix}} sorts data[a:b] using insertion sort.\nfunc insertionSort{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b int {{.ExtraParam}}) {\n\tfor i := a + 1; i < b; i++ {\n\t\tfor j := i; j > a && {{Less \"data\" \"j\" \"j-1\"}}; j-- {\n\t\t\t{{Swap \"data\" \"j\" \"j-1\"}}\n\t\t}\n\t}\n}\n\n// siftDown{{.FuncSuffix}} implements the heap property on data[lo:hi].\n// first is an offset into the array where the root of the heap lies.\nfunc siftDown{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, lo, hi, first int {{.ExtraParam}}) {\n\troot := lo\n\tfor {\n\t\tchild := 2*root + 1\n\t\tif child >= hi {\n\t\t\tbreak\n\t\t}\n\t\tif child+1 < hi && {{Less \"data\" \"first+child\" \"first+child+1\"}} {\n\t\t\tchild++\n\t\t}\n\t\tif !{{Less \"data\" \"first+root\" \"first+child\"}} {\n\t\t\treturn\n\t\t}\n\t\t{{Swap \"data\" \"first+root\" \"first+child\"}}\n\t\troot = child\n\t}\n}\n\nfunc heapSort{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b int {{.ExtraParam}}) {\n\tfirst := a\n\tlo := 0\n\thi := b - a\n\n\t// Build heap with greatest element at top.\n\tfor i := (hi - 1) / 2; i >= 0; i-- {\n\t\tsiftDown{{.FuncSuffix}}(data, i, hi, first {{.ExtraArg}})\n\t}\n\n\t// Pop elements, largest first, into end of data.\n\tfor i := hi - 1; i >= 0; i-- {\n\t\t{{Swap \"data\" \"first\" \"first+i\"}}\n\t\tsiftDown{{.FuncSuffix}}(data, lo, i, first {{.ExtraArg}})\n\t}\n}\n\n// pdqsort{{.FuncSuffix}} sorts data[a:b].\n// The algorithm based on pattern-defeating quicksort(pdqsort), but without the optimizations from BlockQuicksort.\n// pdqsort paper: https://arxiv.org/pdf/2106.05123.pdf\n// C++ implementation: https://github.com/orlp/pdqsort\n// Rust implementation: https://docs.rs/pdqsort/latest/pdqsort/\n// limit is the number of allowed bad (very unbalanced) pivots before falling back to heapsort.\nfunc pdqsort{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b, limit int {{.ExtraParam}}) {\n\tconst maxInsertion = 12\n\n\tvar (\n\t\twasBalanced    = true // whether the last partitioning was reasonably balanced\n\t\twasPartitioned = true // whether the slice was already partitioned\n\t)\n\n\tfor {\n\t\tlength := b - a\n\n\t\tif length <= maxInsertion {\n\t\t\tinsertionSort{{.FuncSuffix}}(data, a, b {{.ExtraArg}})\n\t\t\treturn\n\t\t}\n\n\t\t// Fall back to heapsort if too many bad choices were made.\n\t\tif limit == 0 {\n\t\t\theapSort{{.FuncSuffix}}(data, a, b {{.ExtraArg}})\n\t\t\treturn\n\t\t}\n\n\t\t// If the last partitioning was imbalanced, we need to breaking patterns.\n\t\tif !wasBalanced {\n\t\t\tbreakPatterns{{.FuncSuffix}}(data, a, b {{.ExtraArg}})\n\t\t\tlimit--\n\t\t}\n\n\t\tpivot, hint := choosePivot{{.FuncSuffix}}(data, a, b {{.ExtraArg}})\n\t\tif hint == decreasingHint {\n\t\t\treverseRange{{.FuncSuffix}}(data, a, b {{.ExtraArg}})\n\t\t\t// The chosen pivot was pivot-a elements after the start of the array.\n\t\t\t// After reversing it is pivot-a elements before the end of the array.\n\t\t\t// The idea came from Rust's implementation.\n\t\t\tpivot = (b - 1) - (pivot - a)\n\t\t\thint = increasingHint\n\t\t}\n\n\t\t// The slice is likely already sorted.\n\t\tif wasBalanced && wasPartitioned && hint == increasingHint {\n\t\t\tif partialInsertionSort{{.FuncSuffix}}(data, a, b {{.ExtraArg}}) {\n\t\t\t\treturn\n\t\t\t}\n\t\t}\n\n\t\t// Probably the slice contains many duplicate elements, partition the slice into\n\t\t// elements equal to and elements greater than the pivot.\n\t\tif a > 0 && !{{Less \"data\" \"a-1\" \"pivot\"}} {\n\t\t\tmid := partitionEqual{{.FuncSuffix}}(data, a, b, pivot {{.ExtraArg}})\n\t\t\ta = mid\n\t\t\tcontinue\n\t\t}\n\n\t\tmid, alreadyPartitioned := partition{{.FuncSuffix}}(data, a, b, pivot {{.ExtraArg}})\n\t\twasPartitioned = alreadyPartitioned\n\n\t\tleftLen, rightLen := mid-a, b-mid\n\t\tbalanceThreshold := length / 8\n\t\tif leftLen < rightLen {\n\t\t\twasBalanced = leftLen >= balanceThreshold\n\t\t\tpdqsort{{.FuncSuffix}}(data, a, mid, limit {{.ExtraArg}})\n\t\t\ta = mid + 1\n\t\t} else {\n\t\t\twasBalanced = rightLen >= balanceThreshold\n\t\t\tpdqsort{{.FuncSuffix}}(data, mid+1, b, limit {{.ExtraArg}})\n\t\t\tb = mid\n\t\t}\n\t}\n}\n\n// partition{{.FuncSuffix}} does one quicksort partition.\n// Let p = data[pivot]\n// Moves elements in data[a:b] around, so that data[i]<p and data[j]>=p for i<newpivot and j>newpivot.\n// On return, data[newpivot] = p\nfunc partition{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b, pivot int {{.ExtraParam}}) (newpivot int, alreadyPartitioned bool) {\n\t{{Swap \"data\" \"a\" \"pivot\"}}\n\ti, j := a+1, b-1 // i and j are inclusive of the elements remaining to be partitioned\n\n\tfor i <= j && {{Less \"data\" \"i\" \"a\"}} {\n\t\ti++\n\t}\n\tfor i <= j && !{{Less \"data\" \"j\" \"a\"}} {\n\t\tj--\n\t}\n\tif i > j {\n\t\t{{Swap \"data\" \"j\" \"a\"}}\n\t\treturn j, true\n\t}\n\t{{Swap \"data\" \"i\" \"j\"}}\n\ti++\n\tj--\n\n\tfor {\n\t\tfor i <= j && {{Less \"data\" \"i\" \"a\"}} {\n\t\t\ti++\n\t\t}\n\t\tfor i <= j && !{{Less \"data\" \"j\" \"a\"}} {\n\t\t\tj--\n\t\t}\n\t\tif i > j {\n\t\t\tbreak\n\t\t}\n\t\t{{Swap \"data\" \"i\" \"j\"}}\n\t\ti++\n\t\tj--\n\t}\n\t{{Swap \"data\" \"j\" \"a\"}}\n\treturn j, false\n}\n\n// partitionEqual{{.FuncSuffix}} partitions data[a:b] into elements equal to data[pivot] followed by elements greater than data[pivot].\n// It assumed that data[a:b] does not contain elements smaller than the data[pivot].\nfunc partitionEqual{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b, pivot int {{.ExtraParam}}) (newpivot int) {\n\t{{Swap \"data\" \"a\" \"pivot\"}}\n\ti, j := a+1, b-1 // i and j are inclusive of the elements remaining to be partitioned\n\n\tfor {\n\t\tfor i <= j && !{{Less \"data\" \"a\" \"i\"}} {\n\t\t\ti++\n\t\t}\n\t\tfor i <= j && {{Less \"data\" \"a\" \"j\"}} {\n\t\t\tj--\n\t\t}\n\t\tif i > j {\n\t\t\tbreak\n\t\t}\n\t\t{{Swap \"data\" \"i\" \"j\"}}\n\t\ti++\n\t\tj--\n\t}\n\treturn i\n}\n\n// partialInsertionSort{{.FuncSuffix}} partially sorts a slice, returns true if the slice is sorted at the end.\nfunc partialInsertionSort{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b int {{.ExtraParam}}) bool {\n\tconst (\n\t\tmaxSteps         = 5  // maximum number of adjacent out-of-order pairs that will get shifted\n\t\tshortestShifting = 50 // don't shift any elements on short arrays\n\t)\n\ti := a + 1\n\tfor j := 0; j < maxSteps; j++ {\n\t\tfor i < b && !{{Less \"data\" \"i\" \"i-1\"}} {\n\t\t\ti++\n\t\t}\n\n\t\tif i == b {\n\t\t\treturn true\n\t\t}\n\n\t\tif b-a < shortestShifting {\n\t\t\treturn false\n\t\t}\n\n\t\t{{Swap \"data\" \"i\" \"i-1\"}}\n\n\t\t// Shift the smaller one to the left.\n\t\tif i-a >= 2 {\n\t\t\tfor j := i - 1; j >= 1; j-- {\n\t\t\t\tif !{{Less \"data\" \"j\" \"j-1\"}} {\n\t\t\t\t\tbreak\n\t\t\t\t}\n\t\t\t\t{{Swap \"data\" \"j\" \"j-1\"}}\n\t\t\t}\n\t\t}\n\t\t// Shift the greater one to the right.\n\t\tif b-i >= 2 {\n\t\t\tfor j := i + 1; j < b; j++ {\n\t\t\t\tif !{{Less \"data\" \"j\" \"j-1\"}} {\n\t\t\t\t\tbreak\n\t\t\t\t}\n\t\t\t\t{{Swap \"data\" \"j\" \"j-1\"}}\n\t\t\t}\n\t\t}\n\t}\n\treturn false\n}\n\n// breakPatterns{{.FuncSuffix}} scatters some elements around in an attempt to break some patterns\n// that might cause imbalanced partitions in quicksort.\nfunc breakPatterns{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b int {{.ExtraParam}}) {\n\tlength := b - a\n\tif length >= 8 {\n\t\trandom := xorshift(length)\n\t\tmodulus := nextPowerOfTwo(length)\n\n\t\tfor idx := a + (length/4)*2 - 1; idx <= a + (length/4)*2 + 1; idx++ {\n\t\t\tother := int(uint(random.Next()) & (modulus - 1))\n\t\t\tif other >= length {\n\t\t\t\tother -= length\n\t\t\t}\n\t\t\t{{Swap \"data\" \"idx\" \"a+other\"}}\n\t\t}\n\t}\n}\n\n// choosePivot{{.FuncSuffix}} chooses a pivot in data[a:b].\n//\n// [0,8): chooses a static pivot.\n// [8,shortestNinther): uses the simple median-of-three method.\n// [shortestNinther,∞): uses the Tukey ninther method.\nfunc choosePivot{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b int {{.ExtraParam}}) (pivot int, hint sortedHint) {\n\tconst (\n\t\tshortestNinther = 50\n\t\tmaxSwaps        = 4 * 3\n\t)\n\n\tl := b - a\n\n\tvar (\n\t\tswaps int\n\t\ti     = a + l/4*1\n\t\tj     = a + l/4*2\n\t\tk     = a + l/4*3\n\t)\n\n\tif l >= 8 {\n\t\tif l >= shortestNinther {\n\t\t\t// Tukey ninther method, the idea came from Rust's implementation.\n\t\t\ti = medianAdjacent{{.FuncSuffix}}(data, i, &swaps {{.ExtraArg}})\n\t\t\tj = medianAdjacent{{.FuncSuffix}}(data, j, &swaps {{.ExtraArg}})\n\t\t\tk = medianAdjacent{{.FuncSuffix}}(data, k, &swaps {{.ExtraArg}})\n\t\t}\n\t\t// Find the median among i, j, k and stores it into j.\n\t\tj = median{{.FuncSuffix}}(data, i, j, k, &swaps {{.ExtraArg}})\n\t}\n\n\tswitch swaps {\n\tcase 0:\n\t\treturn j, increasingHint\n\tcase maxSwaps:\n\t\treturn j, decreasingHint\n\tdefault:\n\t\treturn j, unknownHint\n\t}\n}\n\n// order2{{.FuncSuffix}} returns x,y where data[x] <= data[y], where x,y=a,b or x,y=b,a.\nfunc order2{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b int, swaps *int {{.ExtraParam}}) (int, int) {\n\tif {{Less \"data\" \"b\" \"a\"}} {\n\t\t*swaps++\n\t\treturn b, a\n\t}\n\treturn a, b\n}\n\n// median{{.FuncSuffix}} returns x where data[x] is the median of data[a],data[b],data[c], where x is a, b, or c.\nfunc median{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b, c int, swaps *int {{.ExtraParam}}) int {\n\ta, b = order2{{.FuncSuffix}}(data, a, b, swaps {{.ExtraArg}})\n\tb, c = order2{{.FuncSuffix}}(data, b, c, swaps {{.ExtraArg}})\n\ta, b = order2{{.FuncSuffix}}(data, a, b, swaps {{.ExtraArg}})\n\treturn b\n}\n\n// medianAdjacent{{.FuncSuffix}} finds the median of data[a - 1], data[a], data[a + 1] and stores the index into a.\nfunc medianAdjacent{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a int, swaps *int {{.ExtraParam}}) int {\n\treturn median{{.FuncSuffix}}(data, a-1, a, a+1, swaps {{.ExtraArg}})\n}\n\nfunc reverseRange{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b int {{.ExtraParam}}) {\n\ti := a\n\tj := b - 1\n\tfor i < j {\n\t\t{{Swap \"data\" \"i\" \"j\"}}\n\t\ti++\n\t\tj--\n\t}\n}\n\nfunc swapRange{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, b, n int {{.ExtraParam}}) {\n\tfor i := 0; i < n; i++ {\n\t\t{{Swap \"data\" \"a+i\" \"b+i\"}}\n\t}\n}\n\nfunc stable{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, n int {{.ExtraParam}}) {\n\tblockSize := 20 // must be > 0\n\ta, b := 0, blockSize\n\tfor b <= n {\n\t\tinsertionSort{{.FuncSuffix}}(data, a, b {{.ExtraArg}})\n\t\ta = b\n\t\tb += blockSize\n\t}\n\tinsertionSort{{.FuncSuffix}}(data, a, n {{.ExtraArg}})\n\n\tfor blockSize < n {\n\t\ta, b = 0, 2*blockSize\n\t\tfor b <= n {\n\t\t\tsymMerge{{.FuncSuffix}}(data, a, a+blockSize, b {{.ExtraArg}})\n\t\t\ta = b\n\t\t\tb += 2 * blockSize\n\t\t}\n\t\tif m := a + blockSize; m < n {\n\t\t\tsymMerge{{.FuncSuffix}}(data, a, m, n {{.ExtraArg}})\n\t\t}\n\t\tblockSize *= 2\n\t}\n}\n\n// symMerge{{.FuncSuffix}} merges the two sorted subsequences data[a:m] and data[m:b] using\n// the SymMerge algorithm from Pok-Son Kim and Arne Kutzner, \"Stable Minimum\n// Storage Merging by Symmetric Comparisons\", in Susanne Albers and Tomasz\n// Radzik, editors, Algorithms - ESA 2004, volume 3221 of Lecture Notes in\n// Computer Science, pages 714-723. Springer, 2004.\n//\n// Let M = m-a and N = b-n. Wolog M < N.\n// The recursion depth is bound by ceil(log(N+M)).\n// The algorithm needs O(M*log(N/M + 1)) calls to data.Less.\n// The algorithm needs O((M+N)*log(M)) calls to data.Swap.\n//\n// The paper gives O((M+N)*log(M)) as the number of assignments assuming a\n// rotation algorithm which uses O(M+N+gcd(M+N)) assignments. The argumentation\n// in the paper carries through for Swap operations, especially as the block\n// swapping rotate uses only O(M+N) Swaps.\n//\n// symMerge assumes non-degenerate arguments: a < m && m < b.\n// Having the caller check this condition eliminates many leaf recursion calls,\n// which improves performance.\nfunc symMerge{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, m, b int {{.ExtraParam}}) {\n\t// Avoid unnecessary recursions of symMerge\n\t// by direct insertion of data[a] into data[m:b]\n\t// if data[a:m] only contains one element.\n\tif m-a == 1 {\n\t\t// Use binary search to find the lowest index i\n\t\t// such that data[i] >= data[a] for m <= i < b.\n\t\t// Exit the search loop with i == b in case no such index exists.\n\t\ti := m\n\t\tj := b\n\t\tfor i < j {\n\t\t\th := int(uint(i+j) >> 1)\n\t\t\tif {{Less \"data\" \"h\" \"a\"}} {\n\t\t\t\ti = h + 1\n\t\t\t} else {\n\t\t\t\tj = h\n\t\t\t}\n\t\t}\n\t\t// Swap values until data[a] reaches the position before i.\n\t\tfor k := a; k < i-1; k++ {\n\t\t\t{{Swap \"data\" \"k\" \"k+1\"}}\n\t\t}\n\t\treturn\n\t}\n\n\t// Avoid unnecessary recursions of symMerge\n\t// by direct insertion of data[m] into data[a:m]\n\t// if data[m:b] only contains one element.\n\tif b-m == 1 {\n\t\t// Use binary search to find the lowest index i\n\t\t// such that data[i] > data[m] for a <= i < m.\n\t\t// Exit the search loop with i == m in case no such index exists.\n\t\ti := a\n\t\tj := m\n\t\tfor i < j {\n\t\t\th := int(uint(i+j) >> 1)\n\t\t\tif !{{Less \"data\" \"m\" \"h\"}} {\n\t\t\t\ti = h + 1\n\t\t\t} else {\n\t\t\t\tj = h\n\t\t\t}\n\t\t}\n\t\t// Swap values until data[m] reaches the position i.\n\t\tfor k := m; k > i; k-- {\n\t\t\t{{Swap \"data\" \"k\" \"k-1\"}}\n\t\t}\n\t\treturn\n\t}\n\n\tmid := int(uint(a+b) >> 1)\n\tn := mid + m\n\tvar start, r int\n\tif m > mid {\n\t\tstart = n - b\n\t\tr = mid\n\t} else {\n\t\tstart = a\n\t\tr = m\n\t}\n\tp := n - 1\n\n\tfor start < r {\n\t\tc := int(uint(start+r) >> 1)\n\t\tif !{{Less \"data\" \"p-c\" \"c\"}} {\n\t\t\tstart = c + 1\n\t\t} else {\n\t\t\tr = c\n\t\t}\n\t}\n\n\tend := n - start\n\tif start < m && m < end {\n\t\trotate{{.FuncSuffix}}(data, start, m, end {{.ExtraArg}})\n\t}\n\tif a < start && start < mid {\n\t\tsymMerge{{.FuncSuffix}}(data, a, start, mid {{.ExtraArg}})\n\t}\n\tif mid < end && end < b {\n\t\tsymMerge{{.FuncSuffix}}(data, mid, end, b {{.ExtraArg}})\n\t}\n}\n\n// rotate{{.FuncSuffix}} rotates two consecutive blocks u = data[a:m] and v = data[m:b] in data:\n// Data of the form 'x u v y' is changed to 'x v u y'.\n// rotate performs at most b-a many calls to data.Swap,\n// and it assumes non-degenerate arguments: a < m && m < b.\nfunc rotate{{.FuncSuffix}}{{.TypeParam}}(data {{.DataType}}, a, m, b int {{.ExtraParam}}) {\n\ti := m - a\n\tj := b - m\n\n\tfor i != j {\n\t\tif i > j {\n\t\t\tswapRange{{.FuncSuffix}}(data, m-i, m, j {{.ExtraArg}})\n\t\t\ti -= j\n\t\t} else {\n\t\t\tswapRange{{.FuncSuffix}}(data, m-i, m+j-i, i {{.ExtraArg}})\n\t\t\tj -= i\n\t\t}\n\t}\n\t// i == j\n\tswapRange{{.FuncSuffix}}(data, m-i, m, i {{.ExtraArg}})\n}\n"
