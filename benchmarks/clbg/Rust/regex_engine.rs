// Self-contained general byte-oriented regular-expression engine.
//
// The pattern is parsed to an AST, compiled to a bytecode program, and run by
// a greedy backtracking virtual machine.  Supported syntax includes literals
// and escapes, '.', character classes with negation and ranges, the ASCII
// shorthands \d \D \w \W \s \S, anchors ^ and $, grouping, alternation, and
// the greedy quantifiers * + ? {m} {m,} {m,n}.  It does not implement
// backreferences, lookaround, lazy quantifiers, or capture extraction.

#[derive(Clone, Copy)]
struct CharSet([bool; 256]);

impl CharSet {
    fn empty() -> Self {
        CharSet([false; 256])
    }

    fn single(byte: u8) -> Self {
        let mut set = CharSet::empty();
        set.0[byte as usize] = true;
        set
    }

    fn dot() -> Self {
        let mut set = CharSet([true; 256]);
        set.0[b'\n' as usize] = false;
        set
    }

    fn shorthand(code: u8) -> Self {
        let mut set = CharSet::empty();
        let negated = match code {
            b'd' | b'D' => {
                for byte in b'0'..=b'9' {
                    set.0[byte as usize] = true;
                }
                code == b'D'
            }
            b'w' | b'W' => {
                for byte in b'0'..=b'9' {
                    set.0[byte as usize] = true;
                }
                for byte in b'a'..=b'z' {
                    set.0[byte as usize] = true;
                }
                for byte in b'A'..=b'Z' {
                    set.0[byte as usize] = true;
                }
                set.0[b'_' as usize] = true;
                code == b'W'
            }
            _ => {
                set.0[b'\t' as usize] = true;
                set.0[b'\n' as usize] = true;
                set.0[11] = true;
                set.0[12] = true;
                set.0[b'\r' as usize] = true;
                set.0[b' ' as usize] = true;
                code == b'S'
            }
        };
        if negated {
            set.negate();
        }
        set
    }

    fn negate(&mut self) {
        for entry in self.0.iter_mut() {
            *entry = !*entry;
        }
    }

    fn add(&mut self, other: &CharSet) {
        for i in 0..256 {
            self.0[i] = self.0[i] || other.0[i];
        }
    }
}

fn is_shorthand(code: u8) -> bool {
    matches!(code, b'd' | b'D' | b'w' | b'W' | b's' | b'S')
}

fn hex_value(code: u8) -> Option<u8> {
    match code {
        b'0'..=b'9' => Some(code - b'0'),
        b'a'..=b'f' => Some(code - b'a' + 10),
        b'A'..=b'F' => Some(code - b'A' + 10),
        _ => None,
    }
}

fn unescape_char(code: u8) -> u8 {
    match code {
        b'n' => b'\n',
        b'r' => b'\r',
        b't' => b'\t',
        _ => code,
    }
}

enum Node {
    Empty,
    Set(CharSet),
    Concat(Vec<usize>),
    Alt(Vec<usize>),
    Repeat {
        child: usize,
        min: usize,
        max: Option<usize>,
    },
    Bol,
    Eol,
}

enum ClassItem {
    Code(u8),
    Set(CharSet),
}

struct Parser<'a> {
    pattern: &'a [u8],
    pos: usize,
    nodes: Vec<Node>,
}

impl<'a> Parser<'a> {
    fn new(pattern: &'a [u8]) -> Self {
        Parser {
            pattern,
            pos: 0,
            nodes: Vec::new(),
        }
    }

    fn add_node(&mut self, node: Node) -> usize {
        let id = self.nodes.len();
        self.nodes.push(node);
        id
    }

    fn add_list(&mut self, concat: bool, items: Vec<usize>) -> usize {
        if items.is_empty() {
            return self.add_node(Node::Empty);
        }
        if items.len() == 1 {
            return items[0];
        }
        self.add_node(if concat {
            Node::Concat(items)
        } else {
            Node::Alt(items)
        })
    }

    fn add_repeat(&mut self, child: usize, min: usize, max: Option<usize>) -> usize {
        if max == Some(0) {
            return self.add_node(Node::Empty);
        }
        if min == 1 && max == Some(1) {
            return child;
        }
        self.add_node(Node::Repeat { child, min, max })
    }

    fn parse_class_item(&mut self) -> ClassItem {
        if self.pos >= self.pattern.len() {
            return ClassItem::Code(b']');
        }
        let byte = self.pattern[self.pos];
        if byte == b'\\' && self.pos + 1 < self.pattern.len() {
            self.pos += 1;
            return self.read_escape();
        }
        self.pos += 1;
        ClassItem::Code(byte)
    }

    fn read_escape(&mut self) -> ClassItem {
        if self.pos >= self.pattern.len() {
            return ClassItem::Code(b'\\');
        }
        let code = self.pattern[self.pos];
        self.pos += 1;
        if is_shorthand(code) {
            return ClassItem::Set(CharSet::shorthand(code));
        }
        let mut literal = unescape_char(code);
        if code == b'x' && self.pos + 1 < self.pattern.len() {
            if let (Some(hi), Some(lo)) = (
                hex_value(self.pattern[self.pos]),
                hex_value(self.pattern[self.pos + 1]),
            ) {
                literal = hi * 16 + lo;
                self.pos += 2;
            }
        }
        ClassItem::Code(literal)
    }

    fn parse_class(&mut self) -> usize {
        self.pos += 1; // '['
        let mut negated = false;
        if self.pos < self.pattern.len() && self.pattern[self.pos] == b'^' {
            negated = true;
            self.pos += 1;
        }
        let mut set = CharSet::empty();
        let mut first_member = true;
        loop {
            if self.pos >= self.pattern.len() {
                break;
            }
            if self.pattern[self.pos] == b']' && !first_member {
                self.pos += 1;
                break;
            }
            let first = self.parse_class_item();
            match first {
                ClassItem::Code(first_code)
                    if self.pos + 1 < self.pattern.len()
                        && self.pattern[self.pos] == b'-'
                        && self.pattern[self.pos + 1] != b']' =>
                {
                    self.pos += 1;
                    let second = self.parse_class_item();
                    match second {
                        ClassItem::Code(second_code) => {
                            let low = first_code.min(second_code) as usize;
                            let high = first_code.max(second_code) as usize;
                            for entry in set.0.iter_mut().take(high + 1).skip(low) {
                                *entry = true;
                            }
                        }
                        ClassItem::Set(second_set) => {
                            set.0[first_code as usize] = true;
                            set.add(&second_set);
                        }
                    }
                }
                ClassItem::Code(code) => {
                    set.0[code as usize] = true;
                }
                ClassItem::Set(item_set) => {
                    set.add(&item_set);
                }
            }
            first_member = false;
        }
        if negated {
            set.negate();
        }
        self.add_node(Node::Set(set))
    }

    fn parse_escape_node(&mut self) -> usize {
        let item = self.read_escape();
        match item {
            ClassItem::Code(code) => self.add_node(Node::Set(CharSet::single(code))),
            ClassItem::Set(set) => self.add_node(Node::Set(set)),
        }
    }

    fn parse_braces(&self) -> Option<(usize, Option<usize>, usize)> {
        let mut pos = self.pos + 1;
        if pos >= self.pattern.len() {
            return None;
        }
        let mut minimum: usize = 0;
        let mut has_minimum = false;
        while pos < self.pattern.len() && self.pattern[pos].is_ascii_digit() {
            minimum = minimum
                .saturating_mul(10)
                .saturating_add((self.pattern[pos] - b'0') as usize);
            has_minimum = true;
            pos += 1;
        }
        if !has_minimum {
            return None;
        }
        if pos < self.pattern.len() && self.pattern[pos] == b'}' {
            return Some((minimum, Some(minimum), pos + 1));
        }
        if pos >= self.pattern.len() || self.pattern[pos] != b',' {
            return None;
        }
        pos += 1;
        if pos < self.pattern.len() && self.pattern[pos] == b'}' {
            return Some((minimum, None, pos + 1));
        }
        let mut maximum: usize = 0;
        let mut has_maximum = false;
        while pos < self.pattern.len() && self.pattern[pos].is_ascii_digit() {
            maximum = maximum
                .saturating_mul(10)
                .saturating_add((self.pattern[pos] - b'0') as usize);
            has_maximum = true;
            pos += 1;
        }
        if has_maximum && pos < self.pattern.len() && self.pattern[pos] == b'}' {
            if maximum < minimum {
                maximum = minimum;
            }
            return Some((minimum, Some(maximum), pos + 1));
        }
        None
    }

    fn parse_atom(&mut self) -> usize {
        let byte = self.pattern[self.pos];
        match byte {
            b'(' => {
                self.pos += 1;
                let inner = self.parse_alternation();
                if self.pos < self.pattern.len() && self.pattern[self.pos] == b')' {
                    self.pos += 1;
                }
                inner
            }
            b'[' => self.parse_class(),
            b'.' => {
                self.pos += 1;
                self.add_node(Node::Set(CharSet::dot()))
            }
            b'^' => {
                self.pos += 1;
                self.add_node(Node::Bol)
            }
            b'$' => {
                self.pos += 1;
                self.add_node(Node::Eol)
            }
            b'\\' => {
                self.pos += 1;
                self.parse_escape_node()
            }
            _ => {
                self.pos += 1;
                self.add_node(Node::Set(CharSet::single(byte)))
            }
        }
    }

    fn parse_sequence(&mut self) -> usize {
        let mut items = Vec::new();
        while self.pos < self.pattern.len() {
            let byte = self.pattern[self.pos];
            if byte == b'|' || byte == b')' {
                break;
            }
            let mut atom = self.parse_atom();
            if self.pos < self.pattern.len() {
                let quantifier = self.pattern[self.pos];
                match quantifier {
                    b'*' => {
                        self.pos += 1;
                        atom = self.add_repeat(atom, 0, None);
                    }
                    b'+' => {
                        self.pos += 1;
                        atom = self.add_repeat(atom, 1, None);
                    }
                    b'?' => {
                        self.pos += 1;
                        atom = self.add_repeat(atom, 0, Some(1));
                    }
                    b'{' => {
                        if let Some((minimum, maximum, next_pos)) = self.parse_braces() {
                            self.pos = next_pos;
                            atom = self.add_repeat(atom, minimum, maximum);
                        }
                    }
                    _ => {}
                }
            }
            items.push(atom);
        }
        self.add_list(true, items)
    }

    fn parse_alternation(&mut self) -> usize {
        let first = self.parse_sequence();
        let mut items = vec![first];
        while self.pos < self.pattern.len() && self.pattern[self.pos] == b'|' {
            self.pos += 1;
            items.push(self.parse_sequence());
        }
        self.add_list(false, items)
    }
}

fn node_first(nodes: &[Node], index: usize) -> (CharSet, bool) {
    match &nodes[index] {
        Node::Empty | Node::Bol | Node::Eol => (CharSet::empty(), true),
        Node::Set(set) => (*set, false),
        Node::Concat(kids) => {
            let mut map = CharSet::empty();
            let mut nullable = true;
            for &kid in kids {
                if !nullable {
                    break;
                }
                let (child_map, child_nullable) = node_first(nodes, kid);
                map.add(&child_map);
                if !child_nullable {
                    nullable = false;
                }
            }
            (map, nullable)
        }
        Node::Alt(kids) => {
            let mut map = CharSet::empty();
            let mut nullable = false;
            for &kid in kids {
                let (child_map, child_nullable) = node_first(nodes, kid);
                map.add(&child_map);
                if child_nullable {
                    nullable = true;
                }
            }
            (map, nullable)
        }
        Node::Repeat { child, min, .. } => {
            let (map, child_nullable) = node_first(nodes, *child);
            let nullable = child_nullable || *min == 0;
            (map, nullable)
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Op {
    Match,
    Char,
    Star,
    Split,
    Jump,
    Bol,
    Eol,
    Mark,
    Check,
}

#[derive(Clone, Copy)]
struct Inst {
    op: Op,
    set: CharSet,
    a: usize,
    b: usize,
    loop_id: usize,
}

struct Regex {
    code: Vec<Inst>,
    first: CharSet,
    nullable: bool,
    loop_count: usize,
}

fn emit(
    code: &mut Vec<Inst>,
    op: Op,
    set: CharSet,
    a: usize,
    b: usize,
    loop_id: usize,
) -> usize {
    code.push(Inst {
        op,
        set,
        a,
        b,
        loop_id,
    });
    code.len() - 1
}

fn compile_node(
    nodes: &[Node],
    index: usize,
    code: &mut Vec<Inst>,
    next_loop: &mut usize,
) {
    let empty = CharSet::empty();
    match &nodes[index] {
        Node::Empty => {}
        Node::Bol => {
            emit(code, Op::Bol, empty, 0, 0, 0);
        }
        Node::Eol => {
            emit(code, Op::Eol, empty, 0, 0, 0);
        }
        Node::Set(set) => {
            emit(code, Op::Char, *set, 0, 0, 0);
        }
        Node::Concat(kids) => {
            for &kid in kids {
                compile_node(nodes, kid, code, next_loop);
            }
        }
        Node::Alt(kids) => {
            let mut jumps = Vec::new();
            for (i, &kid) in kids.iter().enumerate() {
                if i + 1 < kids.len() {
                    let split_pc = emit(code, Op::Split, empty, 0, 0, 0);
                    code[split_pc].a = code.len();
                    compile_node(nodes, kid, code, next_loop);
                    let jump_pc = emit(code, Op::Jump, empty, 0, 0, 0);
                    jumps.push(jump_pc);
                    code[split_pc].b = code.len();
                } else {
                    compile_node(nodes, kid, code, next_loop);
                }
            }
            let end_pc = code.len();
            for jump_pc in jumps {
                code[jump_pc].a = end_pc;
            }
        }
        Node::Repeat { child, min, max } => {
            let min = *min;
            let max = *max;
            let mut copied = 0;
            while copied < min {
                compile_node(nodes, *child, code, next_loop);
                copied += 1;
            }
            match max {
                None => {
                    if let Node::Set(set) = &nodes[*child] {
                        emit(code, Op::Star, *set, 0, 0, 0);
                    } else {
                        let loop_id = *next_loop;
                        *next_loop += 1;
                        let loop_start = code.len();
                        let split_pc = emit(code, Op::Split, empty, 0, 0, 0);
                        code[split_pc].a = loop_start + 1;
                        emit(code, Op::Mark, empty, 0, 0, loop_id);
                        compile_node(nodes, *child, code, next_loop);
                        emit(code, Op::Check, empty, 0, 0, loop_id);
                        emit(code, Op::Jump, empty, loop_start, 0, 0);
                        code[split_pc].b = code.len();
                    }
                }
                Some(max) => {
                    let mut k = min;
                    while k < max {
                        let split_pc = emit(code, Op::Split, empty, 0, 0, 0);
                        code[split_pc].a = code.len();
                        compile_node(nodes, *child, code, next_loop);
                        code[split_pc].b = code.len();
                        k += 1;
                    }
                }
            }
        }
    }
}

impl Regex {
    fn compile(pattern: &[u8]) -> Self {
        let mut parser = Parser::new(pattern);
        let root = parser.parse_alternation();
        let (first, nullable) = node_first(&parser.nodes, root);
        let mut code = Vec::new();
        let mut next_loop = 0usize;
        compile_node(&parser.nodes, root, &mut code, &mut next_loop);
        emit(&mut code, Op::Match, CharSet::empty(), 0, 0, 0);
        Regex {
            code,
            first,
            nullable,
            loop_count: next_loop,
        }
    }

    fn should_try(&self, text: &[u8], pos: usize) -> bool {
        if self.nullable {
            return true;
        }
        if pos >= text.len() {
            return false;
        }
        self.first.0[text[pos] as usize]
    }
}

#[derive(Clone, Copy)]
struct Frame {
    kind: u8,
    pc: usize,
    pos: usize,
    aux: usize,
    trail: usize,
}

struct Matcher {
    frames: Vec<Frame>,
    loop_pos: Vec<usize>,
    trail: Vec<(usize, usize)>,
}

impl Matcher {
    fn new(loop_count: usize) -> Self {
        Matcher {
            frames: Vec::new(),
            loop_pos: vec![0; loop_count],
            trail: Vec::new(),
        }
    }

    fn match_from(&mut self, prog: &Regex, text: &[u8], start: usize) -> Option<usize> {
        while let Some((id, old)) = self.trail.pop() {
            self.loop_pos[id] = old;
        }
        self.frames.clear();
        let mut pc = 0usize;
        let mut pos = start;
        loop {
            let mut failed = false;
            while !failed {
                let inst = &prog.code[pc];
                match inst.op {
                    Op::Match => return Some(pos),
                    Op::Char => {
                        if pos < text.len() && inst.set.0[text[pos] as usize] {
                            pos += 1;
                            pc += 1;
                        } else {
                            failed = true;
                        }
                    }
                    Op::Star => {
                        let run_start = pos;
                        while pos < text.len() && inst.set.0[text[pos] as usize] {
                            pos += 1;
                        }
                        if pos > run_start {
                            self.frames.push(Frame {
                                kind: 1,
                                pc: pc + 1,
                                pos: pos - 1,
                                aux: run_start,
                                trail: self.trail.len(),
                            });
                        }
                        pc += 1;
                    }
                    Op::Split => {
                        self.frames.push(Frame {
                            kind: 0,
                            pc: inst.b,
                            pos,
                            aux: 0,
                            trail: self.trail.len(),
                        });
                        pc = inst.a;
                    }
                    Op::Jump => {
                        pc = inst.a;
                    }
                    Op::Bol => {
                        if pos == 0 {
                            pc += 1;
                        } else {
                            failed = true;
                        }
                    }
                    Op::Eol => {
                        if pos == text.len() {
                            pc += 1;
                        } else {
                            failed = true;
                        }
                    }
                    Op::Mark => {
                        let old = self.loop_pos[inst.loop_id];
                        self.trail.push((inst.loop_id, old));
                        self.loop_pos[inst.loop_id] = pos;
                        pc += 1;
                    }
                    Op::Check => {
                        if pos == self.loop_pos[inst.loop_id] {
                            failed = true;
                        } else {
                            pc += 1;
                        }
                    }
                }
            }

            let mut found = false;
            let mut next_pc = 0usize;
            let mut next_pos = 0usize;
            while let Some(frame) = self.frames.pop() {
                while self.trail.len() > frame.trail {
                    let (id, old) = self.trail.pop().unwrap();
                    self.loop_pos[id] = old;
                }
                if frame.kind == 0 {
                    next_pc = frame.pc;
                    next_pos = frame.pos;
                    found = true;
                    break;
                } else if frame.pos >= frame.aux {
                    if frame.pos > frame.aux {
                        self.frames.push(Frame {
                            kind: 1,
                            pc: frame.pc,
                            pos: frame.pos - 1,
                            aux: frame.aux,
                            trail: frame.trail,
                        });
                    }
                    next_pc = frame.pc;
                    next_pos = frame.pos;
                    found = true;
                    break;
                }
            }
            if !found {
                return None;
            }
            pc = next_pc;
            pos = next_pos;
        }
    }
}

fn find_from(
    prog: &Regex,
    matcher: &mut Matcher,
    text: &[u8],
    start: usize,
) -> Option<(usize, usize)> {
    if start > text.len() {
        return None;
    }
    let mut pos = start;
    while pos <= text.len() {
        if prog.should_try(text, pos) {
            if let Some(end) = matcher.match_from(prog, text, pos) {
                return Some((pos, end));
            }
        }
        pos += 1;
    }
    None
}

/// Finds the first leftmost match at or after `start`, returning `(start, end)`.
#[allow(dead_code)]
pub fn find(pattern: &[u8], text: &[u8], start: usize) -> Option<(usize, usize)> {
    let prog = Regex::compile(pattern);
    let mut matcher = Matcher::new(prog.loop_count);
    find_from(&prog, &mut matcher, text, start)
}

#[allow(dead_code)]
pub fn contains(pattern: &[u8], text: &[u8]) -> bool {
    find(pattern, text, 0).is_some()
}

/// Counts non-overlapping leftmost greedy matches.  Zero-length matches
/// advance by one byte to guarantee termination.
pub fn count_matches(pattern: &[u8], text: &[u8]) -> usize {
    let prog = Regex::compile(pattern);
    let mut matcher = Matcher::new(prog.loop_count);
    let mut count = 0usize;
    let mut pos = 0usize;
    while let Some((start, end)) = find_from(&prog, &mut matcher, text, pos) {
        count += 1;
        pos = if end > start { end } else { start + 1 };
    }
    count
}

/// Replaces all non-overlapping leftmost greedy matches with literal bytes.
pub fn replace_all(pattern: &[u8], text: &[u8], replacement: &[u8]) -> Vec<u8> {
    let prog = Regex::compile(pattern);
    let mut matcher = Matcher::new(prog.loop_count);
    let mut out = Vec::with_capacity(text.len());
    let mut pos = 0usize;
    let mut last = 0usize;
    while let Some((start, end)) = find_from(&prog, &mut matcher, text, pos) {
        if start > last {
            out.extend_from_slice(&text[last..start]);
        }
        out.extend_from_slice(replacement);
        if end > start {
            last = end;
            pos = end;
        } else {
            last = start;
            pos = start + 1;
        }
    }
    if last < text.len() {
        out.extend_from_slice(&text[last..]);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn basic_syntax() {
        assert_eq!(count_matches(b"a|bc", b"abc"), 2);
        assert_eq!(count_matches(b"^a.*z$", b"abcz"), 1);
        assert!(!contains(b"^bc", b"abc"));
        assert!(contains(b"[cgt]gggtaaa|tttaccc[acg]", b"cgggtaaa"));
        assert_eq!(replace_all(b"[0-9]+", b"a12b345", b"#"), b"a#b#".to_vec());
        assert_eq!(count_matches(br"\d+", b"x12y345"), 2);
        assert_eq!(count_matches(br"\s+", b"a \t\nb"), 1);
        assert_eq!(count_matches(b"a{2,3}", b"aaaaa"), 2);
        assert_eq!(replace_all(b">[^\n]*\n|\n", b">x\nAC\n>y\nGT\n", b""), b"ACGT".to_vec());
        assert_eq!(count_matches(b"a*", b"bbb"), 4);
        assert_eq!(find(b"b+", b"abbbc", 0), Some((1, 4)));
    }
}
