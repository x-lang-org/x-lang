// CLBG benchmark: regex-redux (Zig, single-threaded, Zig 0.17 std)
//
// Self-contained general byte-oriented regular-expression engine compiled to
// bytecode and executed with greedy backtracking.  Supported syntax includes
// literals and escapes, '.', character classes with negation, ranges and the
// \d \D \w \W \s \S shorthands, anchors ^ and $, grouping, alternation and
// the greedy quantifiers *, +, ?, {m}, {m,} and {m,n}.

const std = @import("std");

const CharSet = [256]bool;

fn emptySet() CharSet {
    var s: CharSet = undefined;
    @memset(s[0..], false);
    return s;
}

const NodeTag = enum { empty, set, concat, alt, repeat, bol, eol };

const Node = struct {
    tag: NodeTag,
    set: CharSet = undefined,
    kids: []*Node = &.{},
    child: ?*Node = null,
    min: usize = 0,
    max: ?usize = null,
};

fn newNode(alloc: std.mem.Allocator, tag: NodeTag) std.mem.Allocator.Error!*Node {
    const n = try alloc.create(Node);
    n.* = .{ .tag = tag };
    return n;
}

fn nodeList(alloc: std.mem.Allocator, tag: NodeTag, items: []const *Node) std.mem.Allocator.Error!*Node {
    if (items.len == 0) return try newNode(alloc, .empty);
    if (items.len == 1) return items[0];
    const n = try newNode(alloc, tag);
    n.kids = try alloc.dupe(*Node, items);
    return n;
}

fn nodeRepeat(alloc: std.mem.Allocator, child: *Node, minimum: usize, maximum: ?usize) std.mem.Allocator.Error!*Node {
    if (maximum != null and maximum.? == 0) {
        return try newNode(alloc, .empty);
    }
    if (minimum == 1 and maximum != null and maximum.? == 1) return child;
    const n = try newNode(alloc, .repeat);
    n.child = child;
    n.min = minimum;
    n.max = maximum;
    return n;
}

fn setSingle(c: u8) CharSet {
    var s = emptySet();
    s[c] = true;
    return s;
}

fn setDot() CharSet {
    var s = emptySet();
    @memset(s[0..], true);
    s[@intCast('\n')] = false;
    return s;
}

fn setShorthand(c: u8) CharSet {
    var s = emptySet();
    var negated = false;
    if (c == 'd' or c == 'D') {
        for ('0'..'9' + 1) |i| s[i] = true;
        negated = c == 'D';
    } else if (c == 'w' or c == 'W') {
        for ('0'..'9' + 1) |i| s[i] = true;
        for ('a'..'z' + 1) |i| s[i] = true;
        for ('A'..'Z' + 1) |i| s[i] = true;
        s[@intCast('_')] = true;
        negated = c == 'W';
    } else {
        s[@intCast('\t')] = true;
        s[@intCast('\n')] = true;
        s[11] = true;
        s[12] = true;
        s[@intCast('\r')] = true;
        s[@intCast(' ')] = true;
        negated = c == 'S';
    }
    if (negated) setNegate(&s);
    return s;
}

fn setNegate(s: *CharSet) void {
    for (0..256) |i| s[i] = !s[i];
}

fn isShorthand(c: u8) bool {
    return c == 'd' or c == 'D' or c == 'w' or c == 'W' or c == 's' or c == 'S';
}

fn isHex(c: u8, value: *u8) bool {
    if (c >= '0' and c <= '9') {
        value.* = c - '0';
        return true;
    }
    if (c >= 'a' and c <= 'f') {
        value.* = c - 'a' + 10;
        return true;
    }
    if (c >= 'A' and c <= 'F') {
        value.* = c - 'A' + 10;
        return true;
    }
    return false;
}

fn unescapeChar(c: u8) u8 {
    return switch (c) {
        'n' => '\n',
        'r' => '\r',
        't' => '\t',
        else => c,
    };
}

const ClassItem = struct {
    is_set: bool = false,
    code: u8 = 0,
    set: CharSet = undefined,
};

const Parser = struct {
    allocator: std.mem.Allocator,
    pattern: []const u8,
    pos: usize = 0,

    fn parseClassItem(self: *Parser) ClassItem {
        var item = ClassItem{};
        if (self.pos >= self.pattern.len) {
            item.code = ']';
            return item;
        }
        const c = self.pattern[self.pos];
        if (c == '\\' and self.pos + 1 < self.pattern.len) {
            self.pos += 1;
            const esc = self.pattern[self.pos];
            self.pos += 1;
            if (isShorthand(esc)) {
                item.is_set = true;
                item.set = setShorthand(esc);
                return item;
            }
            if (esc == 'x' and self.pos + 1 < self.pattern.len) {
                var hi: u8 = 0;
                var lo: u8 = 0;
                if (isHex(self.pattern[self.pos], &hi) and isHex(self.pattern[self.pos + 1], &lo)) {
                    item.code = hi * 16 + lo;
                    self.pos += 2;
                    return item;
                }
            }
            item.code = unescapeChar(esc);
            return item;
        }
        self.pos += 1;
        item.code = c;
        return item;
    }

    fn classAddItem(set: *CharSet, item: ClassItem) void {
        if (item.is_set) {
            for (0..256) |i| {
                if (item.set[i]) set[i] = true;
            }
        } else {
            set[item.code] = true;
        }
    }

    fn parseClass(self: *Parser) std.mem.Allocator.Error!*Node {
        self.pos += 1; // '['
        var negated = false;
        if (self.pos < self.pattern.len and self.pattern[self.pos] == '^') {
            negated = true;
            self.pos += 1;
        }
        var set = emptySet();
        var first_member = true;
        while (self.pos < self.pattern.len) {
            if (self.pattern[self.pos] == ']' and !first_member) {
                self.pos += 1;
                break;
            }
            const first = self.parseClassItem();
            if (!first.is_set and self.pos + 1 < self.pattern.len and
                self.pattern[self.pos] == '-' and self.pattern[self.pos + 1] != ']')
            {
                self.pos += 1;
                const second = self.parseClassItem();
                if (!second.is_set) {
                    var low: usize = first.code;
                    var high: usize = second.code;
                    if (low > high) {
                        const tmp = low;
                        low = high;
                        high = tmp;
                    }
                    while (low <= high) : (low += 1) {
                        set[low] = true;
                    }
                } else {
                    classAddItem(&set, first);
                    classAddItem(&set, second);
                }
            } else {
                classAddItem(&set, first);
            }
            first_member = false;
        }
        if (negated) setNegate(&set);
        const n = try newNode(self.allocator, .set);
        n.set = set;
        return n;
    }

    fn parseEscapeNode(self: *Parser) std.mem.Allocator.Error!*Node {
        if (self.pos >= self.pattern.len) {
            const n = try newNode(self.allocator, .set);
            n.set = setSingle('\\');
            return n;
        }
        const c = self.pattern[self.pos];
        self.pos += 1;
        if (isShorthand(c)) {
            const n = try newNode(self.allocator, .set);
            n.set = setShorthand(c);
            return n;
        }
        var code = unescapeChar(c);
        if (c == 'x' and self.pos + 1 < self.pattern.len) {
            var hi: u8 = 0;
            var lo: u8 = 0;
            if (isHex(self.pattern[self.pos], &hi) and isHex(self.pattern[self.pos + 1], &lo)) {
                code = hi * 16 + lo;
                self.pos += 2;
            }
        }
        const n = try newNode(self.allocator, .set);
        n.set = setSingle(code);
        return n;
    }

    const BraceResult = struct {
        valid: bool = false,
        minimum: usize = 0,
        maximum: ?usize = null,
        next_pos: usize = 0,
    };

    fn parseBraces(self: *Parser) BraceResult {
        var result = BraceResult{ .next_pos = self.pos };
        var pos = self.pos + 1;
        if (pos >= self.pattern.len) return result;
        var minimum: usize = 0;
        var has_minimum = false;
        while (pos < self.pattern.len and self.pattern[pos] >= '0' and self.pattern[pos] <= '9') {
            minimum = minimum * 10 + (self.pattern[pos] - '0');
            has_minimum = true;
            pos += 1;
        }
        if (!has_minimum) return result;
        if (pos < self.pattern.len and self.pattern[pos] == '}') {
            result.valid = true;
            result.minimum = minimum;
            result.maximum = minimum;
            result.next_pos = pos + 1;
            return result;
        }
        if (pos >= self.pattern.len or self.pattern[pos] != ',') return result;
        pos += 1;
        if (pos < self.pattern.len and self.pattern[pos] == '}') {
            result.valid = true;
            result.minimum = minimum;
            result.maximum = null;
            result.next_pos = pos + 1;
            return result;
        }
        var maximum: usize = 0;
        var has_maximum = false;
        while (pos < self.pattern.len and self.pattern[pos] >= '0' and self.pattern[pos] <= '9') {
            maximum = maximum * 10 + (self.pattern[pos] - '0');
            has_maximum = true;
            pos += 1;
        }
        if (has_maximum and pos < self.pattern.len and self.pattern[pos] == '}') {
            if (maximum < minimum) maximum = minimum;
            result.valid = true;
            result.minimum = minimum;
            result.maximum = maximum;
            result.next_pos = pos + 1;
        }
        return result;
    }

    fn parseAtom(self: *Parser) std.mem.Allocator.Error!*Node {
        const c = self.pattern[self.pos];
        if (c == '(') {
            self.pos += 1;
            const inner = try self.parseAlternation();
            if (self.pos < self.pattern.len and self.pattern[self.pos] == ')') self.pos += 1;
            return inner;
        }
        if (c == '[') return self.parseClass();
        if (c == '.') {
            self.pos += 1;
            const n = try newNode(self.allocator, .set);
            n.set = setDot();
            return n;
        }
        if (c == '^') {
            self.pos += 1;
            return try newNode(self.allocator, .bol);
        }
        if (c == '$') {
            self.pos += 1;
            return try newNode(self.allocator, .eol);
        }
        if (c == '\\') {
            self.pos += 1;
            return self.parseEscapeNode();
        }
        self.pos += 1;
        const n = try newNode(self.allocator, .set);
        n.set = setSingle(c);
        return n;
    }

    fn parseSequence(self: *Parser) std.mem.Allocator.Error!*Node {
        var items: std.ArrayList(*Node) = .empty;
        defer items.deinit(self.allocator);
        while (self.pos < self.pattern.len) {
            const c = self.pattern[self.pos];
            if (c == '|' or c == ')') break;
            var atom = try self.parseAtom();
            if (self.pos < self.pattern.len) {
                const q = self.pattern[self.pos];
                if (q == '*') {
                    self.pos += 1;
                    atom = try nodeRepeat(self.allocator, atom, 0, null);
                } else if (q == '+') {
                    self.pos += 1;
                    atom = try nodeRepeat(self.allocator, atom, 1, null);
                } else if (q == '?') {
                    self.pos += 1;
                    atom = try nodeRepeat(self.allocator, atom, 0, 1);
                } else if (q == '{') {
                    const braces = self.parseBraces();
                    if (braces.valid) {
                        atom = try nodeRepeat(self.allocator, atom, braces.minimum, braces.maximum);
                        self.pos = braces.next_pos;
                    }
                }
            }
            try items.append(self.allocator, atom);
        }
        return nodeList(self.allocator, .concat, items.items);
    }

    fn parseAlternation(self: *Parser) std.mem.Allocator.Error!*Node {
        var items: std.ArrayList(*Node) = .empty;
        defer items.deinit(self.allocator);
        const first = try self.parseSequence();
        try items.append(self.allocator, first);
        while (self.pos < self.pattern.len and self.pattern[self.pos] == '|') {
            self.pos += 1;
            const branch = try self.parseSequence();
            try items.append(self.allocator, branch);
        }
        return nodeList(self.allocator, .alt, items.items);
    }
};

const FirstInfo = struct {
    map: CharSet,
    nullable: bool,
};

fn firstUnion(dst: *CharSet, src: CharSet) void {
    for (0..256) |i| dst[i] = dst[i] or src[i];
}

fn nodeFirst(node: *const Node) FirstInfo {
    var f = FirstInfo{ .map = emptySet(), .nullable = false };
    switch (node.tag) {
        .empty, .bol, .eol => {
            f.nullable = true;
        },
        .set => {
            f.map = node.set;
            f.nullable = false;
        },
        .concat => {
            f.nullable = true;
            for (node.kids) |kid| {
                if (!f.nullable) break;
                const child = nodeFirst(kid);
                firstUnion(&f.map, child.map);
                if (!child.nullable) f.nullable = false;
            }
        },
        .alt => {
            f.nullable = false;
            for (node.kids) |kid| {
                const child = nodeFirst(kid);
                firstUnion(&f.map, child.map);
                if (child.nullable) f.nullable = true;
            }
        },
        .repeat => {
            const child = nodeFirst(node.child.?);
            f = child;
            if (node.min == 0) f.nullable = true;
        },
    }
    return f;
}

const Op = enum { match, char, star, split, jump, bol, eol, mark, check };

const Inst = struct {
    op: Op,
    set: CharSet = undefined,
    a: usize = 0,
    b: usize = 0,
    loop_id: usize = 0,
};

const Program = struct {
    code: []Inst = &.{},
    first: CharSet = undefined,
    nullable: bool = false,
    next_loop: usize = 0,

    fn deinit(self: *Program, alloc: std.mem.Allocator) void {
        if (self.code.len > 0) alloc.free(self.code);
        self.* = .{};
    }

    fn compile(self: *Program, alloc: std.mem.Allocator, pattern: []const u8) !void {
        var arena = std.heap.ArenaAllocator.init(alloc);
        defer arena.deinit();
        const aa = arena.allocator();
        var parser = Parser{ .allocator = aa, .pattern = pattern };
        const root = try parser.parseAlternation();
        const first = nodeFirst(root);
        var code: std.ArrayList(Inst) = .empty;
        defer code.deinit(alloc);
        var next_loop: usize = 0;
        try compileNode(alloc, &code, &next_loop, root);
        _ = try emit(alloc, &code, .match, emptySet(), 0, 0, 0);
        self.code = try code.toOwnedSlice(alloc);
        self.first = first.map;
        self.nullable = first.nullable;
        self.next_loop = next_loop;
    }
};

fn emit(alloc: std.mem.Allocator, code: *std.ArrayList(Inst), op: Op, set: CharSet, a: usize, b: usize, loop_id: usize) !usize {
    try code.append(alloc, .{ .op = op, .set = set, .a = a, .b = b, .loop_id = loop_id });
    return code.items.len - 1;
}

fn compileNode(alloc: std.mem.Allocator, code: *std.ArrayList(Inst), next_loop: *usize, node: *const Node) !void {
    const empty = emptySet();
    switch (node.tag) {
        .empty => {},
        .bol => {
            _ = try emit(alloc, code, .bol, empty, 0, 0, 0);
        },
        .eol => {
            _ = try emit(alloc, code, .eol, empty, 0, 0, 0);
        },
        .set => {
            _ = try emit(alloc, code, .char, node.set, 0, 0, 0);
        },
        .concat => {
            for (node.kids) |kid| try compileNode(alloc, code, next_loop, kid);
        },
        .alt => {
            var jumps: std.ArrayList(usize) = .empty;
            defer jumps.deinit(alloc);
            for (node.kids, 0..) |kid, i| {
                if (i + 1 < node.kids.len) {
                    const split_pc = try emit(alloc, code, .split, empty, 0, 0, 0);
                    code.items[split_pc].a = code.items.len;
                    try compileNode(alloc, code, next_loop, kid);
                    const jump_pc = try emit(alloc, code, .jump, empty, 0, 0, 0);
                    try jumps.append(alloc, jump_pc);
                    code.items[split_pc].b = code.items.len;
                } else {
                    try compileNode(alloc, code, next_loop, kid);
                }
            }
            const end_pc = code.items.len;
            for (jumps.items) |jump_pc| code.items[jump_pc].a = end_pc;
        },
        .repeat => {
            var copied: usize = 0;
            while (copied < node.min) : (copied += 1) {
                try compileNode(alloc, code, next_loop, node.child.?);
            }
            if (node.max == null) {
                if (node.child.?.tag == .set) {
                    _ = try emit(alloc, code, .star, node.child.?.set, 0, 0, 0);
                } else {
                    const loop_id = next_loop.*;
                    next_loop.* += 1;
                    const loop_start = code.items.len;
                    const split_pc = try emit(alloc, code, .split, empty, 0, 0, 0);
                    code.items[split_pc].a = loop_start + 1;
                    _ = try emit(alloc, code, .mark, empty, 0, 0, loop_id);
                    try compileNode(alloc, code, next_loop, node.child.?);
                    _ = try emit(alloc, code, .check, empty, 0, 0, loop_id);
                    _ = try emit(alloc, code, .jump, empty, loop_start, 0, 0);
                    code.items[split_pc].b = code.items.len;
                }
            } else {
                var k = node.min;
                while (k < node.max.?) : (k += 1) {
                    const split_pc = try emit(alloc, code, .split, empty, 0, 0, 0);
                    code.items[split_pc].a = code.items.len;
                    try compileNode(alloc, code, next_loop, node.child.?);
                    code.items[split_pc].b = code.items.len;
                }
            }
        },
    }
}

const Frame = struct {
    kind: u8,
    pc: usize,
    pos: usize,
    aux: usize,
    trail: usize,
};

const Trail = struct {
    loop_id: usize,
    old: usize,
};

const Matcher = struct {
    frames: std.ArrayList(Frame) = .empty,
    trail: std.ArrayList(Trail) = .empty,
    loop_pos: []usize = &.{},

    fn init(alloc: std.mem.Allocator, loop_count: usize) !Matcher {
        var m = Matcher{};
        if (loop_count > 0) {
            m.loop_pos = try alloc.alloc(usize, loop_count);
            @memset(m.loop_pos, 0);
        }
        return m;
    }

    fn deinit(self: *Matcher, alloc: std.mem.Allocator) void {
        self.frames.deinit(alloc);
        self.trail.deinit(alloc);
        if (self.loop_pos.len > 0) alloc.free(self.loop_pos);
        self.* = .{};
    }

    fn matchFrom(self: *Matcher, alloc: std.mem.Allocator, prog: *const Program, text: []const u8, start: usize) !?usize {
        while (self.trail.items.len > 0) {
            const t = self.trail.pop().?;
            self.loop_pos[t.loop_id] = t.old;
        }
        self.frames.clearRetainingCapacity();
        var pc: usize = 0;
        var pos: usize = start;
        while (true) {
            var failed = false;
            while (!failed) {
                const inst = &prog.code[pc];
                switch (inst.op) {
                    .match => return pos,
                    .char => {
                        if (pos < text.len and inst.set[text[pos]]) {
                            pos += 1;
                            pc += 1;
                        } else {
                            failed = true;
                        }
                    },
                    .star => {
                        const run_start = pos;
                        while (pos < text.len and inst.set[text[pos]]) pos += 1;
                        if (pos > run_start) {
                            try self.frames.append(alloc, .{ .kind = 1, .pc = pc + 1, .pos = pos - 1, .aux = run_start, .trail = self.trail.items.len });
                        }
                        pc += 1;
                    },
                    .split => {
                        try self.frames.append(alloc, .{ .kind = 0, .pc = inst.b, .pos = pos, .aux = 0, .trail = self.trail.items.len });
                        pc = inst.a;
                    },
                    .jump => {
                        pc = inst.a;
                    },
                    .bol => {
                        if (pos == 0) pc += 1 else failed = true;
                    },
                    .eol => {
                        if (pos == text.len) pc += 1 else failed = true;
                    },
                    .mark => {
                        try self.trail.append(alloc, .{ .loop_id = inst.loop_id, .old = self.loop_pos[inst.loop_id] });
                        self.loop_pos[inst.loop_id] = pos;
                        pc += 1;
                    },
                    .check => {
                        if (pos == self.loop_pos[inst.loop_id]) {
                            failed = true;
                        } else {
                            pc += 1;
                        }
                    },
                }
            }
            var found = false;
            var next_pc: usize = 0;
            var next_pos: usize = 0;
            while (self.frames.items.len > 0 and !found) {
                const frame = self.frames.pop().?;
                while (self.trail.items.len > frame.trail) {
                    const t = self.trail.pop().?;
                    self.loop_pos[t.loop_id] = t.old;
                }
                if (frame.kind == 0) {
                    next_pc = frame.pc;
                    next_pos = frame.pos;
                    found = true;
                } else if (frame.pos >= frame.aux) {
                    if (frame.pos > frame.aux) {
                        try self.frames.append(alloc, .{ .kind = 1, .pc = frame.pc, .pos = frame.pos - 1, .aux = frame.aux, .trail = frame.trail });
                    }
                    next_pc = frame.pc;
                    next_pos = frame.pos;
                    found = true;
                }
            }
            if (!found) return null;
            pc = next_pc;
            pos = next_pos;
        }
    }
};

fn shouldTry(prog: *const Program, text: []const u8, pos: usize) bool {
    if (prog.nullable) return true;
    if (pos >= text.len) return false;
    return prog.first[text[pos]];
}

fn countMatches(alloc: std.mem.Allocator, pattern: []const u8, text: []const u8) !usize {
    var prog = Program{};
    defer prog.deinit(alloc);
    try prog.compile(alloc, pattern);
    var matcher = try Matcher.init(alloc, prog.next_loop);
    defer matcher.deinit(alloc);
    var count: usize = 0;
    var pos: usize = 0;
    while (pos <= text.len) {
        if (shouldTry(&prog, text, pos)) {
            const maybe_end = try matcher.matchFrom(alloc, &prog, text, pos);
            if (maybe_end) |end| {
                count += 1;
                if (end > pos) {
                    pos = end;
                    continue;
                }
            }
        }
        pos += 1;
    }
    return count;
}

fn replaceAll(alloc: std.mem.Allocator, pattern: []const u8, text: []const u8, replacement: []const u8) ![]u8 {
    var prog = Program{};
    defer prog.deinit(alloc);
    try prog.compile(alloc, pattern);
    var matcher = try Matcher.init(alloc, prog.next_loop);
    defer matcher.deinit(alloc);
    var out: std.ArrayList(u8) = .empty;
    errdefer out.deinit(alloc);
    var pos: usize = 0;
    var last: usize = 0;
    while (pos <= text.len) {
        if (shouldTry(&prog, text, pos)) {
            const maybe_end = try matcher.matchFrom(alloc, &prog, text, pos);
            if (maybe_end) |end| {
                if (pos > last) try out.appendSlice(alloc, text[last..pos]);
                try out.appendSlice(alloc, replacement);
                if (end > pos) {
                    last = end;
                    pos = end;
                } else {
                    last = pos;
                    pos += 1;
                }
                continue;
            }
        }
        pos += 1;
    }
    if (last < text.len) try out.appendSlice(alloc, text[last..]);
    return out.toOwnedSlice(alloc);
}

pub fn main(init: std.process.Init) !void {
    const alloc = init.gpa;
    const patterns = [_][]const u8{
        "agggtaaa|tttaccct",
        "[cgt]gggtaaa|tttaccc[acg]",
        "a[act]ggtaaa|tttacc[agt]t",
        "ag[act]gtaaa|tttac[agt]ct",
        "agg[act]taaa|ttta[agt]cct",
        "aggg[acg]aaa|ttt[cgt]ccct",
        "agggt[cgt]aa|tt[acg]accct",
        "agggta[cgt]a|t[acg]taccct",
        "agggtaa[cgt]|[acg]ttaccct",
    };
    const MagicStep = struct { pattern: []const u8, replacement: []const u8 };
    const magic_steps = [_]MagicStep{
        .{ .pattern = "tHa[Nt]", .replacement = "<4>" },
        .{ .pattern = "aND|caN|Ha[DS]|WaS", .replacement = "<3>" },
        .{ .pattern = "a[NSt]|BY", .replacement = "<2>" },
        .{ .pattern = "<[^>]*>", .replacement = "|" },
        .{ .pattern = "\\|[^|][^|]*\\|", .replacement = "-" },
    };

    var in_buf: [1 << 16]u8 = undefined;
    var r = std.Io.File.stdin().readerStreaming(init.io, &in_buf);
    const input = &r.interface;

    var raw: std.ArrayList(u8) = .empty;
    defer raw.deinit(alloc);
    var chunk: [1 << 16]u8 = undefined;
    while (true) {
        const got = try input.readSliceShort(&chunk);
        if (got == 0) break;
        try raw.appendSlice(alloc, chunk[0..got]);
    }
    const raw_length = raw.items.len;

    var current = try replaceAll(alloc, ">[^\n]*\n|\n", raw.items, "");
    defer alloc.free(current);
    const sequence_length = current.len;

    var counts: [9]usize = undefined;
    for (patterns, 0..) |pattern, i| {
        counts[i] = try countMatches(alloc, pattern, current);
    }
    for (magic_steps) |step| {
        const next = try replaceAll(alloc, step.pattern, current, step.replacement);
        alloc.free(current);
        current = next;
    }

    var out_buf: [1 << 16]u8 = undefined;
    var w = std.Io.File.stdout().writerStreaming(init.io, &out_buf);
    const out = &w.interface;
    for (patterns, 0..) |pattern, i| {
        try out.print("{s} {d}\n", .{ pattern, counts[i] });
    }
    try out.print("\n{d}\n{d}\n{d}\n", .{ raw_length, sequence_length, current.len });
    try out.flush();
}
