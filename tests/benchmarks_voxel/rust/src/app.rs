// app.rs — the non-physics kernels: json, anim, ui, particles. Each mirrors
// its C reference exactly (integer-only JSON build/parse; fixed float orders
// elsewhere).
use crate::common::{f64_bits, hash_add, mix64, Kernel};

// ====================================================================== json

const OBJECTS: usize = 2048;
const DOC_BYTES: usize = 1 << 18;
const MAX_NODES: usize = 1 << 15;

const N_NULL: usize = 0;
const N_INT: usize = 1;
const N_STR: usize = 2;
const N_ARRAY: usize = 3;
const N_OBJECT: usize = 4;

struct JDoc {
    doc: Vec<u8>,
}

fn json_setup() -> Box<dyn crate::common::KernelState> {
    let mut doc = Vec::with_capacity(DOC_BYTES);
    doc.push(b'[');
    for i in 0..OBJECTS {
        if i > 0 {
            doc.push(b',');
        }
        doc.push(b'{');
        doc.extend_from_slice(b"\"id\":");
        put_int(&mut doc, i as i64);
        doc.extend_from_slice(b",\"x\":");
        put_int(&mut doc, ((i * 7) % 1000) as i64);
        doc.extend_from_slice(b",\"y\":");
        put_int(&mut doc, ((i * 13) % 997) as i64);
        doc.extend_from_slice(b",\"name\":\"n");
        put_int(&mut doc, (i & 255) as i64);
        doc.extend_from_slice(b"\"}");
    }
    doc.push(b']');
    Box::new(JDoc { doc })
}

fn put_int(buf: &mut Vec<u8>, mut v: i64) {
    if v == 0 {
        buf.push(b'0');
        return;
    }
    let mut tmp = [0u8; 32];
    let mut n = 0;
    while v > 0 {
        tmp[n] = b'0' + (v % 10) as u8;
        n += 1;
        v /= 10;
    }
    while n > 0 {
        n -= 1;
        buf.push(tmp[n]);
    }
}

struct Node {
    kind: u8,
    value: i64,
    #[allow(dead_code)]
    first: i32,
    #[allow(dead_code)]
    count: i32,
}

struct Parser<'a> {
    s: &'a [u8],
    pos: usize,
    nodes: Vec<Node>,
}

fn skip_ws(p: &mut Parser) {
    while p.pos < p.s.len() {
        let c = p.s[p.pos];
        if c == b' ' || c == b'\n' || c == b'\r' || c == b'\t' {
            p.pos += 1;
        } else {
            break;
        }
    }
}

fn new_node(p: &mut Parser, kind: u8) -> i32 {
    let idx = p.nodes.len() as i32;
    p.nodes.push(Node {
        kind,
        value: 0,
        first: 0,
        count: 0,
    });
    idx
}

fn parse_int(p: &mut Parser) -> i64 {
    let mut v: i64 = 0;
    let mut neg = false;
    if p.pos < p.s.len() && p.s[p.pos] == b'-' {
        neg = true;
        p.pos += 1;
    }
    while p.pos < p.s.len() {
        let c = p.s[p.pos];
        if !c.is_ascii_digit() {
            break;
        }
        v = v * 10 + (c - b'0') as i64;
        p.pos += 1;
    }
    if neg {
        -v
    } else {
        v
    }
}

fn skip_string(p: &mut Parser) -> i32 {
    if p.pos >= p.s.len() || p.s[p.pos] != b'"' {
        return -1;
    }
    p.pos += 1;
    while p.pos < p.s.len() && p.s[p.pos] != b'"' {
        p.pos += 1;
    }
    if p.pos >= p.s.len() {
        return -1;
    }
    p.pos += 1;
    0
}

fn parse_value(p: &mut Parser, depth: usize) -> i32 {
    skip_ws(p);
    if p.pos >= p.s.len() || depth > 64 {
        return -1;
    }
    let c = p.s[p.pos];
    if p.nodes.len() >= MAX_NODES {
        return -1;
    }
    if c == b'[' {
        let idx = new_node(p, N_ARRAY as u8);
        p.pos += 1;
        skip_ws(p);
        if p.s.get(p.pos) == Some(&b']') {
            p.pos += 1;
            return idx;
        }
        let first = p.nodes.len() as i32;
        loop {
            if parse_value(p, depth + 1) < 0 {
                return -1;
            }
            skip_ws(p);
            if p.s.get(p.pos) == Some(&b',') {
                p.pos += 1;
                continue;
            }
            if p.s.get(p.pos) == Some(&b']') {
                p.pos += 1;
                break;
            }
            return -1;
        }
        p.nodes[idx as usize].first = first;
        p.nodes[idx as usize].count = p.nodes.len() as i32 - first;
        return idx;
    }
    if c == b'{' {
        let idx = new_node(p, N_OBJECT as u8);
        p.pos += 1;
        skip_ws(p);
        if p.s.get(p.pos) == Some(&b'}') {
            p.pos += 1;
            return idx;
        }
        let first = p.nodes.len() as i32;
        loop {
            skip_ws(p);
            if skip_string(p) != 0 {
                return -1;
            }
            skip_ws(p);
            if p.s.get(p.pos) != Some(&b':') {
                return -1;
            }
            p.pos += 1;
            if parse_value(p, depth + 1) < 0 {
                return -1;
            }
            skip_ws(p);
            if p.s.get(p.pos) == Some(&b',') {
                p.pos += 1;
                continue;
            }
            if p.s.get(p.pos) == Some(&b'}') {
                p.pos += 1;
                break;
            }
            return -1;
        }
        p.nodes[idx as usize].first = first;
        p.nodes[idx as usize].count = p.nodes.len() as i32 - first;
        return idx;
    }
    if c == b'"' {
        let idx = new_node(p, N_STR as u8);
        p.pos += 1;
        while p.pos < p.s.len() && p.s[p.pos] != b'"' {
            p.pos += 1;
        }
        if p.pos >= p.s.len() {
            return -1;
        }
        p.pos += 1;
        return idx;
    }
    let idx = new_node(p, N_INT as u8);
    let v = parse_int(p);
    p.nodes[idx as usize].value = v;
    idx
}

fn json_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let j = state.as_any_mut().downcast_mut::<JDoc>().unwrap();
    let doc = j.doc.clone();
    let mut p = Parser {
        s: &doc,
        pos: 0,
        nodes: Vec::with_capacity(MAX_NODES),
    };
    let root = parse_value(&mut p, 0);
    if root != 0 {
        return 0xdead_beef;
    }
    let mut h = 0u64;
    let mut int_sum: i64 = 0;
    let mut kinds = [0u64; 5];
    for n in &p.nodes {
        kinds[n.kind as usize] += 1;
        if n.kind as usize == N_INT {
            int_sum += n.value;
        }
    }
    for k in kinds {
        h = hash_add(h, k);
    }
    h = hash_add(h, int_sum as u64);
    let mut seen = 0;
    for n in &p.nodes {
        if n.kind as usize != N_INT {
            continue;
        }
        if seen % 97 == 0 {
            h = hash_add(h, n.value as u64);
        }
        seen += 1;
    }
    hash_add(h, p.nodes.len() as u64)
}

fn json_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ====================================================================== anim

const PLAYERS: usize = 1024;
const CLIPS: usize = 3;
const TRACKS: usize = 8;
const KEYS: usize = 48;
const FRAMES: usize = 64;

struct Track {
    target: String,
    times: Vec<f64>,
    values: Vec<f64>,
}

struct Player {
    clip: usize,
    time: f64,
    out: [f64; TRACKS],
}

struct Anim {
    clips: Vec<Vec<Track>>,
    players: Vec<Player>,
}

fn anim_setup() -> Box<dyn crate::common::KernelState> {
    let mut clips = Vec::with_capacity(CLIPS);
    for c in 0..CLIPS {
        let mut tracks = Vec::with_capacity(TRACKS);
        for t in 0..TRACKS {
            let mut times = Vec::with_capacity(KEYS);
            let mut values = Vec::with_capacity(KEYS);
            for k in 0..KEYS {
                times.push(k as f64 * 0.5);
                values.push(((k * (t + 1) + c * 7) % 100) as f64 * 0.25);
            }
            tracks.push(Track {
                target: format!("t{}", (t + c) % TRACKS),
                times,
                values,
            });
        }
        clips.push(tracks);
    }
    let mut players = Vec::with_capacity(PLAYERS);
    for p in 0..PLAYERS {
        players.push(Player {
            clip: p % CLIPS,
            time: (mix64(p as u64 ^ 0xa9) & 255) as f64 * 0.125,
            out: [0.0; TRACKS],
        });
    }
    Box::new(Anim { clips, players })
}

fn sample_track(tr: &Track, time: f64) -> f64 {
    if tr.times.is_empty() {
        return 0.0;
    }
    if time <= tr.times[0] {
        return tr.values[0];
    }
    for k in 1..tr.times.len() {
        if time <= tr.times[k] {
            let span = tr.times[k] - tr.times[k - 1];
            let u = if span > 0.0 {
                (time - tr.times[k - 1]) / span
            } else {
                0.0
            };
            return tr.values[k - 1] + (tr.values[k] - tr.values[k - 1]) * u;
        }
    }
    tr.values[tr.times.len() - 1]
}

fn evaluate(a: &mut Anim, p: usize) {
    let cl = &a.clips[a.players[p].clip];
    let time = a.players[p].time;
    let out = &mut a.players[p].out;
    for o in out.iter_mut() {
        *o = 0.0;
    }
    for (t, tr) in cl.iter().enumerate() {
        let v = sample_track(tr, time);
        if tr.target.starts_with('x') {
            continue;
        }
        out[t] = v * 0.5;
    }
}

fn anim_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let a = state.as_any_mut().downcast_mut::<Anim>().unwrap();
    for p in 0..PLAYERS {
        a.players[p].time = (mix64(p as u64 ^ 0xa9) & 255) as f64 * 0.125;
    }
    let mut h = 0u64;
    for frame in 0..FRAMES {
        for p in 0..PLAYERS {
            evaluate(a, p);
            a.players[p].time += 0.025;
        }
        let mut p = 0;
        while p < PLAYERS {
            for t in 0..TRACKS {
                h = hash_add(h, f64_bits(a.players[p].out[t]));
            }
            p += 64;
        }
        h = hash_add(h, frame as u64);
    }
    let mut fin: i64 = 0;
    for p in 0..PLAYERS {
        fin += (a.players[p].out[0] * 1024.0) as i64;
    }
    hash_add(h, fin as u64)
}

fn anim_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ======================================================================== ui

const UI_WIDGETS: usize = 20000;
const UI_VERTS: usize = 6;
const UI_FRAMES: usize = 32;

/// Layout height per widget kind.
const HEIGHT: [f64; 6] = [18.0, 24.0, 32.0, 16.0, 48.0, 12.0];

struct Widget {
    kind: usize,
    flex: f64,
    width: f64,
    height: f64,
    x: f64,
    y: f64,
}

struct Ui {
    widgets: Vec<Widget>,
    verts: Vec<f64>,
    base_flex: Vec<f64>,
}

fn ui_setup() -> Box<dyn crate::common::KernelState> {
    let mut widgets = Vec::with_capacity(UI_WIDGETS);
    let mut base_flex = Vec::with_capacity(UI_WIDGETS);
    for i in 0..UI_WIDGETS {
        let h = mix64(i as u64 ^ 0x1a2b);
        let flex = 1.0 + ((h >> 8) & 7) as f64 * 0.25;
        widgets.push(Widget {
            kind: ((h & 0x7fff_ffff) % 6) as usize,
            flex,
            width: 64.0 + ((h >> 16) & 255) as f64 * 1.5,
            height: HEIGHT[((h & 0x7fff_ffff) % 6) as usize],
            x: 0.0,
            y: 0.0,
        });
        base_flex.push(flex);
    }
    Box::new(Ui {
        widgets,
        verts: vec![0.0; UI_WIDGETS * UI_VERTS * 2],
        base_flex,
    })
}

fn ui_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let u = state.as_any_mut().downcast_mut::<Ui>().unwrap();
    for i in 0..UI_WIDGETS {
        u.widgets[i].flex = u.base_flex[i];
    }
    let mut h = 0u64;
    for frame in 0..UI_FRAMES {
        let mut cursor = 0.0f64;
        for i in 0..UI_WIDGETS {
            let w = &mut u.widgets[i];
            let gap = HEIGHT[w.kind] * 0.5;
            cursor += gap;
            w.x = cursor * 0.25;
            w.y = cursor;
            cursor += w.height * w.flex;
            w.flex += 0.001 * (((frame + i) & 3) as f64);
        }
        for i in 0..UI_WIDGETS {
            let w = &u.widgets[i];
            let base = i * UI_VERTS * 2;
            let x0 = w.x;
            let y0 = w.y;
            let x1 = w.x + w.width * w.flex;
            let y1 = w.y + w.height;
            let v = &mut u.verts[base..base + 12];
            v[0] = x0;
            v[1] = y0;
            v[2] = x1;
            v[3] = y0;
            v[4] = x1;
            v[5] = y1;
            v[6] = x0;
            v[7] = y0;
            v[8] = x1;
            v[9] = y1;
            v[10] = x0;
            v[11] = y1;
            if i & 255 == 0 {
                h = hash_add(h, f64_bits(v[0]));
                h = hash_add(h, f64_bits(v[i % 8]));
            }
        }
        h = hash_add(h, f64_bits(cursor));
        h = hash_add(h, f64_bits(u.widgets[(frame * 617) % UI_WIDGETS].x));
    }
    hash_add(h, UI_WIDGETS as u64)
}

fn ui_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================= particles

const EMITTERS: usize = 12;
const PER_EMITTER: usize = 2048;
const PARTICLES: usize = EMITTERS * PER_EMITTER;
const SUBSTEPS: usize = 6;
const MAX_AGE: i32 = 120;

#[derive(Clone, Copy, Default)]
struct Particle {
    pos: crate::vecmath::Vec3,
    vel: crate::vecmath::Vec3,
    age: i32,
    alive: bool,
}

struct Particles {
    parts: Vec<Particle>,
}

fn particle_seed(idx: usize) -> Particle {
    let h = mix64((idx as u64) ^ 0x73a1);
    Particle {
        pos: crate::vecmath::vec3_make(
            (h & 255) as f64 * 0.5,
            ((h >> 8) & 255) as f64 * 0.5 + 4.0,
            ((h >> 16) & 255) as f64 * 0.5,
        ),
        vel: crate::vecmath::vec3_make(
            ((h >> 24) & 63) as f64 * 0.05 - 1.5,
            ((h >> 30) & 63) as f64 * 0.1 + 0.5,
            ((h >> 36) & 63) as f64 * 0.05 - 1.5,
        ),
        age: (h & 63) as i32,
        alive: true,
    }
}

fn particles_setup() -> Box<dyn crate::common::KernelState> {
    let mut parts = Vec::with_capacity(PARTICLES);
    for i in 0..PARTICLES {
        parts.push(particle_seed(i));
    }
    Box::new(Particles { parts })
}

fn particles_run(state: &mut dyn crate::common::KernelState) -> u64 {
    let s = state.as_any_mut().downcast_mut::<Particles>().unwrap();
    for i in 0..PARTICLES {
        s.parts[i] = particle_seed(i);
    }
    let mut h = 0u64;
    for sub in 0..SUBSTEPS {
        for em in 0..EMITTERS {
            let base = em * PER_EMITTER;
            for i in 0..PER_EMITTER {
                let mut p = s.parts[base + i];
                if !p.alive {
                    continue;
                }
                let drag = -0.02 * ((p.age & 7) as f64);
                let a = crate::vecmath::vec3_make(drag, -0.15, drag);
                p.vel = crate::vecmath::vec3_add(p.vel, a);
                p.pos = crate::vecmath::vec3_add(p.pos, p.vel);
                if p.pos.y < 0.0 {
                    p.pos.y = 0.0;
                    p.vel.y = -p.vel.y * 0.4;
                }
                p.age += 1;
                if p.age > MAX_AGE {
                    p.alive = false;
                    let child = base + ((i * 7 + sub) % PER_EMITTER);
                    if s.parts[child].alive {
                        let self_v = crate::vecmath::vec3_make(p.pos.x, p.pos.y + 0.5, p.pos.z);
                        s.parts[child].vel = crate::vecmath::vec3_add(
                            s.parts[child].vel,
                            crate::vecmath::vec3_scale(self_v, 0.01),
                        );
                    }
                }
                s.parts[base + i] = p;
            }
        }
        for em in 0..EMITTERS {
            let base = em * PER_EMITTER;
            let mut live = 0u64;
            for i in 0..PER_EMITTER {
                if s.parts[base + i].alive {
                    live += 1;
                }
            }
            h = hash_add(h, live);
            let sp = s.parts[base + ((sub * 341 + em) % PER_EMITTER)];
            h = hash_add(h, f64_bits(sp.pos.y));
            h = hash_add(h, f64_bits(sp.vel.x));
        }
    }
    h
}

fn particles_teardown(state: Box<dyn crate::common::KernelState>) {
    drop(state);
}

// ================================================================ registry

pub const KERNELS: &[(&str, Kernel)] = &[
    ("json", Kernel { setup: json_setup, run: json_run, teardown: json_teardown }),
    ("anim", Kernel { setup: anim_setup, run: anim_run, teardown: anim_teardown }),
    ("ui", Kernel { setup: ui_setup, run: ui_run, teardown: ui_teardown }),
    ("particles", Kernel { setup: particles_setup, run: particles_run, teardown: particles_teardown }),
];
