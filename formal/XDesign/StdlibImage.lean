/-
  XDesign.Stdlib.Image
  --------------------
  Lean models and machine-checked laws for the pure algorithmic core of
  X's `stdlib/ext/image` modules:

  * `image.x`   (color records/conversions, rectangle geometry, pixel
                 strides/offsets, alpha compositing, PNG filter/marker
                 helpers, YCbCr subsampling geometry, palette lookup,
                 median-cut bucket helpers)
  * `palette.x` (web-safe 6x6x6 cube and Plan 9 palette tables)
  * `draw.x`    (draw-op codes, uniform clipping, Floyd-Steinberg weights,
                 median-cut quantizer callback)
  * `gif.x` + `gifcodec.x` (strict header validation, palette packing, table
                 sizing, bounded sub-blocks, interlacing order, GIF LZW width
                 schedule and fixed-width gifcodec masks)
  * `jpeg.x`    (64-entry quantization table scaling, zig-zag/table shapes,
                 Huffman build/encode lookup, extend/amplitude roundtrip,
                 category, YCbCr conversion matching image.x, SOF segment
                 validation, DCT structure over an abstract rational cosine
                 kernel, marker/bit-writer helpers)

  Conventions
  * Colours are represented by `Color` with natural-number channels
    (the source `integer` channels are bytes in `[0,255]`); theorems about
    colour arithmetic state the byte-range hypotheses they need.
  * Rectangle coordinates and signed pixel-difference arithmetic use `Int`,
    matching X's signed integers.  Division is Lean's floor/Euclidean `Int`
    division, which matches arithmetic right shift (`>>`) for non-negative
    divisors; signed truncating division in the source (e.g. Floyd-Steinberg
    error diffusion) is modelled with `Int.tdiv`.
  * `Option` models `Result.ok`/`Result.error` where the error payload is
    irrelevant; `Bytes` are modelled as `List Nat` or addressable buffers.
  * No Mathlib, no `sorry`/`admit`, no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.Image

/-! ## Small shared arithmetic helpers -/

/-- `(a * 255 + 127) / 255 = a` (round-to-nearest byte division used by the
    compositing and CMYK formulas; 127 < 255). -/
theorem round255 (a : Nat) : (a * 255 + 127) / 255 = a := by
  rw [Nat.mul_comm a 255]
  rw [Nat.mul_add_div (by decide : 0 < 255)]
  rw [Nat.div_eq_of_lt (by decide : 127 < 255)]
  omega

/-- The process of multiplying a byte by 257 and taking the high byte is the
    identity (fixed-point 8 <-> 16 bit conversion). -/
theorem byte_mul257_high (a : Nat) (h : a < 256) : (a * 257) / 256 = a := by
  have h257 : a * 257 = 256 * a + a := by omega
  rw [h257, Nat.mul_add_div (by decide : 0 < 256), Nat.div_eq_of_lt h]
  omega

/-- Channel scaling does not overflow 16 bits for byte values. -/
theorem byte_mul257_lt (a : Nat) (h : a < 256) : a * 257 < 65536 := by omega

/-! ## Colours (`ImageColor`/`PaletteColor` structure) -/

/-- A colour with precomputed 16-bit fields, mirroring `ImageColor` and
    `PaletteColor` (both have the same eight fields in the source). -/
structure Color where
  r : Nat := 0
  g : Nat := 0
  b : Nat := 0
  a : Nat := 0
  r16 : Nat := 0
  g16 : Nat := 0
  b16 : Nat := 0
  a16 : Nat := 0
deriving Repr, DecidableEq

/-- `image_rgba_color` (`image.x:58`): 8-bit colour constructor that
    precomputes `(c * 257) & 65535` for each channel. -/
def rgbaColor (r g b a : Nat) : Color :=
  { r := r, g := g, b := b, a := a
    r16 := (r * 257) % 65536
    g16 := (g * 257) % 65536
    b16 := (b * 257) % 65536
    a16 := (a * 257) % 65536 }

/-- `image_rgba64_color` (`image.x:67`): 16-bit colour constructor that
    truncates each channel to 16 bits and derives the 8-bit fields by
    shifting right by 8 and masking to 8 bits. -/
def rgba64Color (r g b a : Nat) : Color :=
  { r := (r / 256) % 256, g := (g / 256) % 256
    b := (b / 256) % 256, a := (a / 256) % 256
    r16 := r % 65536, g16 := g % 65536
    b16 := b % 65536, a16 := a % 65536 }

/-- `image_color_r16` (`image.x:73`): returns the stored 16-bit field when
    either it or the 8-bit channel is nonzero, otherwise recomputes `r*257`. -/
def colorR16 (c : Color) : Nat :=
  if c.r16 ≠ 0 ∨ c.r ≠ 0 then c.r16 else (c.r * 257) % 65536

def colorG16 (c : Color) : Nat :=
  if c.g16 ≠ 0 ∨ c.g ≠ 0 then c.g16 else (c.g * 257) % 65536

def colorB16 (c : Color) : Nat :=
  if c.b16 ≠ 0 ∨ c.b ≠ 0 then c.b16 else (c.b * 257) % 65536

def colorA16 (c : Color) : Nat :=
  if c.a16 ≠ 0 ∨ c.a ≠ 0 then c.a16 else (c.a * 257) % 65536

/-- Canonical byte colour: channels in range and 16-bit fields equal to
    `channel * 257` (the invariant established by `image_rgba_color`). -/
def IsByteColor (c : Color) : Prop :=
  c.r < 256 ∧ c.g < 256 ∧ c.b < 256 ∧ c.a < 256 ∧
  c.r16 = c.r * 257 ∧ c.g16 = c.g * 257 ∧
  c.b16 = c.b * 257 ∧ c.a16 = c.a * 257

theorem rgbaColor_isByteColor (r g b a : Nat)
    (hr : r < 256) (hg : g < 256) (hb : b < 256) (ha : a < 256) :
    IsByteColor (rgbaColor r g b a) := by
  refine ⟨hr, hg, hb, ha, ?_, ?_, ?_, ?_⟩
  · simp only [rgbaColor, Nat.mod_eq_of_lt (byte_mul257_lt r hr)]
  · simp only [rgbaColor, Nat.mod_eq_of_lt (byte_mul257_lt g hg)]
  · simp only [rgbaColor, Nat.mod_eq_of_lt (byte_mul257_lt b hb)]
  · simp only [rgbaColor, Nat.mod_eq_of_lt (byte_mul257_lt a ha)]

theorem colorR16_rgbaColor (r g b a : Nat) (h : r < 256) :
    colorR16 (rgbaColor r g b a) = r * 257 := by
  unfold colorR16 rgbaColor
  have hlt := byte_mul257_lt r h
  rw [Nat.mod_eq_of_lt hlt]
  by_cases hr : r = 0
  · subst hr; simp
  · have hpos : r * 257 ≠ 0 := by omega
    simp [hpos]

theorem colorG16_rgbaColor (r g b a : Nat) (h : g < 256) :
    colorG16 (rgbaColor r g b a) = g * 257 := by
  unfold colorG16 rgbaColor
  have hlt := byte_mul257_lt g h
  rw [Nat.mod_eq_of_lt hlt]
  by_cases hg : g = 0
  · subst hg; simp
  · have hpos : g * 257 ≠ 0 := by omega
    simp [hpos]

theorem colorB16_rgbaColor (r g b a : Nat) (h : b < 256) :
    colorB16 (rgbaColor r g b a) = b * 257 := by
  unfold colorB16 rgbaColor
  have hlt := byte_mul257_lt b h
  rw [Nat.mod_eq_of_lt hlt]
  by_cases hb : b = 0
  · subst hb; simp
  · have hpos : b * 257 ≠ 0 := by omega
    simp [hpos]

theorem colorA16_rgbaColor (r g b a : Nat) (h : a < 256) :
    colorA16 (rgbaColor r g b a) = a * 257 := by
  unfold colorA16 rgbaColor
  have hlt := byte_mul257_lt a h
  rw [Nat.mod_eq_of_lt hlt]
  by_cases ha : a = 0
  · subst ha; simp
  · have hpos : a * 257 ≠ 0 := by omega
    simp [hpos]

/-- `image_color_r16` fallback on an all-zero channel is zero. -/
theorem colorR16_zero (c : Color) (h : c.r16 = 0) : colorR16 c = 0 := by
  unfold colorR16
  by_cases hr : c.r = 0
  · simp [hr, h]
  · simp [hr, h]

/-- `image_color_is_opaque` (`image.x:56`). -/
def colorIsOpaque (c : Color) : Bool := c.a == 255

theorem colorIsOpaque_iff (c : Color) : colorIsOpaque c = true ↔ c.a = 255 := by
  unfold colorIsOpaque
  simp

/-- `image_color_black/white/transparent/opaque` (`image.x:51-54`). -/
def colorBlack : Color := rgbaColor 0 0 0 255
def colorWhite : Color := rgbaColor 255 255 255 255
def colorTransparent : Color := rgbaColor 0 0 0 0
def colorOpaque : Color := rgbaColor 0 0 0 255

theorem colorBlack_opaque : colorIsOpaque colorBlack = true := by decide
theorem colorWhite_opaque : colorIsOpaque colorWhite = true := by decide
theorem colorTransparent_not_opaque : colorIsOpaque colorTransparent = false := by decide
theorem colorBlack_eq_opaque : colorBlack = colorOpaque := by decide

/-! ## Rectangle geometry (`image_rect_*`) -/

structure Point where
  x : Int
  y : Int
deriving Repr, DecidableEq

structure Rect where
  minX : Int
  minY : Int
  maxX : Int
  maxY : Int
deriving Repr, DecidableEq

/-- `image_pt` (`image.x:95`). -/
def pt (x y : Int) : Point := { x := x, y := y }

/-- `image_point_add` (`image.x:99`). -/
def pointAdd (p q : Point) : Point := { x := p.x + q.x, y := p.y + q.y }

/-- `image_point_sub` (`image.x:103`). -/
def pointSub (p q : Point) : Point := { x := p.x - q.x, y := p.y - q.y }

/-- `image_point_mul` (`image.x:107`). -/
def pointMul (p : Point) (k : Int) : Point := { x := p.x * k, y := p.y * k }

/-- `image_point_div` (`image.x:111`), integer division. -/
def pointDiv (p : Point) (k : Int) : Point := { x := p.x / k, y := p.y / k }

/-- `image_point_mod` (`image.x:115`), integer modulo. -/
def pointMod (p q : Point) : Point := { x := p.x % q.x, y := p.y % q.y }

/-- `image_point_eq` (`image.x:119`). -/
def pointEq (p q : Point) : Bool := p.x == q.x && p.y == q.y

/-- `image_point_in` (`image.x:123`). -/
def pointIn (p : Point) (r : Rect) : Bool :=
  p.x >= r.minX && p.y >= r.minY && p.x < r.maxX && p.y < r.maxY

/-- Propositional form of point membership, convenient for `omega`. -/
def pointInProp (p : Point) (r : Rect) : Prop :=
  r.minX ≤ p.x ∧ p.x < r.maxX ∧ r.minY ≤ p.y ∧ p.y < r.maxY

theorem pointIn_eq_true_iff (p : Point) (r : Rect) :
    pointIn p r = true ↔ pointInProp p r := by
  unfold pointIn pointInProp
  constructor
  · intro h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    exact ⟨h.1.1.1, h.1.2, h.1.1.2, h.2⟩
  · intro h
    simp only [Bool.and_eq_true, decide_eq_true_eq]
    exact ⟨⟨⟨h.1, h.2.2.1⟩, h.2.1⟩, h.2.2.2⟩

/-- `image_rect` (`image.x:131`). -/
def rect (minX minY maxX maxY : Int) : Rect :=
  { minX := minX, minY := minY, maxX := maxX, maxY := maxY }

/-- `image_rect_zero` (`image.x:135`). -/
def rectZero : Rect := rect 0 0 0 0

/-- `image_rect_dx`/`image_rect_dy` (`image.x:143-144`). -/
def rectDx (r : Rect) : Int := r.maxX - r.minX
def rectDy (r : Rect) : Int := r.maxY - r.minY

/-- `image_rect_empty` (`image.x:145`). -/
def rectEmpty (r : Rect) : Bool := r.maxX <= r.minX || r.maxY <= r.minY

/-- `image_rect_size` (`image.x:146`). -/
def rectSize (r : Rect) : Point := pt (r.maxX - r.minX) (r.maxY - r.minY)

/-- `image_rect_eq` (`image.x:148`). -/
def rectEq (a b : Rect) : Bool :=
  a.minX == b.minX && a.minY == b.minY && a.maxX == b.maxX && a.maxY == b.maxY

/-- `image_rect_in` (`image.x:152`). -/
def rectIn (r s : Rect) : Bool :=
  r.minX >= s.minX && r.minY >= s.minY && r.maxX <= s.maxX && r.maxY <= s.maxY

/-- `image_rect_intersect` (`image.x:156`), written fieldwise as nested
    max/min (exactly equal to the source's `if` clamps). -/
def rectIntersect (a b : Rect) : Rect :=
  { minX := max a.minX b.minX
    minY := max a.minY b.minY
    maxX := max (min a.maxX b.maxX) (max a.minX b.minX)
    maxY := max (min a.maxY b.maxY) (max a.minY b.minY) }

/-- `image_rect_union` (`image.x:170`). -/
def rectUnion (a b : Rect) : Rect :=
  if rectEmpty a then b
  else if rectEmpty b then a
  else
    { minX := min a.minX b.minX, minY := min a.minY b.minY
      maxX := max a.maxX b.maxX, maxY := max a.maxY b.maxY }

/-- `image_rect_inset` (`image.x:184`), written with `max` clamps. -/
def rectInset (r : Rect) (n : Int) : Rect :=
  { minX := r.minX + n, minY := r.minY + n
    maxX := max (r.maxX - n) (r.minX + n)
    maxY := max (r.maxY - n) (r.minY + n) }

/-- `image_rect_overlaps` (`image.x:194`). -/
def rectOverlaps (a b : Rect) : Bool := !(rectEmpty (rectIntersect a b))

/-- `image_rect_add`/`image_rect_sub` (`image.x:198-204`). -/
def rectAdd (a : Rect) (p : Point) : Rect :=
  rect (a.minX + p.x) (a.minY + p.y) (a.maxX + p.x) (a.maxY + p.y)

def rectSub (a : Rect) (p : Point) : Rect :=
  rect (a.minX - p.x) (a.minY - p.y) (a.maxX - p.x) (a.maxY - p.y)

/-- `image_rect_contains_point` (`image.x:206`). -/
def rectContainsPoint (r : Rect) (p : Point) : Bool := pointIn p r

/-- `image_rect_at` (`image.x:210`): a rectangle used as an opaque image
    paints black inside its bounds and transparent outside. -/
def rectAt (r : Rect) (x y : Int) : Color :=
  if pointIn (pt x y) r then colorBlack else colorTransparent

/-- `image_rect_bounds` (`image.x:221`). -/
def rectBounds (r : Rect) : Rect := r

theorem pointAdd_sub_cancel (p q : Point) :
    pointAdd (pointSub p q) q = p := by
  cases p; cases q; simp [pointAdd, pointSub]

theorem pointSub_add_cancel (p q : Point) :
    pointSub (pointAdd p q) q = p := by
  cases p; cases q; simp [pointAdd, pointSub]

theorem pointMul_zero (p : Point) : pointMul p 0 = pt 0 0 := by
  cases p; simp [pointMul, pt]

theorem pointMul_one (p : Point) : pointMul p 1 = p := by
  cases p; simp [pointMul]

theorem pointAdd_zero (p : Point) : pointAdd p (pt 0 0) = p := by
  cases p; simp [pointAdd, pt]

theorem pointEq_iff (p q : Point) : pointEq p q = true ↔ p = q := by
  cases p; cases q
  simp [pointEq]

theorem rectEq_iff (a b : Rect) : rectEq a b = true ↔ a = b := by
  cases a; cases b
  simp only [rectEq, Bool.and_eq_true, beq_iff_eq]
  constructor
  · rintro ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩
    rw [h1, h2, h3, h4]
  · intro h; cases h; simp

theorem rectSize_dx_dy (r : Rect) :
    (rectSize r).x = rectDx r ∧ (rectSize r).y = rectDy r := by
  simp [rectSize, rectDx, rectDy, pt]

theorem rectEmpty_iff (r : Rect) :
    rectEmpty r = true ↔ r.maxX ≤ r.minX ∨ r.maxY ≤ r.minY := by
  unfold rectEmpty
  by_cases hx : r.maxX ≤ r.minX <;> by_cases hy : r.maxY ≤ r.minY <;> simp [hx, hy]

theorem rectEmpty_false_iff (r : Rect) :
    rectEmpty r = false ↔ r.minX < r.maxX ∧ r.minY < r.maxY := by
  unfold rectEmpty
  by_cases hx : r.maxX ≤ r.minX <;> by_cases hy : r.maxY ≤ r.minY <;> simp [hx, hy] <;> omega

theorem pointInProp_empty_false (p : Point) (r : Rect) (h : rectEmpty r = true) :
    ¬ pointInProp p r := by
  rw [rectEmpty_iff] at h
  unfold pointInProp
  omega

theorem pointIn_empty_false (p : Point) (r : Rect) (h : rectEmpty r = true) :
    pointIn p r = false := by
  rw [← Bool.not_eq_true]
  intro ht
  rw [pointIn_eq_true_iff] at ht
  exact pointInProp_empty_false p r h ht

theorem pointInProp_intersect (p : Point) (a b : Rect) :
    pointInProp p (rectIntersect a b) ↔ pointInProp p a ∧ pointInProp p b := by
  unfold pointInProp rectIntersect
  dsimp only
  omega

theorem pointIn_intersect_iff (p : Point) (a b : Rect) :
    pointIn p (rectIntersect a b) = true ↔
      pointIn p a = true ∧ pointIn p b = true := by
  rw [pointIn_eq_true_iff, pointIn_eq_true_iff, pointIn_eq_true_iff]
  exact pointInProp_intersect p a b

theorem rectIntersect_comm (a b : Rect) :
    rectIntersect a b = rectIntersect b a := by
  cases a; cases b
  unfold rectIntersect
  simp only [Int.max_comm, Int.min_comm]

theorem rectIntersect_idem_of_ordered (r : Rect)
    (hx : r.minX ≤ r.maxX) (hy : r.minY ≤ r.maxY) :
    rectIntersect r r = r := by
  cases r with
  | mk minX minY maxX maxY =>
  dsimp only at hx hy
  unfold rectIntersect
  dsimp only
  simp only [Int.max_self, Int.min_self]
  have hx' : max maxX minX = maxX := by omega
  have hy' : max maxY minY = maxY := by omega
  simp only [hx', hy']

theorem rectIntersect_point_subset_left (p : Point) (a b : Rect)
    (h : pointIn p (rectIntersect a b) = true) : pointIn p a = true := by
  rw [pointIn_intersect_iff] at h
  exact h.1

theorem rectIntersect_point_subset_right (p : Point) (a b : Rect)
    (h : pointIn p (rectIntersect a b) = true) : pointIn p b = true := by
  rw [pointIn_intersect_iff] at h
  exact h.2

theorem rectIntersect_empty_left (a b : Rect) (h : rectEmpty a = true) :
    rectEmpty (rectIntersect a b) = true := by
  rw [rectEmpty_iff] at h ⊢
  unfold rectIntersect
  dsimp only
  omega

theorem rectIntersect_empty_right (a b : Rect) (h : rectEmpty b = true) :
    rectEmpty (rectIntersect a b) = true := by
  rw [rectIntersect_comm]
  exact rectIntersect_empty_left b a h

theorem rectOverlaps_comm (a b : Rect) :
    rectOverlaps a b = rectOverlaps b a := by
  unfold rectOverlaps
  rw [rectIntersect_comm]

theorem rectOverlaps_irrefl_empty (r : Rect) (h : rectEmpty r = true) :
    rectOverlaps r r = false := by
  unfold rectOverlaps
  have he := rectIntersect_empty_left r r h
  rw [he]
  decide

theorem rectUnion_empty_left (a b : Rect) (h : rectEmpty a = true) :
    rectUnion a b = b := by
  simp [rectUnion, h]

theorem rectUnion_empty_right (a b : Rect) (h : rectEmpty a = false)
    (hb : rectEmpty b = true) : rectUnion a b = a := by
  simp [rectUnion, h, hb]

theorem rectUnion_idem (a : Rect) : rectUnion a a = a := by
  by_cases h : rectEmpty a = true
  · simp [rectUnion, h]
  · simp [rectUnion, h]

theorem pointIn_union_mem_left (p : Point) (a b : Rect)
    (h : pointIn p a = true) : pointIn p (rectUnion a b) = true := by
  rw [pointIn_eq_true_iff] at h
  rw [pointIn_eq_true_iff]
  unfold pointInProp at h ⊢
  unfold rectUnion
  by_cases ha : rectEmpty a = true
  · rw [if_pos ha]
    exact (pointInProp_empty_false p a ha h).elim
  · rw [if_neg ha]
    by_cases hb : rectEmpty b = true
    · rw [if_pos hb]
      exact h
    · rw [if_neg hb]
      dsimp only
      omega

theorem pointIn_union_mem_right (p : Point) (a b : Rect)
    (h : pointIn p b = true) : pointIn p (rectUnion a b) = true := by
  rw [pointIn_eq_true_iff] at h
  rw [pointIn_eq_true_iff]
  unfold pointInProp at h ⊢
  unfold rectUnion
  by_cases ha : rectEmpty a = true
  · rw [if_pos ha]
    exact h
  · rw [if_neg ha]
    by_cases hb : rectEmpty b = true
    · rw [if_pos hb]
      exact (pointInProp_empty_false p b hb h).elim
    · rw [if_neg hb]
      dsimp only
      omega

theorem rectIn_refl (a : Rect) : rectIn a a = true := by
  simp [rectIn]

theorem rectIn_trans (a b c : Rect) (hab : rectIn a b = true)
    (hbc : rectIn b c = true) : rectIn a c = true := by
  unfold rectIn at *
  simp only [Bool.and_eq_true, decide_eq_true_eq] at *
  omega

theorem pointIn_of_rectIn (a b : Rect) (p : Point) (h : rectIn a b = true)
    (hp : pointIn p a = true) : pointIn p b = true := by
  unfold rectIn at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  rw [pointIn_eq_true_iff] at hp ⊢
  unfold pointInProp at hp ⊢
  omega

theorem rect_inset_zero_of_ordered (r : Rect)
    (hx : r.minX ≤ r.maxX) (hy : r.minY ≤ r.maxY) :
    rectInset r 0 = r := by
  cases r with
  | mk minX minY maxX maxY =>
  dsimp only at hx hy
  unfold rectInset
  dsimp only
  simp only [Int.add_zero, Int.sub_zero]
  have hx' : max maxX minX = maxX := by omega
  have hy' : max maxY minY = maxY := by omega
  simp only [hx', hy']

theorem rect_inset_point_subset (r : Rect) (n : Int) (p : Point) (hn : 0 ≤ n)
    (h : pointIn p (rectInset r n) = true) : pointIn p r = true := by
  rw [pointIn_eq_true_iff] at h ⊢
  unfold pointInProp at h ⊢
  unfold rectInset at h
  dsimp only at h
  omega

theorem rect_inset_empty (r : Rect) (n : Int) :
    rectEmpty (rectInset r n) =
      (max (r.maxX - n) (r.minX + n) ≤ r.minX + n ||
       max (r.maxY - n) (r.minY + n) ≤ r.minY + n) := by
  simp only [rectEmpty, rectInset]
  rfl

theorem rectAdd_sub_roundtrip (a : Rect) (p : Point) :
    rectAdd (rectSub a p) p = a := by
  cases a; cases p
  unfold rectAdd rectSub rect
  simp only [Int.sub_add_cancel]

theorem rectSub_add_roundtrip (a : Rect) (p : Point) :
    rectSub (rectAdd a p) p = a := by
  cases a; cases p
  unfold rectAdd rectSub rect
  simp only [Int.add_sub_cancel]

theorem rect_add_zero (a : Rect) : rectAdd a (pt 0 0) = a := by
  cases a
  unfold rectAdd pt rect
  simp

theorem rectAt_inside (r : Rect) (x y : Int) (h : pointIn (pt x y) r = true) :
    rectAt r x y = colorBlack := by
  simp [rectAt, h]

theorem rectAt_outside (r : Rect) (x y : Int) (h : pointIn (pt x y) r = false) :
    rectAt r x y = colorTransparent := by
  simp [rectAt, h]

theorem rectAt_empty_transparent (r : Rect) (x y : Int) (h : rectEmpty r = true) :
    rectAt r x y = colorTransparent := by
  have hf := pointIn_empty_false (pt x y) r h
  simp [rectAt, hf]

theorem rectBounds_id (r : Rect) : rectBounds r = r := rfl
theorem rectContainsPoint_eq (r : Rect) (p : Point) :
    rectContainsPoint r p = pointIn p r := rfl

/-! ## Color conversions (`image_rgba_from_*`, CMYK, YCbCr) -/

theorem mul257_byte_roundtrip (x : Nat) (hx : x < 256) :
    ((x * 257 % 65536) / 256) % 256 = x := by
  rw [Nat.mod_eq_of_lt (byte_mul257_lt x hx)]
  rw [byte_mul257_high x hx]
  exact Nat.mod_eq_of_lt hx

/-- `image_rgba_from_rgba` (`image.x:558`). -/
def rgbaFromRgba (r g b a : Nat) : Color :=
  rgba64Color ((r * 257) % 65536) ((g * 257) % 65536)
             ((b * 257) % 65536) ((a * 257) % 65536)

theorem rgbaFromRgba_eq_rgbaColor (r g b a : Nat)
    (hr : r < 256) (hg : g < 256) (hb : b < 256) (ha : a < 256) :
    rgbaFromRgba r g b a = rgbaColor r g b a := by
  unfold rgbaFromRgba rgbaColor rgba64Color
  have hr' : (r * 257) % 65536 = r * 257 := Nat.mod_eq_of_lt (byte_mul257_lt r hr)
  have hg' : (g * 257) % 65536 = g * 257 := Nat.mod_eq_of_lt (byte_mul257_lt g hg)
  have hb' : (b * 257) % 65536 = b * 257 := Nat.mod_eq_of_lt (byte_mul257_lt b hb)
  have ha' : (a * 257) % 65536 = a * 257 := Nat.mod_eq_of_lt (byte_mul257_lt a ha)
  rw [hr', hg', hb', ha']
  rw [byte_mul257_high r hr, byte_mul257_high g hg,
      byte_mul257_high b hb, byte_mul257_high a ha]
  simp only [Nat.mod_eq_of_lt hr, Nat.mod_eq_of_lt hg,
             Nat.mod_eq_of_lt hb, Nat.mod_eq_of_lt ha]
  rw [hr', hg', hb', ha']

theorem rgbaFromRgba_channels (r g b a : Nat)
    (hr : r < 256) (hg : g < 256) (hb : b < 256) (ha : a < 256) :
    (rgbaFromRgba r g b a).r = r ∧ (rgbaFromRgba r g b a).g = g ∧
    (rgbaFromRgba r g b a).b = b ∧ (rgbaFromRgba r g b a).a = a := by
  rw [rgbaFromRgba_eq_rgbaColor r g b a hr hg hb ha]
  exact ⟨rfl, rfl, rfl, rfl⟩

/-- `image_rgba_from_alpha` (`image.x:559`). -/
def rgbaFromAlpha (a : Nat) : Color :=
  let a16 := (a * 257) % 65536
  rgba64Color a16 a16 a16 a16

theorem rgbaFromAlpha_eq_rgbaColor (a : Nat) (ha : a < 256) :
    rgbaFromAlpha a = rgbaColor a a a a := by
  unfold rgbaFromAlpha rgbaColor rgba64Color
  dsimp only
  have hlt := byte_mul257_lt a ha
  rw [Nat.mod_eq_of_lt hlt]
  rw [byte_mul257_high a ha]
  rw [Nat.mod_eq_of_lt hlt, Nat.mod_eq_of_lt ha]

/-- `image_rgba_from_alpha16` (`image.x:563`). -/
def rgbaFromAlpha16 (a : Nat) : Color :=
  let a16 := a % 65536
  rgba64Color a16 a16 a16 a16

theorem rgbaFromAlpha16_fields (a : Nat) :
    (rgbaFromAlpha16 a).a16 = a % 65536 ∧
    (rgbaFromAlpha16 a).r = (rgbaFromAlpha16 a).g ∧
    (rgbaFromAlpha16 a).g = (rgbaFromAlpha16 a).b ∧
    (rgbaFromAlpha16 a).b = (rgbaFromAlpha16 a).a := by
  simp [rgbaFromAlpha16, rgba64Color]

/-- `image_rgba_from_gray` (`image.x:567`). -/
def rgbaFromGray (y : Nat) : Color :=
  let v := y % 256
  rgbaColor v v v 255

theorem rgbaFromGray_fields (y : Nat) :
    (rgbaFromGray y).r = y % 256 ∧ (rgbaFromGray y).g = y % 256 ∧
    (rgbaFromGray y).b = y % 256 ∧ (rgbaFromGray y).a = 255 := by
  simp [rgbaFromGray, rgbaColor]

theorem rgbaFromGray_eq (y : Nat) (hy : y < 256) :
    rgbaFromGray y = rgbaColor y y y 255 := by
  unfold rgbaFromGray
  rw [Nat.mod_eq_of_lt hy]

/-- `image_rgba_from_gray16` (`image.x:571`). -/
def rgbaFromGray16 (y : Nat) : Color :=
  let v := y % 65536
  rgba64Color v v v 65535

theorem rgbaFromGray16_fields (y : Nat) :
    (rgbaFromGray16 y).r16 = y % 65536 ∧
    (rgbaFromGray16 y).r = (rgbaFromGray16 y).g ∧
    (rgbaFromGray16 y).g = (rgbaFromGray16 y).b ∧
    (rgbaFromGray16 y).a = 255 := by
  simp [rgbaFromGray16, rgba64Color]

/-- `image_rgba_from_nrgba`/`nrgba64` (`image.x:575-576`). -/
def rgbaFromNrgba (r g b a : Nat) : Color := rgbaColor r g b a
def rgbaFromNrgba64 (r g b a : Nat) : Color := rgba64Color r g b a

theorem rgbaFromNrgba_eq (r g b a : Nat) :
    rgbaFromNrgba r g b a = rgbaColor r g b a := rfl

/-- `image_cmyk_to_rgb` (`image.x:592`).  Restriction: channels are bytes
    (`≤ 255`), so `255 - k` is the mathematical non-negative difference. -/
def cmykToRgb (c m y k : Nat) : Nat × Nat × Nat :=
  let w := 255 - k
  (((255 - c) * w + 127) / 255,
   ((255 - m) * w + 127) / 255,
   ((255 - y) * w + 127) / 255)

/-- `image_rgb_to_cmyk` (`image.x:596`). -/
def rgbToCmyk (r g b : Nat) : Nat × Nat × Nat × Nat :=
  let maxc := max r (max g b)
  if maxc = 0 then (0, 0, 0, 255)
  else
    (((maxc - r) * 255) / maxc,
     ((maxc - g) * 255) / maxc,
     ((maxc - b) * 255) / maxc,
     255 - maxc)

/-- `image_rgba_from_cmyk` (`image.x:577`). -/
def rgbaFromCmyk (c m y k : Nat) : Color :=
  let (r, g, b) := cmykToRgb c m y k
  rgbaColor r g b 255

theorem div255_round_le (x : Nat) (h : x ≤ 255 * 255) : (x + 127) / 255 ≤ 255 := by
  have hlt : x + 127 < 256 * 255 := by omega
  have hdiv : (x + 127) / 255 < 256 :=
    (Nat.div_lt_iff_lt_mul (by decide : 0 < 255)).2 (by omega)
  omega

theorem cmykToRgb_bounds (c m y k : Nat)
    (hc : c ≤ 255) (hm : m ≤ 255) (hy : y ≤ 255) (hk : k ≤ 255) :
    (cmykToRgb c m y k).1 ≤ 255 ∧ (cmykToRgb c m y k).2.1 ≤ 255 ∧
    (cmykToRgb c m y k).2.2 ≤ 255 := by
  unfold cmykToRgb
  dsimp only
  have h1 : (255 - c) * (255 - k) ≤ 255 * 255 :=
    Nat.mul_le_mul (Nat.sub_le 255 c) (Nat.sub_le 255 k)
  have h2 : (255 - m) * (255 - k) ≤ 255 * 255 :=
    Nat.mul_le_mul (Nat.sub_le 255 m) (Nat.sub_le 255 k)
  have h3 : (255 - y) * (255 - k) ≤ 255 * 255 :=
    Nat.mul_le_mul (Nat.sub_le 255 y) (Nat.sub_le 255 k)
  exact ⟨div255_round_le _ h1, div255_round_le _ h2, div255_round_le _ h3⟩

theorem rgbaFromCmyk_channels_bounded (c m y k : Nat)
    (hc : c ≤ 255) (hm : m ≤ 255) (hy : y ≤ 255) (hk : k ≤ 255) :
    (rgbaFromCmyk c m y k).r ≤ 255 ∧ (rgbaFromCmyk c m y k).g ≤ 255 ∧
    (rgbaFromCmyk c m y k).b ≤ 255 ∧ (rgbaFromCmyk c m y k).a = 255 := by
  unfold rgbaFromCmyk
  have hb := cmykToRgb_bounds c m y k hc hm hy hk
  dsimp only at hb ⊢
  exact ⟨hb.1, hb.2.1, hb.2.2, rfl⟩

theorem cmykToRgb_k255 (c m y : Nat) (hc : c ≤ 255) (hm : m ≤ 255) (hy : y ≤ 255) :
    cmykToRgb c m y 255 = (0, 0, 0) := by
  unfold cmykToRgb
  dsimp only
  have h0 : 255 - 255 = 0 := by decide
  simp only [h0, Nat.mul_zero, Nat.zero_add]

theorem cmykToRgb_k0 (c m y : Nat) :
    cmykToRgb c m y 0 = (255 - c, 255 - m, 255 - y) := by
  unfold cmykToRgb
  dsimp only
  have h0 : (255 : Nat) - 0 = 255 := by decide
  simp only [h0, round255]

theorem cmykToRgb_white (c : Nat) : cmykToRgb c c c 0 = (255 - c, 255 - c, 255 - c) :=
  cmykToRgb_k0 c c c

theorem rgbToCmyk_black : rgbToCmyk 0 0 0 = (0, 0, 0, 255) := by decide

theorem rgbToCmyk_bounds (r g b : Nat)
    (hr : r ≤ 255) (hg : g ≤ 255) (hb : b ≤ 255) :
    (rgbToCmyk r g b).1 ≤ 255 ∧ (rgbToCmyk r g b).2.1 ≤ 255 ∧
    (rgbToCmyk r g b).2.2.1 ≤ 255 ∧ (rgbToCmyk r g b).2.2.2 ≤ 255 := by
  unfold rgbToCmyk
  dsimp only
  by_cases h0 : max r (max g b) = 0
  · simp [h0]
  · simp only [h0, ↓reduceIte]
    have hm0 : 0 < max r (max g b) := by omega
    have hmaxle : max r (max g b) ≤ 255 := by omega
    have hle : ∀ x, x ≤ max r (max g b) →
        ((max r (max g b) - x) * 255) / max r (max g b) ≤ 255 := by
      intro x hx
      apply Nat.div_le_of_le_mul
      have hmul : (max r (max g b) - x) * 255 ≤ max r (max g b) * 255 :=
        Nat.mul_le_mul_right 255 (Nat.sub_le (max r (max g b)) x)
      omega
    refine ⟨hle r (by omega), hle g (by omega), hle b (by omega), ?_⟩
    omega

theorem rgbToCmyk_gray (v : Nat) (hv : v ≤ 255) :
    rgbToCmyk v v v = (0, 0, 0, 255 - v) := by
  unfold rgbToCmyk
  dsimp only
  have hmax : max v (max v v) = v := by omega
  rw [hmax]
  by_cases h0 : v = 0
  · subst h0; decide
  · have hvpos : 0 < v := by omega
    have hsub : v - v = 0 := by omega
    have hdiv : (0 * 255) / v = 0 := by
      rw [Nat.zero_mul, Nat.zero_div]
    simp only [h0, ↓reduceIte, hsub, hdiv]

theorem cmykToRgb_rgbToCmyk_gray (v : Nat) (hv : v ≤ 255) :
    let t := rgbToCmyk v v v
    cmykToRgb t.1 t.2.1 t.2.2.1 t.2.2.2 = (v, v, v) := by
  rw [rgbToCmyk_gray v hv]
  unfold cmykToRgb
  dsimp only
  have hw : (255 : Nat) - (255 - v) = v := by omega
  have hsub0 : (255 : Nat) - 0 = 255 := by decide
  simp only [hsub0, hw]
  have hround : (255 * v + 127) / 255 = v := by
    rw [Nat.mul_comm 255 v]
    exact round255 v
  simp only [hround]

theorem rgbToCmyk_of_max255 (r g b : Nat)
    (hr : r ≤ 255) (hg : g ≤ 255) (hb : b ≤ 255)
    (hmax : max r (max g b) = 255) :
    rgbToCmyk r g b = (255 - r, 255 - g, 255 - b, 0) := by
  unfold rgbToCmyk
  have hne : ¬ (max r (max g b) = 0) := by omega
  simp only [hne, ↓reduceIte]
  rw [hmax]
  have hc : (255 - r) * 255 / 255 = 255 - r :=
    Nat.mul_div_left (255 - r) (by decide : 0 < 255)
  have hgm : (255 - g) * 255 / 255 = 255 - g :=
    Nat.mul_div_left (255 - g) (by decide : 0 < 255)
  have hbm : (255 - b) * 255 / 255 = 255 - b :=
    Nat.mul_div_left (255 - b) (by decide : 0 < 255)
  have hk : (255 : Nat) - 255 = 0 := by decide
  rw [hc, hgm, hbm, hk]

theorem cmykToRgb_rgbToCmyk_max255 (r g b : Nat)
    (hr : r ≤ 255) (hg : g ≤ 255) (hb : b ≤ 255)
    (hmax : max r (max g b) = 255) :
    cmykToRgb (rgbToCmyk r g b).1 (rgbToCmyk r g b).2.1
              (rgbToCmyk r g b).2.2.1 (rgbToCmyk r g b).2.2.2 = (r, g, b) := by
  rw [rgbToCmyk_of_max255 r g b hr hg hb hmax]
  unfold cmykToRgb
  dsimp only
  have hw : (255 : Nat) - 0 = 255 := by decide
  have h1 : (255 : Nat) - (255 - r) = r := by omega
  have h2 : (255 : Nat) - (255 - g) = g := by omega
  have h3 : (255 : Nat) - (255 - b) = b := by omega
  simp only [hw, h1, h2, h3, round255]

/-! ### YCbCr conversion (`image_rgb_to_ycbcr`, `image_ycbcr_to_rgb`) -/

def yWeight (r g b : Nat) : Nat := 19595 * r + 38470 * g + 7471 * b

/-- Cb numerator in `image_rgb_to_ycbcr`; non-negative for byte inputs
    because `11056 + 21712 = 32768` and `8421376 = 128.5 * 65536`. -/
def cbNumer (r g b : Nat) : Nat :=
  32768 * b + 8421376 - (11056 * r + 21712 * g)

def crNumer (r g b : Nat) : Nat :=
  32768 * r + 8421376 - (27440 * g + 5328 * b)

/-- `image_rgb_to_ycbcr` (`image.x:606`), written with natural shifts
    (`>> 16` = `/ 65536`, `& 255` = `% 256`). -/
def rgbToYcbcr (r g b : Nat) : Nat × Nat × Nat :=
  ((yWeight r g b + 32768) / 65536 % 256,
   cbNumer r g b / 65536 % 256,
   crNumer r g b / 65536 % 256)

theorem cbNumer_nonneg (r g b : Nat) (hr : r ≤ 255) (hg : g ≤ 255) (hb : b ≤ 255) :
    11056 * r + 21712 * g ≤ 32768 * b + 8421376 := by
  have h1 : 11056 * r ≤ 11056 * 255 := Nat.mul_le_mul_left 11056 hr
  have h2 : 21712 * g ≤ 21712 * 255 := Nat.mul_le_mul_left 21712 hg
  have h3 : 32768 * 255 = 8355840 := by decide
  have hc1 : 11056 * 255 + 21712 * 255 = 8355840 := by decide
  omega

theorem crNumer_nonneg (r g b : Nat) (hr : r ≤ 255) (hg : g ≤ 255) (hb : b ≤ 255) :
    27440 * g + 5328 * b ≤ 32768 * r + 8421376 := by
  have h1 : 27440 * g ≤ 27440 * 255 := Nat.mul_le_mul_left 27440 hg
  have h2 : 5328 * b ≤ 5328 * 255 := Nat.mul_le_mul_left 5328 hb
  have h3 : 32768 * 255 = 8355840 := by decide
  have hc1 : 27440 * 255 + 5328 * 255 = 8355840 := by decide
  omega

theorem rgbToYcbcr_channels_lt256 (r g b : Nat) :
    (rgbToYcbcr r g b).1 < 256 ∧ (rgbToYcbcr r g b).2.1 < 256 ∧
    (rgbToYcbcr r g b).2.2 < 256 := by
  unfold rgbToYcbcr
  dsimp only
  have hmod : ∀ x : Nat, x % 256 < 256 := fun x => Nat.mod_lt x (by decide)
  exact ⟨hmod _, hmod _, hmod _⟩

theorem rgbToYcbcr_gray (v : Nat) (hv : v ≤ 255) :
    rgbToYcbcr v v v = (v % 256, 128, 128) := by
  unfold rgbToYcbcr yWeight cbNumer crNumer
  have hcoef1 : 11056 * v + 21712 * v = 32768 * v := by omega
  have hcoef2 : 27440 * v + 5328 * v = 32768 * v := by omega
  rw [hcoef1, hcoef2]
  have hsub1 : 32768 * v + 8421376 - 32768 * v = 8421376 := by omega
  rw [hsub1]
  have hy : (19595 * v + 38470 * v + 7471 * v + 32768) / 65536 % 256 = v % 256 := by
    have hsum : 19595 * v + 38470 * v + 7471 * v = 65536 * v := by omega
    rw [hsum]
    have hdiv : (65536 * v + 32768) / 65536 = v := by
      rw [Nat.div_eq_of_lt_le] <;> omega
    rw [hdiv]
  rw [hy]

theorem rgbToYcbcr_white : rgbToYcbcr 255 255 255 = (255, 128, 128) := by
  rw [rgbToYcbcr_gray 255 (by decide)]

theorem rgbToYcbcr_black : rgbToYcbcr 0 0 0 = (0, 128, 128) := by
  rw [rgbToYcbcr_gray 0 (by decide)]

/-- Arithmetic right shift by 16 (floor division by 65536) as used by
    `image_ycbcr_to_rgb`; Lean's `Int` division by a positive divisor is the
    floor division matching C signed `>>`. -/
def ashr16 (x : Int) : Int := x / 65536

/-- Clamp a signed channel value to `[0,255]` (`image_ycbcr_to_rgb`,
    `image.x:612-619`, matching `jpeg_rgb_from_ycbcr`). -/
def clampByteInt (x : Int) : Nat :=
  if x < 0 then 0 else if x > 255 then 255 else x.toNat

theorem clampByteInt_bounds (x : Int) :
    clampByteInt x ≤ 255 := by
  unfold clampByteInt
  by_cases h0 : x < 0
  · rw [if_pos h0]; omega
  · by_cases h1 : x > 255
    · rw [if_neg h0, if_pos h1]; omega
    · rw [if_neg h0, if_neg h1]; omega

theorem clampByteInt_in_range (x : Int) (h0 : 0 ≤ x) (h1 : x ≤ 255) :
    clampByteInt x = x.toNat := by
  unfold clampByteInt
  rw [if_neg (by omega : ¬ x < 0), if_neg (by omega : ¬ x > 255)]

theorem clampByteInt_of_nat (v : Nat) (hv : v < 256) :
    clampByteInt (v : Int) = v := by
  have h0 : (0 : Int) ≤ (v : Int) := by omega
  have h1 : (v : Int) ≤ 255 := by omega
  rw [clampByteInt_in_range (v : Int) h0 h1]
  exact Int.toNat_natCast v

/-- `image_ycbcr_to_rgb` (`image.x:612-619`), using floor-arithmetic shift
    and clamping to `[0,255]` (consistent with `jpeg_rgb_from_ycbcr`). -/
def ycbcrToRgb (y cb cr : Nat) : Nat × Nat × Nat :=
  let yy : Int := ((y % 256 : Nat) : Int)
  let cbb : Int := ((cb % 256 : Nat) : Int) - 128
  let crr : Int := ((cr % 256 : Nat) : Int) - 128
  (clampByteInt (yy + ashr16 (91881 * crr)),
   clampByteInt (yy - ashr16 (22554 * cbb + 46802 * crr)),
   clampByteInt (yy + ashr16 (116130 * cbb)))

theorem ycbcrToRgb_channels_lt256 (y cb cr : Nat) :
    (ycbcrToRgb y cb cr).1 < 256 ∧ (ycbcrToRgb y cb cr).2.1 < 256 ∧
    (ycbcrToRgb y cb cr).2.2 < 256 := by
  unfold ycbcrToRgb
  dsimp only
  have h1 := clampByteInt_bounds (((y % 256 : Nat) : Int) + ashr16 (91881 * (((cr % 256 : Nat) : Int) - 128)))
  have h2 := clampByteInt_bounds (((y % 256 : Nat) : Int) - ashr16 (22554 * (((cb % 256 : Nat) : Int) - 128) + 46802 * (((cr % 256 : Nat) : Int) - 128)))
  have h3 := clampByteInt_bounds (((y % 256 : Nat) : Int) + ashr16 (116130 * (((cb % 256 : Nat) : Int) - 128)))
  omega

theorem ycbcrToRgb_neutral (v : Nat) (hv : v < 256) :
    ycbcrToRgb v 128 128 = (v, v, v) := by
  unfold ycbcrToRgb ashr16
  dsimp only
  have hc : ((128 % 256 : Nat) : Int) - 128 = 0 := by decide
  simp only [hc]
  have hz1 : (91881 * (0 : Int)) / 65536 = 0 := by decide
  have hz2 : (22554 * (0 : Int) + 46802 * (0 : Int)) / 65536 = 0 := by decide
  have hz3 : (116130 * (0 : Int)) / 65536 = 0 := by decide
  rw [hz1, hz2, hz3]
  have hsub : (0 : Int) - 0 = 0 := by decide
  simp only [Int.add_zero, hsub, Int.sub_zero]
  have hy : ((v % 256 : Nat) : Int) = (v : Int) := by
    rw [Nat.mod_eq_of_lt hv]
  simp only [hy]
  rw [clampByteInt_of_nat v hv]

theorem ycbcrToRgb_gray_roundtrip (v : Nat) (hv : v ≤ 255) :
    let t := rgbToYcbcr v v v
    ycbcrToRgb t.1 t.2.1 t.2.2 = (v, v, v) := by
  rw [rgbToYcbcr_gray v hv]
  have hv' : v % 256 = v := Nat.mod_eq_of_lt (by omega)
  simp only [hv']
  exact ycbcrToRgb_neutral v (by omega)

theorem rgbaFromYcbcr_gray (v : Nat) (hv : v ≤ 255) :
    let t := rgbToYcbcr v v v
    let rgb := ycbcrToRgb t.1 t.2.1 t.2.2
    rgbaColor rgb.1 rgb.2.1 rgb.2.2 255 = rgbaColor v v v 255 := by
  rw [rgbToYcbcr_gray v hv]
  have hv' : v % 256 = v := Nat.mod_eq_of_lt (by omega)
  simp only [hv']
  rw [ycbcrToRgb_neutral v (by omega)]

/-! ### NRGBA / NYCbCrA premultiplication -/

/-- `(r * a) / 255` premultiplication used by
    `image_rgba_from_nycbcra` (`image.x:584`) and `image_nycbcra_at_raw`. -/
def premultiply (c a : Nat) : Nat := (c * a) / 255

theorem premultiply_zero_alpha (c : Nat) : premultiply c 0 = 0 := by
  simp [premultiply]

theorem premultiply_full_alpha (c : Nat) : premultiply c 255 = c := by
  unfold premultiply
  rw [Nat.mul_comm c 255]
  exact Nat.mul_div_right c (by decide : 0 < 255)

theorem premultiply_le (c a : Nat) (hc : c ≤ 255) (ha : a ≤ 255) :
    premultiply c a ≤ 255 := by
  unfold premultiply
  apply Nat.div_le_of_le_mul
  have h : c * a ≤ 255 * 255 := Nat.mul_le_mul hc ha
  omega

theorem premultiply_mono_alpha (c a1 a2 : Nat) (h : a1 ≤ a2) :
    premultiply c a1 ≤ premultiply c a2 := by
  unfold premultiply
  exact Nat.div_le_div_right (Nat.mul_le_mul_left c h)

theorem premultiply_zero_color (a : Nat) : premultiply 0 a = 0 := by
  simp [premultiply]

/-! ### Color-model conversion (`image_model_convert`) -/

def modelRGBA : Nat := 0
def modelRGBA64 : Nat := 1
def modelNRGBA : Nat := 2
def modelNRGBA64 : Nat := 3
def modelALPHA : Nat := 4
def modelALPHA16 : Nat := 5
def modelGRAY : Nat := 6
def modelGRAY16 : Nat := 7
def modelCMYK : Nat := 8
def modelYCBCR : Nat := 9

/-- Weighted luma used by the GRAY conversion (sum of weights = 65536). -/
def grayByte (r g b : Nat) : Nat :=
  ((19595 * r + 38470 * g + 7471 * b + 32768) / 65536) % 256

def gray16Word (r g b : Nat) : Nat :=
  ((19595 * r + 38470 * g + 7471 * b + 32768) / 65536) % 65536

/-- `image_model_convert` (`image.x:635`) for the capability identifiers.
    The fallback for unknown models returns the color unchanged. -/
def modelConvert (model : Nat) (c : Color) : Color :=
  if model = modelRGBA then rgbaColor c.r c.g c.b c.a
  else if model = modelRGBA64 then
    rgba64Color (colorR16 c) (colorG16 c) (colorB16 c) (colorA16 c)
  else if model = modelNRGBA then
    if c.a = 0 then rgbaColor 0 0 0 0
    else if c.a = 255 then rgbaColor c.r c.g c.b c.a
    else rgbaColor ((c.r * 255) / c.a) ((c.g * 255) / c.a)
                    ((c.b * 255) / c.a) c.a
  else if model = modelNRGBA64 then
    let a16 := colorA16 c
    if a16 = 0 then rgba64Color 0 0 0 0
    else if a16 = 65535 then
      rgba64Color (colorR16 c) (colorG16 c) (colorB16 c) a16
    else rgba64Color ((colorR16 c * 65535) / a16)
                     ((colorG16 c * 65535) / a16)
                     ((colorB16 c * 65535) / a16) a16
  else if model = modelALPHA then
    rgba64Color (c.a * 257) (c.a * 257) (c.a * 257) (c.a * 257)
  else if model = modelALPHA16 then
    let a16 := colorA16 c
    rgba64Color a16 a16 a16 a16
  else if model = modelGRAY then
    let y := grayByte c.r c.g c.b
    rgbaColor y y y 255
  else if model = modelGRAY16 then
    let y := gray16Word (colorR16 c) (colorG16 c) (colorB16 c)
    rgba64Color y y y 65535
  else if model = modelCMYK then
    let t := rgbToCmyk c.r c.g c.b
    rgbaFromCmyk t.1 t.2.1 t.2.2.1 t.2.2.2
  else if model = modelYCBCR then
    let t := rgbToYcbcr c.r c.g c.b
    let rgb := ycbcrToRgb t.1 t.2.1 t.2.2
    rgbaColor rgb.1 rgb.2.1 rgb.2.2 255
  else c

theorem modelConvert_rgba_channels (c : Color) :
    (modelConvert modelRGBA c).r = c.r ∧ (modelConvert modelRGBA c).g = c.g ∧
    (modelConvert modelRGBA c).b = c.b ∧ (modelConvert modelRGBA c).a = c.a := by
  simp [modelConvert, modelRGBA, rgbaColor]

theorem modelConvert_unknown (c : Color) : modelConvert 99 c = c := by
  simp [modelConvert, modelRGBA, modelRGBA64, modelNRGBA, modelNRGBA64,
        modelALPHA, modelALPHA16, modelGRAY, modelGRAY16, modelCMYK, modelYCBCR]

theorem modelConvert_rgba64_of_rgba (r g b a : Nat)
    (hr : r < 256) (hg : g < 256) (hb : b < 256) (ha : a < 256) :
    modelConvert modelRGBA64 (rgbaColor r g b a) = rgbaColor r g b a := by
  unfold modelConvert
  have h0 : (modelRGBA64 = modelRGBA) = False := by decide
  have h1 : (modelRGBA64 = modelRGBA64) = True := by decide
  simp only [h0, h1, if_false, if_true]
  rw [colorR16_rgbaColor r g b a hr, colorG16_rgbaColor r g b a hg,
      colorB16_rgbaColor r g b a hb, colorA16_rgbaColor r g b a ha]
  unfold rgbaColor rgba64Color
  have hr' := byte_mul257_lt r hr
  have hg' := byte_mul257_lt g hg
  have hb' := byte_mul257_lt b hb
  have ha' := byte_mul257_lt a ha
  rw [Nat.mod_eq_of_lt hr', Nat.mod_eq_of_lt hg',
      Nat.mod_eq_of_lt hb', Nat.mod_eq_of_lt ha']
  rw [byte_mul257_high r hr, byte_mul257_high g hg,
      byte_mul257_high b hb, byte_mul257_high a ha]
  simp only [Nat.mod_eq_of_lt hr, Nat.mod_eq_of_lt hg,
             Nat.mod_eq_of_lt hb, Nat.mod_eq_of_lt ha]

theorem modelConvert_nrgba_zero (c : Color) (h : c.a = 0) :
    modelConvert modelNRGBA c = rgbaColor 0 0 0 0 := by
  unfold modelConvert
  have h0 : (modelNRGBA = modelRGBA) = False := by decide
  have h1 : (modelNRGBA = modelRGBA64) = False := by decide
  have h2 : (modelNRGBA = modelNRGBA) = True := by decide
  simp only [h0, h1, h2, if_false, if_true, h]

theorem modelConvert_nrgba_opaque (c : Color) (h : c.a = 255) :
    modelConvert modelNRGBA c = rgbaColor c.r c.g c.b c.a := by
  unfold modelConvert
  have h0 : (modelNRGBA = modelRGBA) = False := by decide
  have h1 : (modelNRGBA = modelRGBA64) = False := by decide
  have h2 : (modelNRGBA = modelNRGBA) = True := by decide
  simp only [h0, h1, h2, if_false, if_true]
  rw [h]
  have hne : (255 : Nat) ≠ 0 := by decide
  simp only [hne, if_false, if_true]

theorem modelConvert_nrgba_bounded (c : Color)
    (hpre : c.r ≤ c.a ∧ c.g ≤ c.a ∧ c.b ≤ c.a)
    (ha : 0 < c.a) (hmax : c.a ≤ 255) :
    (modelConvert modelNRGBA c).r ≤ 255 ∧
    (modelConvert modelNRGBA c).g ≤ 255 ∧
    (modelConvert modelNRGBA c).b ≤ 255 ∧
    (modelConvert modelNRGBA c).a = c.a := by
  unfold modelConvert
  have h0 : (modelNRGBA = modelRGBA) = False := by decide
  have h1 : (modelNRGBA = modelRGBA64) = False := by decide
  have h2 : (modelNRGBA = modelNRGBA) = True := by decide
  simp only [h0, h1, h2, if_false, if_true]
  have hz : c.a ≠ 0 := by omega
  by_cases ho : c.a = 255
  · simp only [ho, if_true]
    have hrb : c.r ≤ 255 := by omega
    have hgb : c.g ≤ 255 := by omega
    have hbb : c.b ≤ 255 := by omega
    dsimp only [rgbaColor]
    exact ⟨hrb, hgb, hbb, rfl⟩
  · simp only [hz, ho, if_false]
    have bound : ∀ x : Nat, x ≤ c.a → (x * 255) / c.a ≤ 255 := by
      intro x hx
      apply Nat.div_le_of_le_mul
      have := Nat.mul_le_mul_right 255 hx
      omega
    dsimp only [rgbaColor]
    exact ⟨bound c.r hpre.1, bound c.g hpre.2.1, bound c.b hpre.2.2, rfl⟩

theorem modelConvert_alpha_of_rgba (a : Nat) (ha : a < 256) :
    modelConvert modelALPHA (rgbaColor 0 0 0 a) = rgbaColor a a a a := by
  unfold modelConvert
  have h0 : (modelALPHA = modelRGBA) = False := by decide
  have h1 : (modelALPHA = modelRGBA64) = False := by decide
  have h2 : (modelALPHA = modelNRGBA) = False := by decide
  have h3 : (modelALPHA = modelNRGBA64) = False := by decide
  have h4 : (modelALPHA = modelALPHA) = True := by decide
  simp only [h0, h1, h2, h3, h4, if_false, if_true]
  unfold rgbaColor rgba64Color
  have hlt := byte_mul257_lt a ha
  rw [Nat.mod_eq_of_lt hlt, byte_mul257_high a ha, Nat.mod_eq_of_lt ha]

theorem grayByte_of_gray (v : Nat) :
    grayByte v v v = v % 256 := by
  unfold grayByte
  have hsum : 19595 * v + 38470 * v + 7471 * v = 65536 * v := by omega
  rw [hsum]
  have hdiv : (65536 * v + 32768) / 65536 = v := by
    rw [Nat.div_eq_of_lt_le] <;> omega
  rw [hdiv]

theorem modelConvert_gray_of_gray (v a : Nat) (hv : v < 256) (ha : a < 256) :
    modelConvert modelGRAY (rgbaColor v v v a) = rgbaColor v v v 255 := by
  unfold modelConvert
  have h0 : (modelGRAY = modelRGBA) = False := by decide
  have h1 : (modelGRAY = modelRGBA64) = False := by decide
  have h2 : (modelGRAY = modelNRGBA) = False := by decide
  have h3 : (modelGRAY = modelNRGBA64) = False := by decide
  have h4 : (modelGRAY = modelALPHA) = False := by decide
  have h5 : (modelGRAY = modelALPHA16) = False := by decide
  have h6 : (modelGRAY = modelGRAY) = True := by decide
  simp only [h0, h1, h2, h3, h4, h5, h6, if_false, if_true]
  simp only [rgbaColor]
  rw [grayByte_of_gray v, Nat.mod_eq_of_lt hv]

theorem modelConvert_ycbcr_of_gray (v a : Nat) (hv : v < 256) (ha : a < 256) :
    modelConvert modelYCBCR (rgbaColor v v v a) = rgbaColor v v v 255 := by
  unfold modelConvert
  have h0 : (modelYCBCR = modelRGBA) = False := by decide
  have h1 : (modelYCBCR = modelRGBA64) = False := by decide
  have h2 : (modelYCBCR = modelNRGBA) = False := by decide
  have h3 : (modelYCBCR = modelNRGBA64) = False := by decide
  have h4 : (modelYCBCR = modelALPHA) = False := by decide
  have h5 : (modelYCBCR = modelALPHA16) = False := by decide
  have h6 : (modelYCBCR = modelGRAY) = False := by decide
  have h7 : (modelYCBCR = modelGRAY16) = False := by decide
  have h8 : (modelYCBCR = modelCMYK) = False := by decide
  have h9 : (modelYCBCR = modelYCBCR) = True := by decide
  simp only [h0, h1, h2, h3, h4, h5, h6, h7, h8, h9, if_false, if_true]
  simp only [rgbaColor]
  rw [rgbToYcbcr_gray v (by omega)]
  have hv' : v % 256 = v := Nat.mod_eq_of_lt hv
  simp only [hv']
  rw [ycbcrToRgb_neutral v hv]

theorem modelConvert_cmyk_of_gray (v a : Nat) (hv : v < 256) (ha : a < 256) :
    modelConvert modelCMYK (rgbaColor v v v a) = rgbaColor v v v 255 := by
  unfold modelConvert
  have h0 : (modelCMYK = modelRGBA) = False := by decide
  have h1 : (modelCMYK = modelRGBA64) = False := by decide
  have h2 : (modelCMYK = modelNRGBA) = False := by decide
  have h3 : (modelCMYK = modelNRGBA64) = False := by decide
  have h4 : (modelCMYK = modelALPHA) = False := by decide
  have h5 : (modelCMYK = modelALPHA16) = False := by decide
  have h6 : (modelCMYK = modelGRAY) = False := by decide
  have h7 : (modelCMYK = modelGRAY16) = False := by decide
  have h8 : (modelCMYK = modelCMYK) = True := by decide
  simp only [h0, h1, h2, h3, h4, h5, h6, h7, h8, if_false, if_true]
  simp only [rgbaColor]
  rw [rgbToCmyk_gray v (by omega)]
  unfold rgbaFromCmyk cmykToRgb
  dsimp only
  have hsub0 : (255 : Nat) - 0 = 255 := by decide
  have hw : (255 : Nat) - (255 - v) = v := by omega
  simp only [hsub0, hw]
  have hround : (255 * v + 127) / 255 = v := by
    rw [Nat.mul_comm 255 v]
    exact round255 v
  simp only [hround, rgbaColor]

/-! ## Pixel strides, offsets and RGBA buffers (`image_new_rgba`, `image_rgba_at/set`) -/

/-- `image_new_rgba` width clamp (`image.x:224-227`): negative `dx` becomes 0. -/
def rectWidthNat (r : Rect) : Nat :=
  let d := r.maxX - r.minX
  if d < 0 then 0 else d.toNat

/-- Height clamp used by `image_new_rgba` and all typed image constructors. -/
def rectHeightNat (r : Rect) : Nat :=
  let d := r.maxY - r.minY
  if d < 0 then 0 else d.toNat

theorem rectWidthNat_nonneg (r : Rect) : 0 ≤ rectWidthNat r := by
  unfold rectWidthNat
  dsimp only
  split <;> omega

theorem rectHeightNat_nonneg (r : Rect) : 0 ≤ rectHeightNat r := by
  unfold rectHeightNat
  dsimp only
  split <;> omega

theorem rectWidthNat_eq_dx_toNat (r : Rect) (h : 0 ≤ r.maxX - r.minX) :
    rectWidthNat r = (r.maxX - r.minX).toNat := by
  unfold rectWidthNat
  have : ¬ (r.maxX - r.minX < 0) := by omega
  simp [this]

theorem rectHeightNat_eq_dy_toNat (r : Rect) (h : 0 ≤ r.maxY - r.minY) :
    rectHeightNat r = (r.maxY - r.minY).toNat := by
  unfold rectHeightNat
  have : ¬ (r.maxY - r.minY < 0) := by omega
  simp [this]

/-- A modelled RGBA image: rectangle, row stride in bytes, pixel buffer length
    and byte-addressable pixel buffer. -/
structure ImageRGBA where
  rect : Rect
  stride : Nat
  pixLen : Nat
  pix : Nat → Nat

/-- `image_new_rgba` (`image.x:223`): zero-filled buffer with stride `w*4`. -/
def rgbaNew (r : Rect) : ImageRGBA :=
  { rect := r
    stride := rectWidthNat r * 4
    pixLen := rectWidthNat r * 4 * rectHeightNat r
    pix := fun _ => 0 }

/-- `image_rgba_pix_offset` (`image.x:239`) in signed arithmetic. -/
def rgbaPixOffsetInt (img : ImageRGBA) (x y : Int) : Int :=
  (y - img.rect.minY) * (img.stride : Int) + (x - img.rect.minX) * 4

/-- Non-negative difference form used after the bounds check. -/
def rgbaPixOffsetNat (img : ImageRGBA) (x y : Int) : Nat :=
  (y - img.rect.minY).toNat * img.stride + (x - img.rect.minX).toNat * 4

/-- `image_rgba_at` bounds predicate (`image.x:244`). -/
def rgbaInBounds (img : ImageRGBA) (x y : Int) : Bool :=
  pointIn (pt x y) img.rect

theorem rgbaInBounds_iff (img : ImageRGBA) (x y : Int) :
    rgbaInBounds img x y = true ↔
      img.rect.minX ≤ x ∧ x < img.rect.maxX ∧
      img.rect.minY ≤ y ∧ y < img.rect.maxY := by
  unfold rgbaInBounds
  rw [pointIn_eq_true_iff]
  unfold pointInProp pt
  exact Iff.rfl

/-- `image_rgba_at` (`image.x:243`): out-of-bounds returns transparent; an
    under-sized buffer also yields transparent. -/
def rgbaAt (img : ImageRGBA) (x y : Int) : Color :=
  if rgbaInBounds img x y then
    let off := rgbaPixOffsetNat img x y
    if off + 3 < img.pixLen then
      rgbaColor (img.pix off % 256) (img.pix (off + 1) % 256)
                (img.pix (off + 2) % 256) (img.pix (off + 3) % 256)
    else colorTransparent
  else colorTransparent

/-- `image_rgba_set` (`image.x:256`): clipped write into the byte buffer. -/
def rgbaSet (img : ImageRGBA) (x y : Int) (c : Color) : ImageRGBA :=
  if rgbaInBounds img x y then
    let off := rgbaPixOffsetNat img x y
    if off + 3 < img.pixLen then
      { img with
        pix := fun i =>
          if i = off then c.r % 256
          else if i = off + 1 then c.g % 256
          else if i = off + 2 then c.b % 256
          else if i = off + 3 then c.a % 256
          else img.pix i }
    else img
  else img

theorem rgbaNew_stride (r : Rect) : (rgbaNew r).stride = rectWidthNat r * 4 := rfl
theorem rgbaNew_len (r : Rect) :
    (rgbaNew r).pixLen = rectWidthNat r * 4 * rectHeightNat r := rfl
theorem rgbaNew_rect (r : Rect) : (rgbaNew r).rect = r := rfl

theorem rgbaPixOffsetInt_add_x (img : ImageRGBA) (x y : Int) :
    rgbaPixOffsetInt img (x + 1) y = rgbaPixOffsetInt img x y + 4 := by
  unfold rgbaPixOffsetInt
  omega

theorem rgbaPixOffsetInt_add_y (img : ImageRGBA) (x y : Int) :
    rgbaPixOffsetInt img x (y + 1) = rgbaPixOffsetInt img x y + img.stride := by
  unfold rgbaPixOffsetInt
  have hy : y + 1 - img.rect.minY = (y - img.rect.minY) + 1 := by omega
  rw [hy, Int.add_mul]
  simp
  omega

theorem rgbaPixOffsetInt_origin (img : ImageRGBA) :
    rgbaPixOffsetInt img img.rect.minX img.rect.minY = 0 := by
  unfold rgbaPixOffsetInt
  simp

theorem rgbaPixOffsetNat_origin (img : ImageRGBA) :
    rgbaPixOffsetNat img img.rect.minX img.rect.minY = 0 := by
  unfold rgbaPixOffsetNat
  simp

theorem rgbaPixOffsetNat_eq_cast (img : ImageRGBA) (x y : Int)
    (hx : img.rect.minX ≤ x) (hy : img.rect.minY ≤ y) :
    (rgbaPixOffsetNat img x y : Int) = rgbaPixOffsetInt img x y := by
  unfold rgbaPixOffsetNat rgbaPixOffsetInt
  have hx0 : 0 ≤ x - img.rect.minX := by omega
  have hy0 : 0 ≤ y - img.rect.minY := by omega
  have hx' : ((x - img.rect.minX).toNat : Int) = x - img.rect.minX := Int.toNat_of_nonneg hx0
  have hy' : ((y - img.rect.minY).toNat : Int) = y - img.rect.minY := Int.toNat_of_nonneg hy0
  simp only [Int.natCast_add, Int.natCast_mul]
  have h4 : ((4 : Nat) : Int) = (4 : Int) := rfl
  rw [h4, hx', hy']

/-- For a newly constructed image, every in-bounds pixel has a complete
    4-byte slot inside the allocated buffer. -/
theorem rgbaNew_offset_add4_le (r : Rect) (x y : Int)
    (h : pointIn (pt x y) r = true) :
    rgbaPixOffsetNat (rgbaNew r) x y + 4 ≤ (rgbaNew r).pixLen := by
  rw [pointIn_eq_true_iff] at h
  unfold pointInProp pt at h
  dsimp only at h
  have hxge : 0 ≤ x - r.minX := by omega
  have hyge : 0 ≤ y - r.minY := by omega
  have hdxpos : 0 < r.maxX - r.minX := by omega
  have hdypos : 0 < r.maxY - r.minY := by omega
  have hdxnonneg : 0 ≤ r.maxX - r.minX := by omega
  have hdynonneg : 0 ≤ r.maxY - r.minY := by omega
  have hw : rectWidthNat r = (r.maxX - r.minX).toNat := rectWidthNat_eq_dx_toNat r hdxnonneg
  have hh : rectHeightNat r = (r.maxY - r.minY).toNat := rectHeightNat_eq_dy_toNat r hdynonneg
  have hxlt : (x - r.minX).toNat < rectWidthNat r := by
    rw [hw]
    have hlt : x - r.minX < r.maxX - r.minX := by omega
    exact (Int.toNat_lt_toNat hdxpos).2 hlt
  have hylt : (y - r.minY).toNat < rectHeightNat r := by
    rw [hh]
    have hlt : y - r.minY < r.maxY - r.minY := by omega
    exact (Int.toNat_lt_toNat hdypos).2 hlt
  have hwpos : 0 < rectWidthNat r := by omega
  have hhpos : 0 < rectHeightNat r := by omega
  have hxle : (x - r.minX).toNat + 1 ≤ rectWidthNat r := by omega
  have hyle : (y - r.minY).toNat + 1 ≤ rectHeightNat r := by omega
  have hmulx : (x - r.minX).toNat * 4 + 4 ≤ rectWidthNat r * 4 := by
    have h := Nat.mul_le_mul_right 4 hxle
    simp only [Nat.add_mul, Nat.one_mul] at h
    omega
  have hmuly : (y - r.minY).toNat * (rectWidthNat r * 4) ≤
      (rectHeightNat r - 1) * (rectWidthNat r * 4) := by
    apply Nat.mul_le_mul_right
    exact Nat.le_sub_one_of_lt hylt
  have hdecomp : (rectHeightNat r - 1) * (rectWidthNat r * 4) + rectWidthNat r * 4 =
      rectHeightNat r * (rectWidthNat r * 4) := by
    have h1 : rectHeightNat r - 1 + 1 = rectHeightNat r := Nat.sub_add_cancel (by omega)
    calc
      (rectHeightNat r - 1) * (rectWidthNat r * 4) + rectWidthNat r * 4
          = (rectHeightNat r - 1) * (rectWidthNat r * 4) + 1 * (rectWidthNat r * 4) := by
              rw [Nat.one_mul]
      _ = (rectHeightNat r - 1 + 1) * (rectWidthNat r * 4) := by
              rw [Nat.add_mul]
      _ = rectHeightNat r * (rectWidthNat r * 4) := by rw [h1]
  have hoff : rgbaPixOffsetNat (rgbaNew r) x y + 4 ≤
      (rectHeightNat r - 1) * (rectWidthNat r * 4) + rectWidthNat r * 4 := by
    unfold rgbaPixOffsetNat
    dsimp only [rgbaNew]
    omega
  have hlen : (rgbaNew r).pixLen = rectHeightNat r * (rectWidthNat r * 4) := by
    dsimp only [rgbaNew]
    exact Nat.mul_comm (rectWidthNat r * 4) (rectHeightNat r)
  rw [hlen]
  omega

theorem rgbaNew_at_inbounds_transparent (r : Rect) (x y : Int)
    (h : pointIn (pt x y) r = true) :
    rgbaAt (rgbaNew r) x y = colorTransparent := by
  have hb := rgbaNew_offset_add4_le r x y h
  have hin : rgbaInBounds (rgbaNew r) x y = true := by
    unfold rgbaInBounds; exact h
  have hok : rgbaPixOffsetNat (rgbaNew r) x y + 3 < (rgbaNew r).pixLen := by
    omega
  unfold rgbaAt
  simp only [hin, hok, if_true]
  unfold colorTransparent rgbaColor
  unfold rgbaNew
  simp

theorem rgbaAt_outside_transparent (img : ImageRGBA) (x y : Int)
    (h : pointIn (pt x y) img.rect = false) :
    rgbaAt img x y = colorTransparent := by
  have hin : rgbaInBounds img x y = false := h
  unfold rgbaAt
  simp [hin]

theorem rgbaAt_buffer_short_transparent (img : ImageRGBA) (x y : Int)
    (hin : rgbaInBounds img x y = true)
    (hshort : ¬ rgbaPixOffsetNat img x y + 3 < img.pixLen) :
    rgbaAt img x y = colorTransparent := by
  unfold rgbaAt
  simp [hin, hshort]

theorem rgbaSet_outside_noop (img : ImageRGBA) (x y : Int) (c : Color)
    (h : pointIn (pt x y) img.rect = false) :
    rgbaSet img x y c = img := by
  have hin : rgbaInBounds img x y = false := h
  unfold rgbaSet
  simp [hin]

theorem rgbaSet_short_noop (img : ImageRGBA) (x y : Int) (c : Color)
    (hin : rgbaInBounds img x y = true)
    (hshort : ¬ rgbaPixOffsetNat img x y + 3 < img.pixLen) :
    rgbaSet img x y c = img := by
  unfold rgbaSet
  simp [hin, hshort]

theorem rgbaSet_get_same (img : ImageRGBA) (x y : Int) (c : Color)
    (hin : rgbaInBounds img x y = true)
    (hok : rgbaPixOffsetNat img x y + 3 < img.pixLen) :
    rgbaAt (rgbaSet img x y c) x y =
      rgbaColor (c.r % 256) (c.g % 256) (c.b % 256) (c.a % 256) := by
  have hrect : (rgbaSet img x y c).rect = img.rect := by
    unfold rgbaSet; simp [hin, hok]
  have hstride : (rgbaSet img x y c).stride = img.stride := by
    unfold rgbaSet; simp [hin, hok]
  have hlen : (rgbaSet img x y c).pixLen = img.pixLen := by
    unfold rgbaSet; simp [hin, hok]
  have hin' : rgbaInBounds (rgbaSet img x y c) x y = true := by
    unfold rgbaInBounds; rw [hrect]; exact hin
  have hoff : rgbaPixOffsetNat (rgbaSet img x y c) x y =
      rgbaPixOffsetNat img x y := by
    unfold rgbaPixOffsetNat; rw [hrect, hstride]
  have hok' : rgbaPixOffsetNat (rgbaSet img x y c) x y + 3 <
      (rgbaSet img x y c).pixLen := by
    rw [hoff, hlen]; exact hok
  have hpix : (rgbaSet img x y c).pix = fun i =>
      if i = rgbaPixOffsetNat img x y then c.r % 256
      else if i = rgbaPixOffsetNat img x y + 1 then c.g % 256
      else if i = rgbaPixOffsetNat img x y + 2 then c.b % 256
      else if i = rgbaPixOffsetNat img x y + 3 then c.a % 256
      else img.pix i := by
    unfold rgbaSet
    simp [hin, hok]
  unfold rgbaAt
  simp only [hin', hok', if_true]
  rw [hoff, hpix]
  dsimp only
  have e0 : (if rgbaPixOffsetNat img x y = rgbaPixOffsetNat img x y then c.r % 256
      else if rgbaPixOffsetNat img x y = rgbaPixOffsetNat img x y + 1 then c.g % 256
      else if rgbaPixOffsetNat img x y = rgbaPixOffsetNat img x y + 2 then c.b % 256
      else if rgbaPixOffsetNat img x y = rgbaPixOffsetNat img x y + 3 then c.a % 256
      else img.pix (rgbaPixOffsetNat img x y)) = c.r % 256 := by simp
  have e1 : (if rgbaPixOffsetNat img x y + 1 = rgbaPixOffsetNat img x y then c.r % 256
      else if rgbaPixOffsetNat img x y + 1 = rgbaPixOffsetNat img x y + 1 then c.g % 256
      else if rgbaPixOffsetNat img x y + 1 = rgbaPixOffsetNat img x y + 2 then c.b % 256
      else if rgbaPixOffsetNat img x y + 1 = rgbaPixOffsetNat img x y + 3 then c.a % 256
      else img.pix (rgbaPixOffsetNat img x y + 1)) = c.g % 256 := by
    have hne : ¬ (rgbaPixOffsetNat img x y + 1 = rgbaPixOffsetNat img x y) := by omega
    simp [hne]
  have e2 : (if rgbaPixOffsetNat img x y + 2 = rgbaPixOffsetNat img x y then c.r % 256
      else if rgbaPixOffsetNat img x y + 2 = rgbaPixOffsetNat img x y + 1 then c.g % 256
      else if rgbaPixOffsetNat img x y + 2 = rgbaPixOffsetNat img x y + 2 then c.b % 256
      else if rgbaPixOffsetNat img x y + 2 = rgbaPixOffsetNat img x y + 3 then c.a % 256
      else img.pix (rgbaPixOffsetNat img x y + 2)) = c.b % 256 := by
    have hne1 : ¬ (rgbaPixOffsetNat img x y + 2 = rgbaPixOffsetNat img x y) := by omega
    have hne2 : ¬ (rgbaPixOffsetNat img x y + 2 = rgbaPixOffsetNat img x y + 1) := by omega
    simp [hne1, hne2]
  have e3 : (if rgbaPixOffsetNat img x y + 3 = rgbaPixOffsetNat img x y then c.r % 256
      else if rgbaPixOffsetNat img x y + 3 = rgbaPixOffsetNat img x y + 1 then c.g % 256
      else if rgbaPixOffsetNat img x y + 3 = rgbaPixOffsetNat img x y + 2 then c.b % 256
      else if rgbaPixOffsetNat img x y + 3 = rgbaPixOffsetNat img x y + 3 then c.a % 256
      else img.pix (rgbaPixOffsetNat img x y + 3)) = c.a % 256 := by
    have hne1 : ¬ (rgbaPixOffsetNat img x y + 3 = rgbaPixOffsetNat img x y) := by omega
    have hne2 : ¬ (rgbaPixOffsetNat img x y + 3 = rgbaPixOffsetNat img x y + 1) := by omega
    have hne3 : ¬ (rgbaPixOffsetNat img x y + 3 = rgbaPixOffsetNat img x y + 2) := by omega
    simp [hne1, hne2, hne3]
  rw [e0, e1, e2, e3]
  simp only [Nat.mod_eq_of_lt (Nat.mod_lt _ (show 0 < 256 by decide))]

theorem rgbaSet_preserves_rect (img : ImageRGBA) (x y : Int) (c : Color)
    (hin : rgbaInBounds img x y = true) :
    (rgbaSet img x y c).rect = img.rect := by
  unfold rgbaSet
  by_cases hok : rgbaPixOffsetNat img x y + 3 < img.pixLen <;> simp [hin, hok]

/-- `image_rgba_sub_image` (`image.x:295`). -/
def rgbaSubImage (img : ImageRGBA) (r : Rect) : ImageRGBA :=
  { img with rect := rectIntersect img.rect r }

theorem rgbaSubImage_rect (img : ImageRGBA) (r : Rect) :
    (rgbaSubImage img r).rect = rectIntersect img.rect r := rfl

theorem rgbaSubImage_point_iff (img : ImageRGBA) (r : Rect) (x y : Int) :
    rgbaInBounds (rgbaSubImage img r) x y = true ↔
      rgbaInBounds img x y = true ∧ pointIn (pt x y) r = true := by
  unfold rgbaSubImage rgbaInBounds
  rw [pointIn_intersect_iff]

/-- `image_rgba_opaque` byte scan (`image.x:286`), unrolled with fuel. -/
def opaqueLoop (img : ImageRGBA) (i : Nat) (fuel : Nat) : Bool :=
  match fuel with
  | 0 => true
  | fuel + 1 =>
    if i < img.pixLen then
      if img.pix i % 256 != 255 then false
      else opaqueLoop img (i + 4) fuel
    else true

/-- `image_rgba_opaque` (`image.x:286`): scan alpha bytes every 4 bytes. -/
def rgbaOpaque (img : ImageRGBA) : Bool :=
  opaqueLoop img 3 (img.pixLen / 4 + 1)

theorem rgbaOpaque_empty (img : ImageRGBA) (h : img.pixLen = 0) :
    rgbaOpaque img = true := by
  unfold rgbaOpaque opaqueLoop
  have hnot : ¬ (3 < img.pixLen) := by omega
  simp [hnot]

theorem rgbaOpaque_false_of_first_alpha (img : ImageRGBA)
    (hlen : 3 < img.pixLen) (hbyte : img.pix 3 % 256 ≠ 255) :
    rgbaOpaque img = false := by
  unfold rgbaOpaque opaqueLoop
  simp [hlen, hbyte]

theorem rgbaOpaque_new_nonempty_false (r : Rect)
    (hw : 0 < rectWidthNat r) (hh : 0 < rectHeightNat r) :
    rgbaOpaque (rgbaNew r) = false := by
  apply rgbaOpaque_false_of_first_alpha
  · have h4 : 4 ≤ rectWidthNat r * 4 := by omega
    have h4h : 4 * rectHeightNat r ≤ (rectWidthNat r * 4) * rectHeightNat r :=
      Nat.mul_le_mul_right (rectHeightNat r) h4
    have hpos : 4 ≤ 4 * rectHeightNat r := by omega
    dsimp only [rgbaNew]
    omega
  · dsimp only [rgbaNew]
    decide

/-! ## PNG filter, Paeth and big-endian helpers (`image.x:307-368`) -/

def intAbs (x : Int) : Int := if x < 0 then -x else x

theorem intAbs_nonneg (x : Int) : 0 ≤ intAbs x := by
  unfold intAbs; split <;> omega

/-- `image_png_paeth` (`image.x:324`): predictor selects `a`, `b` or `c`
    with the smallest absolute distance from `a + b - c`. -/
def pngPaeth (a b c : Int) : Int :=
  let p := a + b - c
  let pa := intAbs (p - a)
  let pb := intAbs (p - b)
  let pc := intAbs (p - c)
  if pa <= pb && pa <= pc then a
  else if pb <= pc then b
  else c

theorem pngPaeth_one_of (a b c : Int) :
    pngPaeth a b c = a ∨ pngPaeth a b c = b ∨ pngPaeth a b c = c := by
  unfold pngPaeth
  dsimp only
  split
  · exact Or.inl rfl
  · split
    · exact Or.inr (Or.inl rfl)
    · exact Or.inr (Or.inr rfl)

theorem pngPaeth_bound (a b c : Int) (ha : 0 ≤ a ∧ a ≤ 255)
    (hb : 0 ≤ b ∧ b ≤ 255) (hc : 0 ≤ c ∧ c ≤ 255) :
    0 ≤ pngPaeth a b c ∧ pngPaeth a b c ≤ 255 := by
  rcases pngPaeth_one_of a b c with h | h | h <;> rw [h] <;> omega

theorem pngPaeth_eq_a_of_b_eq_c (a c : Int) : pngPaeth a c c = a := by
  unfold pngPaeth intAbs
  dsimp only
  have h0 : a + c - c - a = 0 := by omega
  have hpc : a + c - c - c = a - c := by omega
  rw [h0, hpc]
  have hz : (if (0 : Int) < 0 then -(0 : Int) else (0 : Int)) = 0 := by decide
  rw [hz]
  have habs : 0 ≤ (if a - c < 0 then -(a - c) else a - c) := by
    split <;> omega
  have hcond : (decide (0 ≤ (if a - c < 0 then -(a - c) else a - c)) &&
      decide (0 ≤ (if a - c < 0 then -(a - c) else a - c))) = true := by
    simp [habs]
  rw [hcond]
  simp

/-- Byte-level reconstruction for one PNG scanline byte (`image.x:356-362`).
    Unknown filter bytes are rejected (`none`); valid filters return `some`
    of the reconstructed byte. -/
def pngUnfilterByte (filter value left up upleft : Nat) : Option Nat :=
  if filter = 0 then some value
  else if filter = 1 then some ((value + left) % 256)
  else if filter = 2 then some ((value + up) % 256)
  else if filter = 3 then some ((value + (left + up) / 2) % 256)
  else if filter = 4 then
    some ((value + (pngPaeth (left : Int) (up : Int) (upleft : Int)).toNat) % 256)
  else none

theorem pngUnfilterByte_filter0 (value left up upleft : Nat) :
    pngUnfilterByte 0 value left up upleft = some value := by
  simp [pngUnfilterByte]

theorem pngUnfilterByte_filter1 (value left up upleft : Nat) :
    pngUnfilterByte 1 value left up upleft = some ((value + left) % 256) := by
  simp [pngUnfilterByte]

theorem pngUnfilterByte_filter2 (value left up upleft : Nat) :
    pngUnfilterByte 2 value left up upleft = some ((value + up) % 256) := by
  simp [pngUnfilterByte]

theorem pngUnfilterByte_filter3 (value left up upleft : Nat) :
    pngUnfilterByte 3 value left up upleft =
      some ((value + (left + up) / 2) % 256) := by
  simp [pngUnfilterByte]

theorem pngUnfilterByte_filter4 (value left up upleft : Nat) :
    pngUnfilterByte 4 value left up upleft =
      some ((value + (pngPaeth (left : Int) (up : Int) (upleft : Int)).toNat) % 256) := by
  simp [pngUnfilterByte]

theorem pngUnfilterByte_unknown (filter value left up upleft : Nat)
    (h : 5 ≤ filter) : pngUnfilterByte filter value left up upleft = none := by
  unfold pngUnfilterByte
  have h0 : filter ≠ 0 := by omega
  have h1 : filter ≠ 1 := by omega
  have h2 : filter ≠ 2 := by omega
  have h3 : filter ≠ 3 := by omega
  have h4 : filter ≠ 4 := by omega
  simp [h0, h1, h2, h3, h4]

theorem pngUnfilterByte_lt256 (filter value left up upleft out : Nat)
    (hv : value < 256)
    (h : pngUnfilterByte filter value left up upleft = some out) : out < 256 := by
  unfold pngUnfilterByte at h
  split at h
  · simp at h; subst h; exact hv
  · split at h
    · simp at h; subst h; exact Nat.mod_lt _ (show 0 < 256 by decide)
    · split at h
      · simp at h; subst h; exact Nat.mod_lt _ (show 0 < 256 by decide)
      · split at h
        · simp at h; subst h; exact Nat.mod_lt _ (show 0 < 256 by decide)
        · split at h
          · simp at h; subst h; exact Nat.mod_lt _ (show 0 < 256 by decide)
          · simp at h

/-- Append four big-endian bytes (`image_png_append_u32be`, `image.x:317`). -/
def appendU32Be (out : List Nat) (v : Nat) : List Nat :=
  out ++ [v / 16777216 % 256, v / 65536 % 256, v / 256 % 256, v % 256]

/-- Read four big-endian bytes (`image_png_u32be`, `image.x:313`). -/
def byteAt (data : List Nat) (i : Nat) : Nat := data.getD i 0 % 256

def u32BeAt (data : List Nat) (offset : Nat) : Nat :=
  byteAt data offset * 16777216 + byteAt data (offset + 1) * 65536 +
  byteAt data (offset + 2) * 256 + byteAt data (offset + 3)

theorem byteAt_lt256 (data : List Nat) (i : Nat) : byteAt data i < 256 :=
  Nat.mod_lt _ (show 0 < 256 by decide)

theorem getD_append_ge (a b : List Nat) (i : Nat) (h : a.length ≤ i) :
    (a ++ b).getD i 0 = b.getD (i - a.length) 0 := by
  induction a generalizing i with
  | nil => simp
  | cons x xs ih =>
    cases i with
    | zero => simp at h
    | succ i' =>
      simp only [List.length_cons] at h
      have hle' : xs.length ≤ i' := by omega
      have hsim : i' + 1 - (x :: xs).length = i' - xs.length := by
        simp only [List.length_cons]; omega
      simp only [List.cons_append, List.getD_cons_succ, hsim]
      exact ih i' hle' 

theorem appendU32Be_length (out : List Nat) (v : Nat) :
    (appendU32Be out v).length = out.length + 4 := by
  simp [appendU32Be]

theorem u32BeAt_lt (data : List Nat) (offset : Nat) :
    u32BeAt data offset < 4294967296 := by
  unfold u32BeAt
  have h0 := byteAt_lt256 data offset
  have h1 := byteAt_lt256 data (offset + 1)
  have h2 := byteAt_lt256 data (offset + 2)
  have h3 := byteAt_lt256 data (offset + 3)
  omega

/-! ## Palette lookup and conversion (`image_palette_index`, `image_palette_convert`, `image_palette_entry`) -/

/-- `image_palette_entry` (`image.x:1389`): converts a color to a palette
    entry, filling 16-bit fields through `image_color_*16`. -/
def paletteEntry (c : Color) : Color :=
  { r := c.r, g := c.g, b := c.b, a := c.a
    r16 := colorR16 c, g16 := colorG16 c
    b16 := colorB16 c, a16 := colorA16 c }

theorem paletteEntry_rgbaColor (r g b a : Nat)
    (hr : r < 256) (hg : g < 256) (hb : b < 256) (ha : a < 256) :
    paletteEntry (rgbaColor r g b a) = rgbaColor r g b a := by
  unfold paletteEntry
  rw [colorR16_rgbaColor r g b a hr, colorG16_rgbaColor r g b a hg,
      colorB16_rgbaColor r g b a hb, colorA16_rgbaColor r g b a ha]
  unfold rgbaColor
  rw [Nat.mod_eq_of_lt (byte_mul257_lt r hr),
      Nat.mod_eq_of_lt (byte_mul257_lt g hg),
      Nat.mod_eq_of_lt (byte_mul257_lt b hb),
      Nat.mod_eq_of_lt (byte_mul257_lt a ha)]

/-- Channel equality used by `image_palette_index` (`image.x:1372`). -/
def paletteMatch (p c : Color) : Bool :=
  p.r == c.r && p.g == c.g && p.b == c.b && p.a == c.a

theorem paletteMatch_iff (p c : Color) :
    paletteMatch p c = true ↔ p.r = c.r ∧ p.g = c.g ∧ p.b = c.b ∧ p.a = c.a := by
  unfold paletteMatch
  simp only [Bool.and_eq_true, beq_iff_eq]
  constructor
  · rintro ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩
    exact ⟨h1, h2, h3, h4⟩
  · rintro ⟨h1, h2, h3, h4⟩
    exact ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩

theorem paletteMatch_refl (c : Color) : paletteMatch c c = true := by
  rw [paletteMatch_iff]; exact ⟨rfl, rfl, rfl, rfl⟩

theorem paletteMatch_symm (p c : Color) (h : paletteMatch p c = true) :
    paletteMatch c p = true := by
  rw [paletteMatch_iff] at h ⊢
  exact ⟨h.1.symm, h.2.1.symm, h.2.2.1.symm, h.2.2.2.symm⟩

/-- First-match index search returned by `image_palette_index` (`image.x:1368`). -/
def paletteFind : List Color → Color → Option Nat
  | [], _ => none
  | p :: ps, c =>
    if paletteMatch p c then some 0
    else (paletteFind ps c).map (fun i => i + 1)

theorem paletteFind_nil (c : Color) : paletteFind [] c = none := rfl

theorem paletteFind_head_match (p : Color) (ps : List Color) (c : Color)
    (h : paletteMatch p c = true) : paletteFind (p :: ps) c = some 0 := by
  simp [paletteFind, h]

theorem paletteFind_some_lt (l : List Color) (c : Color) (i : Nat)
    (h : paletteFind l c = some i) : i < l.length := by
  induction l generalizing i with
  | nil => simp [paletteFind] at h
  | cons p ps ih =>
    unfold paletteFind at h
    by_cases hm : paletteMatch p c = true
    · simp [hm] at h
      subst h
      simp
    · simp only [hm, Bool.false_eq_true, if_false] at h
      cases hps : paletteFind ps c with
      | none => simp [hps] at h
      | some j =>
        simp [hps] at h
        have := ih j hps
        simp only [List.length_cons]
        omega

theorem paletteFind_some_match (l : List Color) (c : Color) (i : Nat)
    (h : paletteFind l c = some i) :
    i < l.length ∧ paletteMatch (l.getD i c) c = true := by
  induction l generalizing i with
  | nil => simp [paletteFind] at h
  | cons p ps ih =>
    unfold paletteFind at h
    by_cases hm : paletteMatch p c = true
    · simp [hm] at h
      subst h
      simp [hm]
    · simp only [hm, Bool.false_eq_true, if_false] at h
      cases hps : paletteFind ps c with
      | none => simp [hps] at h
      | some j =>
        simp [hps] at h
        have hi : i = j + 1 := by omega
        have ih' := ih j hps
        refine ⟨by simp only [List.length_cons]; omega, ?_⟩
        subst hi
        simp only [List.getD_cons_succ]
        exact ih'.2

theorem paletteFind_none_no_match (l : List Color) (c : Color)
    (h : paletteFind l c = none) :
    ∀ i, i < l.length → paletteMatch (l.getD i c) c = false := by
  induction l with
  | nil => intro i hi; simp at hi
  | cons p ps ih =>
    unfold paletteFind at h
    by_cases hm : paletteMatch p c = true
    · simp [hm] at h
    · have hmf : paletteMatch p c = false := by
        cases hv : paletteMatch p c with
        | false => rfl
        | true => exact (hm hv).elim
      simp only [hmf, Bool.false_eq_true, if_false] at h
      cases hps : paletteFind ps c with
      | some j => simp [hps] at h
      | none =>
        intro i hi
        cases i with
        | zero =>
          simp only [List.getD_cons_zero]
          exact hmf
        | succ i' =>
          simp only [List.getD_cons_succ] at hi ⊢
          apply ih hps i'
          simp only [List.length_cons] at hi
          omega

theorem paletteFind_some_of_match (l : List Color) (c : Color) (k : Nat)
    (hk : k < l.length) (hm : paletteMatch (l.getD k c) c = true) :
    ∃ i, paletteFind l c = some i := by
  induction l generalizing k with
  | nil => simp at hk
  | cons p ps ih =>
    cases k with
    | zero =>
      simp only [List.getD_cons_zero] at hm
      exact ⟨0, by simp [paletteFind, hm]⟩
    | succ k' =>
      unfold paletteFind
      by_cases hp : paletteMatch p c = true
      · exact ⟨0, by simp [hp]⟩
      · simp only [hp, Bool.false_eq_true, if_false]
        have hk' : k' < ps.length := by simp at hk; omega
        have hm' : paletteMatch (ps.getD k' c) c = true := by
          simpa [List.getD_cons_succ] using hm
        obtain ⟨j, hj⟩ := ih k' hk' hm'
        exact ⟨j + 1, by simp [hj]⟩

theorem paletteFind_some_first (l : List Color) (c : Color)
    (h : ∃ i, paletteFind l c = some i) :
    ∃ i, paletteFind l c = some i ∧
      (∀ j, j < i → paletteMatch (l.getD j c) c = false) := by
  induction l with
  | nil => rcases h with ⟨i, hi⟩; simp [paletteFind] at hi
  | cons p ps ih =>
    unfold paletteFind at h ⊢
    by_cases hm : paletteMatch p c = true
    · refine ⟨0, by simp [hm], ?_⟩
      intro j hj; omega
    · simp only [hm, Bool.false_eq_true, if_false] at h ⊢
      rcases h with ⟨i, hi⟩
      cases hps : paletteFind ps c with
      | none => simp [hps] at hi
      | some j =>
        simp [hps] at hi
        obtain ⟨k, hk, hnone⟩ := ih ⟨j, hps⟩
        have hjk : j = k := by
          rw [hps] at hk
          exact Option.some.inj hk
        refine ⟨k + 1, ?_, ?_⟩
        · simp only [hps, Option.map_some, Option.some.injEq]
          omega
        · intro t ht
          cases t with
          | zero =>
            simp only [List.getD_cons_zero]
            exact Bool.eq_false_iff.mpr hm
          | succ t' =>
            simp only [List.getD_cons_succ]
            apply hnone t'
            omega

theorem paletteIndex_nil (c : Color) : (match paletteFind [] c with | some i => (i : Int) | none => -1) = -1 := rfl

/-- `image_palette_index` (`image.x:1368`): first matching palette entry or -1. -/
def paletteIndex (pal : List Color) (c : Color) : Int :=
  match paletteFind pal c with
  | some i => (i : Int)
  | none => -1

theorem paletteIndex_some (pal : List Color) (c : Color) (i : Nat)
    (h : paletteFind pal c = some i) : paletteIndex pal c = (i : Int) := by
  unfold paletteIndex; rw [h]

theorem paletteIndex_none (pal : List Color) (c : Color)
    (h : paletteFind pal c = none) : paletteIndex pal c = -1 := by
  unfold paletteIndex; rw [h]

theorem paletteIndex_nonneg_of_match (pal : List Color) (c : Color) (k : Nat)
    (hk : k < pal.length) (hm : paletteMatch (pal.getD k c) c = true) :
    0 ≤ paletteIndex pal c := by
  obtain ⟨i, hi⟩ := paletteFind_some_of_match pal c k hk hm
  rw [paletteIndex_some pal c i hi]
  omega

theorem paletteIndex_neg_one_of_no_match (pal : List Color) (c : Color)
    (h : ∀ k, k < pal.length → paletteMatch (pal.getD k c) c = false) :
    paletteIndex pal c = -1 := by
  cases hfind : paletteFind pal c with
  | none => exact paletteIndex_none pal c hfind
  | some i =>
    have hs := paletteFind_some_match pal c i hfind
    have hf := h i hs.1
    rw [hs.2] at hf
    contradiction

/-- Absolute channel difference used by the nearest-palette squared distance. -/
def channelDiff (a b : Nat) : Nat :=
  if a ≤ b then b - a else a - b

theorem channelDiff_self (a : Nat) : channelDiff a a = 0 := by
  unfold channelDiff
  simp

/-- Squared RGBA distance between a palette entry and a target colour
    (equivalent to the source's signed `dr*dr + dg*dg + db*db + da*da`). -/
def paletteDist (p c : Color) : Nat :=
  (channelDiff p.r c.r) ^ 2 + (channelDiff p.g c.g) ^ 2 +
  (channelDiff p.b c.b) ^ 2 + (channelDiff p.a c.a) ^ 2

/-- Nearest palette colour in left-to-right order, ties choosing the earlier
    entry (strict improvement only). -/
def paletteNearestColor (c : Color) : List Color → Color
  | [] => c
  | [p] => p
  | p :: q :: qs =>
    let best := paletteNearestColor c (q :: qs)
    if paletteDist p c ≤ paletteDist best c then p else best

theorem paletteNearestColor_mem (c : Color) : ∀ (l : List Color),
    l ≠ [] → paletteNearestColor c l ∈ l
  | [], h => absurd rfl h
  | [p], _ => by simp [paletteNearestColor]
  | p :: q :: qs, _ => by
    unfold paletteNearestColor
    dsimp only
    split
    · exact List.mem_cons_self
    · exact List.mem_cons_of_mem p
        (paletteNearestColor_mem c (q :: qs) (by simp))

theorem paletteNearestColor_min (c : Color) : ∀ (l : List Color) (hne : l ≠ [])
    (p : Color), p ∈ l →
    paletteDist (paletteNearestColor c l) c ≤ paletteDist p c
  | [], hne, _, _ => absurd rfl hne
  | [p0], _, p, hp => by
    have hp0 : p = p0 := by simpa using hp
    subst hp0
    simp [paletteNearestColor]
  | p0 :: q :: qs, _, p, hp => by
    unfold paletteNearestColor
    dsimp only
    by_cases hle : paletteDist p0 c ≤
        paletteDist (paletteNearestColor c (q :: qs)) c
    · rw [if_pos hle]
      rcases List.mem_cons.mp hp with rfl | hp'
      · exact Nat.le_refl _
      · exact Nat.le_trans hle
          (paletteNearestColor_min c (q :: qs) (by simp) p hp')
    · rw [if_neg hle]
      rcases List.mem_cons.mp hp with rfl | hp'
      · exact Nat.le_of_lt (Nat.lt_of_not_ge hle)
      · exact paletteNearestColor_min c (q :: qs) (by simp) p hp'

/-- `image_palette_convert` (`image.x:1379-1419`): first exact palette match;
    otherwise the nearest palette entry by squared RGBA distance, or the
    colour unchanged for an empty palette. -/
def paletteConvert (pal : List Color) (c : Color) : Color :=
  match paletteFind pal c with
  | some i => pal.getD i c
  | none => paletteNearestColor c pal

theorem paletteConvert_nil (c : Color) : paletteConvert [] c = c := rfl

theorem paletteConvert_no_match_nearest (pal : List Color) (c : Color)
    (h : paletteFind pal c = none) :
    paletteConvert pal c = paletteNearestColor c pal := by
  unfold paletteConvert
  rw [h]

theorem paletteConvert_nearest_min (pal : List Color) (c : Color) (hne : pal ≠ [])
    (p : Color) (hp : p ∈ pal) :
    paletteDist (paletteConvert pal c) c ≤ paletteDist p c := by
  unfold paletteConvert
  cases hfind : paletteFind pal c with
  | none => exact paletteNearestColor_min c pal hne p hp
  | some i =>
    obtain ⟨_, hm⟩ := paletteFind_some_match pal c i hfind
    rw [paletteMatch_iff] at hm
    obtain ⟨hr, hg, hb, ha⟩ := hm
    have h0 : paletteDist (pal.getD i c) c = 0 := by
      unfold paletteDist
      rw [hr, hg, hb, ha]
      simp [channelDiff_self]
    rw [h0]
    exact Nat.zero_le _

theorem getD_mem_of_lt {α : Type} (l : List α) (fallback : α) (i : Nat)
    (h : i < l.length) : l.getD i fallback ∈ l := by
  induction l generalizing i with
  | nil => simp at h
  | cons a as ih =>
    cases i with
    | zero => simp
    | succ i' =>
      simp only [List.getD_cons_succ]
      apply List.mem_cons_of_mem
      apply ih
      simp at h; omega

theorem paletteConvert_mem_nonempty (pal : List Color) (c : Color)
    (hne : pal ≠ []) : ∃ p, p ∈ pal ∧ paletteConvert pal c = p := by
  unfold paletteConvert
  cases hfind : paletteFind pal c with
  | none =>
    exact ⟨paletteNearestColor c pal, paletteNearestColor_mem c pal hne, rfl⟩
  | some i =>
    have hs := paletteFind_some_match pal c i hfind
    refine ⟨pal.getD i c, ?_, rfl⟩
    exact getD_mem_of_lt pal c i hs.1

theorem paletteConvert_match_channels (pal : List Color) (c : Color)
    (k : Nat) (hk : k < pal.length)
    (hm : paletteMatch (pal.getD k c) c = true) :
    (paletteConvert pal c).r = c.r ∧ (paletteConvert pal c).g = c.g ∧
    (paletteConvert pal c).b = c.b ∧ (paletteConvert pal c).a = c.a := by
  obtain ⟨i, hi⟩ := paletteFind_some_of_match pal c k hk hm
  have hs := paletteFind_some_match pal c i hi
  have hpm : paletteMatch (pal.getD i c) c = true := hs.2
  rw [paletteMatch_iff] at hpm
  unfold paletteConvert
  rw [hi]
  exact hpm

theorem paletteConvert_empty_color (c : Color) : paletteConvert [] c = c := rfl

theorem getD_mem_iff_exists_getD {α : Type} (l : List α) (fallback : α) (x : α)
    (hx : x ∈ l) : ∃ k, k < l.length ∧ l.getD k fallback = x := by
  induction l with
  | nil => simp at hx
  | cons a as ih =>
    simp only [List.mem_cons] at hx
    rcases hx with rfl | hx
    · exact ⟨0, by simp, by simp⟩
    · obtain ⟨k, hk, hget⟩ := ih hx
      refine ⟨k + 1, by simp; omega, ?_⟩
      simp only [List.getD_cons_succ]
      exact hget

theorem paletteConvert_channels_idempotent (pal : List Color) (c : Color)
    (hne : pal ≠ []) :
    (paletteConvert pal (paletteConvert pal c)).r = (paletteConvert pal c).r ∧
    (paletteConvert pal (paletteConvert pal c)).g = (paletteConvert pal c).g ∧
    (paletteConvert pal (paletteConvert pal c)).b = (paletteConvert pal c).b ∧
    (paletteConvert pal (paletteConvert pal c)).a = (paletteConvert pal c).a := by
  obtain ⟨e, he_mem, hxeq⟩ := paletteConvert_mem_nonempty pal c hne
  have hxmem : paletteConvert pal c ∈ pal := by rw [hxeq]; exact he_mem
  obtain ⟨k, hk, hget⟩ := getD_mem_iff_exists_getD pal (paletteConvert pal c)
      (paletteConvert pal c) hxmem
  have hm : paletteMatch (pal.getD k (paletteConvert pal c)) (paletteConvert pal c) = true := by
    rw [hget]; exact paletteMatch_refl _
  exact paletteConvert_match_channels pal (paletteConvert pal c) k hk hm

/-! ## Median-cut quantizer helper laws (`image_quantize_rgba`, `image.x:1772`) -/

/-- Channel projection used by the median-cut range/split loops. -/
def getChannel (c : Color) (ch : Nat) : Nat :=
  match ch with
  | 0 => c.r
  | 1 => c.g
  | 2 => c.b
  | _ => c.a

/-- Per-channel (min,max) bounds; source initializes `min=255, max=0`. -/
def chBounds (ch : Nat) : List Color → Nat × Nat
  | [] => (255, 0)
  | c :: cs =>
    let r := chBounds ch cs
    (min (getChannel c ch) r.1, max (getChannel c ch) r.2)

theorem chBounds_nonempty_bounds (ch : Nat) (l : List Color) (hne : l ≠ []) :
    let r := chBounds ch l
    (∀ c ∈ l, r.1 ≤ getChannel c ch ∧ getChannel c ch ≤ r.2) ∧ r.1 ≤ r.2 := by
  induction l with
  | nil => contradiction
  | cons c cs ih =>
    cases cs with
    | nil =>
      unfold chBounds
      dsimp only
      constructor
      · intro x hx
        simp only [List.mem_singleton] at hx
        subst hx
        omega
      · omega
    | cons d ds =>
      have hne' : d :: ds ≠ [] := by simp
      have ih' := ih hne'
      unfold chBounds
      dsimp only at ih' ⊢
      constructor
      · intro x hx
        rcases List.mem_cons.mp hx with rfl | hx
        · constructor <;> omega
        · have := ih'.1 x hx
          constructor <;> omega
      · omega

theorem chBounds_max_le (ch : Nat) (l : List Color) (B : Nat) (hB : 0 ≤ B)
    (h : ∀ c ∈ l, getChannel c ch ≤ B) : (chBounds ch l).2 ≤ B := by
  induction l with
  | nil =>
    unfold chBounds
    dsimp only
    exact hB
  | cons c cs ih =>
    unfold chBounds
    dsimp only
    have hc : getChannel c ch ≤ B := h c List.mem_cons_self
    have hcs : ∀ x ∈ cs, getChannel x ch ≤ B := by
      intro x hx; exact h x (List.mem_cons_of_mem c hx)
    have := ih hcs
    omega

theorem channelRange_le255 (ch : Nat) (l : List Color)
    (hchan : ∀ c ∈ l, getChannel c ch ≤ 255) :
    (chBounds ch l).2 - (chBounds ch l).1 ≤ 255 := by
  have hmax : (chBounds ch l).2 ≤ 255 := chBounds_max_le ch l 255 (Nat.zero_le _) hchan
  have hmin : 0 ≤ (chBounds ch l).1 := Nat.zero_le _
  omega

/-- Sequential largest-range channel picker (`image.x:1828-1837`), with
    strict `>` so earlier channels win ties. -/
def pickChannel (rr gr br ar : Nat) : Nat :=
  if gr > rr then
    if br > gr then
      if ar > br then 3 else 2
    else
      if ar > gr then 3 else 1
  else
    if br > rr then
      if ar > br then 3 else 2
    else
      if ar > rr then 3 else 0

def rangeAt (rr gr br ar : Nat) (ch : Nat) : Nat :=
  match ch with
  | 0 => rr
  | 1 => gr
  | 2 => br
  | _ => ar

theorem pickChannel_lt4 (rr gr br ar : Nat) : pickChannel rr gr br ar < 4 := by
  unfold pickChannel
  by_cases h1 : gr > rr <;> simp only [h1, if_true, if_false]
  · by_cases h2 : br > gr <;> simp only [h2, if_true, if_false]
    · by_cases h3 : ar > br <;> simp only [h3, if_true, if_false] <;> decide
    · by_cases h3 : ar > gr <;> simp only [h3, if_true, if_false] <;> decide
  · by_cases h2 : br > rr <;> simp only [h2, if_true, if_false]
    · by_cases h3 : ar > br <;> simp only [h3, if_true, if_false] <;> decide
    · by_cases h3 : ar > rr <;> simp only [h3, if_true, if_false] <;> decide

theorem pickChannel_range_is_max (rr gr br ar : Nat) :
    rangeAt rr gr br ar (pickChannel rr gr br ar) =
      max (max (max rr gr) br) ar := by
  unfold pickChannel rangeAt
  by_cases h1 : gr > rr <;> simp only [h1, if_true, if_false]
  · by_cases h2 : br > gr <;> simp only [h2, if_true, if_false]
    · by_cases h3 : ar > br <;> simp only [h3, if_true, if_false] <;> omega
    · by_cases h3 : ar > gr <;> simp only [h3, if_true, if_false] <;> omega
  · by_cases h2 : br > rr <;> simp only [h2, if_true, if_false]
    · by_cases h3 : ar > br <;> simp only [h3, if_true, if_false] <;> omega
    · by_cases h3 : ar > rr <;> simp only [h3, if_true, if_false] <;> omega

theorem pickChannel_head_tie (rr gr br ar : Nat)
    (h1 : gr ≤ rr) (h2 : br ≤ rr) (h3 : ar ≤ rr) :
    pickChannel rr gr br ar = 0 := by
  unfold pickChannel
  have hg : ¬ gr > rr := by omega
  have hb : ¬ br > rr := by omega
  have ha : ¬ ar > rr := by omega
  simp [hg, hb, ha]

/-- Partition by a channel and midpoint: `< mid` goes low, `≥ mid` high. -/
def partitionLt (ch mid : Nat) : List Color → List Color × List Color
  | [] => ([], [])
  | c :: cs =>
    let p := partitionLt ch mid cs
    if getChannel c ch < mid then (c :: p.1, p.2) else (p.1, c :: p.2)

theorem partitionLt_length (ch mid : Nat) (l : List Color) :
    let p := partitionLt ch mid l
    p.1.length + p.2.length = l.length := by
  induction l with
  | nil => simp [partitionLt]
  | cons c cs ih =>
    unfold partitionLt
    dsimp only at ih ⊢
    split <;> simp only [List.length_cons] <;> omega

theorem partitionLt_low_lt (ch mid : Nat) (l : List Color) :
    ∀ c ∈ (partitionLt ch mid l).1, getChannel c ch < mid := by
  induction l with
  | nil => simp [partitionLt]
  | cons a as ih =>
    unfold partitionLt
    dsimp only
    split
    · intro c hc
      simp only [List.mem_cons] at hc
      rcases hc with rfl | hc
      · omega
      · exact ih c hc
    · exact ih

theorem partitionLt_high_ge (ch mid : Nat) (l : List Color) :
    ∀ c ∈ (partitionLt ch mid l).2, mid ≤ getChannel c ch := by
  induction l with
  | nil => simp [partitionLt]
  | cons a as ih =>
    unfold partitionLt
    dsimp only
    split
    · intro c hc
      exact ih c hc
    · intro c hc
      simp only [List.mem_cons] at hc
      rcases hc with rfl | hc
      · omega
      · exact ih c hc

theorem partitionLt_mem (ch mid : Nat) (l : List Color) (c : Color) :
    c ∈ (partitionLt ch mid l).1 ∨ c ∈ (partitionLt ch mid l).2 ↔ c ∈ l := by
  induction l with
  | nil => simp [partitionLt]
  | cons a as ih =>
    unfold partitionLt
    dsimp only
    by_cases hc : getChannel a ch < mid
    · simp only [hc, if_true]
      constructor
      · intro h
        simp only [List.mem_cons] at h ⊢
        rcases h with (rfl | h) | h
        · exact Or.inl rfl
        · exact Or.inr (ih.mp (Or.inl h))
        · exact Or.inr (ih.mp (Or.inr h))
      · intro h
        simp only [List.mem_cons] at h ⊢
        rcases h with rfl | h
        · exact Or.inl (Or.inl rfl)
        · rcases ih.mpr h with h' | h'
          · exact Or.inl (Or.inr h')
          · exact Or.inr h'
    · simp only [hc, if_false]
      constructor
      · intro h
        simp only [List.mem_cons] at h ⊢
        rcases h with h | (rfl | h)
        · exact Or.inr (ih.mp (Or.inl h))
        · exact Or.inl rfl
        · exact Or.inr (ih.mp (Or.inr h))
      · intro h
        simp only [List.mem_cons] at h ⊢
        rcases h with rfl | h
        · exact Or.inr (Or.inl rfl)
        · rcases ih.mpr h with h' | h'
          · exact Or.inl h'
          · exact Or.inr (Or.inr h')

/-- Alternating even/odd fallback split (`image.x:1867-1876`). -/
def alternateSplit : List Color → List Color × List Color
  | [] => ([], [])
  | [c] => ([c], [])
  | c0 :: c1 :: cs =>
    let p := alternateSplit cs
    (c0 :: p.1, c1 :: p.2)

theorem alternateSplit_length (l : List Color) :
    let p := alternateSplit l
    p.1.length + p.2.length = l.length := by
  induction l using alternateSplit.induct with
  | case1 => simp [alternateSplit]
  | case2 c => simp [alternateSplit]
  | case3 c0 c1 cs ih =>
    unfold alternateSplit
    dsimp only at ih ⊢
    simp only [List.length_cons] at ih ⊢
    omega

theorem alternateSplit_nonempty (l : List Color) (h : 2 ≤ l.length) :
    (alternateSplit l).1 ≠ [] ∧ (alternateSplit l).2 ≠ [] := by
  match l with
  | [] => simp at h
  | [c] => simp at h
  | c0 :: c1 :: cs =>
    unfold alternateSplit
    simp only [ne_eq, List.cons_ne_nil, not_false_eq_true, and_self]

theorem alternateSplit_mem (l : List Color) (c : Color) :
    c ∈ (alternateSplit l).1 ∨ c ∈ (alternateSplit l).2 ↔ c ∈ l := by
  induction l using alternateSplit.induct with
  | case1 => simp [alternateSplit]
  | case2 c => simp [alternateSplit]
  | case3 c0 c1 cs ih =>
    unfold alternateSplit
    dsimp only
    simp only [List.mem_cons]
    constructor
    · intro h
      rcases h with (rfl | h) | (rfl | h)
      · exact Or.inl rfl
      · exact Or.inr (Or.inr (ih.mp (Or.inl h)))
      · exact Or.inr (Or.inl rfl)
      · exact Or.inr (Or.inr (ih.mp (Or.inr h)))
    · intro h
      rcases h with rfl | rfl | h
      · exact Or.inl (Or.inl rfl)
      · exact Or.inr (Or.inl rfl)
      · rcases ih.mpr h with h' | h'
        · exact Or.inl (Or.inr h')
        · exact Or.inr (Or.inr h')

/-- One median-cut split: channel sum / length midpoint with alternating
    fallback when a side is empty (`image.x:1842-1880`). -/
def channelSum (ch : Nat) (l : List Color) : Nat :=
  match l with
  | [] => 0
  | c :: cs => getChannel c ch + channelSum ch cs

def splitBucket (ch : Nat) (bucket : List Color) : List Color × List Color :=
  let mid := channelSum ch bucket / bucket.length
  let p := partitionLt ch mid bucket
  if p.1 = [] ∨ p.2 = [] then alternateSplit bucket else p

theorem splitBucket_length (ch : Nat) (bucket : List Color) :
    let p := splitBucket ch bucket
    p.1.length + p.2.length = bucket.length := by
  unfold splitBucket
  dsimp only
  split
  · exact alternateSplit_length bucket
  · exact partitionLt_length ch _ bucket

theorem splitBucket_nonempty (ch : Nat) (bucket : List Color)
    (h : 2 ≤ bucket.length) :
    (splitBucket ch bucket).1 ≠ [] ∧ (splitBucket ch bucket).2 ≠ [] := by
  unfold splitBucket
  dsimp only
  split
  · exact alternateSplit_nonempty bucket h
  · rename_i hboth
    constructor
    · intro he; exact hboth (Or.inl he)
    · intro he; exact hboth (Or.inr he)

/-! ## YCbCr subsample geometry (`image_ycbcr_ratio_shift`, `image_ycbcr_new`) -/

/-- `image_ycbcr_ratio_shift` (`image.x:1238`): (horizontal, vertical) shifts. -/
def ratioShift (ratio : Nat) : Nat × Nat :=
  if ratio = 1 then (1, 0)
  else if ratio = 2 then (1, 1)
  else if ratio = 3 then (0, 1)
  else if ratio = 4 then (2, 0)
  else if ratio = 5 then (2, 1)
  else (0, 0)

theorem ratioShift_444 : ratioShift 0 = (0, 0) := by decide
theorem ratioShift_422 : ratioShift 1 = (1, 0) := by decide
theorem ratioShift_420 : ratioShift 2 = (1, 1) := by decide
theorem ratioShift_440 : ratioShift 3 = (0, 1) := by decide
theorem ratioShift_411 : ratioShift 4 = (2, 0) := by decide
theorem ratioShift_410 : ratioShift 5 = (2, 1) := by decide

theorem ratioShift_unknown (ratio : Nat) (h : 5 < ratio) : ratioShift ratio = (0, 0) := by
  unfold ratioShift
  have h1 : ratio ≠ 1 := by omega
  have h2 : ratio ≠ 2 := by omega
  have h3 : ratio ≠ 3 := by omega
  have h4 : ratio ≠ 4 := by omega
  have h5 : ratio ≠ 5 := by omega
  simp [h1, h2, h3, h4, h5]

theorem ratioShift_bounds (ratio : Nat) :
    (ratioShift ratio).1 ≤ 2 ∧ (ratioShift ratio).2 ≤ 1 := by
  unfold ratioShift
  by_cases h1 : ratio = 1
  · simp [h1]
  · simp only [h1, if_false]
    by_cases h2 : ratio = 2
    · simp [h2]
    · simp only [h2, if_false]
      by_cases h3 : ratio = 3
      · simp [h3]
      · simp only [h3, if_false]
        by_cases h4 : ratio = 4
        · simp [h4]
        · simp only [h4, if_false]
          by_cases h5 : ratio = 5
          · simp [h5]
          · simp [h5]

theorem ratioShift_h_le2 (ratio : Nat) : (ratioShift ratio).1 ≤ 2 :=
  (ratioShift_bounds ratio).1

theorem ratioShift_v_le1 (ratio : Nat) : (ratioShift ratio).2 ≤ 1 :=
  (ratioShift_bounds ratio).2

/-- Ceiling division by a power of two: `(w + 2^k - 1) >> k`. -/
def ceilDivPow2 (w k : Nat) : Nat := (w + 2 ^ k - 1) / 2 ^ k

theorem pow2_pos (k : Nat) : 0 < 2 ^ k := by
  induction k with
  | zero => decide
  | succ k ih =>
    rw [Nat.pow_succ]
    omega

theorem ceilDivPow2_mul_ge (w k : Nat) : w ≤ ceilDivPow2 w k * 2 ^ k := by
  unfold ceilDivPow2
  have hd : 0 < 2 ^ k := pow2_pos k
  have hqr := Nat.div_add_mod (w + 2 ^ k - 1) (2 ^ k)
  have hmod : (w + 2 ^ k - 1) % 2 ^ k < 2 ^ k :=
    Nat.mod_lt _ hd
  have hpos : 1 ≤ 2 ^ k := hd
  -- d * q + r = w + d - 1, r < d
  have hq : 2 ^ k * ((w + 2 ^ k - 1) / 2 ^ k) ≥ w := by omega
  rw [Nat.mul_comm]
  exact hq

theorem ceilDivPow2_over (w k : Nat) :
    ceilDivPow2 w k * 2 ^ k - w < 2 ^ k := by
  unfold ceilDivPow2
  have hd : 0 < 2 ^ k := pow2_pos k
  have hqr := Nat.div_add_mod (w + 2 ^ k - 1) (2 ^ k)
  have hmod : (w + 2 ^ k - 1) % 2 ^ k < 2 ^ k := Nat.mod_lt _ hd
  have hge := ceilDivPow2_mul_ge w k
  unfold ceilDivPow2 at hge
  have hq : 2 ^ k * ((w + 2 ^ k - 1) / 2 ^ k) ≥ w := by
    have h := hge
    rw [Nat.mul_comm] at h
    exact h
  have hw : w ≤ 2 ^ k * ((w + 2 ^ k - 1) / 2 ^ k) := hq
  have hle : 2 ^ k * ((w + 2 ^ k - 1) / 2 ^ k) ≤ w + 2 ^ k - 1 := by omega
  rw [Nat.mul_comm] at hle
  omega

theorem ceilDivPow2_zero (w : Nat) : ceilDivPow2 w 0 = w := by
  unfold ceilDivPow2
  simp

theorem ceilDivPow2_one (w : Nat) : ceilDivPow2 w 1 = (w + 1) / 2 := by
  unfold ceilDivPow2
  have hpow : (2 : Nat) ^ 1 = 2 := by decide
  rw [hpow]
  have h : w + 2 - 1 = w + 1 := by omega
  rw [h]

/-! ## Alpha compositing (`image_draw_over_rgba`, `image_draw_over_mask_rgba`) -/

/-- Output alpha in `image_draw_over_rgba` (`image.x:1517`). -/
def overAlpha (sa da : Nat) : Nat :=
  sa + (da * (255 - sa) + 127) / 255

/-- Per-channel source-over formula (`image.x:1522-1524`) with upper clamp. -/
def overChannel (sc dc sa da outa : Nat) : Nat :=
  if sa > 0 ∨ da > 0 then
    min 255 ((sc * sa + ((dc * da) * (255 - sa) / 255) + outa / 2) / outa)
  else min 255 dc

/-- Source-over pixel composition in `image_draw_over_rgba`. -/
def overColor (sc dc : Color) : Color :=
  let sa := sc.a
  let da := dc.a
  let outa := overAlpha sa da
  rgbaColor (overChannel sc.r dc.r sa da outa)
            (overChannel sc.g dc.g sa da outa)
            (overChannel sc.b dc.b sa da outa) outa

theorem overAlpha_le255 (sa da : Nat) (hs : sa ≤ 255) (hd : da ≤ 255) :
    overAlpha sa da ≤ 255 := by
  unfold overAlpha
  have hq : (da * (255 - sa) + 127) / 255 ≤ 255 - sa := by
    have hle : 255 * (255 - sa) + 127 < 255 * (256 - sa) := by
      have : 256 - sa = (255 - sa) + 1 := by omega
      rw [this, Nat.mul_add, Nat.mul_one]
      omega
    have hnum : da * (255 - sa) + 127 ≤ 255 * (255 - sa) + 127 := by
      have := Nat.mul_le_mul_right (255 - sa) hd
      omega
    have hlt : (da * (255 - sa) + 127) / 255 < 256 - sa :=
      (Nat.div_lt_iff_lt_mul (by decide : 0 < 255)).2 (by omega)
    omega
  omega

theorem overAlpha_ge_sa (sa da : Nat) : sa ≤ overAlpha sa da := by
  unfold overAlpha; omega

theorem overAlpha_sa_zero (da : Nat) (hd : da ≤ 255) :
    overAlpha 0 da = da := by
  unfold overAlpha
  have h : 255 - 0 = 255 := by decide
  rw [h]
  have hd255 : da * 255 + 127 = 255 * da + 127 := by omega
  rw [hd255]
  rw [Nat.mul_add_div (by decide : 0 < 255), Nat.div_eq_of_lt (by decide : 127 < 255)]
  omega

theorem overAlpha_sa_255 (da : Nat) : overAlpha 255 da = 255 := by
  unfold overAlpha
  have h : 255 - 255 = 0 := by decide
  simp [h]

theorem overAlpha_da_zero (sa : Nat) (hs : sa ≤ 255) : overAlpha sa 0 = sa := by
  unfold overAlpha
  have h : 0 * (255 - sa) = 0 := Nat.zero_mul _
  rw [h, Nat.zero_add, Nat.div_eq_of_lt (by decide : 127 < 255)]
  omega

theorem overChannel_lt256 (sc dc sa da outa : Nat) : overChannel sc dc sa da outa < 256 := by
  unfold overChannel
  split <;> omega

theorem overChannel_opaque_src (sc dc da : Nat) (hsc : sc ≤ 255) (hd : da ≤ 255) :
    overChannel sc dc 255 da 255 = sc := by
  unfold overChannel
  have hcond : 255 > 0 ∨ da > 0 := by omega
  rw [if_pos hcond]
  have hdsub : 255 - 255 = 0 := by decide
  simp only [hdsub, Nat.mul_zero, Nat.zero_div, Nat.zero_add]
  have hdiv : (sc * 255 + 127) / 255 = sc := by
    rw [Nat.mul_comm sc 255, Nat.mul_add_div (by decide : 0 < 255),
        Nat.div_eq_of_lt (by decide : 127 < 255)]
    omega
  change min 255 ((sc * 255 + 127) / 255) = sc
  rw [hdiv]
  exact Nat.min_eq_right hsc

theorem overChannel_transparent_src (sc dc sa da outa : Nat) (hdc : dc ≤ 255)
    (hsa0 : sa = 0) (hout : outa = da) (hdale : da ≤ 255) :
    overChannel sc dc sa da outa = dc := by
  subst hsa0
  rw [hout]
  unfold overChannel
  by_cases hda : da = 0
  · subst hda
    have hcond : ¬ ((0 : Nat) > 0 ∨ 0 > 0) := by omega
    rw [if_neg hcond]
    omega
  · have hcond : (0 : Nat) > 0 ∨ da > 0 := by omega
    rw [if_pos hcond]
    have h0 : 255 - 0 = 255 := by decide
    simp only [h0, Nat.zero_mul, Nat.zero_add, Nat.mul_zero]
    have hdiv : (dc * da * 255 / 255 + da / 2) / da = dc := by
      have h255 : dc * da * 255 / 255 = dc * da := by
        rw [Nat.mul_comm (dc * da) 255]
        exact Nat.mul_div_right (dc * da) (by decide : 0 < 255)
      rw [h255]
      have hlt : da / 2 < da := by omega
      have hlo : dc * da ≤ dc * da + da / 2 := by omega
      have hhi : dc * da + da / 2 < (dc + 1) * da := by
        have : (dc + 1) * da = dc * da + da := by rw [Nat.add_mul, Nat.one_mul]
        omega
      exact Nat.div_eq_of_lt_le hlo hhi
    rw [hdiv]
    exact Nat.min_eq_right hdc

theorem overChannel_transparent_dst (sc dc sa outa : Nat) (hsc : sc ≤ 255)
    (hsa : 0 < sa) (hout : outa = sa) (hsale : sa ≤ 255) :
    overChannel sc dc sa 0 outa = sc := by
  rw [hout]
  unfold overChannel
  have hcond : sa > 0 ∨ (0 : Nat) > 0 := by omega
  rw [if_pos hcond]
  have hzero : (dc * 0) * (255 - sa) / 255 = 0 := by
    rw [Nat.mul_zero, Nat.zero_mul, Nat.zero_div]
  simp only [hzero, Nat.zero_add]
  have hlt : sa / 2 < sa := by omega
  have hlo : sc * sa ≤ sc * sa + sa / 2 := by omega
  have hhi : sc * sa + sa / 2 < (sc + 1) * sa := by
    have : (sc + 1) * sa = sc * sa + sa := by rw [Nat.add_mul, Nat.one_mul]
    omega
  have hsum : sc * sa + 0 + sa / 2 = sc * sa + sa / 2 := by omega
  have hdiv : (sc * sa + sa / 2) / sa = sc := Nat.div_eq_of_lt_le hlo hhi
  rw [hsum, hdiv]
  exact Nat.min_eq_right hsc

theorem overChannel_sa_zero_eq (sc dc da : Nat) (hdc : dc ≤ 255) (hda : da ≤ 255) :
    overChannel sc dc 0 da da = dc :=
  overChannel_transparent_src sc dc 0 da da hdc rfl rfl hda

/-- Source-over with transparent or opaque source has exact identity laws. -/
theorem overColor_opaque_src (sc dc : Color)
    (hsc : sc.a = 255) (hch : sc.r ≤ 255 ∧ sc.g ≤ 255 ∧ sc.b ≤ 255)
    (hd : dc.a ≤ 255) :
    overColor sc dc = rgbaColor sc.r sc.g sc.b 255 := by
  unfold overColor
  dsimp only
  rw [hsc, overAlpha_sa_255]
  rw [overChannel_opaque_src sc.r dc.r dc.a hch.1 hd,
      overChannel_opaque_src sc.g dc.g dc.a hch.2.1 hd,
      overChannel_opaque_src sc.b dc.b dc.a hch.2.2 hd]

theorem overColor_sa_zero (sc dc : Color) (hsa : sc.a = 0)
    (hdc : dc.r ≤ 255 ∧ dc.g ≤ 255 ∧ dc.b ≤ 255) (hda : dc.a ≤ 255) :
    overColor sc dc = rgbaColor dc.r dc.g dc.b dc.a := by
  unfold overColor
  dsimp only
  rw [hsa]
  rw [overAlpha_sa_zero dc.a hda]
  rw [overChannel_transparent_src sc.r dc.r 0 dc.a dc.a hdc.1 rfl rfl hda,
      overChannel_transparent_src sc.g dc.g 0 dc.a dc.a hdc.2.1 rfl rfl hda,
      overChannel_transparent_src sc.b dc.b 0 dc.a dc.a hdc.2.2 rfl rfl hda]

theorem overColor_transparent_dst (sc dc : Color)
    (hda : dc.a = 0) (hsa : 0 < sc.a) (hscale : sc.a ≤ 255)
    (hch : sc.r ≤ 255 ∧ sc.g ≤ 255 ∧ sc.b ≤ 255) :
    overColor sc dc = rgbaColor sc.r sc.g sc.b sc.a := by
  unfold overColor
  dsimp only
  rw [hda]
  rw [overAlpha_da_zero sc.a hscale]
  rw [overChannel_transparent_dst sc.r dc.r sc.a sc.a hch.1 hsa rfl hscale,
      overChannel_transparent_dst sc.g dc.g sc.a sc.a hch.2.1 hsa rfl hscale,
      overChannel_transparent_dst sc.b dc.b sc.a sc.a hch.2.2 hsa rfl hscale]

theorem overColor_alpha_le255 (sc dc : Color)
    (hs : sc.a ≤ 255) (hd : dc.a ≤ 255) : (overColor sc dc).a ≤ 255 := by
  unfold overColor
  dsimp only
  exact overAlpha_le255 sc.a dc.a hs hd

theorem overColor_alpha_ge_src (sc dc : Color) : sc.a ≤ (overColor sc dc).a := by
  unfold overColor
  dsimp only
  exact overAlpha_ge_sa sc.a dc.a

theorem overColor_channel_bounds (sc dc : Color) :
    (overColor sc dc).r ≤ 255 ∧ (overColor sc dc).g ≤ 255 ∧
    (overColor sc dc).b ≤ 255 := by
  unfold overColor rgbaColor
  dsimp only
  exact ⟨by have := overChannel_lt256 sc.r dc.r sc.a dc.a (overAlpha sc.a dc.a); omega,
         by have := overChannel_lt256 sc.g dc.g sc.a dc.a (overAlpha sc.a dc.a); omega,
         by have := overChannel_lt256 sc.b dc.b sc.a dc.a (overAlpha sc.a dc.a); omega⟩

/-- Masked source-over pixel (`image_draw_over_mask_rgba`, `image.x:1560-1575`):
    `ma = 0` skips the pixel; otherwise source alpha is scaled by `ma/255`. -/
def maskDrawColor (sc : Color) (ma : Nat) (dc : Color) : Color :=
  if ma = 0 then dc
  else overColor (rgbaColor sc.r sc.g sc.b ((sc.a * ma) / 255)) dc

theorem maskDrawColor_zero (sc dc : Color) : maskDrawColor sc 0 dc = dc := by
  simp [maskDrawColor]

theorem maskDrawColor_full (sc dc : Color) (h : sc.a ≤ 255) :
    maskDrawColor sc 255 dc = overColor (rgbaColor sc.r sc.g sc.b sc.a) dc := by
  unfold maskDrawColor
  have hne : (255 : Nat) ≠ 0 := by decide
  rw [if_neg hne]
  have hmul : sc.a * 255 / 255 = sc.a := by
    rw [Nat.mul_comm sc.a 255]
    exact Nat.mul_div_right sc.a (by decide : 0 < 255)
  rw [hmul]

theorem maskDrawColor_alpha_le (sc dc : Color) (ma : Nat)
    (hsa : sc.a ≤ 255) (hma : ma ≤ 255) (hda : dc.a ≤ 255) :
    (maskDrawColor sc ma dc).a ≤ 255 := by
  unfold maskDrawColor
  split
  · exact hda
  · apply overColor_alpha_le255
    · exact premultiply_le sc.a ma hsa hma
    · exact hda


/-! ## `palette.x`: web-safe cube and Plan 9 palette tables -/

/-- `levels` in `palette_web_safe` (`palette.x:12`). -/
def webLevels : List Nat := [0, 51, 102, 153, 204, 255]

theorem webLevels_length : webLevels.length = 6 := rfl

theorem webLevels_mem_iff (x : Nat) :
    x ∈ webLevels ↔ x = 0 ∨ x = 51 ∨ x = 102 ∨ x = 153 ∨ x = 204 ∨ x = 255 := by
  simp [webLevels]

theorem webLevels_le (x : Nat) (h : x ∈ webLevels) : x ≤ 255 := by
  rw [webLevels_mem_iff] at h
  omega

/-- Colors emitted for one fixed red level (`palette.x:14-25` inner loops). -/
def webSafeForR (r : Nat) : List Color :=
  webLevels.flatMap fun g =>
    webLevels.map fun b => rgbaColor r g b 255

/-- `palette_web_safe` (`palette.x:10-27`): the 6x6x6 cube, pushed in
    `r`/`g`/`b` order with alpha 255.  (Each pushed value goes through
    `image_palette_entry`, which is the identity on `rgba_color` bytes.) -/
def webSafePalette : List Color :=
  webLevels.flatMap webSafeForR

theorem webSafePalette_mem_iff (c : Color) :
    c ∈ webSafePalette ↔
      ∃ r g b, r ∈ webLevels ∧ g ∈ webLevels ∧ b ∈ webLevels ∧
        c = rgbaColor r g b 255 := by
  unfold webSafePalette webSafeForR
  simp only [List.mem_flatMap, List.mem_map]
  constructor
  · rintro ⟨r, hr, g, hg, b, hb, rfl⟩
    exact ⟨r, g, b, hr, hg, hb, rfl⟩
  · rintro ⟨r, g, b, hr, hg, hb, rfl⟩
    exact ⟨r, hr, g, hg, b, hb, rfl⟩

theorem webSafeForR_length (r : Nat) : (webSafeForR r).length = 36 := by
  unfold webSafeForR
  rw [List.length_flatMap]
  simp [webLevels]

theorem webSafePalette_length : webSafePalette.length = 216 := by
  unfold webSafePalette
  rw [List.length_flatMap]
  have hf : ∀ r, (webSafeForR r).length = 36 := webSafeForR_length
  simp [hf, webLevels]

theorem webSafePalette_byte_opaque (c : Color) (hc : c ∈ webSafePalette) :
    c.r ≤ 255 ∧ c.g ≤ 255 ∧ c.b ≤ 255 ∧ c.a = 255 := by
  rw [webSafePalette_mem_iff] at hc
  rcases hc with ⟨r, g, b, hr, hg, hb, rfl⟩
  have h1 := webLevels_le r hr
  have h2 := webLevels_le g hg
  have h3 := webLevels_le b hb
  simp only [rgbaColor]
  exact ⟨h1, h2, h3, trivial⟩

theorem webSafePalette_contains_black : rgbaColor 0 0 0 255 ∈ webSafePalette := by
  rw [webSafePalette_mem_iff]
  refine ⟨0, 0, 0, ?_, ?_, ?_, rfl⟩ <;> simp [webLevels]

theorem webSafePalette_contains_white : rgbaColor 255 255 255 255 ∈ webSafePalette := by
  rw [webSafePalette_mem_iff]
  refine ⟨255, 255, 255, ?_, ?_, ?_, rfl⟩ <;> simp [webLevels]

theorem webSafePalette_contains_gray (k : Nat) (hk : k ∈ webLevels) :
    rgbaColor k k k 255 ∈ webSafePalette := by
  rw [webSafePalette_mem_iff]
  exact ⟨k, k, k, hk, hk, hk, rfl⟩

/-- Raw triples in `palette_plan9` (`palette.x:29-35`) after removing the
    duplicate cyan `(0,238,238)` entry. -/
def plan9Raw : List (Nat × Nat × Nat) :=
  [(0, 0, 0), (0, 0, 238), (0, 238, 0), (0, 238, 238),
   (238, 0, 0), (238, 0, 238), (238, 238, 0), (238, 238, 238),
   (119, 119, 119), (51, 102, 204), (51, 187, 102),
   (238, 102, 102), (187, 85, 187), (238, 238, 119), (255, 255, 255)]

/-- `palette_plan9` (`palette.x:29-43`). -/
def plan9Palette : List Color :=
  plan9Raw.map fun t => rgbaColor t.1 t.2.1 t.2.2 255

theorem plan9Palette_length : plan9Palette.length = 15 := by
  unfold plan9Palette plan9Raw
  decide

theorem plan9Raw_all_channels_le :
    plan9Raw.all (fun t => decide (t.1 ≤ 255) && decide (t.2.1 ≤ 255) &&
      decide (t.2.2 ≤ 255)) = true := by
  unfold plan9Raw
  decide

theorem plan9Palette_byte_opaque (c : Color) (hc : c ∈ plan9Palette) :
    c.r ≤ 255 ∧ c.g ≤ 255 ∧ c.b ≤ 255 ∧ c.a = 255 := by
  unfold plan9Palette at hc
  simp only [List.mem_map] at hc
  rcases hc with ⟨t, ht, rfl⟩
  have hall := List.all_eq_true.mp plan9Raw_all_channels_le t ht
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hall
  simp only [rgbaColor]
  exact ⟨hall.1.1, hall.1.2, hall.2, trivial⟩

def plan9ColorAt (i : Nat) : Color := plan9Palette.getD i colorBlack

theorem plan9Palette_first_black : plan9ColorAt 0 = rgbaColor 0 0 0 255 := by
  unfold plan9ColorAt plan9Palette plan9Raw rgbaColor
  decide

theorem plan9Palette_last_white : plan9ColorAt 14 = rgbaColor 255 255 255 255 := by
  unfold plan9ColorAt plan9Palette plan9Raw rgbaColor
  decide

theorem plan9Palette_cyan :
    plan9ColorAt 3 = rgbaColor 0 238 238 255 := by
  unfold plan9ColorAt plan9Palette plan9Raw rgbaColor
  decide

theorem plan9Palette_nodup : plan9Palette.Nodup := by
  unfold plan9Palette plan9Raw
  decide


/-! ## `draw.x`: draw ops, uniform fill clipping, median-cut quantizer, Floyd-Steinberg -/

/-- `DRAW_OVER` (`draw.x:30`). -/
def drawOverCode : Nat := 0
/-- `DRAW_SRC` (`draw.x:31`). -/
def drawSrcCode : Nat := 1

/-- `draw_op_code` (`draw.x:33-38`) over the two `DrawOp` alternatives. -/
def drawOpCode : Bool → Nat
  | false => drawOverCode
  | true => drawSrcCode

theorem drawOpCode_over : drawOpCode false = 0 := rfl
theorem drawOpCode_src : drawOpCode true = 1 := rfl

theorem drawOpCode_distinct : drawOverCode ≠ drawSrcCode := by decide

theorem drawOpCode_injective : ∀ a b : Bool, drawOpCode a = drawOpCode b → a = b := by
  intro a b h
  cases a <;> cases b <;> simp [drawOpCode, drawOverCode, drawSrcCode] at h ⊢

/-- Pixel produced by `draw_uniform` (`draw.x:70-81`): the loop visits every
    pixel of `rect_intersect(dst.rect, r)` and writes `c`; all other pixels
    keep their previous colour. -/
def uniformFillPixel (dst : ImageRGBA) (r : Rect) (c : Color) (p : Point) : Color :=
  if pointIn p (rectIntersect dst.rect r) then c else rgbaAt dst p.x p.y

theorem uniformFillPixel_inside (dst : ImageRGBA) (r : Rect) (c : Color) (p : Point)
    (h : pointIn p (rectIntersect dst.rect r) = true) :
    uniformFillPixel dst r c p = c := by
  unfold uniformFillPixel
  rw [if_pos h]

theorem uniformFillPixel_outside (dst : ImageRGBA) (r : Rect) (c : Color) (p : Point)
    (h : pointIn p (rectIntersect dst.rect r) = false) :
    uniformFillPixel dst r c p = rgbaAt dst p.x p.y := by
  unfold uniformFillPixel
  simp [h]

theorem uniformFillPixel_empty (dst : ImageRGBA) (r : Rect) (c : Color) (p : Point)
    (h : rectEmpty (rectIntersect dst.rect r) = true) :
    uniformFillPixel dst r c p = rgbaAt dst p.x p.y := by
  apply uniformFillPixel_outside
  exact pointIn_empty_false p (rectIntersect dst.rect r) h

theorem uniformFillPixel_target_empty (dst : ImageRGBA) (r : Rect) (c : Color) (p : Point)
    (h : rectEmpty r = true) :
    uniformFillPixel dst r c p = rgbaAt dst p.x p.y := by
  apply uniformFillPixel_empty
  exact rectIntersect_empty_right dst.rect r h

theorem uniformFillPixel_outside_dst (dst : ImageRGBA) (r : Rect) (c : Color) (p : Point)
    (h : pointIn p dst.rect = false) :
    uniformFillPixel dst r c p = rgbaAt dst p.x p.y := by
  apply uniformFillPixel_outside
  cases hh : pointIn p (rectIntersect dst.rect r) with
  | false => rfl
  | true =>
    rw [pointIn_intersect_iff] at hh
    rw [h] at hh
    simp at hh

theorem pointIn_intersect_self (p : Point) (r : Rect) :
    pointIn p (rectIntersect r r) = pointIn p r := by
  cases hr : pointIn p r with
  | false =>
    have hnot : pointIn p (rectIntersect r r) = false := by
      cases hh : pointIn p (rectIntersect r r) with
      | false => rfl
      | true =>
        rw [pointIn_intersect_iff, hr] at hh
        simp at hh
    exact hnot
  | true =>
    have htrue : pointIn p (rectIntersect r r) = true := by
      rw [pointIn_intersect_iff]
      exact ⟨hr, hr⟩
    exact htrue

theorem uniformFillPixel_full_inside (dst : ImageRGBA) (c : Color) (p : Point)
    (h : pointIn p dst.rect = true) :
    uniformFillPixel dst dst.rect c p = c := by
  apply uniformFillPixel_inside
  rw [pointIn_intersect_self]
  exact h

theorem uniformFillPixel_full_outside (dst : ImageRGBA) (c : Color) (p : Point)
    (h : pointIn p dst.rect = false) :
    uniformFillPixel dst dst.rect c p = rgbaAt dst p.x p.y := by
  apply uniformFillPixel_outside
  rw [pointIn_intersect_self]
  exact h

theorem pointIn_intersect_implies_target (p : Point) (dst : ImageRGBA) (r : Rect)
    (h : pointIn p (rectIntersect dst.rect r) = true) : pointIn p r = true := by
  rw [pointIn_intersect_iff] at h
  exact h.2

/-- Range of a channel over a bucket (`max - min`), using `chBounds`. -/
def bucketRange (ch : Nat) (bucket : List Color) : Nat :=
  (chBounds ch bucket).2 - (chBounds ch bucket).1

/-- Channel with largest range in a bucket; ties choose the earlier channel. -/
def bucketChannel (bucket : List Color) : Nat :=
  pickChannel (bucketRange 0 bucket) (bucketRange 1 bucket)
              (bucketRange 2 bucket) (bucketRange 3 bucket)

/-- Largest channel range of a bucket. -/
def bucketMaxRange (bucket : List Color) : Nat :=
  rangeAt (bucketRange 0 bucket) (bucketRange 1 bucket)
          (bucketRange 2 bucket) (bucketRange 3 bucket)
          (bucketChannel bucket)

/-- Replace the bucket at index `i` by `repl`. -/
def replaceBucket : Nat → List (List Color) → List Color → List (List Color)
  | _, [], _ => []
  | 0, _ :: bs, repl => repl :: bs
  | i + 1, b :: bs, repl => b :: replaceBucket i bs repl

/-- Bucket selection loop (`draw.x:109-152`): tracks `(best_index,
    best_channel)`, considering only buckets with length > 1 and strict
    improvement of the largest channel range over a running `bestRange`
    initialized to 0. -/
def chooseBucketAux (best : Option (Nat × Nat)) (bestRange : Nat) :
    Nat → List (List Color) → Option (Nat × Nat)
  | _, [] => best
  | i, b :: bs =>
    if 1 < b.length then
      let ch := bucketChannel b
      let rng := bucketMaxRange b
      if bestRange < rng then
        chooseBucketAux (some (i, ch)) rng (i + 1) bs
      else chooseBucketAux best bestRange (i + 1) bs
    else chooseBucketAux best bestRange (i + 1) bs

def chooseBucket (buckets : List (List Color)) : Option (Nat × Nat) :=
  chooseBucketAux none 0 0 buckets

/-- Split the chosen bucket and append the high half, mirroring the in-place
    `buckets[best] = low; buckets.push(high)` (`draw.x:175-187`). -/
def splitChosenBucket (buckets : List (List Color)) (idx ch : Nat) : List (List Color) :=
  let bucket := buckets.getD idx []
  let p := splitBucket ch bucket
  replaceBucket idx buckets p.1 ++ [p.2]

/-- One iteration of the median-cut loop (`draw.x:104-187`). -/
def drawQuantizerStep (numColors : Nat) (buckets : List (List Color)) :
    List (List Color) :=
  if buckets.length < numColors then
    match chooseBucket buckets with
    | none => buckets
    | some (idx, ch) => splitChosenBucket buckets idx ch
  else buckets

/-- Fuel-bounded execution of the loop; fuel `numColors` suffices because each
    successful split increases `buckets.length` by one and the loop stops at
    `numColors`. -/
def drawQuantizerBucketsAux (numColors : Nat) :
    Nat → List (List Color) → List (List Color)
  | 0, buckets => buckets
  | fuel + 1, buckets =>
    drawQuantizerBucketsAux numColors fuel (drawQuantizerStep numColors buckets)

/-- Average colour of a nonempty bucket (`draw.x:188-211`). -/
def drawBucketAverage (bucket : List Color) : Color :=
  let n := bucket.length
  paletteEntry (rgbaColor
    (channelSum 0 bucket / n) (channelSum 1 bucket / n)
    (channelSum 2 bucket / n) (channelSum 3 bucket / n))

/-- `draw_quantizer_median_cut` (`draw.x:95-214`): median-cut on the supplied
    colours.  Returns empty for `numColors = 0` or empty input; otherwise
    starts with one bucket, splits the widest-range bucket by its chosen
    channel mean until `numColors` buckets or no splittable bucket remains,
    and averages each bucket. -/
def drawQuantizer (colors : List Color) (numColors : Nat) : List Color :=
  if numColors = 0 ∨ colors = [] then []
  else
    (drawQuantizerBucketsAux numColors numColors [colors]).map drawBucketAverage

theorem drawQuantizer_nil (n : Nat) : drawQuantizer [] n = [] := by
  unfold drawQuantizer
  simp

theorem drawQuantizer_zero (colors : List Color) : drawQuantizer colors 0 = [] := by
  unfold drawQuantizer
  simp

theorem replaceBucket_length (i : Nat) (buckets : List (List Color))
    (repl : List Color) (h : i < buckets.length) :
    (replaceBucket i buckets repl).length = buckets.length := by
  induction i generalizing buckets with
  | zero =>
    cases buckets with
    | nil => simp at h
    | cons b bs => simp [replaceBucket]
  | succ i ih =>
    cases buckets with
    | nil => simp at h
    | cons b bs =>
      have h' : i < bs.length := by simp at h; omega
      simp only [replaceBucket, List.length_cons]
      rw [ih bs h']

theorem splitChosenBucket_length (buckets : List (List Color)) (idx ch : Nat)
    (h : idx < buckets.length) :
    (splitChosenBucket buckets idx ch).length = buckets.length + 1 := by
  unfold splitChosenBucket
  dsimp only
  have hp := replaceBucket_length idx buckets
    (splitBucket ch (buckets.getD idx [])).1 h
  simp only [List.length_append, List.length_singleton]
  rw [hp]

theorem chooseBucketAux_spec (best : Option (Nat × Nat)) (bestRange : Nat)
    (i : Nat) (bs : List (List Color))
    (hbest : ∀ idx ch, best = some (idx, ch) → idx < i ∧ ch < 4) :
    ∀ idx ch, chooseBucketAux best bestRange i bs = some (idx, ch) →
      idx < i + bs.length ∧ ch < 4 := by
  induction bs generalizing i best bestRange with
  | nil =>
    intro idx ch h
    simp only [chooseBucketAux] at h
    have hb := hbest idx ch h
    simpa using hb
  | cons b bs ih =>
    intro idx ch h
    simp only [chooseBucketAux] at h
    by_cases hlen : 1 < b.length
    · simp only [hlen, if_true] at h
      by_cases hrng : bestRange < bucketMaxRange b
      · simp only [hrng, if_true] at h
        have hbest' : ∀ j c, some (i, bucketChannel b) = some (j, c) →
            j < i + 1 ∧ c < 4 := by
          intro j c hj
          simp only [Option.some.injEq, Prod.mk.injEq] at hj
          obtain ⟨rfl, rfl⟩ := hj
          exact ⟨by omega, pickChannel_lt4 _ _ _ _⟩
        have h' := ih (i := i + 1) (best := some (i, bucketChannel b))
          (bestRange := bucketMaxRange b) hbest' idx ch h
        simp only [List.length_cons] at h' ⊢
        omega
      · simp only [hrng, if_false] at h
        have hbest' : ∀ j c, best = some (j, c) → j < i + 1 ∧ c < 4 := by
          intro j c hj
          have := hbest j c hj
          omega
        have h' := ih (i := i + 1) (best := best)
          (bestRange := bestRange) hbest' idx ch h
        simp only [List.length_cons] at h' ⊢
        omega
    · simp only [hlen, if_false] at h
      have hbest' : ∀ j c, best = some (j, c) → j < i + 1 ∧ c < 4 := by
        intro j c hj
        have := hbest j c hj
        omega
      have h' := ih (i := i + 1) (best := best)
        (bestRange := bestRange) hbest' idx ch h
      simp only [List.length_cons] at h' ⊢
      omega

theorem chooseBucket_spec (buckets : List (List Color)) (idx ch : Nat)
    (h : chooseBucket buckets = some (idx, ch)) :
    idx < buckets.length ∧ ch < 4 := by
  unfold chooseBucket at h
  have h' := chooseBucketAux_spec none 0 0 buckets (by
    intro j c hj; cases hj) idx ch h
  simpa using h'

theorem drawQuantizerStep_length_ge (numColors : Nat)
    (buckets : List (List Color)) :
    buckets.length ≤ (drawQuantizerStep numColors buckets).length := by
  unfold drawQuantizerStep
  by_cases hlen : buckets.length < numColors
  · rw [if_pos hlen]
    cases hch : chooseBucket buckets with
    | none => exact Nat.le_refl _
    | some p =>
      obtain ⟨idx, ch⟩ := p
      have hs := chooseBucket_spec buckets idx ch hch
      rw [splitChosenBucket_length buckets idx ch hs.1]
      omega
  · rw [if_neg hlen]
    exact Nat.le_refl _

theorem drawQuantizerStep_length_le (numColors : Nat)
    (buckets : List (List Color)) :
    (drawQuantizerStep numColors buckets).length ≤
      max buckets.length numColors := by
  unfold drawQuantizerStep
  by_cases hlen : buckets.length < numColors
  · rw [if_pos hlen]
    cases hch : chooseBucket buckets with
    | none => exact Nat.le_max_left _ _
    | some p =>
      obtain ⟨idx, ch⟩ := p
      have hs := chooseBucket_spec buckets idx ch hch
      rw [splitChosenBucket_length buckets idx ch hs.1]
      omega
  · rw [if_neg hlen]
    exact Nat.le_max_left _ _

theorem drawQuantizerBucketsAux_length_ge (numColors : Nat) :
    ∀ (fuel : Nat) (buckets : List (List Color)),
      buckets.length ≤ (drawQuantizerBucketsAux numColors fuel buckets).length
  | 0, buckets => by simp [drawQuantizerBucketsAux]
  | fuel + 1, buckets => by
    unfold drawQuantizerBucketsAux
    have h1 := drawQuantizerStep_length_ge numColors buckets
    have h2 := drawQuantizerBucketsAux_length_ge numColors fuel
      (drawQuantizerStep numColors buckets)
    exact Nat.le_trans h1 h2

theorem drawQuantizerBucketsAux_length_le (numColors : Nat) :
    ∀ (fuel : Nat) (buckets : List (List Color)),
      (drawQuantizerBucketsAux numColors fuel buckets).length ≤
        max buckets.length numColors
  | 0, buckets => by
    simp only [drawQuantizerBucketsAux]
    exact Nat.le_max_left _ _
  | fuel + 1, buckets => by
    unfold drawQuantizerBucketsAux
    have h1 := drawQuantizerStep_length_le numColors buckets
    have h2 := drawQuantizerBucketsAux_length_le numColors fuel
      (drawQuantizerStep numColors buckets)
    refine Nat.le_trans h2 ?_
    by_cases hle : (drawQuantizerStep numColors buckets).length ≤ numColors
    · rw [Nat.max_eq_right hle]
      exact Nat.le_max_right _ _
    · have hge : numColors ≤ (drawQuantizerStep numColors buckets).length := by omega
      rw [Nat.max_eq_left hge]
      exact h1

theorem drawQuantizerBucketsAux_nonempty (numColors : Nat) (fuel : Nat)
    (buckets : List (List Color)) (hne : buckets ≠ []) :
    drawQuantizerBucketsAux numColors fuel buckets ≠ [] := by
  intro hnil
  have hge := drawQuantizerBucketsAux_length_ge numColors fuel buckets
  rw [hnil] at hge
  simp at hge
  exact hne hge

theorem drawQuantizer_length_le_num (colors : List Color) (numColors : Nat) :
    (drawQuantizer colors numColors).length ≤ numColors := by
  unfold drawQuantizer
  by_cases h : numColors = 0 ∨ colors = []
  · rw [if_pos h]
    simp
  · rw [if_neg h]
    have hn : numColors ≠ 0 := by intro hz; exact h (Or.inl hz)
    have hc : colors ≠ [] := by intro he; exact h (Or.inr he)
    have hpos : 0 < numColors := Nat.pos_of_ne_zero hn
    simp only [List.length_map]
    have hle := drawQuantizerBucketsAux_length_le numColors numColors [colors]
    simp only [List.length_cons, List.length_nil] at hle
    have hmax : max 1 numColors = numColors :=
      Nat.max_eq_right (by omega)
    rw [hmax] at hle
    exact hle

theorem drawQuantizer_nonempty (colors : List Color) (numColors : Nat)
    (hc : colors ≠ []) (hn : numColors ≠ 0) :
    drawQuantizer colors numColors ≠ [] := by
  unfold drawQuantizer
  have hnot : ¬ (numColors = 0 ∨ colors = []) := by
    intro h
    rcases h with h | h
    · exact hn h
    · exact hc h
  rw [if_neg hnot]
  have hne : [colors] ≠ ([] : List (List Color)) := by simp
  have hb := drawQuantizerBucketsAux_nonempty numColors numColors [colors] hne
  simpa using hb

theorem getChannel_le255 (c : Color) (ch : Nat)
    (hr : c.r ≤ 255) (hg : c.g ≤ 255)
    (hb : c.b ≤ 255) (ha : c.a ≤ 255) :
    getChannel c ch ≤ 255 := by
  unfold getChannel
  split <;> assumption

theorem channelSum_le_mul (ch : Nat) (l : List Color) (B : Nat)
    (h : ∀ c ∈ l, getChannel c ch ≤ B) :
    channelSum ch l ≤ B * l.length := by
  induction l with
  | nil => simp [channelSum]
  | cons c cs ih =>
    unfold channelSum
    have hc : getChannel c ch ≤ B := h c List.mem_cons_self
    have hcs : ∀ x ∈ cs, getChannel x ch ≤ B := by
      intro x hx; exact h x (List.mem_cons_of_mem c hx)
    have htail := ih hcs
    simp only [List.length_cons, Nat.mul_add, Nat.mul_one]
    omega

theorem channelSum_div_le255 (ch : Nat) (bucket : List Color) (hne : bucket ≠ [])
    (h : ∀ c ∈ bucket, getChannel c ch ≤ 255) :
    channelSum ch bucket / bucket.length ≤ 255 := by
  have hsum := channelSum_le_mul ch bucket 255 h
  have hlen : 0 < bucket.length := by
    cases bucket with
    | nil => contradiction
    | cons _ _ => simp
  apply Nat.div_le_of_le_mul
  rw [Nat.mul_comm]
  exact hsum

/-- Averaging a nonempty bucket whose channels are byte-valued yields a valid
    canonical byte palette colour. -/
theorem drawBucketAverage_isByteColor (bucket : List Color)
    (hne : bucket ≠ [])
    (hr : ∀ c ∈ bucket, c.r ≤ 255)
    (hg : ∀ c ∈ bucket, c.g ≤ 255)
    (hb : ∀ c ∈ bucket, c.b ≤ 255)
    (ha : ∀ c ∈ bucket, c.a ≤ 255) :
    IsByteColor (drawBucketAverage bucket) := by
  unfold drawBucketAverage
  have h0 : channelSum 0 bucket / bucket.length ≤ 255 :=
    channelSum_div_le255 0 bucket hne (fun c hc => hr c hc)
  have h1 : channelSum 1 bucket / bucket.length ≤ 255 :=
    channelSum_div_le255 1 bucket hne (fun c hc => hg c hc)
  have h2 : channelSum 2 bucket / bucket.length ≤ 255 :=
    channelSum_div_le255 2 bucket hne (fun c hc => hb c hc)
  have h3 : channelSum 3 bucket / bucket.length ≤ 255 :=
    channelSum_div_le255 3 bucket hne (fun c hc => ha c hc)
  have e0 : channelSum 0 bucket / bucket.length < 256 := by omega
  have e1 : channelSum 1 bucket / bucket.length < 256 := by omega
  have e2 : channelSum 2 bucket / bucket.length < 256 := by omega
  have e3 : channelSum 3 bucket / bucket.length < 256 := by omega
  rw [paletteEntry_rgbaColor _ _ _ _ e0 e1 e2 e3]
  exact rgbaColor_isByteColor _ _ _ _ e0 e1 e2 e3

/-- Floyd-Steinberg per-channel clamping (`draw.x:134-141`). -/
def fsClamp (v : Int) : Int :=
  if v < 0 then 0 else if v > 255 then 255 else v

theorem fsClamp_bounds (v : Int) : 0 ≤ fsClamp v ∧ fsClamp v ≤ 255 := by
  unfold fsClamp
  by_cases h1 : v < 0
  · rw [if_pos h1]; omega
  · by_cases h2 : v > 255
    · rw [if_neg h1, if_pos h2]; omega
    · rw [if_neg h1, if_neg h2]; omega

theorem fsClamp_nonpos (v : Int) (h : v ≤ 0) : fsClamp v = 0 := by
  unfold fsClamp
  by_cases h1 : v < 0
  · rw [if_pos h1]
  · rw [if_neg h1]
    have hv : v = 0 := by omega
    subst hv
    rw [if_neg (by decide : ¬ (0 : Int) > 255)]

theorem fsClamp_in_range (v : Int) (h0 : 0 ≤ v) (h1 : v ≤ 255) : fsClamp v = v := by
  unfold fsClamp
  rw [if_neg (by omega : ¬ v < 0)]
  rw [if_neg (by omega : ¬ v > 255)]

theorem fsClamp_high (v : Int) (h : 255 ≤ v) : fsClamp v = 255 := by
  unfold fsClamp
  rw [if_neg (by omega : ¬ v < 0)]
  by_cases hgt : v > 255
  · rw [if_pos hgt]
  · have hv : v = 255 := by omega
    subst hv
    rw [if_neg (by decide : ¬ (255 : Int) > 255)]

theorem fsClamp_mono (v w : Int) (h : v ≤ w) : fsClamp v ≤ fsClamp w := by
  have hwb := fsClamp_bounds w
  by_cases hv : v < 0
  · have hvz : fsClamp v = 0 := fsClamp_nonpos v (by omega)
    rw [hvz]
    omega
  · by_cases hvhigh : v > 255
    · have hvh : fsClamp v = 255 := fsClamp_high v (by omega)
      have hwh : fsClamp w = 255 := fsClamp_high w (by omega)
      rw [hvh, hwh]
      omega
    · have hvi : fsClamp v = v := fsClamp_in_range v (by omega) (by omega)
      rw [hvi]
      by_cases hwhigh : w > 255
      · have hwh : fsClamp w = 255 := fsClamp_high w (by omega)
        rw [hwh]
        omega
      · have hwi : fsClamp w = w := fsClamp_in_range w (by omega) (by omega)
        rw [hwi]
        exact h

theorem fsClamp_idem (v : Int) : fsClamp (fsClamp v) = fsClamp v := by
  have hb := fsClamp_bounds v
  exact fsClamp_in_range (fsClamp v) hb.1 hb.2

/-- The four Floyd-Steinberg weights (`draw.x:147-159`). -/
def fsWeightRight : Nat := 7
def fsWeightDown : Nat := 5
def fsWeightDownLeft : Nat := 3
def fsWeightDownRight : Nat := 1

theorem fsWeights_sum : fsWeightRight + fsWeightDown + fsWeightDownLeft + fsWeightDownRight = 16 := by
  decide

theorem fsWeights_bounds :
    fsWeightRight ≤ 16 ∧ fsWeightDown ≤ 16 ∧
    fsWeightDownLeft ≤ 16 ∧ fsWeightDownRight ≤ 16 := by
  decide

/-- Error diffusion `(err * weight) / 16` with X's truncating signed division
    (`Int.tdiv`). -/
def fsDiffuse (err : Int) (weight : Nat) : Int :=
  Int.tdiv (err * (weight : Int)) 16

theorem fsDiffuse_zero (weight : Nat) : fsDiffuse 0 weight = 0 := by
  unfold fsDiffuse
  rw [Int.zero_mul, Int.zero_tdiv]

theorem fsDiffuse_full_weight (err : Int) : fsDiffuse err 16 = err := by
  unfold fsDiffuse
  have hb : (16 : Int) ≠ 0 := by decide
  have := Int.mul_tdiv_cancel err hb
  simpa using this

theorem fsDiffuse_abs_le (err : Int) (weight : Nat) (hw : weight ≤ 16) :
    Int.natAbs (fsDiffuse err weight) ≤ Int.natAbs err := by
  unfold fsDiffuse
  rw [Int.natAbs_tdiv]
  have h16 : Int.natAbs (16 : Int) = 16 := rfl
  rw [h16]
  have hmul : Int.natAbs (err * (weight : Int)) = Int.natAbs err * weight := by
    rw [Int.natAbs_mul, Int.natAbs_natCast]
  rw [hmul]
  have hm : Int.natAbs err * weight ≤ 16 * Int.natAbs err := by
    have := Nat.mul_le_mul_left (Int.natAbs err) hw
    rw [Nat.mul_comm 16 (Int.natAbs err)]
    exact this
  exact Nat.div_le_of_le_mul hm

theorem fsDiffuse_truncates_toward_zero :
    fsDiffuse 15 7 = 6 ∧ fsDiffuse (-15) 7 = -6 ∧
    fsDiffuse 16 7 = 7 ∧ fsDiffuse (-16) 7 = -7 := by
  decide

/-- Flat pixel index `y * width + x` (`draw.x:125-126`). -/
def fsIndex (width x y : Nat) : Nat := y * width + x

theorem fsIndex_lt (width height x' y' : Nat)
    (hx : x' < width) (hy : y' < height) :
    y' * width + x' < width * height := by
  have h1 : y' * width + x' < y' * width + width :=
    Nat.add_lt_add_left hx (y' * width)
  have h2 : y' * width + width = (y' + 1) * width := by
    rw [Nat.add_mul, Nat.one_mul]
  have h3 : (y' + 1) * width ≤ height * width :=
    Nat.mul_le_mul_right width hy
  have h4 : height * width = width * height := Nat.mul_comm height width
  have hle : y' * width + x' < (y' + 1) * width := by
    rw [← h2]
    exact h1
  have h3' : (y' + 1) * width ≤ width * height := by
    rw [← h4]
    exact h3
  exact Nat.lt_of_lt_of_le hle h3'

theorem fsIndex_lt_of_lt (width height x y : Nat)
    (hx : x < width) (hy : y < height) :
    fsIndex width x y < width * height :=
  fsIndex_lt width height x y hx hy

theorem fsRight_neighbor_bound (width height x y : Nat)
    (hx : x + 1 < width) (hy : y < height) :
    fsIndex width x y + 1 < width * height := by
  have h : fsIndex width x y + 1 = (y * width) + (x + 1) := by
    unfold fsIndex; omega
  rw [h]
  exact fsIndex_lt width height (x + 1) y hx hy

theorem fsDown_neighbor_bound (width height x y : Nat)
    (hx : x < width) (hy : y + 1 < height) :
    fsIndex width x y + width < width * height := by
  have h : fsIndex width x y + width = (y + 1) * width + x := by
    unfold fsIndex
    rw [Nat.add_mul, Nat.one_mul]
    omega
  rw [h]
  exact fsIndex_lt width height x (y + 1) hx hy

theorem fsDownLeft_neighbor_bound (width height x y : Nat)
    (hx0 : 0 < x) (hx : x < width) (hy : y + 1 < height) :
    fsIndex width x y + width - 1 < width * height := by
  have h : fsIndex width x y + width - 1 = (y + 1) * width + (x - 1) := by
    unfold fsIndex
    rw [Nat.add_mul, Nat.one_mul]
    omega
  rw [h]
  exact fsIndex_lt width height (x - 1) (y + 1) (by omega) hy

theorem fsDownRight_neighbor_bound (width height x y : Nat)
    (hx : x + 1 < width) (hy : y + 1 < height) :
    fsIndex width x y + width + 1 < width * height := by
  have h : fsIndex width x y + width + 1 = (y + 1) * width + (x + 1) := by
    unfold fsIndex
    rw [Nat.add_mul, Nat.one_mul]
    omega
  rw [h]
  exact fsIndex_lt width height (x + 1) (y + 1) hx hy

/-- Palette lookup used for each Floyd-Steinberg pixel (`draw.x:142`). -/
def drawFloydChosen (palette : List Color) (c : Color) : Color :=
  paletteConvert palette c

theorem drawFloydChosen_empty (c : Color) :
    drawFloydChosen [] c = c := rfl

theorem drawFloydChosen_mem (palette : List Color) (c : Color) (hne : palette ≠ []) :
    drawFloydChosen palette c ∈ palette := by
  obtain ⟨p, hp, heq⟩ := paletteConvert_mem_nonempty palette c hne
  unfold drawFloydChosen
  rw [heq]
  exact hp


/-! ## `gif.x` and `gifcodec.x`: header, palettes, sub-blocks, interlacing, LZW -/

/-- Disposal methods (`gif.x:19-21`). -/
def gifDisposalNone : Nat := 0
def gifDisposalBackground : Nat := 1
def gifDisposalPrevious : Nat := 2

theorem gifDisposal_distinct :
    gifDisposalNone ≠ gifDisposalBackground ∧
    gifDisposalBackground ≠ gifDisposalPrevious ∧
    gifDisposalNone ≠ gifDisposalPrevious := by
  decide

/-- Byte read with the `& 255` masking used by the GIF/JPEG byte helpers. -/
def gifByteAt (data : List Nat) (i : Nat) : Nat := data.getD i 0 % 256

/-- Raw byte read used by sub-block copying (no extra mask). -/
def gifRawAt (data : List Nat) (i : Nat) : Nat := data.getD i 0

/-- `gif_u16_le` (`gif.x:32-34`) in arithmetic form (masked bytes make
    `|` equal to addition). -/
def gifU16LEAt (data : List Nat) (offset : Nat) : Nat :=
  gifByteAt data offset + gifByteAt data (offset + 1) * 256

theorem gifU16LEAt_lt_65536 (data : List Nat) (offset : Nat) :
    gifU16LEAt data offset < 65536 := by
  unfold gifU16LEAt
  have h0 := Nat.mod_lt (data.getD offset 0) (show 0 < 256 by decide)
  have h1 := Nat.mod_lt (data.getD (offset + 1) 0) (show 0 < 256 by decide)
  unfold gifByteAt
  omega

/-- Byte pair read by `gif_append_u16_le` (`gif.x:36-39`). -/
def gifAppendU16LE (out : List Nat) (value : Nat) : List Nat :=
  out ++ [value % 256, (value / 256) % 256]

theorem gifAppendU16LE_length (out : List Nat) (value : Nat) :
    (gifAppendU16LE out value).length = out.length + 2 := by
  simp [gifAppendU16LE]

theorem gifU16Pair (v : Nat) :
    v % 256 + ((v / 256) % 256) * 256 = v % 65536 := by
  let q := v / 256
  have hv : v = 256 * q + v % 256 := (Nat.div_add_mod v 256).symm
  have hq : q = 256 * (q / 256) + q % 256 := (Nat.div_add_mod q 256).symm
  let s := v % 256 + 256 * (q % 256)
  have hv' : v = 256 * (256 * (q / 256) + q % 256) + v % 256 := by
    rw [← hq]
    exact hv
  have hs : v = 65536 * (q / 256) + s := by
    rw [hv']
    unfold s
    simp only [Nat.mul_add, Nat.mul_assoc]
    omega
  have hrem0 := Nat.mod_lt v (show 0 < 256 by decide)
  have hremq := Nat.mod_lt q (show 0 < 256 by decide)
  have hslt : s < 65536 := by
    unfold s; omega
  have hmod : (65536 * (q / 256) + s) % 65536 = s := by
    rw [Nat.mul_add_mod_self_left, Nat.mod_eq_of_lt hslt]
  have hcomm : v % 256 + (q % 256) * 256 = s := by
    unfold s; rw [Nat.mul_comm (q % 256) 256]
  rw [hcomm, ← hmod, ← hs]

theorem gifAppendU16LE_roundtrip (value : Nat) (h : value < 65536) :
    gifU16LEAt (gifAppendU16LE [] value) 0 = value := by
  have hq : value / 256 < 256 := by omega
  have hqmod : (value / 256) % 256 = value / 256 := Nat.mod_eq_of_lt hq
  have hvalmod : value % 256 = value % 256 := rfl
  unfold gifU16LEAt gifByteAt gifAppendU16LE
  simp only [List.nil_append, List.getD_cons_zero, List.getD_cons_succ,
    List.getD_nil, Nat.zero_add]
  rw [hqmod, Nat.mod_mod]
  have hpair := gifU16Pair value
  rw [Nat.mod_eq_of_lt h] at hpair
  exact hpair

/-- Strict GIF header test from `gif_decode` (`gif.x:79-85`): at least 13
    bytes, `GIF8`, version `7` or `9`, then `a`. -/
def gifHeaderOk (data : List Nat) : Bool :=
  decide (13 ≤ data.length) &&
  (gifByteAt data 0 == 71) && (gifByteAt data 1 == 73) &&
  (gifByteAt data 2 == 70) && (gifByteAt data 3 == 56) &&
  ((gifByteAt data 4 == 55) || (gifByteAt data 4 == 57)) &&
  (gifByteAt data 5 == 97)

/-- Strict header test from `gif_decode_config` (`gif.x:228-234`), now
    identical to `gif_decode`: length >= 13, `GIF8`, version `7` or `9`, `a`. -/
def gifConfigHeaderOk (data : List Nat) : Bool :=
  decide (13 ≤ data.length) &&
  (gifByteAt data 0 == 71) && (gifByteAt data 1 == 73) &&
  (gifByteAt data 2 == 70) && (gifByteAt data 3 == 56) &&
  ((gifByteAt data 4 == 55) || (gifByteAt data 4 == 57)) &&
  (gifByteAt data 5 == 97)

theorem gifConfigHeaderOk_eq_headerOk (data : List Nat) :
    gifConfigHeaderOk data = gifHeaderOk data := rfl

theorem gifHeaderOk_implies_config (data : List Nat)
    (h : gifHeaderOk data = true) : gifConfigHeaderOk data = true := by
  rw [gifConfigHeaderOk_eq_headerOk]
  exact h

/-- Canonical 13-byte GIF89a screen descriptor: `GIF89a`, little-endian
    width/height, no global table (packed 0), background index and aspect
    ratio. -/
def gifHeader (w h background aspect : Nat) : List Nat :=
  [71, 73, 70, 56, 57, 97,
   w % 256, (w / 256) % 256,
   h % 256, (h / 256) % 256,
   0, background % 256, aspect % 256]

theorem gifHeader_length (w h bg asp : Nat) :
    (gifHeader w h bg asp).length = 13 := by
  simp [gifHeader]

theorem gifHeaderOk_canonical (w h bg asp : Nat) :
    gifHeaderOk (gifHeader w h bg asp) = true := by
  unfold gifHeaderOk gifByteAt gifHeader
  simp

theorem gifConfigHeaderOk_canonical (w h bg asp : Nat) :
    gifConfigHeaderOk (gifHeader w h bg asp) = true :=
  gifHeaderOk_implies_config _ (gifHeaderOk_canonical w h bg asp)

theorem gifHeader_accepts_87a :
    gifHeaderOk [71, 73, 70, 56, 55, 97, 0, 0, 0, 0, 0, 0, 0] = true := by
  decide

theorem gifHeader_rejects_88a :
    gifHeaderOk [71, 73, 70, 56, 56, 97, 0, 0, 0, 0, 0, 0, 0] = false := by
  decide

theorem gifHeader_rejects_short :
    gifHeaderOk [71, 73, 70, 56, 57, 97, 0, 0, 0, 0, 0, 0] = false := by
  decide

/-- `gif_decode_config` now rejects `GIF88a`, matching `gif_decode`. -/
theorem gifConfigHeaderOk_rejects_88a :
    gifConfigHeaderOk [71, 73, 70, 56, 56, 97, 0, 0, 0, 0, 0, 0, 0] = false := by
  decide

theorem gifConfigHeaderOk_rejects_bad_version :
    gifConfigHeaderOk [71, 73, 70, 56, 56, 56, 97, 0, 0, 0, 0, 0, 0] = false := by
  decide

theorem gifHeader_width (w h bg asp : Nat) :
    gifU16LEAt (gifHeader w h bg asp) 6 = w % 65536 := by
  unfold gifU16LEAt gifHeader gifByteAt
  simp only [List.getD_cons_zero, List.getD_cons_succ]
  rw [Nat.mod_mod, Nat.mod_mod]
  exact gifU16Pair w

theorem gifHeader_height (w h bg asp : Nat) :
    gifU16LEAt (gifHeader w h bg asp) 8 = h % 65536 := by
  unfold gifU16LEAt gifHeader gifByteAt
  simp only [List.getD_cons_zero, List.getD_cons_succ]
  rw [Nat.mod_mod, Nat.mod_mod]
  exact gifU16Pair h

theorem gifHeader_background_byte (w h bg asp : Nat) :
    gifByteAt (gifHeader w h bg asp) 11 = bg % 256 := by
  unfold gifByteAt gifHeader
  simp

/-- Logical-screen background byte (`gif.x:88-91` reads `packed` at 10 but
    never reads byte 11; keep an explicit accessor to document the gap). -/
def gifLogicalBackground (data : List Nat) : Nat := gifByteAt data 11

theorem gifLogicalBackground_canonical (w h bg asp : Nat) :
    gifLogicalBackground (gifHeader w h bg asp) = bg % 256 :=
  gifHeader_background_byte w h bg asp

/-- `gif_decode_config` model (`gif.x:228-234`): returns screen width/height
    when the strict header test passes. -/
def gifDecodeConfigModel (data : List Nat) : Option (Nat × Nat) :=
  if gifConfigHeaderOk data then some (gifU16LEAt data 6, gifU16LEAt data 8)
  else none

theorem gifDecodeConfigModel_canonical (w h bg asp : Nat) :
    gifDecodeConfigModel (gifHeader w h bg asp) =
      some (w % 65536, h % 65536) := by
  unfold gifDecodeConfigModel
  rw [gifConfigHeaderOk_canonical]
  simp only [if_true]
  rw [gifHeader_width, gifHeader_height]

theorem gifDecodeConfigModel_rejects_short (data : List Nat) (h : data.length < 13) :
    gifDecodeConfigModel data = none := by
  unfold gifDecodeConfigModel gifConfigHeaderOk
  have hle : ¬ (13 ≤ data.length) := by omega
  simp [hle]

theorem gifDecodeConfigModel_rejects_88a :
    gifDecodeConfigModel [71, 73, 70, 56, 56, 97, 0, 0, 0, 0, 0, 0, 0] = none := by
  unfold gifDecodeConfigModel
  rw [gifConfigHeaderOk_rejects_88a]
  simp

/-- Table size loop from `gif_encode_rgba` (`gif.x:244-247`):
    `size_bits` starts at 2 and increments while `1<<size_bits < entries`
    and `size_bits < 8`. -/
def gifSizeBitsLoop (entries : Nat) : Nat → Nat → Nat
  | 0, s => s
  | fuel + 1, s =>
    if (1 <<< s) < entries ∧ s < 8 then gifSizeBitsLoop entries fuel (s + 1)
    else s

def gifSizeBits (entries : Nat) : Nat := gifSizeBitsLoop entries 7 2

theorem gifSizeBitsLoop_spec (entries fuel s : Nat)
    (hs : s ≤ 8) (hent : entries ≤ 256) (hfuel : 8 - s ≤ fuel) :
    gifSizeBitsLoop entries fuel s ≤ 8 ∧
    entries ≤ 1 <<< gifSizeBitsLoop entries fuel s := by
  induction fuel generalizing s with
  | zero =>
    have hs8 : s = 8 := by omega
    subst hs8
    unfold gifSizeBitsLoop
    have hpow : (1 : Nat) <<< 8 = 256 := by decide
    constructor
    · omega
    · rw [hpow]
      exact hent
  | succ fuel ih =>
    unfold gifSizeBitsLoop
    by_cases hc : (1 <<< s) < entries ∧ s < 8
    · rw [if_pos hc]
      have hs' : s + 1 ≤ 8 := by omega
      have hf' : 8 - (s + 1) ≤ fuel := by omega
      exact ih (s + 1) hs' hf'
    · rw [if_neg hc]
      constructor
      · exact hs
      · by_cases hlt : (1 <<< s) < entries
        · have hsnot : ¬ s < 8 := by intro h; exact hc ⟨hlt, h⟩
          have hs8 : s = 8 := by omega
          subst hs8
          have hpow : (1 : Nat) <<< 8 = 256 := by decide
          rw [hpow]
          exact hent
        · omega

theorem gifSizeBitsLoop_ge (entries fuel s : Nat) :
    s ≤ gifSizeBitsLoop entries fuel s := by
  induction fuel generalizing s with
  | zero => simp [gifSizeBitsLoop]
  | succ fuel ih =>
    unfold gifSizeBitsLoop
    by_cases hc : (1 <<< s) < entries ∧ s < 8
    · rw [if_pos hc]
      have := ih (s + 1)
      omega
    · rw [if_neg hc]
      exact Nat.le_refl s

theorem gifSizeBits_spec (entries : Nat) (hent : entries ≤ 256) :
    gifSizeBits entries ≤ 8 ∧ entries ≤ 1 <<< gifSizeBits entries := by
  unfold gifSizeBits
  exact gifSizeBitsLoop_spec entries 7 2 (by decide) hent (by decide)

theorem gifSizeBitsLoop_le8 (entries fuel s : Nat) (hs : s ≤ 8) :
    gifSizeBitsLoop entries fuel s ≤ 8 := by
  induction fuel generalizing s with
  | zero => exact hs
  | succ fuel ih =>
    unfold gifSizeBitsLoop
    by_cases hc : (1 <<< s) < entries ∧ s < 8
    · rw [if_pos hc]
      exact ih (s + 1) (by omega)
    · rw [if_neg hc]
      exact hs

theorem gifSizeBits_upper (entries : Nat) :
    2 ≤ gifSizeBits entries ∧ gifSizeBits entries ≤ 8 := by
  unfold gifSizeBits
  constructor
  · have := gifSizeBitsLoop_ge entries 7 2
    omega
  · exact gifSizeBitsLoop_le8 entries 7 2 (by decide)

def gifTableEntries (entries : Nat) : Nat := 1 <<< gifSizeBits entries

theorem gifSizeBits_min (entries : Nat) (hent : entries ≤ 256) :
    entries ≤ gifTableEntries entries := by
  unfold gifTableEntries
  exact (gifSizeBits_spec entries hent).2

theorem gifTableEntries_le_256 (entries : Nat) :
    gifTableEntries entries ≤ 256 := by
  unfold gifTableEntries
  have hs := gifSizeBits_upper entries
  have hcases : gifSizeBits entries = 2 ∨ gifSizeBits entries = 3 ∨
      gifSizeBits entries = 4 ∨ gifSizeBits entries = 5 ∨
      gifSizeBits entries = 6 ∨ gifSizeBits entries = 7 ∨
      gifSizeBits entries = 8 := by omega
  rcases hcases with h | h | h | h | h | h | h <;> rw [h] <;> decide

/-- Header packed byte written by `gif_encode_rgba` (`gif.x:255`):
    `128 | ((size_bits - 1) <<< 4) | (size_bits - 1)`.  For `2 ≤ size_bits ≤ 8`
    the fields do not overlap, so ordinary addition models the bitwise OR. -/
def gifPackedByte (sizeBits : Nat) : Nat :=
  128 + (sizeBits - 1) * 16 + (sizeBits - 1)

theorem gifPackedByte_le_255 (s : Nat) (h2 : 2 ≤ s) (h8 : s ≤ 8) :
    gifPackedByte s ≤ 255 := by
  unfold gifPackedByte
  omega

theorem gifPackedByte_global_flag (s : Nat) (h8 : s ≤ 8) :
    128 ≤ gifPackedByte s := by
  unfold gifPackedByte
  omega

/-- Table-size bits decoded from a packed screen/image descriptor
    (`(packed & 7) + 1`, `gif.x:96,132`). -/
def gifPackedSizeBits (packed : Nat) : Nat := (packed % 8) + 1

theorem gifPackedSizeBits_roundtrip (s : Nat) (h2 : 2 ≤ s) (h8 : s ≤ 8) :
    gifPackedSizeBits (gifPackedByte s) = s := by
  have hcases : s = 2 ∨ s = 3 ∨ s = 4 ∨ s = 5 ∨ s = 6 ∨ s = 7 ∨ s = 8 := by omega
  rcases hcases with h | h | h | h | h | h | h <;> rw [h] <;> decide

theorem gifTableEntriesFromPacked_roundtrip (s : Nat) (h2 : 2 ≤ s) (h8 : s ≤ 8) :
    (1 <<< gifPackedSizeBits (gifPackedByte s)) = 1 <<< s := by
  rw [gifPackedSizeBits_roundtrip s h2 h8]

/-- 24-bit RGB packing used by GIF color-table reads (`gif.x:101,137`). -/
def gifPackRGB (r g b : Nat) : Nat :=
  (r % 256) * 65536 + (g % 256) * 256 + (b % 256)

def gifUnpackRed (rgb : Nat) : Nat := (rgb / 65536) % 256
def gifUnpackGreen (rgb : Nat) : Nat := (rgb / 256) % 256
def gifUnpackBlue (rgb : Nat) : Nat := rgb % 256

theorem gifUnpack_bounds (rgb : Nat) :
    gifUnpackRed rgb ≤ 255 ∧ gifUnpackGreen rgb ≤ 255 ∧ gifUnpackBlue rgb ≤ 255 := by
  unfold gifUnpackRed gifUnpackGreen gifUnpackBlue
  have h1 := Nat.mod_lt (rgb / 65536) (show 0 < 256 by decide)
  have h2 := Nat.mod_lt (rgb / 256) (show 0 < 256 by decide)
  have h3 := Nat.mod_lt rgb (show 0 < 256 by decide)
  omega

theorem gifPackRGB_lt (r g b : Nat) : gifPackRGB r g b < 16777216 := by
  unfold gifPackRGB
  have h1 := Nat.mod_lt r (show 0 < 256 by decide)
  have h2 := Nat.mod_lt g (show 0 < 256 by decide)
  have h3 := Nat.mod_lt b (show 0 < 256 by decide)
  omega

theorem gifPackRGB_unpack_red (r g b : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256) :
    gifUnpackRed (gifPackRGB r g b) = r := by
  unfold gifPackRGB gifUnpackRed
  rw [Nat.mod_eq_of_lt hr, Nat.mod_eq_of_lt hg, Nat.mod_eq_of_lt hb]
  have hrest : g * 256 + b < 65536 := by omega
  have heq : r * 65536 + g * 256 + b = r * 65536 + (g * 256 + b) := by
    rw [Nat.add_assoc]
  have hlo : r * 65536 ≤ r * 65536 + (g * 256 + b) :=
    Nat.le_add_right (r * 65536) (g * 256 + b)
  have hhi0 : r * 65536 + (g * 256 + b) < r * 65536 + 65536 :=
    Nat.add_lt_add_left hrest (r * 65536)
  have hhi : r * 65536 + (g * 256 + b) < (r + 1) * 65536 := by
    have hsucc : (r + 1) * 65536 = r * 65536 + 65536 := by
      rw [Nat.add_mul, Nat.one_mul]
    rw [hsucc]
    exact hhi0
  have hdiv : (r * 65536 + (g * 256 + b)) / 65536 = r :=
    Nat.div_eq_of_lt_le hlo hhi
  rw [heq, hdiv, Nat.mod_eq_of_lt hr]


theorem gifPackDiv256 (r g : Nat) : (r * 256 + g) * 256 = r * 65536 + g * 256 := by
  rw [Nat.add_mul, Nat.mul_assoc]

theorem gifPackRGB_unpack_green (r g b : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256) :
    gifUnpackGreen (gifPackRGB r g b) = g := by
  unfold gifPackRGB gifUnpackGreen
  rw [Nat.mod_eq_of_lt hr, Nat.mod_eq_of_lt hg, Nat.mod_eq_of_lt hb]
  have hdiv : (r * 65536 + g * 256 + b) / 256 = r * 256 + g := by
    apply Nat.div_eq_of_lt_le
    · have h : (r * 256 + g) * 256 = r * 65536 + g * 256 := gifPackDiv256 r g
      rw [h]
      omega
    · have hlo : (r * 256 + g) * 256 = r * 65536 + g * 256 := gifPackDiv256 r g
      have hup : (r * 256 + g + 1) * 256 = (r * 256 + g) * 256 + 256 := by
        rw [Nat.add_mul, Nat.one_mul]
      rw [hup, hlo]
      omega
  rw [hdiv]
  have hrew : r * 256 + g = g + r * 256 := by omega
  rw [hrew, Nat.mul_comm r 256, Nat.add_mul_mod_self_left,
      Nat.mod_eq_of_lt hg]

theorem gifPackRGB_unpack_blue (r g b : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256) :
    gifUnpackBlue (gifPackRGB r g b) = b := by
  unfold gifPackRGB gifUnpackBlue
  rw [Nat.mod_eq_of_lt hr, Nat.mod_eq_of_lt hg, Nat.mod_eq_of_lt hb]
  have hrew : r * 65536 + g * 256 + b = b + 256 * (r * 256 + g) := by
    have hback : r * 65536 + g * 256 = (r * 256 + g) * 256 := (gifPackDiv256 r g).symm
    calc
      r * 65536 + g * 256 + b = (r * 256 + g) * 256 + b := by rw [hback]
      _ = b + (r * 256 + g) * 256 := Nat.add_comm _ _
      _ = b + 256 * (r * 256 + g) := by rw [Nat.mul_comm (r * 256 + g) 256]
  rw [hrew, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hb]

theorem gifPackRGB_unpack_roundtrip (r g b : Nat)
    (hr : r < 256) (hg : g < 256) (hb : b < 256) :
    gifUnpackRed (gifPackRGB r g b) = r ∧
    gifUnpackGreen (gifPackRGB r g b) = g ∧
    gifUnpackBlue (gifPackRGB r g b) = b :=
  ⟨gifPackRGB_unpack_red r g b hr hg hb,
   gifPackRGB_unpack_green r g b hr hg hb,
   gifPackRGB_unpack_blue r g b hr hg hb⟩

/-! ### GIF sub-blocks (`gif_read_subblocks`, `gif_write_subblocks`) -/

/-- `gif_read_subblocks` (`gif.x:41-60`) modelled as a fuel-recursive scan.
    The fuel is `data.length + 1`, enough because every iteration advances
    `offset` by at least one. -/
def gifReadSubblocksAux (data : List Nat) : Nat → Nat → List Nat × Nat
  | offset, 0 => ([], offset)
  | offset, fuel + 1 =>
    if offset < data.length then
      let size := gifByteAt data offset
      let offset1 := offset + 1
      if size = 0 then ([], offset1)
      else
        let avail := data.length - offset1
        let n := min size avail
        let chunk := (List.range n).map (fun j => gifRawAt data (offset1 + j))
        let next := min (offset1 + size) data.length
        let rest := gifReadSubblocksAux data next fuel
        (chunk ++ rest.1, rest.2)
    else ([], offset)

def gifReadSubblocks (data : List Nat) (offset : Nat) : List Nat × Nat :=
  gifReadSubblocksAux data offset (data.length + 1)

theorem gifReadSubblocks_nil : gifReadSubblocks [] 0 = ([], 0) := by
  decide

theorem gifReadSubblocks_terminator_only : gifReadSubblocks [0] 0 = ([], 1) := by
  decide

theorem gifReadSubblocks_simple : gifReadSubblocks [3, 1, 2, 3, 0] 0 = ([1, 2, 3], 5) := by
  decide

theorem gifReadSubblocks_two_blocks :
    gifReadSubblocks [2, 7, 8, 0, 9, 9] 0 = ([7, 8], 4) := by
  decide

theorem gifReadSubblocks_no_terminator :
    gifReadSubblocks [2, 4, 5] 0 = ([4, 5], 3) := by
  decide

/-- A declared sub-block size larger than the remaining bytes is truncated
    on copy and the offset is clamped to `data.length`: here `[5,1,2]`
    yields bytes `[1,2]` and offset `3`. -/
theorem gifReadSubblocks_truncated_offset_clamped :
    gifReadSubblocks [5, 1, 2] 0 = ([1, 2], 3) := by
  decide

theorem gifReadSubblocksAux_offset_le (data : List Nat) :
    ∀ (fuel offset : Nat), offset ≤ data.length →
      (gifReadSubblocksAux data offset fuel).2 ≤ data.length := by
  intro fuel
  induction fuel with
  | zero =>
    intro offset h
    simp only [gifReadSubblocksAux]
    exact h
  | succ fuel ih =>
    intro offset h
    simp only [gifReadSubblocksAux]
    by_cases hoff : offset < data.length
    · rw [if_pos hoff]
      by_cases hsize : gifByteAt data offset = 0
      · rw [if_pos hsize]
        omega
      · rw [if_neg hsize]
        have hnext : min (offset + 1 + gifByteAt data offset) data.length ≤ data.length :=
          Nat.min_le_right _ _
        exact ih _ hnext
    · rw [if_neg hoff]
      omega

theorem gifReadSubblocks_offset_le (data : List Nat) (offset : Nat)
    (h : offset ≤ data.length) :
    (gifReadSubblocks data offset).2 ≤ data.length := by
  unfold gifReadSubblocks
  exact gifReadSubblocksAux_offset_le data (data.length + 1) offset h

theorem gifReadSubblocks_zero_stops (data : List Nat) (offset : Nat)
    (hoff : offset < data.length) (hbyte : gifByteAt data offset = 0) :
    gifReadSubblocks data offset = ([], offset + 1) := by
  unfold gifReadSubblocks
  unfold gifReadSubblocksAux
  rw [if_pos hoff]
  dsimp only
  rw [hbyte]
  simp

/-- Chunk size chosen by `gif_write_subblocks` (`gif.x:70-73`). -/
def gifSubblockChunk (remaining : Nat) : Nat :=
  if remaining > 255 then 255 else remaining

theorem gifSubblockChunk_le_255 (remaining : Nat) : gifSubblockChunk remaining ≤ 255 := by
  unfold gifSubblockChunk
  split <;> omega

theorem gifSubblockChunk_le_self (remaining : Nat) : gifSubblockChunk remaining ≤ remaining := by
  unfold gifSubblockChunk
  split <;> omega

theorem gifSubblockChunk_pos (remaining : Nat) (h : 0 < remaining) :
    0 < gifSubblockChunk remaining := by
  unfold gifSubblockChunk
  split <;> omega

theorem gifSubblockChunk_small (remaining : Nat) (h : remaining ≤ 255) :
    gifSubblockChunk remaining = remaining := by
  unfold gifSubblockChunk
  rw [if_neg (by omega : ¬ remaining > 255)]

theorem gifSubblockChunk_large (remaining : Nat) (h : 255 < remaining) :
    gifSubblockChunk remaining = 255 := by
  unfold gifSubblockChunk
  rw [if_pos h]

/-! ### GIF interlace row order (`gif.x:170-193`) -/

def gifInterlacePassAux (start step height : Nat) : Nat → List Nat
  | 0 => []
  | fuel + 1 =>
    if start < height then
      start :: gifInterlacePassAux (start + step) step height fuel
    else []

def gifInterlacePass (start step height : Nat) : List Nat :=
  gifInterlacePassAux start step height (height + 1)

/-- The four GIF interlace passes: starts `[0,4,2,1]`, steps `[8,8,4,2]`. -/
def gifInterlaceOrder (height : Nat) : List Nat :=
  gifInterlacePass 0 8 height ++
    (gifInterlacePass 4 8 height ++
      (gifInterlacePass 2 4 height ++ gifInterlacePass 1 2 height))

def gifRowOrder (interlaced : Bool) (height : Nat) : List Nat :=
  if interlaced then gifInterlaceOrder height else List.range height

theorem gifInterlacePass_mem_lt (start step height fuel x : Nat)
    (h : x ∈ gifInterlacePassAux start step height fuel) : x < height := by
  induction fuel generalizing start with
  | zero => simp [gifInterlacePassAux] at h
  | succ fuel ih =>
    unfold gifInterlacePassAux at h
    by_cases hs : start < height
    · rw [if_pos hs] at h
      simp only [List.mem_cons] at h
      rcases h with rfl | htail
      · exact hs
      · exact ih (start + step) htail
    · rw [if_neg hs] at h
      simp at h

theorem gifInterlaceOrder_mem_lt (height x : Nat)
    (h : x ∈ gifInterlaceOrder height) : x < height := by
  unfold gifInterlaceOrder at h
  rcases List.mem_append.mp h with h | h
  · unfold gifInterlacePass at h
    exact gifInterlacePass_mem_lt 0 8 height (height + 1) x h
  · rcases List.mem_append.mp h with h | h
    · unfold gifInterlacePass at h
      exact gifInterlacePass_mem_lt 4 8 height (height + 1) x h
    · rcases List.mem_append.mp h with h | h
      · unfold gifInterlacePass at h
        exact gifInterlacePass_mem_lt 2 4 height (height + 1) x h
      · unfold gifInterlacePass at h
        exact gifInterlacePass_mem_lt 1 2 height (height + 1) x h

theorem gifRowOrder_mem_lt (interlaced : Bool) (height x : Nat)
    (h : x ∈ gifRowOrder interlaced height) : x < height := by
  unfold gifRowOrder at h
  by_cases hi : interlaced
  · rw [if_pos hi] at h
    exact gifInterlaceOrder_mem_lt height x h
  · rw [if_neg hi] at h
    simp only [List.mem_range] at h
    exact h

theorem gifInterlaceOrder_height8 :
    gifInterlaceOrder 8 = [0, 4, 2, 6, 1, 3, 5, 7] := by
  decide

theorem gifInterlaceOrder_height9 :
    gifInterlaceOrder 9 = [0, 8, 4, 2, 6, 1, 3, 5, 7] := by
  decide

theorem gifInterlaceOrder_mem_zero (height : Nat) (h : 0 < height) :
    0 ∈ gifInterlaceOrder height := by
  unfold gifInterlaceOrder
  apply List.mem_append_left
  unfold gifInterlacePass gifInterlacePassAux
  rw [if_pos h]
  simp

theorem gifNonInterlaced_length (height : Nat) :
    (gifRowOrder false height).length = height := by
  simp [gifRowOrder]

/-! ### GIF LZW width schedule (`gif.x:299-340`, `gifcodec.x:13-60`) -/

def gifClearCode (minCode : Nat) : Nat := 1 <<< minCode
def gifEoiCode (minCode : Nat) : Nat := gifClearCode minCode + 1

theorem gifEoiCode_gt_clear (minCode : Nat) :
    gifClearCode minCode < gifEoiCode minCode := by
  unfold gifEoiCode; omega

theorem gifClearCode_two : gifClearCode 2 = 4 := by decide
theorem gifEoiCode_two : gifEoiCode 2 = 5 := by decide

theorem oneShiftLeft_succ (m : Nat) :
    (1 : Nat) <<< (m + 1) = 2 * ((1 : Nat) <<< m) := by
  rw [Nat.shiftLeft_eq, Nat.shiftLeft_eq, Nat.pow_succ]
  simp only [Nat.one_mul]
  exact Nat.mul_comm (2 ^ m) 2

theorem oneShiftLeft_ne_three (m : Nat) : (1 : Nat) <<< m ≠ 3 := by
  induction m with
  | zero => decide
  | succ m ih =>
    rw [oneShiftLeft_succ]
    intro h
    have hx : (1 : Nat) <<< m = 3 := by omega
    exact ih hx

/-- One literal update of the `gif_lzw_encode` state (`gif.x:327-334`). -/
def gifLzwStep (width next : Nat) : Nat × Nat :=
  if next < 4096 then
    let next' := next + 1
    if next' = (1 <<< width) ∧ width < 12 then (width + 1, next')
    else (width, next')
  else (width, next)

theorem gifLzwStep_width_bounds (width next : Nat) (hw : width ≤ 12) :
    width ≤ (gifLzwStep width next).1 ∧ (gifLzwStep width next).1 ≤ 12 := by
  unfold gifLzwStep
  by_cases hn : next < 4096
  · rw [if_pos hn]
    show width ≤ (if next + 1 = 1 <<< width ∧ width < 12
      then (width + 1, next + 1) else (width, next + 1)).1 ∧
      (if next + 1 = 1 <<< width ∧ width < 12
      then (width + 1, next + 1) else (width, next + 1)).1 ≤ 12
    by_cases hg : next + 1 = 1 <<< width ∧ width < 12
    · rw [if_pos hg]
      constructor <;> omega
    · rw [if_neg hg]
      constructor <;> omega
  · rw [if_neg hn]
    constructor <;> omega

theorem gifLzwStep_next_bounds (width next : Nat) (hn : next ≤ 4096) :
    next ≤ (gifLzwStep width next).2 ∧ (gifLzwStep width next).2 ≤ 4096 := by
  unfold gifLzwStep
  by_cases hlt : next < 4096
  · rw [if_pos hlt]
    show next ≤ (if next + 1 = 1 <<< width ∧ width < 12
      then (width + 1, next + 1) else (width, next + 1)).2 ∧
      (if next + 1 = 1 <<< width ∧ width < 12
      then (width + 1, next + 1) else (width, next + 1)).2 ≤ 4096
    by_cases hg : next + 1 = 1 <<< width ∧ width < 12
    · rw [if_pos hg]
      omega
    · rw [if_neg hg]
      omega
  · rw [if_neg hlt]
    omega

def gifLzwSteps : Nat → Nat → Nat → Nat × Nat
  | 0, w, n => (w, n)
  | k + 1, w, n => gifLzwSteps k (gifLzwStep w n).1 (gifLzwStep w n).2

theorem gifLzwSteps_width_bounds (k w n : Nat) (hw : w ≤ 12) :
    w ≤ (gifLzwSteps k w n).1 ∧ (gifLzwSteps k w n).1 ≤ 12 := by
  induction k generalizing w n with
  | zero => exact ⟨Nat.le_refl w, hw⟩
  | succ k ih =>
    unfold gifLzwSteps
    have hs := gifLzwStep_width_bounds w n hw
    have hr := ih (gifLzwStep w n).1 (gifLzwStep w n).2 hs.2
    exact ⟨Nat.le_trans hs.1 hr.1, hr.2⟩

theorem gifLzwSteps_next_bounds (k w n : Nat) (hn : n ≤ 4096) :
    n ≤ (gifLzwSteps k w n).2 ∧ (gifLzwSteps k w n).2 ≤ 4096 := by
  induction k generalizing w n with
  | zero => exact ⟨Nat.le_refl n, hn⟩
  | succ k ih =>
    unfold gifLzwSteps
    have hs := gifLzwStep_next_bounds w n hn
    have hr := ih (gifLzwStep w n).1 (gifLzwStep w n).2 hs.2
    exact ⟨Nat.le_trans hs.1 hr.1, hr.2⟩

/-- State `(width, next)` after emitting `literals` literal codes in
    `gif_lzw_encode` (`gif.x:304-335`): the initial width is `min_code + 1`,
    `next = eoi + 1`, and only literal 2 onward increments `next`. -/
def gifLzwStateAfterLiterals (literals minCode : Nat) : Nat × Nat :=
  let w := minCode + 1
  let n := gifEoiCode minCode + 1
  if literals ≤ 1 then (w, n) else gifLzwSteps (literals - 1) w n

theorem gifEoiCode_add_one_le_4096 (m : Nat) (hm : m ≤ 11) :
    gifEoiCode m + 1 ≤ 4096 := by
  have hpow : (2 : Nat) ^ m ≤ 2 ^ 11 :=
    Nat.pow_le_pow_right (by decide : 0 < 2) hm
  have h11 : (2 : Nat) ^ 11 = 2048 := by decide
  unfold gifEoiCode gifClearCode
  rw [Nat.shiftLeft_eq]
  simp only [Nat.one_mul]
  omega

theorem gifLzwStateAfterLiterals_bounds (literals m : Nat) (hm : m ≤ 11) :
    (gifLzwStateAfterLiterals literals m).1 ≤ 12 ∧
    (gifLzwStateAfterLiterals literals m).2 ≤ 4096 := by
  unfold gifLzwStateAfterLiterals
  by_cases hl : literals ≤ 1
  · rw [if_pos hl]
    constructor
    · omega
    · exact gifEoiCode_add_one_le_4096 m hm
  · rw [if_neg hl]
    have hw : m + 1 ≤ 12 := by omega
    have hn : gifEoiCode m + 1 ≤ 4096 := gifEoiCode_add_one_le_4096 m hm
    have hwb := gifLzwSteps_width_bounds (literals - 1) (m + 1) (gifEoiCode m + 1) hw
    have hnb := gifLzwSteps_next_bounds (literals - 1) (m + 1) (gifEoiCode m + 1) hn
    exact ⟨hwb.2, hnb.2⟩

theorem gifLzwState_after_0_2 : gifLzwStateAfterLiterals 0 2 = (3, 6) := by decide
theorem gifLzwState_after_1_2 : gifLzwStateAfterLiterals 1 2 = (3, 6) := by decide
theorem gifLzwState_after_2_2 : gifLzwStateAfterLiterals 2 2 = (3, 7) := by decide
theorem gifLzwState_after_3_2 : gifLzwStateAfterLiterals 3 2 = (4, 8) := by decide

/-- `gifcodec_lzw_encode` (`gifcodec.x:13-60`) now uses a single constant
    code width `min_code + 1` for clear, literal and EOI codes. -/
def gifcodecWidth (minCode : Nat) : Nat := minCode + 1

/-- Mask `(1 << width) - 1` used by both literal and clear writes; the EOI
    write uses the identical mask expression. -/
def gifcodecMask (minCode : Nat) : Nat :=
  (1 <<< gifcodecWidth minCode) - 1

theorem gifcodecWidth_pos (minCode : Nat) : 1 ≤ gifcodecWidth minCode := by
  unfold gifcodecWidth
  omega

theorem gifcodecWidth_le_twelve (minCode : Nat) (h : minCode ≤ 11) :
    gifcodecWidth minCode ≤ 12 := by
  unfold gifcodecWidth; omega

/-- For valid GIF code sizes (`minCode ≥ 1`), both the clear code and the EOI
    code fit under the constant-width mask, so masking preserves them. -/
theorem gifcodec_mask_covers_codes (minCode : Nat) (hm : 1 ≤ minCode) :
    gifClearCode minCode ≤ gifcodecMask minCode ∧
    gifEoiCode minCode ≤ gifcodecMask minCode := by
  unfold gifcodecMask gifcodecWidth gifEoiCode gifClearCode
  rw [oneShiftLeft_succ]
  have hshift_eq : (1 : Nat) <<< minCode = 2 ^ minCode := by
    rw [Nat.shiftLeft_eq, Nat.one_mul]
  have hpow : (2 : Nat) ^ 1 ≤ 2 ^ minCode :=
    Nat.pow_le_pow_right (by decide : 0 < 2) hm
  have hpow2 : (2 : Nat) ^ 1 = 2 := by decide
  have hq : 2 ≤ (1 : Nat) <<< minCode := by
    rw [hshift_eq]
    omega
  constructor <;> omega

theorem gifcodecMask_ge_three (minCode : Nat) (hm : 1 ≤ minCode) :
    3 ≤ gifcodecMask minCode := by
  have hc := (gifcodec_mask_covers_codes minCode hm).2
  have heoi : gifEoiCode minCode = gifClearCode minCode + 1 := rfl
  have hpos : 2 ≤ gifClearCode minCode := by
    unfold gifClearCode
    rw [Nat.shiftLeft_eq, Nat.one_mul]
    have hpow : (2 : Nat) ^ 1 ≤ 2 ^ minCode :=
      Nat.pow_le_pow_right (by decide : 0 < 2) hm
    have hpow2 : (2 : Nat) ^ 1 = 2 := by decide
    omega
  omega

/-- `gif_decode_all` wrapper only exposes the first decoded frame
    (`gif.x:410-420`); model that list has at most one element. -/
def gifDecodeAllModel (first : Option ImageRGBA) : List ImageRGBA :=
  match first with
  | none => []
  | some img => [img]

theorem gifDecodeAllModel_length_le_one (first : Option ImageRGBA) :
    (gifDecodeAllModel first).length ≤ 1 := by
  cases first with
  | none => simp [gifDecodeAllModel]
  | some img => simp [gifDecodeAllModel]


/-! ## `jpeg.x`: quantization, zig-zag, YCbCr, Huffman, amplitude/category -/

def jpegDefaultQuality : Nat := 75

theorem jpegDefaultQuality_eq : jpegDefaultQuality = 75 := rfl

/-- `jpeg_scale_quant` quality clamp (`jpeg.x:69-72`). -/
def jpegClampQuality (q : Int) : Nat :=
  if q < 1 then 1 else if q > 100 then 100 else q.toNat

theorem jpegClampQuality_bounds (q : Int) :
    1 ≤ jpegClampQuality q ∧ jpegClampQuality q ≤ 100 := by
  unfold jpegClampQuality
  by_cases h1 : q < 1
  · rw [if_pos h1]; omega
  · by_cases h2 : q > 100
    · rw [if_neg h1, if_pos h2]; omega
    · rw [if_neg h1, if_neg h2]; omega

theorem jpegClampQuality_low (q : Int) (h : q < 1) : jpegClampQuality q = 1 := by
  unfold jpegClampQuality
  rw [if_pos h]

theorem jpegClampQuality_high (q : Int) (h : 100 < q) : jpegClampQuality q = 100 := by
  unfold jpegClampQuality
  rw [if_neg (by omega : ¬ q < 1), if_pos h]

theorem jpegClampQuality_mid (q : Int) (h1 : 1 ≤ q) (h2 : q ≤ 100) :
    jpegClampQuality q = q.toNat := by
  unfold jpegClampQuality
  rw [if_neg (by omega : ¬ q < 1), if_neg (by omega : ¬ q > 100)]

theorem jpegClampQuality_0_1 : jpegClampQuality 0 = jpegClampQuality 1 := by decide
theorem jpegClampQuality_200_100 : jpegClampQuality 200 = jpegClampQuality 100 := by decide

/-- Scale factor in `jpeg_scale_quant` (`jpeg.x:73-74`);
    for quality `1..50` it is `5000 / q`, for `50..100` it is `200 - 2q`. -/
def jpegScaleFactor (q : Nat) : Nat :=
  if q < 50 then 5000 / q else 200 - q * 2

theorem jpegScaleFactor_50 : jpegScaleFactor 50 = 100 := by decide
theorem jpegScaleFactor_100 : jpegScaleFactor 100 = 0 := by decide
theorem jpegScaleFactor_1 : jpegScaleFactor 1 = 5000 := by decide
theorem jpegScaleFactor_75 : jpegScaleFactor 75 = 50 := by decide

theorem jpegScaleFactor_le (q : Nat) (h1 : 1 ≤ q) (h2 : q ≤ 100) :
    jpegScaleFactor q ≤ 5000 := by
  unfold jpegScaleFactor
  by_cases h : q < 50
  · rw [if_pos h]
    exact Nat.div_le_self 5000 q
  · rw [if_neg h]; omega

def jpegClampEntry (v : Nat) : Nat :=
  if v < 1 then 1 else if v > 255 then 255 else v

theorem jpegClampEntry_bounds (v : Nat) : 1 ≤ jpegClampEntry v ∧ jpegClampEntry v ≤ 255 := by
  unfold jpegClampEntry
  by_cases h1 : v < 1
  · rw [if_pos h1]; omega
  · by_cases h2 : v > 255
    · rw [if_neg h1, if_pos h2]; omega
    · rw [if_neg h1, if_neg h2]; omega

theorem jpegClampEntry_in_range (v : Nat) (h1 : 1 ≤ v) (h2 : v ≤ 255) :
    jpegClampEntry v = v := by
  unfold jpegClampEntry
  rw [if_neg (by omega : ¬ v < 1), if_neg (by omega : ¬ v > 255)]

/-- One quantisation entry of `jpeg_scale_quant` (`jpeg.x:75-82`), with a
    natural quality assumed already in `[1,100]`. -/
def jpegScaleEntryNat (base q : Nat) : Nat :=
  jpegClampEntry ((base * jpegScaleFactor q + 50) / 100)

def jpegScaleEntry (base : Nat) (quality : Int) : Nat :=
  jpegScaleEntryNat base (jpegClampQuality quality)

theorem jpegScaleEntryNat_bounds (base q : Nat) :
    1 ≤ jpegScaleEntryNat base q ∧ jpegScaleEntryNat base q ≤ 255 :=
  jpegClampEntry_bounds _

theorem jpegScaleEntry_bounds (base : Nat) (quality : Int) :
    1 ≤ jpegScaleEntry base quality ∧ jpegScaleEntry base quality ≤ 255 :=
  jpegScaleEntryNat_bounds base (jpegClampQuality quality)

theorem jpegScaleEntryNat_quality50 (b : Nat) (h1 : 1 ≤ b) (h2 : b ≤ 255) :
    jpegScaleEntryNat b 50 = b := by
  unfold jpegScaleEntryNat jpegScaleFactor
  rw [if_neg (by decide : ¬ (50 : Nat) < 50)]
  have h200 : 200 - 50 * 2 = 100 := by decide
  rw [h200]
  have hdiv : (b * 100 + 50) / 100 = b := by
    rw [Nat.mul_comm b 100, Nat.mul_add_div (by decide : 0 < 100),
        Nat.div_eq_of_lt (by decide : 50 < 100)]
    omega
  rw [hdiv]
  exact jpegClampEntry_in_range b h1 h2

theorem jpegScaleEntryNat_quality100 (b : Nat) :
    jpegScaleEntryNat b 100 = 1 := by
  unfold jpegScaleEntryNat jpegScaleFactor jpegClampEntry
  have h0 : 200 - 100 * 2 = 0 := by decide
  rw [if_neg (by decide : ¬ (100 : Nat) < 50), h0]
  have hdiv : (b * 0 + 50) / 100 = 0 := by
    rw [Nat.mul_zero, Nat.zero_add]
  rw [hdiv]
  simp

theorem jpegScaleEntry_quality_clamped (base : Nat) :
    jpegScaleEntry base 0 = jpegScaleEntry base 1 ∧
    jpegScaleEntry base 200 = jpegScaleEntry base 100 := by
  constructor
  · unfold jpegScaleEntry
    rw [jpegClampQuality_low 0 (by decide),
        jpegClampQuality_mid 1 (by decide) (by decide)]
    rfl
  · unfold jpegScaleEntry
    rw [jpegClampQuality_high 200 (by decide),
        jpegClampQuality_mid 100 (by decide) (by decide)]
    rfl

theorem jpegScaleEntryNat_q1_luma0 : jpegScaleEntryNat 16 1 = 255 := by decide
theorem jpegScaleEntryNat_q1_luma1 : jpegScaleEntryNat 11 1 = 255 := by decide
theorem jpegScaleEntryNat_q100 : jpegScaleEntryNat 16 100 = 1 := by decide

/-- Per-index body of `jpeg_scale_quant` (`jpeg.x:69-86`): missing base
    entries fall back to `b = 1` before scaling. -/
def jpegScaleQuantAt (base : List Nat) (quality : Int) (i : Nat) : Nat :=
  let b := if i < base.length then base.getD i 0 else 1
  jpegScaleEntry b quality

/-- Model of `jpeg_scale_quant` (`jpeg.x:69-86`): always emits 64 scaled
    entries, taking `base[i]` when present and `1` otherwise. -/
def jpegScaleQuant (base : List Nat) (quality : Int) : List Nat :=
  (List.range 64).map (fun i => jpegScaleQuantAt base quality i)

theorem jpegScaleQuant_length (base : List Nat) (quality : Int) :
    (jpegScaleQuant base quality).length = 64 := by
  unfold jpegScaleQuant
  simp

theorem jpegScaleQuant_mem_bounds (base : List Nat) (quality : Int) (x : Nat)
    (h : x ∈ jpegScaleQuant base quality) :
    1 ≤ x ∧ x ≤ 255 := by
  unfold jpegScaleQuant at h
  simp only [List.mem_map, List.mem_range] at h
  rcases h with ⟨i, hi, rfl⟩
  unfold jpegScaleQuantAt
  split
  · exact jpegScaleEntry_bounds (base.getD i 0) quality
  · exact jpegScaleEntry_bounds 1 quality

theorem jpegScaleQuant_quality100_all_one (base : List Nat) (x : Nat)
    (h : x ∈ jpegScaleQuant base 100) : x = 1 := by
  unfold jpegScaleQuant at h
  simp only [List.mem_map, List.mem_range] at h
  rcases h with ⟨i, hi, rfl⟩
  unfold jpegScaleQuantAt
  split
  · unfold jpegScaleEntry
    rw [jpegClampQuality_mid 100 (by decide) (by decide)]
    exact jpegScaleEntryNat_quality100 _
  · unfold jpegScaleEntry
    rw [jpegClampQuality_mid 100 (by decide) (by decide)]
    exact jpegScaleEntryNat_quality100 _

theorem jpegScaleQuant_fallback_mem (base : List Nat) (quality : Int)
    (h : base.length < 64) :
    jpegScaleEntry 1 quality ∈ jpegScaleQuant base quality := by
  unfold jpegScaleQuant jpegScaleQuantAt
  simp only [List.mem_map, List.mem_range]
  refine ⟨base.length, h, ?_⟩
  have hnot : ¬ base.length < base.length := Nat.lt_irrefl _
  simp [hnot]

/-- `jpeg_zigzag` (`jpeg.x:48-53`). -/
def jpegZigzag : List Nat :=
  [0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25, 18, 11, 4, 5,
   12, 19, 26, 33, 40, 48, 41, 34, 27, 20, 13, 6, 7, 14, 21, 28,
   35, 42, 49, 56, 57, 50, 43, 36, 29, 22, 15, 23, 30, 37, 44, 51,
   58, 59, 52, 45, 38, 31, 39, 46, 53, 60, 61, 54, 47, 55, 62, 63]

theorem jpegZigzag_length : jpegZigzag.length = 64 := by decide

theorem jpegZigzag_mem_lt (x : Nat) (h : x ∈ jpegZigzag) : x < 64 := by
  have hall : jpegZigzag.all (fun v => decide (v < 64)) = true := by decide
  exact decide_eq_true_eq.mp (List.all_eq_true.mp hall x h)

theorem jpegZigzag_nodup : jpegZigzag.Nodup := by decide

theorem jpegZigzag_head : jpegZigzag.getD 0 0 = 0 := by decide
theorem jpegZigzag_second : jpegZigzag.getD 1 0 = 1 := by decide
theorem jpegZigzag_last : jpegZigzag.getD 63 0 = 63 := by decide

/-- Standard Annex K quantisation tables (`jpeg.x:55-67`). -/
def jpegStdLumaQuant : List Nat :=
  [16, 11, 10, 16, 24, 40, 51, 61, 12, 12, 14, 19, 26, 58, 60, 55,
   14, 13, 16, 24, 40, 57, 69, 56, 14, 17, 22, 29, 51, 87, 80, 62,
   18, 22, 37, 56, 68, 109, 103, 77, 24, 35, 55, 64, 81, 104, 113, 92,
   49, 64, 78, 87, 103, 121, 120, 101, 72, 92, 95, 98, 112, 100, 103, 99]

def jpegStdChromaQuant : List Nat :=
  [17, 18, 24, 47, 99, 99, 99, 99, 18, 21, 26, 66, 99, 99, 99, 99,
   24, 26, 56, 99, 99, 99, 99, 99, 47, 66, 99, 99, 99, 99, 99, 99,
   99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99,
   99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99, 99]

theorem jpegStdLumaQuant_length : jpegStdLumaQuant.length = 64 := by decide
theorem jpegStdChromaQuant_length : jpegStdChromaQuant.length = 64 := by decide

theorem jpegStdLumaQuant_mem_bounds (x : Nat) (h : x ∈ jpegStdLumaQuant) :
    1 ≤ x ∧ x ≤ 255 := by
  have hall : jpegStdLumaQuant.all
      (fun v => decide (1 ≤ v) && decide (v ≤ 255)) = true := by decide
  have hx := List.all_eq_true.mp hall x h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hx
  exact hx

theorem jpegStdChromaQuant_mem_bounds (x : Nat) (h : x ∈ jpegStdChromaQuant) :
    1 ≤ x ∧ x ≤ 255 := by
  have hall : jpegStdChromaQuant.all
      (fun v => decide (1 ≤ v) && decide (v ≤ 255)) = true := by decide
  have hx := List.all_eq_true.mp hall x h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at hx
  exact hx

theorem jpegStdLumaQuant_first : jpegStdLumaQuant.getD 0 0 = 16 := by decide
theorem jpegStdChromaQuant_first : jpegStdChromaQuant.getD 0 0 = 17 := by decide

/-- JPEG clamp (`jpeg_clamp`, `jpeg.x:295-300`) after the float-to-integer
    conversion: clamping the integer `v` to `[0,255]`.  The `+128.5` offset
    and truncation are handled in the caller model; see ledger gap. -/
def jpegClampInt (v : Int) : Int :=
  if v < 0 then 0 else if v > 255 then 255 else v

theorem jpegClampInt_bounds (v : Int) :
    0 ≤ jpegClampInt v ∧ jpegClampInt v ≤ 255 := by
  unfold jpegClampInt
  by_cases h1 : v < 0
  · rw [if_pos h1]; omega
  · by_cases h2 : v > 255
    · rw [if_neg h1, if_pos h2]; omega
    · rw [if_neg h1, if_neg h2]; omega

theorem jpegClampInt_in_range (v : Int) (h0 : 0 ≤ v) (h1 : v ≤ 255) :
    jpegClampInt v = v := by
  unfold jpegClampInt
  rw [if_neg (by omega : ¬ v < 0), if_neg (by omega : ¬ v > 255)]

theorem jpegClampInt_low (v : Int) (h : v ≤ 0) : jpegClampInt v = 0 := by
  unfold jpegClampInt
  by_cases h1 : v < 0
  · rw [if_pos h1]
  · rw [if_neg h1]
    have hv : v = 0 := by omega
    subst hv
    rw [if_neg (by decide : ¬ (0 : Int) > 255)]

theorem jpegClampInt_high (v : Int) (h : 255 ≤ v) : jpegClampInt v = 255 := by
  unfold jpegClampInt
  rw [if_neg (by omega : ¬ v < 0)]
  by_cases h2 : v > 255
  · rw [if_pos h2]
  · have hv : v = 255 := by omega
    subst hv
    rw [if_neg (by decide : ¬ (255 : Int) > 255)]

theorem jpegClampInt_mono (v w : Int) (h : v ≤ w) :
    jpegClampInt v ≤ jpegClampInt w := by
  have hwb := jpegClampInt_bounds w
  by_cases hv0 : v < 0
  · have hvz : jpegClampInt v = 0 := jpegClampInt_low v (by omega)
    rw [hvz]
    omega
  · by_cases hvhi : v > 255
    · have hvh : jpegClampInt v = 255 := jpegClampInt_high v (by omega)
      have hwh : jpegClampInt w = 255 := jpegClampInt_high w (by omega)
      rw [hvh, hwh]
      omega
    · have hvi : jpegClampInt v = v :=
        jpegClampInt_in_range v (by omega) (by omega)
      rw [hvi]
      by_cases hwhi : w > 255
      · have hwh : jpegClampInt w = 255 := jpegClampInt_high w (by omega)
        rw [hwh]
        omega
      · have hwi : jpegClampInt w = w :=
          jpegClampInt_in_range w (by omega) (by omega)
        rw [hwi]
        exact h

theorem jpegClampInt_idem (v : Int) : jpegClampInt (jpegClampInt v) = jpegClampInt v := by
  have hb := jpegClampInt_bounds v
  exact jpegClampInt_in_range (jpegClampInt v) hb.1 hb.2

/-- `jpeg_rgb_from_ycbcr` (`jpeg.x:302-318`) with arithmetic right shifts
    modelled by floor division `/ 65536` and byte clamping. -/
def jpegRgbFromYcbcr (y cb cr : Int) : Nat × Nat × Nat :=
  let cbb := cb - 128
  let crr := cr - 128
  let r := y + (91881 * crr) / 65536
  let g := y - (22554 * cbb + 46802 * crr) / 65536
  let b := y + (116130 * cbb) / 65536
  ((jpegClampInt r).toNat, (jpegClampInt g).toNat, (jpegClampInt b).toNat)

theorem jpegRgbFromYcbcr_bounds (y cb cr : Int) :
    (jpegRgbFromYcbcr y cb cr).1 ≤ 255 ∧
    (jpegRgbFromYcbcr y cb cr).2.1 ≤ 255 ∧
    (jpegRgbFromYcbcr y cb cr).2.2 ≤ 255 := by
  unfold jpegRgbFromYcbcr
  dsimp only
  have h1 := jpegClampInt_bounds (y + 91881 * (cr - 128) / 65536)
  have h2 := jpegClampInt_bounds (y - (22554 * (cb - 128) + 46802 * (cr - 128)) / 65536)
  have h3 := jpegClampInt_bounds (y + 116130 * (cb - 128) / 65536)
  refine ⟨?_, ?_, ?_⟩
  · have := Int.toNat_le_toNat h1.2
    simpa using this
  · have := Int.toNat_le_toNat h2.2
    simpa using this
  · have := Int.toNat_le_toNat h3.2
    simpa using this

theorem jpegRgbFromYcbcr_gray (y : Int) (h0 : 0 ≤ y) (h1 : y ≤ 255) :
    jpegRgbFromYcbcr y 128 128 = (y.toNat, y.toNat, y.toNat) := by
  unfold jpegRgbFromYcbcr
  dsimp only
  have hz1 : (91881 : Int) * (128 - 128) / 65536 = 0 := by decide
  have hz2 : ((22554 : Int) * (128 - 128) + 46802 * (128 - 128)) / 65536 = 0 := by decide
  have hz3 : (116130 : Int) * (128 - 128) / 65536 = 0 := by decide
  rw [hz1, hz2, hz3]
  simp only [Int.add_zero, Int.sub_zero]
  rw [jpegClampInt_in_range y h0 h1]

theorem jpegRgbFromYcbcr_black : jpegRgbFromYcbcr 0 128 128 = (0, 0, 0) := by decide

theorem jpegRgbFromYcbcr_white : jpegRgbFromYcbcr 255 128 128 = (255, 255, 255) := by decide

theorem jpegRgbFromYcbcr_clamp_low : jpegRgbFromYcbcr (-1000) 128 128 = (0, 0, 0) := by decide
theorem jpegRgbFromYcbcr_clamp_high : jpegRgbFromYcbcr 1000 128 128 = (255, 255, 255) := by decide

theorem clampByteInt_eq_jpegClampInt (x : Int) :
    clampByteInt x = (jpegClampInt x).toNat := by
  unfold clampByteInt jpegClampInt
  by_cases h0 : x < 0
  · rw [if_pos h0, if_pos h0]
    simp
  · by_cases h1 : x > 255
    · rw [if_neg h0, if_pos h1, if_neg h0, if_pos h1]
      simp
    · rw [if_neg h0, if_neg h1, if_neg h0, if_neg h1]

/-- For byte-range inputs (`0..255`), fixed `image_ycbcr_to_rgb` and
    `jpeg_rgb_from_ycbcr` agree exactly, including clamping. -/
theorem ycbcrToRgb_eq_jpegRgbFromYcbcr (y cb cr : Nat)
    (hy : y < 256) (hcb : cb < 256) (hcr : cr < 256) :
    ycbcrToRgb y cb cr =
      jpegRgbFromYcbcr (y : Int) (cb : Int) (cr : Int) := by
  unfold ycbcrToRgb jpegRgbFromYcbcr ashr16
  dsimp only
  rw [Nat.mod_eq_of_lt hy, Nat.mod_eq_of_lt hcb, Nat.mod_eq_of_lt hcr]
  simp only [clampByteInt_eq_jpegClampInt]

/-- Luma value used by the encoder (`jpeg.x:923`):
    `((19595 r + 38470 g + 7471 b + 32768) >> 16) - 128`. -/
def jpegYFromRgb (r g b : Nat) : Nat :=
  (19595 * r + 38470 * g + 7471 * b + 32768) / 65536

theorem jpegYFromRgb_gray (k : Nat) (hk : k < 256) :
    jpegYFromRgb k k k = k := by
  unfold jpegYFromRgb
  have hcoef : 19595 + 38470 + 7471 = 65536 := by decide
  have hnum : 19595 * k + 38470 * k + 7471 * k + 32768 = 65536 * k + 32768 := by
    have h1 : 19595 * k + 38470 * k + 7471 * k = (19595 + 38470 + 7471) * k := by
      rw [Nat.add_mul, Nat.add_mul]
    rw [h1, hcoef]
  rw [hnum]
  have hmul : 65536 * k + 32768 = 65536 * k + 32768 := rfl
  rw [Nat.mul_add_div (by decide : 0 < 65536),
      Nat.div_eq_of_lt (by decide : 32768 < 65536)]
  omega

theorem jpegYFromRgb_black : jpegYFromRgb 0 0 0 = 0 := by decide
theorem jpegYFromRgb_white : jpegYFromRgb 255 255 255 = 255 := by decide

/-- Cb sample before subtracting 128 (`jpeg.x:935`), over Int division. -/
def jpegCbRaw (r g b : Nat) : Int :=
  (-11056 * (r : Int) - 21712 * (g : Int) + 32768 * (b : Int) + 8421376) / 65536

/-- Cr sample before subtracting 128 (`jpeg.x:936`). -/
def jpegCrRaw (r g b : Nat) : Int :=
  (32768 * (r : Int) - 27440 * (g : Int) - 5328 * (b : Int) + 8421376) / 65536

theorem jpegCbRaw_gray (k : Nat) : jpegCbRaw k k k = 128 := by
  unfold jpegCbRaw
  have hnum : (-11056 * (k : Int) - 21712 * (k : Int) + 32768 * (k : Int) + 8421376)
      = 8421376 := by omega
  rw [hnum]
  decide

theorem jpegCrRaw_gray (k : Nat) : jpegCrRaw k k k = 128 := by
  unfold jpegCrRaw
  have hnum : (32768 * (k : Int) - 27440 * (k : Int) - 5328 * (k : Int) + 8421376)
      = 8421376 := by omega
  rw [hnum]
  decide

/-- Category / bit-length (`jpeg_category`, `jpeg.x:708-716`): number of
    bits in the absolute value, represented via `Nat.log2`. -/
def jpegCategory (value : Int) : Nat :=
  if value.natAbs = 0 then 0 else value.natAbs.log2 + 1

theorem jpegCategory_zero : jpegCategory 0 = 0 := by decide
theorem jpegCategory_one : jpegCategory 1 = 1 := by decide
theorem jpegCategory_neg_one : jpegCategory (-1) = 1 := by decide
theorem jpegCategory_two : jpegCategory 2 = 2 := by decide
theorem jpegCategory_three : jpegCategory 3 = 2 := by decide
theorem jpegCategory_four : jpegCategory 4 = 3 := by decide

theorem jpegCategory_neg (value : Int) : jpegCategory (-value) = jpegCategory value := by
  unfold jpegCategory
  rw [Int.natAbs_neg]

theorem jpegCategory_eq_zero_iff (value : Int) :
    jpegCategory value = 0 ↔ value = 0 := by
  unfold jpegCategory
  by_cases h : value.natAbs = 0
  · rw [if_pos h]
    constructor
    · intro _; exact Int.natAbs_eq_zero.mp h
    · intro hv; subst hv; rfl
  · rw [if_neg h]
    constructor
    · intro heq; omega
    · intro hv; subst hv; exact absurd rfl h

def jpegPow2 (b : Nat) : Nat := 2 ^ b
def jpegPow2Int (b : Nat) : Int := (jpegPow2 b : Int)

theorem jpegPow2Int_nonneg (b : Nat) : 0 ≤ jpegPow2Int b := by
  unfold jpegPow2Int
  exact Int.natCast_nonneg _

theorem jpegCategory_pow_bounds (value : Int) (h : value ≠ 0) :
    jpegPow2 (jpegCategory value - 1) ≤ value.natAbs ∧
    value.natAbs < jpegPow2 (jpegCategory value) := by
  unfold jpegCategory jpegPow2
  have hne : value.natAbs ≠ 0 := by
    intro h0
    exact h (Int.natAbs_eq_zero.mp h0)
  rw [if_neg hne]
  constructor
  · have hsub : value.natAbs.log2 + 1 - 1 = value.natAbs.log2 := by omega
    rw [hsub]
    exact Nat.log2_self_le hne
  · exact Nat.lt_log2_self

/-- `jpeg_extend` (`jpeg.x:235-242`). -/
def jpegExtend (value : Int) (bits : Nat) : Int :=
  if bits = 0 then 0
  else if value < jpegPow2Int (bits - 1) then
    value - (jpegPow2Int bits - 1)
  else value

/-- `jpeg_amplitude_bits` (`jpeg.x:719-722`). -/
def jpegAmplitudeBits (value : Int) (bits : Nat) : Int :=
  if 0 ≤ value then value else value + (jpegPow2Int bits - 1)

theorem jpegExtend_bits_zero (value : Int) : jpegExtend value 0 = 0 := by
  simp [jpegExtend]

theorem jpegAmplitudeBits_nonneg (value : Int) (bits : Nat) (h : 0 ≤ value) :
    jpegAmplitudeBits value bits = value := by
  unfold jpegAmplitudeBits
  rw [if_pos h]

theorem jpegExtend_amplitude_nonneg (value : Int) (bits : Nat)
    (hbits : bits ≠ 0) (hlo : jpegPow2Int (bits - 1) ≤ value) :
    jpegExtend (jpegAmplitudeBits value bits) bits = value := by
  have hnonneg : 0 ≤ value := by
    have h0 := jpegPow2Int_nonneg (bits - 1)
    omega
  rw [jpegAmplitudeBits_nonneg value bits hnonneg]
  unfold jpegExtend
  rw [if_neg hbits]
  have hnot : ¬ value < jpegPow2Int (bits - 1) := by omega
  rw [if_neg hnot]

theorem jpegExtend_amplitude_neg (value : Int) (bits : Nat)
    (hbits : bits ≠ 0) (hle0 : value < 0)
    (hlo : jpegPow2Int (bits - 1) ≤ -value)
    (hhi : -value < jpegPow2Int bits) :
    jpegExtend (jpegAmplitudeBits value bits) bits = value := by
  unfold jpegAmplitudeBits
  have hnot : ¬ 0 ≤ value := by omega
  rw [if_neg hnot]
  unfold jpegExtend
  rw [if_neg hbits]
  have henc_lo : 0 ≤ value + (jpegPow2Int bits - 1) := by omega
  have henc_lt : value + (jpegPow2Int bits - 1) < jpegPow2Int (bits - 1) := by
    -- split bits = (bits-1)+1 so 2^bits = 2 * 2^(bits-1)
    have hb : bits = (bits - 1) + 1 := by omega
    have hpow : jpegPow2Int bits = 2 * jpegPow2Int (bits - 1) := by
      unfold jpegPow2Int jpegPow2
      rw [hb, Nat.pow_succ]
      push_cast
      omega
    omega
  rw [if_pos henc_lt]
  omega

/-- Standard am mcoded value round-trip: extending the amplitude bits of
    `value` at its category recovers `value`. -/
theorem jpegAmplitudeExtend_roundtrip (value : Int) :
    jpegExtend (jpegAmplitudeBits value (jpegCategory value))
      (jpegCategory value) = value := by
  by_cases hzero : value = 0
  · subst hzero
    decide
  · have hcat : jpegCategory value ≠ 0 := by
      intro hc
      exact hzero ((jpegCategory_eq_zero_iff value).mp hc)
    have hbits : jpegCategory value ≠ 0 := hcat
    have hp := jpegCategory_pow_bounds value hzero
    by_cases hneg : value < 0
    · have hpos : 0 < value.natAbs := by
        have := Int.natAbs_pos.mpr hzero
        exact this
      have habs : ((value.natAbs : Nat) : Int) = -value :=
        Int.ofNat_natAbs_of_nonpos (by omega)
      have hlo_nat : jpegPow2 (jpegCategory value - 1) ≤ value.natAbs := hp.1
      have hhi_nat : value.natAbs < jpegPow2 (jpegCategory value) := hp.2
      have hlo : jpegPow2Int (jpegCategory value - 1) ≤ -value := by
        unfold jpegPow2Int
        rw [← habs]
        exact Int.ofNat_le.mpr hlo_nat
      have hhi : -value < jpegPow2Int (jpegCategory value) := by
        unfold jpegPow2Int
        rw [← habs]
        exact Int.ofNat_lt.mpr hhi_nat
      exact jpegExtend_amplitude_neg value (jpegCategory value) hbits hneg hlo hhi
    · have hnonneg : 0 ≤ value := by omega
      have hlo : jpegPow2Int (jpegCategory value - 1) ≤ value := by
        unfold jpegPow2Int
        have hval : value = (value.natAbs : Int) := Int.eq_natAbs_of_nonneg hnonneg
        rw [hval]
        exact Int.ofNat_le.mpr hp.1
      exact jpegExtend_amplitude_nonneg value (jpegCategory value) hbits hlo


/-! ### JPEG Huffman table construction and code lookup -/

structure JpegHuffman where
  codes : List Nat
  lengths : List Nat
  symbols : List Nat

def jpegHuffBlock (vals : List Nat) (len code k : Nat) : Nat → List (Nat × Nat × Nat)
  | 0 => []
  | count + 1 =>
    let sym := if k < vals.length then vals.getD k 0 else 0
    (code, len, sym) :: jpegHuffBlock vals len (code + 1) (k + 1) count

theorem jpegHuffBlock_length (vals : List Nat) (len code k count : Nat) :
    (jpegHuffBlock vals len code k count).length = count := by
  induction count generalizing code k with
  | zero => rfl
  | succ count ih =>
    simp [jpegHuffBlock, ih]

/-- Fuel-recursive `jpeg_build_huffman` (`jpeg.x:138-168`).  `fuel = 16`
    runs code lengths `len = 1..16`; `code` doubles after each length. -/
def jpegHuffmanLevels (bits vals : List Nat) :
    Nat → Nat → Nat → Nat → List (Nat × Nat × Nat)
  | 0, _, _, _ => []
  | fuel + 1, len, code, k =>
    let count := bits.getD (len - 1) 0
    let block := jpegHuffBlock vals len code k count
    block ++ jpegHuffmanLevels bits vals fuel (len + 1) ((code + count) * 2) (k + count)

def jpegHuffmanCount (bits : List Nat) : Nat → Nat → Nat
  | 0, _ => 0
  | fuel + 1, len => bits.getD (len - 1) 0 + jpegHuffmanCount bits fuel (len + 1)

def jpegBuildHuffman (bits vals : List Nat) : JpegHuffman :=
  let triples := jpegHuffmanLevels bits vals 16 1 0 0
  { codes := triples.map (fun t => t.1)
    lengths := triples.map (fun t => t.2.1)
    symbols := triples.map (fun t => t.2.2) }

theorem jpegHuffmanLevels_length (bits vals : List Nat) (fuel len code k : Nat) :
    (jpegHuffmanLevels bits vals fuel len code k).length =
      jpegHuffmanCount bits fuel len := by
  induction fuel generalizing len code k with
  | zero => rfl
  | succ fuel ih =>
    unfold jpegHuffmanLevels jpegHuffmanCount
    rw [List.length_append, jpegHuffBlock_length]
    rw [ih (len + 1) ((code + bits.getD (len - 1) 0) * 2)
      (k + bits.getD (len - 1) 0)]

theorem jpegBuildHuffman_codes_length (bits vals : List Nat) :
    (jpegBuildHuffman bits vals).codes.length = jpegHuffmanCount bits 16 1 := by
  unfold jpegBuildHuffman
  simp only [List.length_map]
  exact jpegHuffmanLevels_length bits vals 16 1 0 0

theorem jpegBuildHuffman_same_length (bits vals : List Nat) :
    (jpegBuildHuffman bits vals).codes.length =
      (jpegBuildHuffman bits vals).lengths.length ∧
    (jpegBuildHuffman bits vals).lengths.length =
      (jpegBuildHuffman bits vals).symbols.length := by
  simp [jpegBuildHuffman]

/-- Symbol-value lookup in `jpeg_huffman_encode_code` (`jpeg.x:652-661`):
    scan `symbols`; on a match return the corresponding `(code, length)`,
    else `(0,0)`.  The source uses equal-length parallel arrays; `drop`/`getD`
    give the same head at each aligned step. -/
def jpegHuffmanEncodeCodeAux (codes lengths symbols : List Nat) (symbol : Nat) : Nat × Nat :=
  match symbols with
  | [] => (0, 0)
  | s :: ss =>
    if s = symbol then (codes.getD 0 0, lengths.getD 0 0)
    else jpegHuffmanEncodeCodeAux (codes.drop 1) (lengths.drop 1) ss symbol

def jpegHuffmanEncodeCode (table : JpegHuffman) (symbol : Nat) : Nat × Nat :=
  jpegHuffmanEncodeCodeAux table.codes table.lengths table.symbols symbol

theorem jpegHuffmanEncodeCode_empty (table : JpegHuffman) (h : table.symbols = [])
    (symbol : Nat) : jpegHuffmanEncodeCode table symbol = (0, 0) := by
  unfold jpegHuffmanEncodeCode
  rw [h]
  simp [jpegHuffmanEncodeCodeAux]

theorem jpegHuffmanEncodeCode_zero_of_not_mem (table : JpegHuffman) (symbol : Nat)
    (h : symbol ∉ table.symbols) :
    jpegHuffmanEncodeCode table symbol = (0, 0) := by
  unfold jpegHuffmanEncodeCode
  suffices ∀ (symbols codes lengths : List Nat),
      symbol ∉ symbols →
      jpegHuffmanEncodeCodeAux codes lengths symbols symbol = (0, 0) from
    this table.symbols table.codes table.lengths h
  intro symbols
  induction symbols with
  | nil => intro codes lengths _; simp [jpegHuffmanEncodeCodeAux]
  | cons s ss ih =>
    intro codes lengths hnot
    unfold jpegHuffmanEncodeCodeAux
    have hne : s ≠ symbol := by
      intro heq; apply hnot; rw [heq]; exact List.mem_cons_self
    rw [if_neg (by simpa using hne)]
    apply ih
    intro hm; apply hnot; exact List.mem_cons_of_mem s hm

theorem jpegHuffmanEncodeCode_mem_or_zero (table : JpegHuffman) (symbol c l : Nat)
    (h : jpegHuffmanEncodeCode table symbol = (c, l)) :
    symbol ∈ table.symbols ∨ (c, l) = (0, 0) := by
  by_cases hm : symbol ∈ table.symbols
  · exact Or.inl hm
  · right
    rw [jpegHuffmanEncodeCode_zero_of_not_mem table symbol hm] at h
    exact h.symm

/-- Standard DC Huffman bit-count/value tables (`jpeg.x:87-92,109-114`). -/
def jpegStdLumaDcBits : List Nat := [0, 1, 5, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, 0]
def jpegStdLumaDcVals : List Nat := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]
def jpegStdChromaDcBits : List Nat := [0, 3, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0, 0, 0]
def jpegStdChromaDcVals : List Nat := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11]

theorem jpegStdLumaDcBits_length : jpegStdLumaDcBits.length = 16 := by decide
theorem jpegStdLumaDcVals_length : jpegStdLumaDcVals.length = 12 := by decide
theorem jpegStdChromaDcBits_length : jpegStdChromaDcBits.length = 16 := by decide
theorem jpegStdChromaDcVals_length : jpegStdChromaDcVals.length = 12 := by decide

theorem jpegLumaDcBuild_codes_length :
    (jpegBuildHuffman jpegStdLumaDcBits jpegStdLumaDcVals).codes.length = 12 := by
  decide

theorem jpegChromaDcBuild_codes_length :
    (jpegBuildHuffman jpegStdChromaDcBits jpegStdChromaDcVals).codes.length = 12 := by
  decide

theorem jpegLumaDcBuild_first_entry :
    let t := jpegBuildHuffman jpegStdLumaDcBits jpegStdLumaDcVals
    t.codes.getD 0 0 = 0 ∧ t.lengths.getD 0 0 = 2 ∧ t.symbols.getD 0 0 = 0 := by
  decide

theorem jpegLumaDcBuild_lookup_first :
    jpegHuffmanEncodeCode
      (jpegBuildHuffman jpegStdLumaDcBits jpegStdLumaDcVals) 0 = (0, 2) := by
  decide


/-! ### JPEG DCT structure over an abstract rational cosine kernel -/

/-- Left fold of `f 0 .. f (n-1)` used to model the 8-tap IDCT/FDCT sums. -/
def jpegSum : Nat → (Nat → Rat) → Rat
  | 0, _ => 0
  | n + 1, f => jpegSum n f + f n

def jpegSum8 (f : Nat → Rat) : Rat := jpegSum 8 f

theorem jpegSum_zero (n : Nat) : jpegSum n (fun _ => 0) = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [jpegSum, ih, Rat.add_zero]

theorem jpegSum_zero_fn (n : Nat) (f : Nat → Rat) (hf : ∀ i, f i = 0) :
    jpegSum n f = 0 := by
  induction n with
  | zero => rfl
  | succ n ih => simp only [jpegSum, ih, hf n, Rat.add_zero]

theorem jpegSum_succ_of_tail_zero (n : Nat) (f : Nat → Rat)
    (hf : ∀ i, 0 < i → i ≤ n → f i = 0) :
    jpegSum (n + 1) f = f 0 := by
  induction n with
  | zero =>
    show jpegSum 1 f = f 0
    simp only [jpegSum, Rat.zero_add]
  | succ n ih =>
    have hprev : jpegSum (n + 1) f = f 0 := by
      apply ih
      intro i hi0 hin
      exact hf i hi0 (by omega)
    have hstep : jpegSum (n + 1 + 1) f = jpegSum (n + 1) f + f (n + 1) := by
      rfl
    rw [hstep, hprev, hf (n + 1) (by omega) (by omega), Rat.add_zero]

theorem jpegSum8_zero_fn (f : Nat → Rat) (hf : ∀ i, f i = 0) :
    jpegSum8 f = 0 := by
  unfold jpegSum8
  exact jpegSum_zero_fn 8 f hf

theorem jpegSum8_eq_zero_index (f : Nat → Rat)
    (hf : ∀ i, 0 < i → i ≤ 7 → f i = 0) : jpegSum8 f = f 0 := by
  unfold jpegSum8
  exact jpegSum_succ_of_tail_zero 7 f hf

/-- Rational cosine constants from `jpeg.x`: `0.3535533905932738` for
    FDCT's zero-frequency scale, twice that for IDCT, and `1/2`. -/
def jpegHalf : Rat := 1 / 2
def jpegFdctC0 : Rat := (3535533905932738 : Rat) / 10000000000000000
def jpegIdctC0 : Rat := (7071067811865476 : Rat) / 10000000000000000

def jpegFdctC (u : Nat) : Rat := if u = 0 then jpegFdctC0 else jpegHalf
def jpegIdctC (x : Nat) : Rat := if x = 0 then jpegIdctC0 else 1

/-- `K i j` abstracts `cos((2i+1) j π / 16)` (the `math.cos` call is outside
    the rational model; see the ledger gap).  Both transforms use the same
    orientation. -/
def jpegFdctTmp (input : Nat → Rat) (K : Nat → Nat → Rat) (row u : Nat) : Rat :=
  jpegSum8 (fun x => input (row * 8 + x) * K x u) * jpegFdctC u

def jpegFdctAt (input : Nat → Rat) (K : Nat → Nat → Rat) (v col : Nat) : Rat :=
  jpegSum8 (fun y => jpegFdctTmp input K y col * K y v) * jpegFdctC v

def jpegIdctCoeff (input quant : Nat → Nat) (i : Nat) : Rat :=
  ((input i * quant i : Nat) : Rat)

def jpegIdctRow (coef : Nat → Rat) (K : Nat → Nat → Rat) (row col : Nat) : Rat :=
  jpegHalf * jpegSum8 (fun x => jpegIdctC x * coef (row * 8 + x) * K col x)

def jpegIdctAt (input quant : Nat → Nat) (K : Nat → Nat → Rat) (r col : Nat) : Rat :=
  jpegHalf * jpegSum8 (fun y =>
    jpegIdctC y *
      (jpegHalf * jpegSum8 (fun x =>
        jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x)) *
      K r y)

theorem jpegIdctCoeff_zero_input (input quant : Nat → Nat)
    (h : ∀ i, input i = 0) (i : Nat) : jpegIdctCoeff input quant i = 0 := by
  unfold jpegIdctCoeff
  rw [h i]
  simp

theorem jpegIdctCoeff_zero_quant (input quant : Nat → Nat)
    (h : ∀ i, quant i = 0) (i : Nat) : jpegIdctCoeff input quant i = 0 := by
  unfold jpegIdctCoeff
  rw [h i]
  simp

theorem jpegFdctTmp_zero (input : Nat → Rat) (K : Nat → Nat → Rat) (row u : Nat)
    (h : ∀ i, input i = 0) : jpegFdctTmp input K row u = 0 := by
  unfold jpegFdctTmp
  have hf : ∀ x, input (row * 8 + x) * K x u = 0 := by
    intro x; rw [h (row * 8 + x)]; simp
  rw [jpegSum8_zero_fn _ hf]
  simp

theorem jpegFdctAt_zero (input : Nat → Rat) (K : Nat → Nat → Rat)
    (h : ∀ i, input i = 0) (v col : Nat) : jpegFdctAt input K v col = 0 := by
  unfold jpegFdctAt
  have hf : ∀ y, jpegFdctTmp input K y col * K y v = 0 := by
    intro y; rw [jpegFdctTmp_zero input K y col h]; simp
  rw [jpegSum8_zero_fn _ hf]
  simp

theorem jpegIdctAt_zero_input (input quant : Nat → Nat) (K : Nat → Nat → Rat)
    (h : ∀ i, input i = 0) (r col : Nat) : jpegIdctAt input quant K r col = 0 := by
  unfold jpegIdctAt
  have hrow : ∀ y,
      jpegHalf * jpegSum8 (fun x =>
        jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x) = 0 := by
    intro y
    have hf : ∀ x, jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x = 0 := by
      intro x
      rw [jpegIdctCoeff_zero_input input quant h (y * 8 + x)]
      simp
    rw [jpegSum8_zero_fn _ hf]
    simp
  have hf : ∀ y, jpegIdctC y *
      (jpegHalf * jpegSum8 (fun x =>
        jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x)) *
      K r y = 0 := by
    intro y; rw [hrow y]; simp
  rw [jpegSum8_zero_fn _ hf]
  simp

theorem jpegIdctAt_zero_quant (input quant : Nat → Nat) (K : Nat → Nat → Rat)
    (h : ∀ i, quant i = 0) (r col : Nat) : jpegIdctAt input quant K r col = 0 := by
  unfold jpegIdctAt
  have hf : ∀ y, jpegIdctC y *
      (jpegHalf * jpegSum8 (fun x =>
        jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x)) *
      K r y = 0 := by
    intro y
    have hinner : ∀ x, jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x = 0 := by
      intro x
      rw [jpegIdctCoeff_zero_quant input quant h (y * 8 + x)]
      simp
    rw [jpegSum8_zero_fn _ hinner]
    simp
  rw [jpegSum8_zero_fn _ hf]
  simp

/-- DC-only IDCT: if all non-DC coefficients vanish and the abstract kernel
    satisfies `K i 0 = 1`, every output pixel is the same constant. -/
theorem jpegIdctAt_dc_only (input quant : Nat → Nat) (K : Nat → Nat → Rat)
    (hK0 : ∀ i, K i 0 = 1)
    (hcoef : ∀ i, i ≠ 0 → jpegIdctCoeff input quant i = 0)
    (r col : Nat) :
    jpegIdctAt input quant K r col =
      jpegHalf * (jpegIdctC 0 *
        (jpegHalf * (jpegIdctC 0 * jpegIdctCoeff input quant 0))) := by
  have hrow0 : jpegHalf * jpegSum8 (fun x =>
      jpegIdctC x * jpegIdctCoeff input quant (0 * 8 + x) * K col x) =
      jpegHalf * (jpegIdctC 0 * jpegIdctCoeff input quant 0) := by
    have htail : jpegSum8 (fun x =>
        jpegIdctC x * jpegIdctCoeff input quant (0 * 8 + x) * K col x) =
        jpegIdctC 0 * jpegIdctCoeff input quant 0 * K col 0 := by
      apply jpegSum8_eq_zero_index
      intro i hi0 hi7
      have hne : 0 * 8 + i ≠ 0 := by omega
      rw [hcoef _ hne]
      simp
    rw [htail, hK0 col]
    simp
  have hrowzero : ∀ y, y ≠ 0 →
      jpegHalf * jpegSum8 (fun x =>
        jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x) = 0 := by
    intro y hy
    have hzero : ∀ x, jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x = 0 := by
      intro x
      have hne : y * 8 + x ≠ 0 := by
        intro h0
        have : y * 8 = 0 := by omega
        have : y = 0 := by omega
        exact hy this
      rw [hcoef _ hne]
      simp
    rw [jpegSum8_zero_fn _ hzero]
    simp
  unfold jpegIdctAt
  have htail : jpegSum8 (fun y => jpegIdctC y *
      (jpegHalf * jpegSum8 (fun x =>
        jpegIdctC x * jpegIdctCoeff input quant (y * 8 + x) * K col x)) *
      K r y) =
      jpegIdctC 0 *
        (jpegHalf * jpegSum8 (fun x =>
          jpegIdctC x * jpegIdctCoeff input quant (0 * 8 + x) * K col x)) *
        K r 0 := by
    apply jpegSum8_eq_zero_index
    intro i hi0 hi7
    rw [hrowzero i (by omega)]
    simp
  rw [htail, hK0 r, hrow0]
  simp


/-! ### JPEG byte/marker helpers, bit stuffing, and stream readers -/

/-- `jpeg_u8` (`jpeg.x:39-42`) for non-negative offsets: out-of-range is 0,
    in-range bytes are masked to 8 bits. -/
def jpegByteAt (data : List Nat) (offset : Nat) : Nat :=
  if offset < data.length then data.getD offset 0 % 256 else 0

theorem jpegByteAt_eq_zero_of_ge (data : List Nat) (offset : Nat)
    (h : data.length ≤ offset) : jpegByteAt data offset = 0 := by
  unfold jpegByteAt
  rw [if_neg (by omega : ¬ offset < data.length)]

theorem jpegByteAt_lt_256 (data : List Nat) (offset : Nat) :
    jpegByteAt data offset < 256 := by
  unfold jpegByteAt
  by_cases h : offset < data.length
  · rw [if_pos h]
    exact Nat.mod_lt _ (show 0 < 256 by decide)
  · rw [if_neg h]
    decide

theorem jpegByteAt_in_range (data : List Nat) (offset : Nat)
    (h : offset < data.length) :
    jpegByteAt data offset = data.getD offset 0 % 256 := by
  unfold jpegByteAt
  rw [if_pos h]

def jpegU16BEAt (data : List Nat) (offset : Nat) : Nat :=
  jpegByteAt data offset * 256 + jpegByteAt data (offset + 1)

theorem jpegU16BEAt_lt_65536 (data : List Nat) (offset : Nat) :
    jpegU16BEAt data offset < 65536 := by
  unfold jpegU16BEAt
  have h0 := jpegByteAt_lt_256 data offset
  have h1 := jpegByteAt_lt_256 data (offset + 1)
  omega

/-- Big-endian pair appended by `jpeg_append_u16_be` (`jpeg.x:785-788`). -/
def jpegAppendU16BE (out : List Nat) (value : Nat) : List Nat :=
  out ++ [(value / 256) % 256, value % 256]

theorem jpegAppendU16BE_length (out : List Nat) (value : Nat) :
    (jpegAppendU16BE out value).length = out.length + 2 := by
  simp [jpegAppendU16BE]

theorem jpegAppendU16BE_roundtrip (value : Nat) (h : value < 65536) :
    jpegU16BEAt (jpegAppendU16BE [] value) 0 = value := by
  unfold jpegU16BEAt jpegAppendU16BE jpegByteAt
  simp only [List.nil_append, List.getD_cons_zero, List.getD_cons_succ, Nat.zero_add]
  rw [Nat.mod_mod, Nat.mod_mod]
  have hq : (value / 256) % 256 = value / 256 :=
    Nat.mod_eq_of_lt (by omega)
  rw [hq]
  have hd := Nat.div_add_mod value 256
  rw [Nat.mul_comm 256 (value / 256)] at hd
  exact hd

/-- JPEG marker constants used by the decoder/config scanner. -/
def jpegMarkerSOI : Nat := 216
def jpegMarkerEOI : Nat := 217
def jpegMarkerSOS : Nat := 218
def jpegMarkerDQT : Nat := 219
def jpegMarkerDHT : Nat := 196
def jpegMarkerSOF0 : Nat := 192
def jpegMarkerSOF1 : Nat := 193
def jpegMarkerSOF2 : Nat := 194
def jpegMarkerAPP0 : Nat := 224

theorem jpegMarker_distinct :
    jpegMarkerSOI ≠ jpegMarkerEOI ∧ jpegMarkerEOI ≠ jpegMarkerSOS ∧
    jpegMarkerSOF0 ≠ jpegMarkerSOF1 ∧ jpegMarkerSOF1 ≠ jpegMarkerSOF2 ∧
    jpegMarkerDQT ≠ jpegMarkerDHT := by decide

def jpegIsSOF (marker : Nat) : Bool :=
  (marker == jpegMarkerSOF0) || (marker == jpegMarkerSOF1) ||
  (marker == jpegMarkerSOF2)

theorem jpegIsSOF_iff (marker : Nat) :
    jpegIsSOF marker = true ↔
      marker = 192 ∨ marker = 193 ∨ marker = 194 := by
  unfold jpegIsSOF jpegMarkerSOF0 jpegMarkerSOF1 jpegMarkerSOF2
  simp only [Bool.or_eq_true, beq_iff_eq]
  constructor
  · intro h
    rcases h with (h | h) | h
    · exact Or.inl h
    · exact Or.inr (Or.inl h)
    · exact Or.inr (Or.inr h)
  · intro h
    rcases h with h | h | h
    · exact Or.inl (Or.inl h)
    · exact Or.inl (Or.inr h)
    · exact Or.inr h

/-- Markers that `jpeg_decode_config` skips with `pos += 2` (`jpeg.x:614`):
    SOI, TEM (`0x01`), and restart markers `0xD0..0xD7`. -/
def jpegIsStandalone (marker : Nat) : Bool :=
  (marker == 216) || (marker == 1) ||
    (decide (208 ≤ marker) && decide (marker ≤ 215))

theorem jpegIsStandalone_iff (marker : Nat) :
    jpegIsStandalone marker = true ↔
      marker = 216 ∨ marker = 1 ∨ (208 ≤ marker ∧ marker ≤ 215) := by
  unfold jpegIsStandalone
  simp only [Bool.or_eq_true, Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq]
  constructor
  · rintro ((h | h) | ⟨h1, h2⟩)
    · exact Or.inl h
    · exact Or.inr (Or.inl h)
    · exact Or.inr (Or.inr ⟨h1, h2⟩)
  · intro h
    rcases h with h | h | ⟨h1, h2⟩
    · exact Or.inl (Or.inl h)
    · exact Or.inl (Or.inr h)
    · exact Or.inr ⟨h1, h2⟩

theorem jpegIsSOF_concrete :
    jpegIsSOF 192 = true ∧ jpegIsSOF 193 = true ∧
    jpegIsSOF 194 = true ∧ jpegIsSOF 195 = false := by decide

theorem jpegIsStandalone_concrete :
    jpegIsStandalone 1 = true ∧ jpegIsStandalone 216 = true ∧
    jpegIsStandalone 208 = true ∧ jpegIsStandalone 215 = true ∧
    jpegIsStandalone 217 = false ∧ jpegIsStandalone 218 = false ∧
    jpegIsStandalone 192 = false := by decide

/-- SOI check `jpeg_decode`/`jpeg_decode_config` (`jpeg.x:320-323,599-602`). -/
def jpegHasSOI (data : List Nat) : Bool :=
  decide (4 ≤ data.length) && (jpegByteAt data 0 == 255) &&
    (jpegByteAt data 1 == 216)

theorem jpegHasSOI_example :
    jpegHasSOI [255, 216, 255, 224] = true := by decide

theorem jpegHasSOI_wrong_marker :
    jpegHasSOI [255, 215, 255, 224] = false := by decide

theorem jpegHasSOI_short : jpegHasSOI [255] = false := by decide

/-- A synthetic SOF0 segment with height 480 and width 640, laid out as the
    decoder's config scan expects. -/
def jpegSOFExample : List Nat :=
  [255, 192, 0, 17, 8, 1, 224, 2, 128, 3, 1, 34, 0, 2, 17, 1, 3, 17, 1]

theorem jpegSOFExample_marker :
    jpegByteAt jpegSOFExample 0 = 255 ∧ jpegByteAt jpegSOFExample 1 = 192 := by
  decide

theorem jpegSOFExample_height : jpegU16BEAt jpegSOFExample 5 = 480 := by decide
theorem jpegSOFExample_width : jpegU16BEAt jpegSOFExample 7 = 640 := by decide

/-- SOF segment validation added to `jpeg_decode_config`
    (`jpeg.x:616-626`): a SOF segment needs length at least 8 and must end
    within the input (`pos + 2 + length <= total`). -/
def jpegSOFSegmentOk (data : List Nat) (pos : Nat) : Bool :=
  decide (8 ≤ jpegU16BEAt data (pos + 2)) &&
  decide (pos + 2 + jpegU16BEAt data (pos + 2) ≤ data.length)

theorem jpegSOFSegmentOk_spec (data : List Nat) (pos : Nat) :
    jpegSOFSegmentOk data pos = true ↔
      8 ≤ jpegU16BEAt data (pos + 2) ∧
      pos + 2 + jpegU16BEAt data (pos + 2) ≤ data.length := by
  unfold jpegSOFSegmentOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]

/-- SOF dimension extraction used by `jpeg_decode_config` (`jpeg.x:616-626`):
    marker at `pos`, segment-length validation, height at `pos+5`, width at
    `pos+7`.  Invalid/truncated SOF segments return `none`. -/
def jpegSOFDims (data : List Nat) (pos : Nat) : Option (Nat × Nat) :=
  if (jpegByteAt data pos == 255) && jpegIsSOF (jpegByteAt data (pos + 1)) then
    if jpegSOFSegmentOk data pos then
      some (jpegU16BEAt data (pos + 7), jpegU16BEAt data (pos + 5))
    else none
  else none

theorem jpegSOFDims_example :
    jpegSOFDims jpegSOFExample 0 = some (640, 480) := by decide

theorem jpegSOFDims_none_of_not_sof (data : List Nat) (pos : Nat)
    (h : jpegIsSOF (jpegByteAt data (pos + 1)) = false) :
    jpegSOFDims data pos = none := by
  unfold jpegSOFDims
  simp [h]

theorem jpegSOFDims_none_of_bad_segment (data : List Nat) (pos : Nat)
    (h : jpegSOFSegmentOk data pos = false) :
    jpegSOFDims data pos = none := by
  unfold jpegSOFDims
  by_cases hm : ((jpegByteAt data pos == 255) &&
      jpegIsSOF (jpegByteAt data (pos + 1))) = true
  · simp [hm, h]
  · simp [hm]

theorem jpegSOFDims_requires_segment_ok (data : List Nat) (pos : Nat)
    (w h : Nat) (hs : jpegSOFDims data pos = some (w, h)) :
    jpegSOFSegmentOk data pos = true := by
  unfold jpegSOFDims at hs
  by_cases hm : ((jpegByteAt data pos == 255) &&
      jpegIsSOF (jpegByteAt data (pos + 1))) = true
  · rw [if_pos hm] at hs
    by_cases hok : jpegSOFSegmentOk data pos = true
    · exact hok
    · rw [if_neg hok] at hs
      simp at hs
  · rw [if_neg hm] at hs
    simp at hs

/-- Short SOF length (3) is rejected even though the containing bytes exist. -/
theorem jpegSOFDims_rejects_short_sof_length :
    jpegSOFDims [255, 216, 255, 192, 0, 3, 8, 0, 0] 2 = none := by decide

/-- A SOF declaring length 8 but truncated by the input is rejected. -/
theorem jpegSOFDims_rejects_truncated_sof :
    jpegSOFDims [255, 216, 255, 192, 0, 8, 8, 0, 0] 2 = none := by decide

/-- Byte stuffing in `jpeg_write_bits` (`jpeg.x:641-642`): a `0xFF` data
    byte is followed by `0x00`. -/
def jpegStuffByte (b : Nat) : List Nat :=
  if b % 256 = 255 then [255, 0] else [b % 256]

theorem jpegStuffByte_ff (b : Nat) (h : b % 256 = 255) :
    jpegStuffByte b = [255, 0] := by
  unfold jpegStuffByte
  rw [if_pos h]

theorem jpegStuffByte_other (b : Nat) (h : b % 256 ≠ 255) :
    jpegStuffByte b = [b % 256] := by
  unfold jpegStuffByte
  rw [if_neg h]

theorem jpegStuffByte_head (b : Nat) : (jpegStuffByte b).getD 0 0 = b % 256 := by
  unfold jpegStuffByte
  by_cases h : b % 256 = 255
  · rw [if_pos h, h]
    simp
  · rw [if_neg h]
    simp

theorem jpegStuffByte_length_le_two (b : Nat) : (jpegStuffByte b).length ≤ 2 := by
  unfold jpegStuffByte
  split <;> simp

theorem jpegStuffByte_mem_bounds (b x : Nat) (h : x ∈ jpegStuffByte b) : x ≤ 255 := by
  unfold jpegStuffByte at h
  by_cases hb : b % 256 = 255
  · rw [if_pos hb] at h
    simp at h
    rcases h with rfl | rfl <;> decide
  · rw [if_neg hb] at h
    simp at h
    subst h
    have := Nat.mod_lt b (show 0 < 256 by decide)
    omega

/-- `jpeg_reader_advance` (`jpeg.x:1001-1006`), clamped to the data length. -/
def jpegReaderAdvance (pos count total : Nat) : Nat :=
  let p := pos + count
  if p > total then total else p

theorem jpegReaderAdvance_le_total (pos count total : Nat) (hp : pos ≤ total) :
    jpegReaderAdvance pos count total ≤ total := by
  unfold jpegReaderAdvance
  dsimp only
  split <;> omega

theorem jpegReaderAdvance_no_clamp (pos count total : Nat)
    (h : pos + count ≤ total) :
    jpegReaderAdvance pos count total = pos + count := by
  unfold jpegReaderAdvance
  dsimp only
  rw [if_neg (by omega : ¬ pos + count > total)]

theorem jpegReaderAdvance_clamps (pos count total : Nat)
    (h : total < pos + count) :
    jpegReaderAdvance pos count total = total := by
  unfold jpegReaderAdvance
  dsimp only
  rw [if_pos h]

theorem jpegReaderAdvance_zero_count (pos total : Nat) :
    jpegReaderAdvance pos 0 total = min pos total := by
  unfold jpegReaderAdvance
  simp only [Nat.add_zero]
  by_cases h : pos > total
  · rw [if_pos h]
    omega
  · rw [if_neg h]
    omega

/-- Number of bytes returned by `jpeg_reader_read` (`jpeg.x:989-995`). -/
def jpegReaderReadLen (pos maxBytes total : Nat) : Nat :=
  if pos ≥ total then 0 else min maxBytes (total - pos)

theorem jpegReaderReadLen_le_max (pos maxBytes total : Nat) :
    jpegReaderReadLen pos maxBytes total ≤ maxBytes := by
  unfold jpegReaderReadLen
  split
  · exact Nat.zero_le _
  · exact Nat.min_le_left _ _

theorem jpegReaderReadLen_le_remaining (pos maxBytes total : Nat) :
    jpegReaderReadLen pos maxBytes total ≤ total - pos := by
  unfold jpegReaderReadLen
  split
  · exact Nat.zero_le _
  · exact Nat.min_le_right _ _

theorem jpegReaderReadLen_at_end (pos total : Nat) (h : total ≤ pos) :
    jpegReaderReadLen pos 0 total = 0 := by
  unfold jpegReaderReadLen
  rw [if_pos h]

/-! ## PNG signature, chunk framing, IHDR and row unfiltering -/

theorem byteAt_cons_zero_img (x : Nat) (xs : List Nat) :
    byteAt (x :: xs) 0 = x % 256 := by
  unfold byteAt
  simp

theorem byteAt_cons_succ_img (x : Nat) (xs : List Nat) (i : Nat) :
    byteAt (x :: xs) (i + 1) = byteAt xs i := by
  unfold byteAt
  rw [List.getD_cons_succ]

theorem byteAt_of_ge_img (data : List Nat) (i : Nat) (h : data.length ≤ i) :
    byteAt data i = 0 := by
  unfold byteAt
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_none h]
  rfl

theorem byteAt_append_left_img (a b : List Nat) (i : Nat) (h : i < a.length) :
    byteAt (a ++ b) i = byteAt a i := by
  unfold byteAt
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
      List.getElem?_append_left h]

theorem byteAt_append_right_img (a b : List Nat) (i : Nat) :
    byteAt (a ++ b) (a.length + i) = byteAt b i := by
  unfold byteAt
  by_cases h : i < b.length
  · have hlt : a.length + i < (a ++ b).length := by simp; omega
    rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD]
    rw [List.getElem?_append_right (by omega : a.length ≤ a.length + i)]
    have hsub : a.length + i - a.length = i := by omega
    rw [hsub]
  · have hge : (a ++ b).length ≤ a.length + i := by simp; omega
    have hbge : b.length ≤ i := Nat.le_of_not_lt h
    rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
        List.getElem?_eq_none hge, List.getElem?_eq_none hbge]

theorem be32_combine_mod (v : Nat) :
    (v / 16777216 % 256) * 16777216 + (v / 65536 % 256) * 65536 +
      (v / 256 % 256) * 256 + v % 256 = v % 4294967296 := by
  have h0 : 256 * (v / 256) + v % 256 = v := Nat.div_add_mod v 256
  have h1 : 256 * ((v / 256) / 256) + (v / 256) % 256 = v / 256 :=
    Nat.div_add_mod (v / 256) 256
  rw [Nat.div_div_eq_div_mul] at h1
  have h2 : 256 * ((v / 65536) / 256) + (v / 65536) % 256 = v / 65536 :=
    Nat.div_add_mod (v / 65536) 256
  rw [Nat.div_div_eq_div_mul] at h2
  have h3 : 256 * ((v / 16777216) / 256) + (v / 16777216) % 256 = v / 16777216 :=
    Nat.div_add_mod (v / 16777216) 256
  rw [Nat.div_div_eq_div_mul] at h3
  have ha := Nat.mod_lt (v / 16777216) (show 0 < 256 by decide)
  have hb := Nat.mod_lt (v / 65536) (show 0 < 256 by decide)
  have hc := Nat.mod_lt (v / 256) (show 0 < 256 by decide)
  have hd := Nat.mod_lt v (show 0 < 256 by decide)
  have hlt : (v / 16777216 % 256) * 16777216 + (v / 65536 % 256) * 65536 +
      (v / 256 % 256) * 256 + v % 256 < 4294967296 := by omega
  have hdec : v = 4294967296 * (v / 4294967296) +
      ((v / 16777216 % 256) * 16777216 + (v / 65536 % 256) * 65536 +
        (v / 256 % 256) * 256 + v % 256) := by omega
  calc
    (v / 16777216 % 256) * 16777216 + (v / 65536 % 256) * 65536 +
        (v / 256 % 256) * 256 + v % 256
        = (4294967296 * (v / 4294967296) +
            ((v / 16777216 % 256) * 16777216 + (v / 65536 % 256) * 65536 +
              (v / 256 % 256) * 256 + v % 256)) % 4294967296 := by
          rw [Nat.mul_add_mod_self_left, Nat.mod_eq_of_lt hlt]
    _ = v % 4294967296 := by rw [← hdec]

theorem byteAt_appendU32Be_digit (out : List Nat) (v j : Nat) (hj : j < 4) :
    byteAt (appendU32Be out v) (out.length + j) =
      (v / 256 ^ (3 - j)) % 256 := by
  unfold appendU32Be
  have h := byteAt_append_right_img out
    [v / 16777216 % 256, v / 65536 % 256, v / 256 % 256, v % 256] j
  rw [h]
  have hj' : j = 0 ∨ j = 1 ∨ j = 2 ∨ j = 3 := by omega
  rcases hj' with rfl | rfl | rfl | rfl
  · simp [byteAt, List.getD_cons_zero, List.getD_cons_succ]
  · simp [byteAt, List.getD_cons_zero, List.getD_cons_succ]
  · simp [byteAt, List.getD_cons_zero, List.getD_cons_succ]
  · simp [byteAt, List.getD_cons_zero, List.getD_cons_succ]

theorem u32BeAt_appendU32Be (out : List Nat) (v : Nat) :
    u32BeAt (appendU32Be out v) out.length = v % 4294967296 := by
  unfold u32BeAt
  have h0 : byteAt (appendU32Be out v) out.length = (v / 16777216) % 256 := by
    simpa using byteAt_appendU32Be_digit out v 0 (by decide)
  have h1 : byteAt (appendU32Be out v) (out.length + 1) = (v / 65536) % 256 := by
    have h := byteAt_appendU32Be_digit out v 1 (by decide)
    simpa using h
  have h2 : byteAt (appendU32Be out v) (out.length + 2) = (v / 256) % 256 := by
    have h := byteAt_appendU32Be_digit out v 2 (by decide)
    simpa using h
  have h3 : byteAt (appendU32Be out v) (out.length + 3) = v % 256 := by
    have h := byteAt_appendU32Be_digit out v 3 (by decide)
    simpa using h
  rw [h0, h1, h2, h3]
  exact be32_combine_mod v

theorem u32BeAt_append_left_img (a b : List Nat) (off : Nat) (h : off + 3 < a.length) :
    u32BeAt (a ++ b) off = u32BeAt a off := by
  unfold u32BeAt
  rw [byteAt_append_left_img a b off (by omega),
      byteAt_append_left_img a b (off + 1) (by omega),
      byteAt_append_left_img a b (off + 2) (by omega),
      byteAt_append_left_img a b (off + 3) (by omega)]

theorem u32BeAt_append_right_img (a b : List Nat) (off : Nat) :
    u32BeAt (a ++ b) (a.length + off) = u32BeAt b off := by
  unfold u32BeAt
  rw [show a.length + off + 1 = a.length + (off + 1) by omega,
      show a.length + off + 2 = a.length + (off + 2) by omega,
      show a.length + off + 3 = a.length + (off + 3) by omega]
  rw [byteAt_append_right_img a b off,
      byteAt_append_right_img a b (off + 1),
      byteAt_append_right_img a b (off + 2),
      byteAt_append_right_img a b (off + 3)]

/-- `image_png_chunk` (`image.x:388-398`) with the CRC primitive abstracted
    as a function on the `kind ++ content` byte list. -/
def pngChunkEncode (crc : List Nat → Nat) (kind content : List Nat) : List Nat :=
  appendU32Be [] content.length ++
    ((kind ++ content) ++ appendU32Be [] (crc (kind ++ content)))

theorem pngChunkEncode_length (crc : List Nat → Nat) (kind content : List Nat) :
    (pngChunkEncode crc kind content).length = kind.length + content.length + 8 := by
  unfold pngChunkEncode
  simp [appendU32Be, List.length_append]
  omega

theorem u32BeAt_pngChunk_length (crc : List Nat → Nat) (kind content : List Nat) :
    u32BeAt (pngChunkEncode crc kind content) 0 = content.length % 4294967296 := by
  unfold pngChunkEncode
  have hpre : (appendU32Be [] content.length).length = 4 := by simp [appendU32Be]
  have h := u32BeAt_append_left_img (appendU32Be [] content.length)
    ((kind ++ content) ++ appendU32Be [] (crc (kind ++ content))) 0
    (by rw [hpre]; decide)
  rw [h]
  have h2 := u32BeAt_appendU32Be [] content.length
  simpa using h2

theorem byteAt_pngChunk_mid (crc : List Nat → Nat) (kind content : List Nat) (i : Nat)
    (hi : i < (kind ++ content).length) :
    byteAt (pngChunkEncode crc kind content) (4 + i) =
      byteAt (kind ++ content) i := by
  unfold pngChunkEncode
  have hpre : (appendU32Be [] content.length).length = 4 := by simp [appendU32Be]
  have h := byteAt_append_right_img (appendU32Be [] content.length)
    ((kind ++ content) ++ appendU32Be [] (crc (kind ++ content))) i
  rw [← hpre, h]
  exact byteAt_append_left_img (kind ++ content)
    (appendU32Be [] (crc (kind ++ content))) i hi

theorem byteAt_pngChunk_kind (crc : List Nat → Nat) (kind content : List Nat) (i : Nat)
    (hi : i < kind.length) :
    byteAt (pngChunkEncode crc kind content) (4 + i) = byteAt kind i := by
  rw [byteAt_pngChunk_mid crc kind content i (by simp; omega)]
  exact byteAt_append_left_img kind content i hi

theorem byteAt_pngChunk_content (crc : List Nat → Nat) (kind content : List Nat) (i : Nat)
    (hi : i < content.length) :
    byteAt (pngChunkEncode crc kind content) (4 + kind.length + i) =
      byteAt content i := by
  have hmid : kind.length + i < (kind ++ content).length := by simp; omega
  have h := byteAt_pngChunk_mid crc kind content (kind.length + i) hmid
  have heq : 4 + (kind.length + i) = 4 + kind.length + i := by omega
  rw [← heq, h]
  exact byteAt_append_right_img kind content i

theorem u32BeAt_pngChunk_crc (crc : List Nat → Nat) (kind content : List Nat) :
    u32BeAt (pngChunkEncode crc kind content) (4 + (kind ++ content).length) =
      crc (kind ++ content) % 4294967296 := by
  unfold pngChunkEncode
  have hpre : (appendU32Be [] content.length).length = 4 := by simp [appendU32Be]
  have h1 := u32BeAt_append_right_img (appendU32Be [] content.length)
    ((kind ++ content) ++ appendU32Be [] (crc (kind ++ content)))
    (kind ++ content).length
  rw [hpre] at h1
  rw [h1]
  have h3 : u32BeAt ((kind ++ content) ++ appendU32Be [] (crc (kind ++ content)))
      (kind ++ content).length =
        u32BeAt (appendU32Be [] (crc (kind ++ content))) 0 := by
    have hh := u32BeAt_append_right_img (kind ++ content)
      (appendU32Be [] (crc (kind ++ content))) 0
    simpa using hh
  rw [h3]
  have h4 := u32BeAt_appendU32Be [] (crc (kind ++ content))
  simpa using h4

/-- `image_png_ihdr` content (`image.x:373-386`): 13-byte IHDR payload. -/
def pngIhdrContent (width height colorType : Nat) : List Nat :=
  appendU32Be [] width ++ (appendU32Be [] height ++ [8, colorType % 256, 0, 0, 0])

theorem pngIhdrContent_length (width height colorType : Nat) :
    (pngIhdrContent width height colorType).length = 13 := by
  unfold pngIhdrContent
  simp [appendU32Be, List.length_append]

theorem u32BeAt_pngIhdrContent_width (width height colorType : Nat) :
    u32BeAt (pngIhdrContent width height colorType) 0 = width % 4294967296 := by
  unfold pngIhdrContent
  have hw : (appendU32Be [] width).length = 4 := by simp [appendU32Be]
  have h := u32BeAt_append_left_img (appendU32Be [] width)
    (appendU32Be [] height ++ [8, colorType % 256, 0, 0, 0]) 0
    (by rw [hw]; decide)
  rw [h]
  have h2 := u32BeAt_appendU32Be [] width
  simpa using h2

theorem u32BeAt_pngIhdrContent_height (width height colorType : Nat) :
    u32BeAt (pngIhdrContent width height colorType) 4 = height % 4294967296 := by
  unfold pngIhdrContent
  have hw : (appendU32Be [] width).length = 4 := by simp [appendU32Be]
  have h := u32BeAt_append_right_img (appendU32Be [] width)
    (appendU32Be [] height ++ [8, colorType % 256, 0, 0, 0]) 0
  rw [hw] at h
  rw [h]
  have hh : (appendU32Be [] height).length = 4 := by simp [appendU32Be]
  have h2 := u32BeAt_append_left_img (appendU32Be [] height)
    [8, colorType % 256, 0, 0, 0] 0 (by rw [hh]; decide)
  rw [h2]
  have h3 := u32BeAt_appendU32Be [] height
  simpa using h3

theorem byteAt_pngIhdrContent_tail (width height colorType i : Nat) (hi : i < 5) :
    byteAt (pngIhdrContent width height colorType) (8 + i) =
      byteAt [8, colorType % 256, 0, 0, 0] i := by
  unfold pngIhdrContent
  let A := appendU32Be [] width
  let B := appendU32Be [] height
  have hA : A.length = 4 := by simp [A, appendU32Be]
  have hB : B.length = 4 := by simp [B, appendU32Be]
  have h1 := byteAt_append_right_img A (B ++ [8, colorType % 256, 0, 0, 0]) (4 + i)
  have h2 := byteAt_append_right_img B [8, colorType % 256, 0, 0, 0] i
  have e1 : A.length + (4 + i) = 8 + i := by rw [hA]; omega
  have e2 : B.length + i = 4 + i := by rw [hB]
  calc
    byteAt (A ++ (B ++ [8, colorType % 256, 0, 0, 0])) (8 + i)
        = byteAt (A ++ (B ++ [8, colorType % 256, 0, 0, 0])) (A.length + (4 + i)) := by
            rw [e1]
    _ = byteAt (B ++ [8, colorType % 256, 0, 0, 0]) (4 + i) := h1
    _ = byteAt (B ++ [8, colorType % 256, 0, 0, 0]) (B.length + i) := by rw [e2]
    _ = byteAt [8, colorType % 256, 0, 0, 0] i := h2

theorem pngIhdrContent_bytes (width height colorType : Nat) :
    byteAt (pngIhdrContent width height colorType) 8 = 8 ∧
    byteAt (pngIhdrContent width height colorType) 9 = colorType % 256 ∧
    byteAt (pngIhdrContent width height colorType) 10 = 0 ∧
    byteAt (pngIhdrContent width height colorType) 11 = 0 ∧
    byteAt (pngIhdrContent width height colorType) 12 = 0 := by
  have h0 := byteAt_pngIhdrContent_tail width height colorType 0 (by decide)
  have h1 := byteAt_pngIhdrContent_tail width height colorType 1 (by decide)
  have h2 := byteAt_pngIhdrContent_tail width height colorType 2 (by decide)
  have h3 := byteAt_pngIhdrContent_tail width height colorType 3 (by decide)
  have h4 := byteAt_pngIhdrContent_tail width height colorType 4 (by decide)
  simp only [Nat.add_zero] at h0
  simp [byteAt, List.getD_cons_zero, List.getD_cons_succ] at h0 h1 h2 h3 h4
  exact ⟨h0, h1, h2, h3, h4⟩

/-- `image_png_ihdr` (`image.x:373-386`) as a complete 25-byte chunk. -/
def pngIhdrEncode (crc : List Nat → Nat) (width height colorType : Nat) : List Nat :=
  pngChunkEncode crc [73, 72, 68, 82] (pngIhdrContent width height colorType)

theorem pngIhdrEncode_length (crc : List Nat → Nat) (width height colorType : Nat) :
    (pngIhdrEncode crc width height colorType).length = 25 := by
  unfold pngIhdrEncode
  rw [pngChunkEncode_length, pngIhdrContent_length]
  decide

theorem pngIhdrEncode_length_field (crc : List Nat → Nat) (width height colorType : Nat) :
    u32BeAt (pngIhdrEncode crc width height colorType) 0 = 13 := by
  unfold pngIhdrEncode
  rw [u32BeAt_pngChunk_length, pngIhdrContent_length]

theorem pngIhdrEncode_kind (crc : List Nat → Nat) (width height colorType : Nat) :
    byteAt (pngIhdrEncode crc width height colorType) 4 = 73 ∧
    byteAt (pngIhdrEncode crc width height colorType) 5 = 72 ∧
    byteAt (pngIhdrEncode crc width height colorType) 6 = 68 ∧
    byteAt (pngIhdrEncode crc width height colorType) 7 = 82 := by
  unfold pngIhdrEncode
  refine ⟨?_, ?_, ?_, ?_⟩
  · have h := byteAt_pngChunk_kind crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 0 (by decide)
    simpa [byteAt, List.getD_cons_zero] using h
  · have h := byteAt_pngChunk_kind crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 1 (by decide)
    simpa [byteAt, List.getD_cons_zero, List.getD_cons_succ] using h
  · have h := byteAt_pngChunk_kind crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 2 (by decide)
    simpa [byteAt, List.getD_cons_zero, List.getD_cons_succ] using h
  · have h := byteAt_pngChunk_kind crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 3 (by decide)
    simpa [byteAt, List.getD_cons_zero, List.getD_cons_succ] using h

theorem u32BeAt_pngChunk_content (crc : List Nat → Nat) (kind content : List Nat) (off : Nat)
    (h : off + 3 < content.length) :
    u32BeAt (pngChunkEncode crc kind content) (4 + kind.length + off) =
      u32BeAt content off := by
  unfold u32BeAt
  rw [show 4 + kind.length + off + 1 = 4 + kind.length + (off + 1) by omega,
      show 4 + kind.length + off + 2 = 4 + kind.length + (off + 2) by omega,
      show 4 + kind.length + off + 3 = 4 + kind.length + (off + 3) by omega]
  rw [byteAt_pngChunk_content crc kind content off (by omega),
      byteAt_pngChunk_content crc kind content (off + 1) (by omega),
      byteAt_pngChunk_content crc kind content (off + 2) (by omega),
      byteAt_pngChunk_content crc kind content (off + 3) (by omega)]

theorem pngIhdrEncode_width (crc : List Nat → Nat) (width height colorType : Nat) :
    u32BeAt (pngIhdrEncode crc width height colorType) 8 = width % 4294967296 := by
  unfold pngIhdrEncode
  have h := u32BeAt_pngChunk_content crc [73, 72, 68, 82]
    (pngIhdrContent width height colorType) 0
    (by rw [pngIhdrContent_length]; decide)
  have he : 4 + ([73, 72, 68, 82] : List Nat).length + 0 = 8 := rfl
  rw [he] at h
  rw [h]
  exact u32BeAt_pngIhdrContent_width width height colorType

theorem pngIhdrEncode_height (crc : List Nat → Nat) (width height colorType : Nat) :
    u32BeAt (pngIhdrEncode crc width height colorType) 12 = height % 4294967296 := by
  unfold pngIhdrEncode
  have h := u32BeAt_pngChunk_content crc [73, 72, 68, 82]
    (pngIhdrContent width height colorType) 4
    (by rw [pngIhdrContent_length]; decide)
  have he : 4 + ([73, 72, 68, 82] : List Nat).length + 4 = 12 := rfl
  rw [he] at h
  rw [h]
  exact u32BeAt_pngIhdrContent_height width height colorType

theorem pngIhdrEncode_body_bytes (crc : List Nat → Nat) (width height colorType : Nat) :
    byteAt (pngIhdrEncode crc width height colorType) 16 = 8 ∧
    byteAt (pngIhdrEncode crc width height colorType) 17 = colorType % 256 ∧
    byteAt (pngIhdrEncode crc width height colorType) 18 = 0 ∧
    byteAt (pngIhdrEncode crc width height colorType) 19 = 0 ∧
    byteAt (pngIhdrEncode crc width height colorType) 20 = 0 := by
  unfold pngIhdrEncode
  have hb := pngIhdrContent_bytes width height colorType
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · have h := byteAt_pngChunk_content crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 8 (by rw [pngIhdrContent_length]; decide)
    have he : 4 + ([73, 72, 68, 82] : List Nat).length + 8 = 16 := rfl
    rw [he] at h; rw [h]; exact hb.1
  · have h := byteAt_pngChunk_content crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 9 (by rw [pngIhdrContent_length]; decide)
    have he : 4 + ([73, 72, 68, 82] : List Nat).length + 9 = 17 := rfl
    rw [he] at h; rw [h]; exact hb.2.1
  · have h := byteAt_pngChunk_content crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 10 (by rw [pngIhdrContent_length]; decide)
    have he : 4 + ([73, 72, 68, 82] : List Nat).length + 10 = 18 := rfl
    rw [he] at h; rw [h]; exact hb.2.2.1
  · have h := byteAt_pngChunk_content crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 11 (by rw [pngIhdrContent_length]; decide)
    have he : 4 + ([73, 72, 68, 82] : List Nat).length + 11 = 19 := rfl
    rw [he] at h; rw [h]; exact hb.2.2.2.1
  · have h := byteAt_pngChunk_content crc [73, 72, 68, 82]
      (pngIhdrContent width height colorType) 12 (by rw [pngIhdrContent_length]; decide)
    have he : 4 + ([73, 72, 68, 82] : List Nat).length + 12 = 20 := rfl
    rw [he] at h; rw [h]; exact hb.2.2.2.2

theorem pngIhdrEncode_crc (crc : List Nat → Nat) (width height colorType : Nat) :
    u32BeAt (pngIhdrEncode crc width height colorType) 21 =
      crc ([73, 72, 68, 82] ++ pngIhdrContent width height colorType) % 4294967296 := by
  unfold pngIhdrEncode
  have hlen : (([73, 72, 68, 82] : List Nat) ++ pngIhdrContent width height colorType).length = 17 := by
    rw [List.length_append, pngIhdrContent_length]; rfl
  rw [show (21 : Nat) = 4 + (([73, 72, 68, 82] : List Nat) ++
      pngIhdrContent width height colorType).length by omega]
  rw [u32BeAt_pngChunk_crc]

def pngSignature : List Nat := [137, 80, 78, 71, 13, 10, 26, 10]

def pngSignatureOk (data : List Nat) : Bool :=
  decide (8 ≤ data.length) && byteAt data 0 == 137 && byteAt data 1 == 80 &&
    byteAt data 2 == 78 && byteAt data 3 == 71 && byteAt data 4 == 13 &&
    byteAt data 5 == 10 && byteAt data 6 == 26 && byteAt data 7 == 10

theorem pngSignature_length : pngSignature.length = 8 := rfl

theorem pngSignature_byte_values :
    byteAt pngSignature 0 = 137 ∧ byteAt pngSignature 1 = 80 ∧
    byteAt pngSignature 2 = 78 ∧ byteAt pngSignature 3 = 71 ∧
    byteAt pngSignature 4 = 13 ∧ byteAt pngSignature 5 = 10 ∧
    byteAt pngSignature 6 = 26 ∧ byteAt pngSignature 7 = 10 := by
  unfold pngSignature byteAt
  decide

theorem pngSignatureOk_iff (data : List Nat) :
    pngSignatureOk data = true ↔
      8 ≤ data.length ∧ byteAt data 0 = 137 ∧ byteAt data 1 = 80 ∧
      byteAt data 2 = 78 ∧ byteAt data 3 = 71 ∧ byteAt data 4 = 13 ∧
      byteAt data 5 = 10 ∧ byteAt data 6 = 26 ∧ byteAt data 7 = 10 := by
  unfold pngSignatureOk
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, and_assoc]

theorem pngSignatureOk_canonical (tail : List Nat) :
    pngSignatureOk (pngSignature ++ tail) = true := by
  rw [pngSignatureOk_iff]
  have hlen : 8 ≤ (pngSignature ++ tail).length := by simp [pngSignature]
  have hbytes := pngSignature_byte_values
  have b0 : byteAt (pngSignature ++ tail) 0 = 137 := by
    rw [byteAt_append_left_img pngSignature tail 0 (by decide)]; exact hbytes.1
  have b1 : byteAt (pngSignature ++ tail) 1 = 80 := by
    rw [byteAt_append_left_img pngSignature tail 1 (by decide)]; exact hbytes.2.1
  have b2 : byteAt (pngSignature ++ tail) 2 = 78 := by
    rw [byteAt_append_left_img pngSignature tail 2 (by decide)]; exact hbytes.2.2.1
  have b3 : byteAt (pngSignature ++ tail) 3 = 71 := by
    rw [byteAt_append_left_img pngSignature tail 3 (by decide)]; exact hbytes.2.2.2.1
  have b4 : byteAt (pngSignature ++ tail) 4 = 13 := by
    rw [byteAt_append_left_img pngSignature tail 4 (by decide)]; exact hbytes.2.2.2.2.1
  have b5 : byteAt (pngSignature ++ tail) 5 = 10 := by
    rw [byteAt_append_left_img pngSignature tail 5 (by decide)]; exact hbytes.2.2.2.2.2.1
  have b6 : byteAt (pngSignature ++ tail) 6 = 26 := by
    rw [byteAt_append_left_img pngSignature tail 6 (by decide)]; exact hbytes.2.2.2.2.2.2.1
  have b7 : byteAt (pngSignature ++ tail) 7 = 10 := by
    rw [byteAt_append_left_img pngSignature tail 7 (by decide)]; exact hbytes.2.2.2.2.2.2.2
  exact ⟨hlen, b0, b1, b2, b3, b4, b5, b6, b7⟩

theorem pngSignatureOk_rejects_short (data : List Nat) (h : data.length < 8) :
    pngSignatureOk data = false := by
  cases hv : pngSignatureOk data with
  | false => rfl
  | true =>
      rw [pngSignatureOk_iff] at hv
      have hl := hv.1
      omega

def pngDecodeConfigModel (data : List Nat) : Option (Nat × Nat × Nat) :=
  if 33 ≤ data.length ∧ byteAt data 0 = 137 ∧ byteAt data 1 = 80 ∧
      byteAt data 2 = 78 ∧ byteAt data 3 = 71 then
    let length := u32BeAt data 8
    let kindOk := byteAt data 12 == 73 && byteAt data 13 == 72 &&
      byteAt data 14 == 68 && byteAt data 15 == 82
    if length = 13 ∧ kindOk = true then
      some (u32BeAt data 16, u32BeAt data 20, byteAt data 25)
    else none
  else none

theorem pngDecodeConfigModel_canonical (crc : List Nat → Nat)
    (width height colorType : Nat) :
    pngDecodeConfigModel (pngSignature ++ pngIhdrEncode crc width height colorType) =
      some (width % 4294967296, height % 4294967296, colorType % 256) := by
  unfold pngDecodeConfigModel
  have hlen : (pngSignature ++ pngIhdrEncode crc width height colorType).length = 33 := by
    rw [List.length_append, pngSignature_length, pngIhdrEncode_length]
  have hsig := pngSignatureOk_canonical (pngIhdrEncode crc width height colorType)
  rw [pngSignatureOk_iff] at hsig
  have hcond : 33 ≤ (pngSignature ++ pngIhdrEncode crc width height colorType).length ∧
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 0 = 137 ∧
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 1 = 80 ∧
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 2 = 78 ∧
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 3 = 71 := by
    refine ⟨by omega, ?_, ?_, ?_, ?_⟩
    · exact hsig.2.1
    · exact hsig.2.2.1
    · exact hsig.2.2.2.1
    · exact hsig.2.2.2.2.1
  rw [if_pos hcond]
  have hlen13 : u32BeAt (pngSignature ++ pngIhdrEncode crc width height colorType) 8 = 13 := by
    have h := u32BeAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 0
    rw [pngSignature_length, Nat.add_zero] at h
    rw [h]
    exact pngIhdrEncode_length_field crc width height colorType
  have hkind : (byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 12 == 73 &&
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 13 == 72 &&
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 14 == 68 &&
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 15 == 82) = true := by
    have hk := pngIhdrEncode_kind crc width height colorType
    have h12 : byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 12 = 73 := by
      simpa [pngSignature_length, hk.1] using
        byteAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 4
    have h13 : byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 13 = 72 := by
      simpa [pngSignature_length, hk.2.1] using
        byteAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 5
    have h14 : byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 14 = 68 := by
      simpa [pngSignature_length, hk.2.2.1] using
        byteAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 6
    have h15 : byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 15 = 82 := by
      simpa [pngSignature_length, hk.2.2.2] using
        byteAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 7
    simp [h12, h13, h14, h15]
  have hw : u32BeAt (pngSignature ++ pngIhdrEncode crc width height colorType) 16 =
      width % 4294967296 := by
    have h := u32BeAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 8
    rw [pngSignature_length] at h
    exact h.trans (pngIhdrEncode_width crc width height colorType)
  have hh : u32BeAt (pngSignature ++ pngIhdrEncode crc width height colorType) 20 =
      height % 4294967296 := by
    have h := u32BeAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 12
    rw [pngSignature_length] at h
    exact h.trans (pngIhdrEncode_height crc width height colorType)
  have hc : byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 25 =
      colorType % 256 := by
    have h := byteAt_append_right_img pngSignature (pngIhdrEncode crc width height colorType) 17
    rw [pngSignature_length] at h
    exact h.trans (pngIhdrEncode_body_bytes crc width height colorType).2.1
  have hif : u32BeAt (pngSignature ++ pngIhdrEncode crc width height colorType) 8 = 13 ∧
      (byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 12 == 73 &&
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 13 == 72 &&
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 14 == 68 &&
      byteAt (pngSignature ++ pngIhdrEncode crc width height colorType) 15 == 82) = true :=
    ⟨hlen13, hkind⟩
  rw [if_pos hif]
  rw [hw, hh, hc]

theorem pngDecodeConfigModel_rejects_short (data : List Nat) (h : data.length < 33) :
    pngDecodeConfigModel data = none := by
  unfold pngDecodeConfigModel
  have hc : ¬ (33 ≤ data.length ∧ byteAt data 0 = 137 ∧
      byteAt data 1 = 80 ∧ byteAt data 2 = 78 ∧ byteAt data 3 = 71) := by
    intro hx; omega
  rw [if_neg hc]

theorem pngDecodeConfigModel_rejects_signature (data : List Nat)
    (h : byteAt data 0 ≠ 137 ∨ byteAt data 1 ≠ 80 ∨
      byteAt data 2 ≠ 78 ∨ byteAt data 3 ≠ 71) :
    pngDecodeConfigModel data = none := by
  unfold pngDecodeConfigModel
  have hc : ¬ (33 ≤ data.length ∧ byteAt data 0 = 137 ∧
      byteAt data 1 = 80 ∧ byteAt data 2 = 78 ∧ byteAt data 3 = 71) := by
    intro hx
    rcases h with h0 | h1 | h2 | h3
    · exact h0 hx.2.1
    · exact h1 hx.2.2.1
    · exact h2 hx.2.2.2.1
    · exact h3 hx.2.2.2.2
  rw [if_neg hc]

/-- Sequential byte read used by filter-0 row reconstruction. -/
def pngRawFrom (raw : List Nat) : Nat → Nat → List Nat
  | _, 0 => []
  | x, n + 1 => byteAt raw x :: pngRawFrom raw (x + 1) n

theorem pngRawFrom_length (raw : List Nat) (x n : Nat) :
    (pngRawFrom raw x n).length = n := by
  induction n generalizing x with
  | zero => rfl
  | succ n ih => simp [pngRawFrom, ih]

theorem pngRawFrom_zero (raw : List Nat) (x : Nat) :
    pngRawFrom raw x 0 = [] := rfl

theorem pngRawFrom_succ (raw : List Nat) (x n : Nat) :
    pngRawFrom raw x (n + 1) = byteAt raw x :: pngRawFrom raw (x + 1) n := rfl

theorem pngRawFrom_getD (raw : List Nat) (x n i : Nat) (hi : i < n) :
    byteAt (pngRawFrom raw x n) i = byteAt raw (x + i) := by
  induction n generalizing x i with
  | zero => simp at hi
  | succ n ih =>
      cases i with
      | zero =>
          rw [pngRawFrom_succ]
          simp [byteAt, List.getD_cons_zero]
      | succ i' =>
          have hi' : i' < n := by omega
          rw [pngRawFrom_succ, byteAt_cons_succ_img]
          have h := ih (x + 1) i' hi'
          have e : x + 1 + i' = x + (i' + 1) := by omega
          rw [e] at h
          exact h

theorem pngRawFrom_shift_cons (b : Nat) (rest : List Nat) (x n : Nat) :
    pngRawFrom (b :: rest) (x + 1) n = pngRawFrom rest x n := by
  induction n generalizing x with
  | zero => rfl
  | succ n ih =>
      rw [pngRawFrom_succ, pngRawFrom_succ, byteAt_cons_succ_img]
      rw [show x + 1 + 1 = (x + 1) + 1 by omega]
      rw [ih (x + 1)]

theorem pngRawFrom_eq_self (row : List Nat) (hbytes : ∀ b ∈ row, b < 256) :
    pngRawFrom row 0 row.length = row := by
  induction row with
  | nil => rfl
  | cons b rest ih =>
      have hb : b < 256 := hbytes b (by simp)
      have hrest : ∀ x ∈ rest, x < 256 := by
        intro x hx; exact hbytes x (by simp [hx])
      show byteAt (b :: rest) 0 :: pngRawFrom (b :: rest) 1 rest.length = b :: rest
      have h1 : byteAt (b :: rest) 0 = b := by
        rw [byteAt_cons_zero_img, Nat.mod_eq_of_lt hb]
      rw [h1]
      have hshift : pngRawFrom (b :: rest) (0 + 1) rest.length = pngRawFrom rest 0 rest.length := by
        simpa using pngRawFrom_shift_cons b rest 0 rest.length
      rw [hshift, ih hrest]

/-- Reconstruction of one PNG filter byte (`image_png_unfilter`,
    `image.x:350-366`), reuse of the per-byte helper for all valid filters. -/
def pngUnfilterRecon (filter value left up upleft : Nat) : Nat :=
  if filter = 0 then value
  else if filter = 1 then (value + left) % 256
  else if filter = 2 then (value + up) % 256
  else if filter = 3 then (value + (left + up) / 2) % 256
  else if filter = 4 then
    (value + (pngPaeth (left : Int) (up : Int) (upleft : Int)).toNat) % 256
  else value

theorem pngUnfilterRecon_lt256 (filter value left up upleft : Nat) (hv : value < 256) :
    pngUnfilterRecon filter value left up upleft < 256 := by
  unfold pngUnfilterRecon
  by_cases h0 : filter = 0
  · simp [h0, hv]
  · by_cases h1 : filter = 1
    · simp [h1, Nat.mod_lt _ (show 0 < 256 by decide)]
    · by_cases h2 : filter = 2
      · simp [h2, Nat.mod_lt _ (show 0 < 256 by decide)]
      · by_cases h3 : filter = 3
        · simp [h3, Nat.mod_lt _ (show 0 < 256 by decide)]
        · by_cases h4 : filter = 4
          · simp [h4, Nat.mod_lt _ (show 0 < 256 by decide)]
          · simp [h0, h1, h2, h3, h4]
            exact hv

def pngUnfilterRowAux (filter bpp stride : Nat) (prev raw : List Nat) :
    Nat → Nat → List Nat → List Nat
  | 0, _, out => out
  | fuel + 1, x, out =>
      if x < stride then
        let value := byteAt raw x
        let left := if bpp ≤ x then byteAt out (x - bpp) else 0
        let up := byteAt prev x
        let upleft := if bpp ≤ x then byteAt prev (x - bpp) else 0
        let recon := pngUnfilterRecon filter value left up upleft
        pngUnfilterRowAux filter bpp stride prev raw fuel (x + 1) (out ++ [recon])
      else out

def pngUnfilterRow (filter bpp stride : Nat) (prev raw : List Nat) : List Nat :=
  pngUnfilterRowAux filter bpp stride prev raw stride 0 []

theorem pngUnfilterRowAux_filter0 (bpp stride x fuel : Nat) (prev raw : List Nat)
    (out : List Nat) (hx : x ≤ stride) (hfuel : stride - x ≤ fuel) :
    pngUnfilterRowAux 0 bpp stride prev raw fuel x out =
      out ++ pngRawFrom raw x (stride - x) := by
  induction fuel generalizing x out with
  | zero =>
      have hzero : stride - x = 0 := by omega
      have hxeq : x = stride := by omega
      subst hxeq
      simp [pngUnfilterRowAux, pngRawFrom_zero]
  | succ fuel ih =>
      unfold pngUnfilterRowAux
      by_cases hlt : x < stride
      · rw [if_pos hlt]
        dsimp only
        have hrecon : pngUnfilterRecon 0 (byteAt raw x)
            (if bpp ≤ x then byteAt out (x - bpp) else 0) (byteAt prev x)
            (if bpp ≤ x then byteAt prev (x - bpp) else 0) = byteAt raw x := by
          simp [pngUnfilterRecon]
        rw [hrecon]
        have hrec := ih (x + 1) (out ++ [byteAt raw x]) (by omega) (by omega)
        rw [hrec]
        have npos : stride - x = (stride - (x + 1)) + 1 := by omega
        rw [npos, pngRawFrom_succ]
        simp [List.append_assoc]
      · rw [if_neg hlt]
        have hxeq : x = stride := by omega
        subst hxeq
        simp [pngUnfilterRowAux, pngRawFrom_zero]

theorem pngUnfilterRow_filter0 (bpp stride : Nat) (prev raw : List Nat) :
    pngUnfilterRow 0 bpp stride prev raw = pngRawFrom raw 0 stride := by
  unfold pngUnfilterRow
  have h := pngUnfilterRowAux_filter0 bpp stride 0 stride prev raw [] (Nat.zero_le _) (by omega)
  simpa using h

theorem pngUnfilterRow_filter0_bytes (bpp : Nat) (prev row : List Nat)
    (hbytes : ∀ b ∈ row, b < 256) :
    pngUnfilterRow 0 bpp row.length prev row = row := by
  rw [pngUnfilterRow_filter0]
  exact pngRawFrom_eq_self row hbytes

theorem pngUnfilterRowAux_length (filter bpp stride x fuel : Nat) (prev raw : List Nat)
    (out : List Nat) (hx : x ≤ stride) (hfuel : stride - x ≤ fuel) :
    (pngUnfilterRowAux filter bpp stride prev raw fuel x out).length =
      out.length + (stride - x) := by
  induction fuel generalizing x out with
  | zero =>
      have hxeq : x = stride := by omega
      subst hxeq
      simp [pngUnfilterRowAux]
  | succ fuel ih =>
      unfold pngUnfilterRowAux
      by_cases hlt : x < stride
      · rw [if_pos hlt]
        dsimp only
        have hrec := ih (x + 1) (out ++ [pngUnfilterRecon filter (byteAt raw x)
          (if bpp ≤ x then byteAt out (x - bpp) else 0)
          (byteAt prev x)
          (if bpp ≤ x then byteAt prev (x - bpp) else 0)]) (by omega) (by omega)
        rw [hrec, List.length_append]
        simp
        omega
      · rw [if_neg hlt]
        have hxeq : x = stride := by omega
        subst hxeq
        simp

theorem pngUnfilterRow_length (filter bpp stride : Nat) (prev raw : List Nat) :
    (pngUnfilterRow filter bpp stride prev raw).length = stride := by
  unfold pngUnfilterRow
  have h := pngUnfilterRowAux_length filter bpp stride 0 stride prev raw []
    (Nat.zero_le _) (by omega)
  simpa using h

theorem pngUnfilterRowAux_lt256 (filter bpp stride x fuel : Nat) (prev raw : List Nat)
    (out : List Nat) (hout : ∀ b ∈ out, b < 256) :
    ∀ b ∈ pngUnfilterRowAux filter bpp stride prev raw fuel x out, b < 256 := by
  induction fuel generalizing x out with
  | zero =>
      intro b hb
      exact hout b hb
  | succ fuel ih =>
      intro b hb
      unfold pngUnfilterRowAux at hb
      by_cases hlt : x < stride
      · rw [if_pos hlt] at hb
        dsimp only at hb
        have hout' : ∀ c ∈ out ++ [pngUnfilterRecon filter (byteAt raw x)
            (if bpp ≤ x then byteAt out (x - bpp) else 0) (byteAt prev x)
            (if bpp ≤ x then byteAt prev (x - bpp) else 0)], c < 256 := by
          intro c hc
          rcases List.mem_append.mp hc with hc | hc
          · exact hout c hc
          · simp only [List.mem_singleton] at hc
            rw [hc]
            exact pngUnfilterRecon_lt256 _ _ _ _ _ (byteAt_lt256 raw x)
        exact ih (x + 1) _ hout' b hb
      · rw [if_neg hlt] at hb
        exact hout b hb

theorem pngUnfilterRow_lt256 (filter bpp stride : Nat) (prev raw : List Nat)
    (b : Nat) (hb : b ∈ pngUnfilterRow filter bpp stride prev raw) : b < 256 := by
  unfold pngUnfilterRow at hb
  exact pngUnfilterRowAux_lt256 filter bpp stride 0 stride prev raw [] (by simp) b hb

/-! ## GIF header, descriptor, sub-block and frame loop helpers -/

/-- GIF logical-screen descriptor with a global colour table flag and packed
    fields as produced by `gif_encode_rgba` (`gif.x:250-255`). -/
def gifHeaderGlobal (w h sizeBits bg asp : Nat) : List Nat :=
  [71, 73, 70, 56, 57, 97,
   w % 256, (w / 256) % 256,
   h % 256, (h / 256) % 256,
   128 + (sizeBits - 1) * 16 + (sizeBits - 1), bg % 256, asp % 256]

theorem gifHeaderGlobal_length (w h s bg asp : Nat) :
    (gifHeaderGlobal w h s bg asp).length = 13 := by
  simp [gifHeaderGlobal]

theorem gifHeaderGlobal_ok (w h s bg asp : Nat) :
    gifHeaderOk (gifHeaderGlobal w h s bg asp) = true := by
  unfold gifHeaderOk gifByteAt gifHeaderGlobal
  simp

theorem gifHeaderGlobal_width (w h s bg asp : Nat) :
    gifU16LEAt (gifHeaderGlobal w h s bg asp) 6 = w % 65536 := by
  unfold gifU16LEAt gifHeaderGlobal gifByteAt
  simp only [List.getD_cons_zero, List.getD_cons_succ]
  rw [Nat.mod_mod, Nat.mod_mod]
  exact gifU16Pair w

theorem gifHeaderGlobal_height (w h s bg asp : Nat) :
    gifU16LEAt (gifHeaderGlobal w h s bg asp) 8 = h % 65536 := by
  unfold gifU16LEAt gifHeaderGlobal gifByteAt
  simp only [List.getD_cons_zero, List.getD_cons_succ]
  rw [Nat.mod_mod, Nat.mod_mod]
  exact gifU16Pair h

theorem gifHeaderGlobal_packed (w h s bg asp : Nat) :
    gifByteAt (gifHeaderGlobal w h s bg asp) 10 = gifPackedByte s % 256 := by
  unfold gifByteAt gifHeaderGlobal gifPackedByte
  simp [List.getD_cons_zero, List.getD_cons_succ]

theorem gifHeaderGlobal_sizeBits (w h s bg asp : Nat) (h2 : 2 ≤ s) (h8 : s ≤ 8) :
    gifPackedSizeBits (gifByteAt (gifHeaderGlobal w h s bg asp) 10) = s := by
  rw [gifHeaderGlobal_packed]
  have hle : gifPackedByte s ≤ 255 := gifPackedByte_le_255 s h2 h8
  have hmod : gifPackedByte s % 256 = gifPackedByte s := Nat.mod_eq_of_lt (by omega)
  rw [hmod]
  exact gifPackedSizeBits_roundtrip s h2 h8

theorem gifHeaderGlobal_table_entries (w h s bg asp : Nat) :
    (1 <<< gifPackedSizeBits (gifByteAt (gifHeaderGlobal w h s bg asp) 10)) =
      1 <<< gifPackedSizeBits (gifPackedByte s % 256) := by
  rw [gifHeaderGlobal_packed]

/-- Image descriptor packed fields (`gif.x:144-162`): local colour table
    flag, size bits, interlaced flag, and the table byte count. -/
def gifLocalColorEntries (packed : Nat) : Nat :=
  if packed &&& 128 ≠ 0 then 1 <<< ((packed &&& 7) + 1) else 0

theorem gifLocalColorEntries_le_256 (packed : Nat) : gifLocalColorEntries packed ≤ 256 := by
  unfold gifLocalColorEntries
  by_cases h : packed &&& 128 ≠ 0
  · rw [if_pos h]
    have hlt := Nat.and_lt_two_pow packed (y := 7) (n := 3) (by decide : 7 < 2 ^ 3)
    have hp3 : (2 : Nat) ^ 3 = 8 := by decide
    have hle : (packed &&& 7) + 1 ≤ 8 := by omega
    rw [Nat.shiftLeft_eq, Nat.one_mul]
    have h2 : (2 : Nat) ^ ((packed &&& 7) + 1) ≤ 2 ^ 8 := by
      exact Nat.pow_le_pow_right (by decide) hle
    have h8 : (2 : Nat) ^ 8 = 256 := by decide
    omega
  · rw [if_neg h]; omega

theorem gifLocalColorEntries_bytes_le_768 (packed : Nat) :
    3 * gifLocalColorEntries packed ≤ 768 := by
  have := gifLocalColorEntries_le_256 packed
  omega

theorem gifLocalColorEntries_none (packed : Nat) (h : packed &&& 128 = 0) :
    gifLocalColorEntries packed = 0 := by
  unfold gifLocalColorEntries
  rw [if_neg (by omega : ¬ packed &&& 128 ≠ 0)]

theorem gifLocalColorEntries_flag_set (packed : Nat) (h : packed &&& 128 ≠ 0) :
    gifLocalColorEntries packed = 1 <<< ((packed &&& 7) + 1) := by
  unfold gifLocalColorEntries; rw [if_pos h]

/-- Graphic control extension fields (`gif.x:117-129`). -/
def gifGceDisposal (packed : Nat) : Nat := (packed >>> 2) &&& 7

def gifGceTransparent (packed : Nat) (transparentByte : Nat) : Option Nat :=
  if packed &&& 1 ≠ 0 then some (transparentByte % 256) else none

theorem gifGceDisposal_lt8 (packed : Nat) : gifGceDisposal packed < 8 := by
  unfold gifGceDisposal
  have h := Nat.and_lt_two_pow (packed >>> 2) (y := 7) (n := 3) (by decide : 7 < 2 ^ 3)
  have hp : (2 : Nat) ^ 3 = 8 := by decide
  rwa [hp] at h

theorem gifGceDisposal_shift (packed : Nat) :
    gifGceDisposal packed = (packed / 4) % 8 := by
  unfold gifGceDisposal
  rw [Nat.shiftRight_eq_div_pow]
  have hp4 : (2 : Nat) ^ 2 = 4 := by decide
  rw [hp4]
  have h := Nat.and_two_pow_sub_one_eq_mod (packed / 4) 3
  have hp7 : (2 : Nat) ^ 3 - 1 = 7 := by decide
  have hp8 : (2 : Nat) ^ 3 = 8 := by decide
  rw [hp7, hp8] at h
  exact h

theorem gifGceTransparent_some (packed byte : Nat) (h : packed &&& 1 ≠ 0) :
    gifGceTransparent packed byte = some (byte % 256) := by
  unfold gifGceTransparent; rw [if_pos h]

theorem gifGceTransparent_none (packed byte : Nat) (h : packed &&& 1 = 0) :
    gifGceTransparent packed byte = none := by
  unfold gifGceTransparent; rw [if_neg (by omega : ¬ packed &&& 1 ≠ 0)]

/-- Sub-block chunking of `gif_write_subblocks` (`gif.x:63-78`):
    each chunk is at most 255 bytes, nonempty, and the final terminator is
    byte 0. -/
def gifChunksAux : Nat → List Nat → List (List Nat)
  | 0, _ => []
  | fuel + 1, [] => []
  | fuel + 1, data =>
      data.take 255 :: gifChunksAux fuel (data.drop 255)

def gifChunks (data : List Nat) : List (List Nat) :=
  gifChunksAux (data.length / 255 + 1) data

theorem gifChunksAux_flatten (data : List Nat) :
    ∀ fuel, data.length ≤ fuel * 255 → (gifChunksAux fuel data).flatten = data := by
  intro fuel
  induction fuel generalizing data with
  | zero =>
      intro h
      have hz : data = [] := by
        cases data with
        | nil => rfl
        | cons b bs => simp at h
      subst hz; rfl
  | succ fuel ih =>
      intro h
      cases data with
      | nil => rfl
      | cons b bs =>
          unfold gifChunksAux
          have htake : (b :: bs).take 255 ≠ [] := by simp
          have hdrop : ((b :: bs).drop 255).length ≤ fuel * 255 := by
            rw [List.length_drop]
            have hlen : (b :: bs).length ≤ (fuel + 1) * 255 := by simpa using h
            omega
          simp only [List.flatten_cons]
          rw [ih ((b :: bs).drop 255) hdrop]
          exact List.take_append_drop 255 (b :: bs)

theorem gifChunksAux_flattenGifChunks (data : List Nat) :
    (gifChunks data).flatten = data := by
  unfold gifChunks
  apply gifChunksAux_flatten
  have hlen : data.length ≤ (data.length / 255 + 1) * 255 := by
    have hdiv := Nat.div_add_mod data.length 255
    have hmod := Nat.mod_lt data.length (show 0 < 255 by decide)
    omega
  exact hlen

theorem gifChunksAux_mem_nonempty (data : List Nat) :
    ∀ fuel, data.length ≤ fuel * 255 → ∀ c ∈ gifChunksAux fuel data, c ≠ [] := by
  intro fuel
  induction fuel generalizing data with
  | zero =>
      intro h c hc
      have hz : data = [] := by
        cases data with
        | nil => rfl
        | cons b bs => simp at h
      subst hz; simp [gifChunksAux] at hc
  | succ fuel ih =>
      intro h c hc
      cases data with
      | nil => simp [gifChunksAux] at hc
      | cons b bs =>
          unfold gifChunksAux at hc
          rcases List.mem_cons.mp hc with rfl | htail
          · intro hnil
            have hpos : 0 < ((b :: bs).take 255).length := by
              rw [List.length_take]
              exact Nat.lt_min.mpr ⟨by decide, by simp⟩
            rw [hnil] at hpos
            simp at hpos
          · apply ih ((b :: bs).drop 255)
            · rw [List.length_drop]
              have hlen : (b :: bs).length ≤ (fuel + 1) * 255 := by simpa using h
              omega
            · exact htail

theorem gifChunksAux_mem_length_le (data : List Nat) (fuel : Nat) :
    ∀ c ∈ gifChunksAux fuel data, c.length ≤ 255 := by
  induction fuel generalizing data with
  | zero => intro c hc; simp [gifChunksAux] at hc
  | succ fuel ih =>
      intro c hc
      cases data with
      | nil => simp [gifChunksAux] at hc
      | cons b bs =>
          unfold gifChunksAux at hc
          rcases List.mem_cons.mp hc with rfl | htail
          · rw [List.length_take]; exact Nat.min_le_left _ _
          · exact ih ((b :: bs).drop 255) c htail

theorem gifChunks_mem_nonempty (data : List Nat) (c : List Nat)
    (hc : c ∈ gifChunks data) : c ≠ [] := by
  unfold gifChunks at hc
  apply gifChunksAux_mem_nonempty data (data.length / 255 + 1)
  · have hdiv := Nat.div_add_mod data.length 255
    have hmod := Nat.mod_lt data.length (show 0 < 255 by decide)
    omega
  · exact hc

theorem gifChunks_mem_length_le (data : List Nat) (c : List Nat)
    (hc : c ∈ gifChunks data) : c.length ≤ 255 := by
  unfold gifChunks at hc
  exact gifChunksAux_mem_length_le data (data.length / 255 + 1) c hc

/-- Serialised block stream emitted by `gif_write_subblocks`. -/
def gifWriteChunks : List (List Nat) → List Nat
  | [] => [0]
  | c :: cs => c.length :: (c ++ gifWriteChunks cs)

theorem gifWriteChunks_length (chunks : List (List Nat)) :
    (gifWriteChunks chunks).length = chunks.flatten.length + chunks.length + 1 := by
  induction chunks with
  | nil => rfl
  | cons c cs ih =>
      simp [gifWriteChunks, List.length_append, ih]
      omega

def gifWriteSubblocksModel (data : List Nat) : List Nat :=
  gifWriteChunks (gifChunks data)

theorem gifWriteSubblocksModel_length (data : List Nat) :
    (gifWriteSubblocksModel data).length =
      data.length + (gifChunks data).length + 1 := by
  unfold gifWriteSubblocksModel
  rw [gifWriteChunks_length]
  rw [gifChunksAux_flattenGifChunks data]

/-- Functional block decoder matching the copying/terminator behaviour of
    `gif_read_subblocks` (`gif.x:41-61`) over a complete written block stream. -/
def gifDecodeChunksAux : Nat → List Nat → Option (List Nat × List Nat)
  | 0, _ => none
  | fuel + 1, [] => some ([], [])
  | fuel + 1, size :: rest =>
      if size = 0 then some ([], rest)
      else if size ≤ 255 ∧ size ≤ rest.length then
        let chunk := rest.take size
        match gifDecodeChunksAux fuel (rest.drop size) with
        | some (out, rem) => some (chunk ++ out, rem)
        | none => none
      else none

def gifDecodeChunks (stream : List Nat) : Option (List Nat × List Nat) :=
  gifDecodeChunksAux stream.length stream

theorem gifDecodeChunks_writeChunks (chunks : List (List Nat))
    (hnonempty : ∀ c ∈ chunks, c ≠ [])
    (hlen : ∀ c ∈ chunks, c.length ≤ 255) :
    gifDecodeChunks (gifWriteChunks chunks) = some (chunks.flatten, []) := by
  have hmain : ∀ (chunks : List (List Nat)) (fuel : Nat),
      (∀ c ∈ chunks, c ≠ []) →
      (∀ c ∈ chunks, c.length ≤ 255) →
      (gifWriteChunks chunks).length ≤ fuel →
      gifDecodeChunksAux fuel (gifWriteChunks chunks) =
        some (chunks.flatten, []) := by
    intro chunks
    induction chunks with
    | nil =>
        intro fuel _ _ hfuel
        cases fuel with
        | zero => simp [gifWriteChunks] at hfuel
        | succ f =>
            simp [gifWriteChunks, gifDecodeChunksAux]
    | cons c cs ih =>
        intro fuel hnonempty hlen hfuel
        have hcne : c ≠ [] := hnonempty c (by simp)
        have hclen : c.length ≤ 255 := hlen c (by simp)
        have hcsne : ∀ d ∈ cs, d ≠ [] := by
          intro d hd; exact hnonempty d (by simp [hd])
        have hcslen : ∀ d ∈ cs, d.length ≤ 255 := by
          intro d hd; exact hlen d (by simp [hd])
        have hpos : 0 < c.length := by
          cases c with
          | nil => contradiction
          | cons _ _ => simp
        cases fuel with
        | zero => simp [gifWriteChunks] at hfuel
        | succ f =>
            have hcne0 : c.length ≠ 0 := by omega
            have hle : c.length ≤ 255 ∧ c.length ≤ (c ++ gifWriteChunks cs).length := by
              constructor
              · exact hclen
              · simp [List.length_append]
            simp only [gifWriteChunks]
            unfold gifDecodeChunksAux
            rw [if_neg hcne0, if_pos hle]
            have htake : (c ++ gifWriteChunks cs).take c.length = c := by
              rw [List.take_left]
            have hdrop : (c ++ gifWriteChunks cs).drop c.length = gifWriteChunks cs := by
              rw [List.drop_left]
            dsimp only
            rw [htake, hdrop]
            have hcsfuel : (gifWriteChunks cs).length ≤ f := by
              have ht := hfuel
              simp only [gifWriteChunks, List.length_cons, List.length_append] at ht
              omega
            rw [ih f hcsne hcslen hcsfuel]
            rfl
  unfold gifDecodeChunks
  apply hmain chunks (gifWriteChunks chunks).length hnonempty hlen (Nat.le_refl _)

theorem gifWriteRead_roundtrip (data : List Nat) :
    gifDecodeChunks (gifWriteSubblocksModel data) = some (data, []) := by
  unfold gifWriteSubblocksModel
  rw [gifDecodeChunks_writeChunks (gifChunks data)
    (gifChunks_mem_nonempty data) (gifChunks_mem_length_le data)]
  rw [gifChunksAux_flattenGifChunks data]

/-- `gif_write_subblocks` chunk sizes mirror the source's read/write bounds:
    every emitted size byte is in `[1,255]` and the stream ends in 0. -/
theorem gifWriteSubblocksModel_head_bounds (data : List Nat) (h : data ≠ []) :
    ∃ size rest, gifWriteSubblocksModel data = size :: rest ∧
      1 ≤ size ∧ size ≤ 255 := by
  cases hchunks : gifChunks data with
  | nil =>
      have hflat := gifChunksAux_flattenGifChunks data
      rw [hchunks] at hflat
      simp at hflat
      exact absurd hflat h
  | cons c cs =>
      have hcne : c ≠ [] := gifChunks_mem_nonempty data c (by rw [hchunks]; simp)
      have hclen : c.length ≤ 255 := gifChunks_mem_length_le data c (by rw [hchunks]; simp)
      have hpos : 0 < c.length := by
        cases c with
        | nil => contradiction
        | cons _ _ => simp
      refine ⟨c.length, c ++ gifWriteChunks cs, ?_, by omega, hclen⟩
      unfold gifWriteSubblocksModel
      rw [hchunks]
      rfl

/-- Frame pixel placement bounds from `gif_decode` (`gif.x:199-213`). -/
def gifPixelInBounds (left top width height screenW screenH row x : Nat) : Bool :=
  decide (row < height) && decide (x < width) &&
    decide (top + row < screenH) && decide (left + x < screenW)

theorem gifPixelInBounds_target (left top width height screenW screenH row x : Nat)
    (h : gifPixelInBounds left top width height screenW screenH row x = true) :
    top + row < screenH ∧ left + x < screenW := by
  unfold gifPixelInBounds at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, and_assoc] at h
  exact ⟨h.2.2.1, h.2.2.2⟩

theorem gifPixelInBounds_index (left top width height screenW screenH row x : Nat)
    (h : gifPixelInBounds left top width height screenW screenH row x = true) :
    row * width + x < width * height := by
  unfold gifPixelInBounds at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, and_assoc] at h
  have hrow : row < height := h.1
  have hx : x < width := h.2.1
  exact fsIndex_lt width height x row hx hrow

/-! ## JPEG segment, scan header, Huffman lookup and quantizer helpers -/

def jpegSegmentOk (data : List Nat) (pos : Nat) : Bool :=
  let length := jpegU16BEAt data (pos + 2)
  decide (2 ≤ length) && decide (pos + 2 + length ≤ data.length)

theorem jpegSegmentOk_iff (data : List Nat) (pos : Nat) :
    jpegSegmentOk data pos = true ↔
      2 ≤ jpegU16BEAt data (pos + 2) ∧
      pos + 2 + jpegU16BEAt data (pos + 2) ≤ data.length := by
  unfold jpegSegmentOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem jpegSegmentOk_rejects_short (data : List Nat) (pos : Nat)
    (h : jpegU16BEAt data (pos + 2) < 2) : jpegSegmentOk data pos = false := by
  unfold jpegSegmentOk
  have : ¬ 2 ≤ jpegU16BEAt data (pos + 2) := by omega
  simp [this]

theorem jpegSegmentOk_rejects_overrun (data : List Nat) (pos : Nat)
    (h : data.length < pos + 2 + jpegU16BEAt data (pos + 2)) :
    jpegSegmentOk data pos = false := by
  unfold jpegSegmentOk
  have : ¬ pos + 2 + jpegU16BEAt data (pos + 2) ≤ data.length := by omega
  simp [this]

theorem jpegSegmentOk_progress (data : List Nat) (pos : Nat)
    (h : jpegSegmentOk data pos = true) :
    pos < pos + 2 + jpegU16BEAt data (pos + 2) ∧
      pos + 2 + jpegU16BEAt data (pos + 2) ≤ data.length := by
  rw [jpegSegmentOk_iff] at h
  omega

theorem jpegSOFSegmentOk_implies_segmentOk (data : List Nat) (pos : Nat)
    (h : jpegSOFSegmentOk data pos = true) : jpegSegmentOk data pos = true := by
  rw [jpegSOFSegmentOk_spec] at h
  rw [jpegSegmentOk_iff]
  exact ⟨by omega, h.2⟩

/-- Scan-header extraction from `jpeg_decode`'s SOS branch
    (`jpeg.x:437-449`) at the length-field offset `lenPos`: component count
    byte at `lenPos+2`, table selector bytes at `lenPos+4+2*i`. -/
def jpegScanTableBytes (data : List Nat) (lenPos count : Nat) : List Nat :=
  (List.range count).map (fun i => jpegByteAt data (lenPos + 4 + i * 2))

def jpegScanDcTables (data : List Nat) (lenPos count : Nat) : List Nat :=
  (jpegScanTableBytes data lenPos count).map (fun b => b / 16)

def jpegScanAcTables (data : List Nat) (lenPos count : Nat) : List Nat :=
  (jpegScanTableBytes data lenPos count).map (fun b => b % 16)

def jpegScanComponentCount (data : List Nat) (lenPos : Nat) : Nat :=
  jpegByteAt data (lenPos + 2)

theorem jpegScanDcTables_length (data : List Nat) (lenPos count : Nat) :
    (jpegScanDcTables data lenPos count).length = count := by
  simp [jpegScanDcTables, jpegScanTableBytes]

theorem jpegScanAcTables_length (data : List Nat) (lenPos count : Nat) :
    (jpegScanAcTables data lenPos count).length = count := by
  simp [jpegScanAcTables, jpegScanTableBytes]

theorem jpegScanTableBytes_mem (data : List Nat) (lenPos count x : Nat)
    (hx : x ∈ jpegScanTableBytes data lenPos count) :
    ∃ i, i < count ∧ x = jpegByteAt data (lenPos + 4 + i * 2) := by
  unfold jpegScanTableBytes at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨i, hi, rfl⟩
  rw [List.mem_range] at hi
  exact ⟨i, hi, rfl⟩

theorem jpegScanDcTables_lt16 (data : List Nat) (lenPos count x : Nat)
    (hx : x ∈ jpegScanDcTables data lenPos count) : x < 16 := by
  unfold jpegScanDcTables at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨b, hb, rfl⟩
  rcases jpegScanTableBytes_mem data lenPos count b hb with ⟨i, hi, rfl⟩
  have hbyte := jpegByteAt_lt_256 data (lenPos + 4 + i * 2)
  omega

theorem jpegScanAcTables_lt16 (data : List Nat) (lenPos count x : Nat)
    (hx : x ∈ jpegScanAcTables data lenPos count) : x < 16 := by
  unfold jpegScanAcTables at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨b, hb, rfl⟩
  rcases jpegScanTableBytes_mem data lenPos count b hb with ⟨i, hi, rfl⟩
  exact Nat.mod_lt _ (show 0 < 16 by decide)

theorem jpegScanTables_spec (data : List Nat) (lenPos count i : Nat) (hi : i < count) :
    let b := jpegByteAt data (lenPos + 4 + i * 2)
    (jpegScanDcTables data lenPos count).getD i 0 = b / 16 ∧
    (jpegScanAcTables data lenPos count).getD i 0 = b % 16 := by
  unfold jpegScanDcTables jpegScanAcTables jpegScanTableBytes
  simp only [List.getD_eq_getElem?_getD, List.getElem?_map, List.getElem?_range, hi, ↓reduceIte]
  simp

/-- Acceptance predicate for a scan header: length field covers the component
    selector byte and two bytes per component, within the input. -/
def jpegScanHeaderBoundsOk (data : List Nat) (lenPos comps : Nat) : Bool :=
  decide (comps ≠ 0) && decide (3 + 2 * comps ≤ jpegU16BEAt data lenPos) &&
    decide (lenPos + jpegU16BEAt data lenPos ≤ data.length)

theorem jpegScanHeaderBoundsOk_spec (data : List Nat) (lenPos comps : Nat)
    (h : jpegScanHeaderBoundsOk data lenPos comps = true) :
    comps ≠ 0 ∧ 3 + 2 * comps ≤ jpegU16BEAt data lenPos ∧
      lenPos + jpegU16BEAt data lenPos ≤ data.length := by
  unfold jpegScanHeaderBoundsOk at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, and_assoc] at h
  exact ⟨h.1, h.2.1, h.2.2⟩

theorem jpegScanTableReads_bounded (data : List Nat) (lenPos comps i : Nat)
    (hcomp : 3 + 2 * comps ≤ jpegU16BEAt data lenPos)
    (hfit : lenPos + jpegU16BEAt data lenPos ≤ data.length)
    (hi : i < comps) :
    lenPos + 4 + i * 2 < data.length := by
  have h1 : 4 + i * 2 < 3 + 2 * comps := by omega
  omega

def jpegScanHeaderEofOk (data : List Nat) (lenPos : Nat) (comps : Nat) : Bool :=
  jpegScanHeaderBoundsOk data lenPos comps && decide (comps = 3)

theorem jpegScanHeaderEofOk_three (data : List Nat) (lenPos : Nat)
    (h : jpegScanHeaderEofOk data lenPos 3 = true) :
    lenPos + 3 + 2 * 3 ≤ lenPos + jpegU16BEAt data lenPos ∧
      lenPos + jpegU16BEAt data lenPos ≤ data.length := by
  unfold jpegScanHeaderEofOk at h
  simp only [Bool.and_eq_true] at h
  have hs := jpegScanHeaderBoundsOk_spec data lenPos 3 h.1
  omega

/-! ### JPEG Huffman lookup (`jpeg_huffman_decode`, `jpeg.x:218-235`) -/

def jpegHuffmanLookupAux : List Nat → List Nat → List Nat → Nat → Nat → Option Nat
  | [], _, _, _, _ => none
  | _, [], _, _, _ => none
  | _, _, [], _, _ => none
  | c :: cs, l :: ls, s :: ss, code, len =>
      if c = code ∧ l = len then some s
      else jpegHuffmanLookupAux cs ls ss code len

def jpegHuffmanLookup (table : JpegHuffman) (code len : Nat) : Option Nat :=
  jpegHuffmanLookupAux table.codes table.lengths table.symbols code len

theorem jpegHuffmanLookup_zero_of_not_mem (table : JpegHuffman) (code len : Nat)
    (h : ∀ i, i < table.symbols.length →
      ¬ (table.codes.getD i 0 = code ∧ table.lengths.getD i 0 = len)) :
    jpegHuffmanLookup table code len = none := by
  unfold jpegHuffmanLookup
  suffices ∀ (codes lengths symbols : List Nat),
      (∀ i, i < symbols.length →
        ¬ (codes.getD i 0 = code ∧ lengths.getD i 0 = len)) →
      jpegHuffmanLookupAux codes lengths symbols code len = none from
    this _ _ _ h
  intro codes lengths symbols h
  induction symbols generalizing codes lengths with
  | nil =>
      cases codes with
      | nil => rfl
      | cons c cs =>
          cases lengths with
          | nil => rfl
          | cons l ls => rfl
  | cons s ss ih =>
      cases codes with
      | nil => rfl
      | cons c cs =>
          cases lengths with
          | nil => rfl
          | cons l ls =>
              unfold jpegHuffmanLookupAux
              have h0 := h 0 (by simp)
              simp only [List.getD_cons_zero] at h0
              have hne : ¬ (c = code ∧ l = len) := h0
              rw [if_neg hne]
              apply ih
              intro i hi
              have h1 := h (i + 1) (by simp; omega)
              simpa [List.getD_cons_succ] using h1

theorem jpegHuffmanLookup_some_of_mem (table : JpegHuffman) (code len i : Nat)
    (halign : table.codes.length = table.symbols.length ∧
      table.lengths.length = table.symbols.length)
    (hi : i < table.symbols.length)
    (hc : table.codes.getD i 0 = code) (hl : table.lengths.getD i 0 = len) :
    ∃ s, jpegHuffmanLookup table code len = some s := by
  unfold jpegHuffmanLookup
  suffices ∀ (codes lengths symbols : List Nat) (i : Nat),
      codes.length = symbols.length →
      lengths.length = symbols.length →
      i < symbols.length →
      codes.getD i 0 = code → lengths.getD i 0 = len →
      ∃ s, jpegHuffmanLookupAux codes lengths symbols code len = some s from
    this table.codes table.lengths table.symbols i halign.1 halign.2 hi hc hl
  intro codes lengths symbols
  induction symbols generalizing codes lengths with
  | nil => intro i _ _ hi; simp at hi
  | cons s ss ih =>
      intro i hcl1 hcl2 hi hc hl
      cases codes with
      | nil => simp at hcl1
      | cons c cs =>
          cases lengths with
          | nil => simp at hcl2
          | cons l ls =>
              have hcl1' : cs.length = ss.length := by simp at hcl1; exact hcl1
              have hcl2' : ls.length = ss.length := by simp at hcl2; exact hcl2
              cases i with
              | zero =>
                  simp only [List.getD_cons_zero] at hc hl
                  unfold jpegHuffmanLookupAux
                  rw [if_pos ⟨hc, hl⟩]
                  exact ⟨s, rfl⟩
              | succ i' =>
                  have hi' : i' < ss.length := by simp at hi; omega
                  have hc' : cs.getD i' 0 = code := by
                    simpa [List.getD_cons_succ] using hc
                  have hl' : ls.getD i' 0 = len := by
                    simpa [List.getD_cons_succ] using hl
                  rcases ih cs ls i' hcl1' hcl2' hi' hc' hl' with ⟨sym, hs⟩
                  unfold jpegHuffmanLookupAux
                  by_cases hm : c = code ∧ l = len
                  · refine ⟨s, ?_⟩
                    rw [if_pos hm]
                  · refine ⟨sym, ?_⟩
                    rw [if_neg hm]; exact hs

theorem jpegHuffmanLookup_sound (table : JpegHuffman) (code len : Nat)
    (halign : table.codes.length = table.symbols.length ∧
      table.lengths.length = table.symbols.length)
    {s : Nat} (h : jpegHuffmanLookup table code len = some s) :
    ∃ i, i < table.symbols.length ∧ table.codes.getD i 0 = code ∧
      table.lengths.getD i 0 = len ∧ table.symbols.getD i 0 = s := by
  unfold jpegHuffmanLookup at h
  suffices ∀ (codes lengths symbols : List Nat),
      codes.length = symbols.length →
      lengths.length = symbols.length →
      jpegHuffmanLookupAux codes lengths symbols code len = some s →
      ∃ i, i < symbols.length ∧ codes.getD i 0 = code ∧
        lengths.getD i 0 = len ∧ symbols.getD i 0 = s from
    this table.codes table.lengths table.symbols halign.1 halign.2 h
  intro codes lengths symbols
  induction symbols generalizing codes lengths with
  | nil =>
      intro _ _ h
      cases codes with
      | nil => simp [jpegHuffmanLookupAux] at h
      | cons c cs =>
          cases lengths with
          | nil => simp [jpegHuffmanLookupAux] at h
          | cons l ls => simp [jpegHuffmanLookupAux] at h
  | cons sym ss ih =>
      intro hcl1 hcl2 h
      cases codes with
      | nil => simp at hcl1
      | cons c cs =>
          cases lengths with
          | nil => simp at hcl2
          | cons l ls =>
              have hcl1' : cs.length = ss.length := by simp at hcl1; exact hcl1
              have hcl2' : ls.length = ss.length := by simp at hcl2; exact hcl2
              unfold jpegHuffmanLookupAux at h
              by_cases hm : c = code ∧ l = len
              · rw [if_pos hm] at h
                have hs : sym = s := by injection h
                subst hs
                refine ⟨0, by simp, ?_, ?_, ?_⟩
                · simp [List.getD_cons_zero, hm.1]
                · simp [List.getD_cons_zero, hm.2]
                · simp [List.getD_cons_zero]
              · rw [if_neg hm] at h
                rcases ih cs ls hcl1' hcl2' h with ⟨i, hi, hc, hl, hsym⟩
                refine ⟨i + 1, by simp; omega, ?_, ?_, ?_⟩
                · simpa [List.getD_cons_succ] using hc
                · simpa [List.getD_cons_succ] using hl
                · simpa [List.getD_cons_succ] using hsym

/-! ## PNG full codec pure helpers (full-pipeline sync)

    Models the pure helpers added to `image.x` for the full PNG pipeline:
    colour-type channel counts and bit-depth admission, 16-bit sample
    scaling, Adam7 pass geometry, scanline byte counts, tRNS/PLTE/IHDR-method
    validation, PNG encoding options, row-filter prediction/residuals and
    the filter encode/decode roundtrip.  Chunk framing, unfiltering and
    palette lookup were already modelled above. -/

def pngChannels (colorType : Nat) : Nat :=
  if colorType = 0 then 1
  else if colorType = 2 then 3
  else if colorType = 3 then 1
  else if colorType = 4 then 2
  else if colorType = 6 then 4
  else 0

theorem pngChannels_zero : pngChannels 0 = 1 := by simp [pngChannels]
theorem pngChannels_rgb : pngChannels 2 = 3 := by simp [pngChannels]
theorem pngChannels_palette : pngChannels 3 = 1 := by simp [pngChannels]
theorem pngChannels_gray_alpha : pngChannels 4 = 2 := by simp [pngChannels]
theorem pngChannels_rgba : pngChannels 6 = 4 := by simp [pngChannels]

theorem pngChannels_unknown (ct : Nat) (h0 : ct ≠ 0) (h2 : ct ≠ 2)
    (h3 : ct ≠ 3) (h4 : ct ≠ 4) (h6 : ct ≠ 6) : pngChannels ct = 0 := by
  unfold pngChannels
  simp [h0, h2, h3, h4, h6]

theorem pngChannels_le_four (ct : Nat) : pngChannels ct ≤ 4 := by
  unfold pngChannels
  by_cases h0 : ct = 0
  · simp [h0]
  by_cases h2 : ct = 2
  · simp [h0, h2]
  by_cases h3 : ct = 3
  · simp [h0, h2, h3]
  by_cases h4 : ct = 4
  · simp [h0, h2, h3, h4]
  by_cases h6 : ct = 6
  · simp [h0, h2, h3, h4, h6]
  · simp [h0, h2, h3, h4, h6]

def pngBitDepthValid (colorType bitDepth : Nat) : Bool :=
  if colorType = 0 then
    decide (bitDepth = 1 ∨ bitDepth = 2 ∨ bitDepth = 4 ∨ bitDepth = 8 ∨ bitDepth = 16)
  else if colorType = 2 then decide (bitDepth = 8 ∨ bitDepth = 16)
  else if colorType = 3 then
    decide (bitDepth = 1 ∨ bitDepth = 2 ∨ bitDepth = 4 ∨ bitDepth = 8)
  else if colorType = 4 then decide (bitDepth = 8 ∨ bitDepth = 16)
  else if colorType = 6 then decide (bitDepth = 8 ∨ bitDepth = 16)
  else false

theorem pngBitDepthValid_gray_iff (d : Nat) :
    pngBitDepthValid 0 d = true ↔ (d = 1 ∨ d = 2 ∨ d = 4 ∨ d = 8 ∨ d = 16) := by
  unfold pngBitDepthValid
  simp

theorem pngBitDepthValid_rgb_iff (d : Nat) :
    pngBitDepthValid 2 d = true ↔ (d = 8 ∨ d = 16) := by
  unfold pngBitDepthValid
  simp

theorem pngBitDepthValid_palette_iff (d : Nat) :
    pngBitDepthValid 3 d = true ↔ (d = 1 ∨ d = 2 ∨ d = 4 ∨ d = 8) := by
  unfold pngBitDepthValid
  simp

theorem pngBitDepthValid_gray_alpha_iff (d : Nat) :
    pngBitDepthValid 4 d = true ↔ (d = 8 ∨ d = 16) := by
  unfold pngBitDepthValid
  simp

theorem pngBitDepthValid_rgba_iff (d : Nat) :
    pngBitDepthValid 6 d = true ↔ (d = 8 ∨ d = 16) := by
  unfold pngBitDepthValid
  simp

theorem pngBitDepthValid_unknown (ct d : Nat) (h0 : ct ≠ 0) (h2 : ct ≠ 2)
    (h3 : ct ≠ 3) (h4 : ct ≠ 4) (h6 : ct ≠ 6) :
    pngBitDepthValid ct d = false := by
  unfold pngBitDepthValid
  simp [h0, h2, h3, h4, h6]

theorem pngBitDepthValid_accepts_gray_1 : pngBitDepthValid 0 1 = true := by decide
theorem pngBitDepthValid_accepts_rgb_16 : pngBitDepthValid 2 16 = true := by decide
theorem pngBitDepthValid_rejects_rgb_4 : pngBitDepthValid 2 4 = false := by decide
theorem pngBitDepthValid_rejects_palette_16 : pngBitDepthValid 3 16 = false := by decide
theorem pngBitDepthValid_rejects_alpha_1 : pngBitDepthValid 6 1 = false := by decide

theorem pngBitDepthValid_implies_color (ct d : Nat)
    (h : pngBitDepthValid ct d = true) :
    ct = 0 ∨ ct = 2 ∨ ct = 3 ∨ ct = 4 ∨ ct = 6 := by
  unfold pngBitDepthValid at h
  by_cases h0 : ct = 0
  · exact Or.inl h0
  by_cases h2 : ct = 2
  · exact Or.inr (Or.inl h2)
  by_cases h3 : ct = 3
  · exact Or.inr (Or.inr (Or.inl h3))
  by_cases h4 : ct = 4
  · exact Or.inr (Or.inr (Or.inr (Or.inl h4)))
  by_cases h6 : ct = 6
  · exact Or.inr (Or.inr (Or.inr (Or.inr h6)))
  · simp [h0, h2, h3, h4, h6] at h

theorem pngBitDepthValid_channels_pos (ct d : Nat)
    (h : pngBitDepthValid ct d = true) : 1 ≤ pngChannels ct := by
  rcases pngBitDepthValid_implies_color ct d h with rfl | rfl | rfl | rfl | rfl
  · simp [pngChannels]
  · simp [pngChannels]
  · simp [pngChannels]
  · simp [pngChannels]
  · simp [pngChannels]

def pngScale16 (sample bitDepth : Nat) : Nat :=
  if bitDepth = 16 then sample % 65536
  else if bitDepth = 8 then (sample % 256) * 257
  else if bitDepth = 4 then (sample % 16) * 4369
  else if bitDepth = 2 then (sample % 4) * 21845
  else if bitDepth = 1 then (sample % 2) * 65535
  else 0

theorem pngScale16_lt65536 (sample d : Nat)
    (hd : d = 1 ∨ d = 2 ∨ d = 4 ∨ d = 8 ∨ d = 16) :
    pngScale16 sample d < 65536 := by
  rcases hd with rfl | rfl | rfl | rfl | rfl
  · unfold pngScale16
    simp
    have h : sample % 2 < 2 := Nat.mod_lt sample (by decide)
    omega
  · unfold pngScale16
    simp
    have h : sample % 4 < 4 := Nat.mod_lt sample (by decide)
    omega
  · unfold pngScale16
    simp
    have h : sample % 16 < 16 := Nat.mod_lt sample (by decide)
    omega
  · unfold pngScale16
    simp
    have h : sample % 256 < 256 := Nat.mod_lt sample (by decide)
    omega
  · unfold pngScale16
    simp
    exact Nat.mod_lt sample (by decide)

theorem pngScale16_zero (d : Nat) : pngScale16 0 d = 0 := by
  unfold pngScale16
  split <;> simp

theorem pngScale16_full_one : pngScale16 1 1 = 65535 := by decide
theorem pngScale16_full_two : pngScale16 3 2 = 65535 := by decide
theorem pngScale16_full_four : pngScale16 15 4 = 65535 := by decide
theorem pngScale16_full_eight : pngScale16 255 8 = 65535 := by decide
theorem pngScale16_full_sixteen : pngScale16 65535 16 = 65535 := by decide

theorem pngScale16_high_byte_eight (sample : Nat) (h : sample < 256) :
    pngScale16 sample 8 / 256 = sample := by
  unfold pngScale16
  simp only [show (8 : Nat) ≠ 16 by decide, if_false, if_true]
  rw [Nat.mod_eq_of_lt h]
  exact byte_mul257_high sample h

theorem pngScale16_high_byte_sixteen (sample : Nat) (h : sample < 65536) :
    pngScale16 sample 16 / 256 = sample / 256 := by
  unfold pngScale16
  simp [Nat.mod_eq_of_lt h]

theorem pngPassDim_of_le (length start step : Nat) (h : length ≤ start) :
    (if length ≤ start then 0 else (length - start + step - 1) / step) = 0 := by
  simp [h]

def pngPassDim (length start step : Nat) : Nat :=
  if length ≤ start then 0 else (length - start + step - 1) / step

theorem pngPassDim_zero_of_le (length start step : Nat) (h : length ≤ start) :
    pngPassDim length start step = 0 := by
  unfold pngPassDim
  simp [h]

theorem pngPassDim_step_one (length start : Nat) (h : start < length) :
    pngPassDim length start 1 = length - start := by
  unfold pngPassDim
  have hnot : ¬ length ≤ start := by omega
  simp [hnot]

theorem pngPassDim_pos (length start step : Nat) (hs : 0 < step) (h : start < length) :
    0 < pngPassDim length start step := by
  unfold pngPassDim
  have hnot : ¬ length ≤ start := by omega
  rw [if_neg hnot]
  exact Nat.div_pos (by omega : step ≤ length - start + step - 1) hs

theorem pngPassDim_le_length (length start step : Nat) (hs : 0 < step) :
    pngPassDim length start step ≤ length := by
  unfold pngPassDim
  by_cases hle : length ≤ start
  · simp [hle]
  · have hlt : start < length := by omega
    rw [if_neg hle]
    apply Nat.div_le_of_le_mul
    have hlen : 1 ≤ length := by omega
    have hge : step - 1 ≤ (step - 1) * length := by
      calc step - 1 = (step - 1) * 1 := by rw [Nat.mul_one]
        _ ≤ (step - 1) * length := Nat.mul_le_mul_left (step - 1) hlen
    have hstep : step * length = length + (step - 1) * length := by
      have hs' : step = (step - 1) + 1 := by omega
      calc step * length = ((step - 1) + 1) * length := congrArg (fun x => x * length) hs'
        _ = (step - 1) * length + 1 * length := by rw [Nat.add_mul]
        _ = (step - 1) * length + length := by rw [Nat.one_mul]
        _ = length + (step - 1) * length := by rw [Nat.add_comm]
    have h1 : length - start + step - 1 ≤ length + step - 1 := by omega
    omega

def pngAdam7SX : List Nat := [0, 4, 0, 2, 0, 1, 0]
def pngAdam7SY : List Nat := [0, 0, 4, 0, 2, 0, 1]
def pngAdam7STX : List Nat := [8, 8, 4, 4, 2, 2, 1]
def pngAdam7STY : List Nat := [8, 8, 8, 4, 4, 2, 2]

def pngAdam7Width (w i : Nat) : Nat :=
  pngPassDim w (pngAdam7SX.getD i 0) (pngAdam7STX.getD i 0)

def pngAdam7Height (h i : Nat) : Nat :=
  pngPassDim h (pngAdam7SY.getD i 0) (pngAdam7STY.getD i 0)

theorem pngAdam7_arrays_length :
    pngAdam7SX.length = 7 ∧ pngAdam7SY.length = 7 ∧
      pngAdam7STX.length = 7 ∧ pngAdam7STY.length = 7 := by decide

theorem pngAdam7_step_pos (i : Nat) (hi : i < 7) :
    0 < pngAdam7STX.getD i 0 ∧ 0 < pngAdam7STY.getD i 0 := by
  have hi' : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 := by omega
  rcases hi' with rfl | rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem pngAdam7_pass_sizes_4x4 :
    (pngAdam7Width 4 0, pngAdam7Height 4 0) = (1, 1) ∧
    (pngAdam7Width 4 1, pngAdam7Height 4 1) = (0, 1) ∧
    (pngAdam7Width 4 2, pngAdam7Height 4 2) = (1, 0) ∧
    (pngAdam7Width 4 3, pngAdam7Height 4 3) = (1, 1) ∧
    (pngAdam7Width 4 4, pngAdam7Height 4 4) = (2, 1) ∧
    (pngAdam7Width 4 5, pngAdam7Height 4 5) = (2, 2) ∧
    (pngAdam7Width 4 6, pngAdam7Height 4 6) = (4, 2) := by decide

def pngRowBytes (pixels bitDepth channels : Nat) : Nat :=
  (pixels * bitDepth * channels + 7) / 8

theorem pngRowBytes_zero (bitDepth channels : Nat) :
    pngRowBytes 0 bitDepth channels = 0 := by simp [pngRowBytes]

theorem pngRowBytes_mul8_ge (pixels bitDepth channels : Nat) :
    pixels * bitDepth * channels ≤ 8 * pngRowBytes pixels bitDepth channels := by
  unfold pngRowBytes
  have hmod := Nat.div_add_mod (pixels * bitDepth * channels + 7) 8
  have hlt := Nat.mod_lt (pixels * bitDepth * channels + 7) (show 0 < 8 by decide)
  omega

theorem pngRowBytes_lt_add8 (pixels bitDepth channels : Nat) :
    8 * pngRowBytes pixels bitDepth channels < pixels * bitDepth * channels + 8 := by
  unfold pngRowBytes
  have hmod := Nat.div_add_mod (pixels * bitDepth * channels + 7) 8
  have hlt := Nat.mod_lt (pixels * bitDepth * channels + 7) (show 0 < 8 by decide)
  omega

theorem pngRowBytes_pos (pixels bitDepth channels : Nat)
    (hp : 0 < pixels) (hd : 0 < bitDepth) (hc : 0 < channels) :
    0 < pngRowBytes pixels bitDepth channels := by
  unfold pngRowBytes
  have h1 : 0 < pixels * bitDepth := Nat.mul_pos hp hd
  have h2 : 0 < pixels * bitDepth * channels := Nat.mul_pos h1 hc
  exact Nat.div_pos (by omega : 8 ≤ pixels * bitDepth * channels + 7) (by decide : 0 < 8)

theorem pngRowBytes_8_1 (pixels : Nat) : pngRowBytes pixels 8 1 = pixels := by
  unfold pngRowBytes
  have h : pixels * 8 * 1 = 8 * pixels := by omega
  rw [h, Nat.mul_add_div (by decide : 0 < 8), Nat.div_eq_of_lt (by decide : 7 < 8)]
  omega

theorem pngRowBytes_8_2 (pixels : Nat) : pngRowBytes pixels 8 2 = pixels * 2 := by
  unfold pngRowBytes
  have h : pixels * 8 * 2 = 8 * (pixels * 2) := by omega
  rw [h, Nat.mul_add_div (by decide : 0 < 8), Nat.div_eq_of_lt (by decide : 7 < 8)]
  omega

theorem pngRowBytes_8_3 (pixels : Nat) : pngRowBytes pixels 8 3 = pixels * 3 := by
  unfold pngRowBytes
  have h : pixels * 8 * 3 = 8 * (pixels * 3) := by omega
  rw [h, Nat.mul_add_div (by decide : 0 < 8), Nat.div_eq_of_lt (by decide : 7 < 8)]
  omega

theorem pngRowBytes_8_4 (pixels : Nat) : pngRowBytes pixels 8 4 = pixels * 4 := by
  unfold pngRowBytes
  have h : pixels * 8 * 4 = 8 * (pixels * 4) := by omega
  rw [h, Nat.mul_add_div (by decide : 0 < 8), Nat.div_eq_of_lt (by decide : 7 < 8)]
  omega

theorem pngRowBytes_16_4 (pixels : Nat) : pngRowBytes pixels 16 4 = pixels * 8 := by
  unfold pngRowBytes
  have h : pixels * 16 * 4 = 8 * (pixels * 8) := by omega
  rw [h, Nat.mul_add_div (by decide : 0 < 8), Nat.div_eq_of_lt (by decide : 7 < 8)]
  omega

theorem pngRowBytes_1_1 (pixels : Nat) : pngRowBytes pixels 1 1 = (pixels + 7) / 8 := by
  unfold pngRowBytes
  have h : pixels * 1 * 1 = pixels := by omega
  rw [h]

theorem pngRowBytes_mono_pixels (a b bitDepth channels : Nat) (h : a ≤ b) :
    pngRowBytes a bitDepth channels ≤ pngRowBytes b bitDepth channels := by
  unfold pngRowBytes
  apply Nat.div_le_div_right
  exact Nat.add_le_add_right
    (Nat.mul_le_mul_right channels (Nat.mul_le_mul_right bitDepth h)) 7

def pngTrnsOk (colorType length plteEntries : Nat) (hasPlte : Bool) : Bool :=
  if colorType = 0 then decide (length = 2)
  else if colorType = 2 then decide (length = 6)
  else if colorType = 3 then hasPlte && decide (length ≤ plteEntries)
  else false

theorem pngTrnsOk_gray_iff (length plteEntries : Nat) (hasPlte : Bool) :
    pngTrnsOk 0 length plteEntries hasPlte = true ↔ length = 2 := by
  unfold pngTrnsOk
  simp

theorem pngTrnsOk_rgb_iff (length plteEntries : Nat) (hasPlte : Bool) :
    pngTrnsOk 2 length plteEntries hasPlte = true ↔ length = 6 := by
  unfold pngTrnsOk
  simp

theorem pngTrnsOk_palette_iff (length plteEntries : Nat) (hasPlte : Bool) :
    pngTrnsOk 3 length plteEntries hasPlte = true ↔
      hasPlte = true ∧ length ≤ plteEntries := by
  unfold pngTrnsOk
  simp only [show (3 : Nat) ≠ 0 by decide, show (3 : Nat) ≠ 2 by decide,
    if_false, if_true, Bool.and_eq_true, decide_eq_true_eq]

theorem pngTrnsOk_alpha_rejected (colorType length plteEntries : Nat) (hasPlte : Bool)
    (h : colorType = 4 ∨ colorType = 6) :
    pngTrnsOk colorType length plteEntries hasPlte = false := by
  rcases h with rfl | rfl <;> unfold pngTrnsOk <;> simp

theorem pngTrnsOk_rejects_bad_gray : pngTrnsOk 0 1 0 false = false := by decide
theorem pngTrnsOk_rejects_bad_rgb : pngTrnsOk 2 4 0 false = false := by decide
theorem pngTrnsOk_rejects_palette_without_plte :
    pngTrnsOk 3 1 4 false = false := by decide
theorem pngTrnsOk_rejects_palette_too_long :
    pngTrnsOk 3 5 4 true = false := by decide

def pngPlteLenOk (length : Nat) : Bool :=
  decide (0 < length) && decide (length ≤ 768) && decide (length % 3 = 0)

theorem pngPlteLenOk_iff (length : Nat) :
    pngPlteLenOk length = true ↔ 0 < length ∧ length ≤ 768 ∧ length % 3 = 0 := by
  unfold pngPlteLenOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩
    exact ⟨h1, h2, h3⟩
  · rintro ⟨h1, h2, h3⟩
    exact ⟨⟨h1, h2⟩, h3⟩

theorem pngPlteLenOk_three : pngPlteLenOk 3 = true := by decide
theorem pngPlteLenOk_768 : pngPlteLenOk 768 = true := by decide
theorem pngPlteLenOk_zero : pngPlteLenOk 0 = false := by decide
theorem pngPlteLenOk_not_multiple : pngPlteLenOk 4 = false := by decide
theorem pngPlteLenOk_too_long : pngPlteLenOk 771 = false := by decide

def pngPlteEntriesOk (colorType bitDepth length : Nat) : Bool :=
  if colorType = 3 then decide (length / 3 ≤ 2 ^ bitDepth) else true

theorem pngPlteEntriesOk_palette_iff (bitDepth length : Nat) :
    pngPlteEntriesOk 3 bitDepth length = true ↔ length / 3 ≤ 2 ^ bitDepth := by
  unfold pngPlteEntriesOk
  simp

theorem pngPlteEntriesOk_truecolor (colorType bitDepth length : Nat)
    (h : colorType ≠ 3) : pngPlteEntriesOk colorType bitDepth length = true := by
  unfold pngPlteEntriesOk
  simp [h]

theorem pngPlteEntriesOk_rejects_depth1_six_bytes :
    pngPlteEntriesOk 3 1 9 = false := by decide
theorem pngPlteEntriesOk_accepts_depth1_six_bytes :
    pngPlteEntriesOk 3 1 6 = true := by decide

def pngIhdrMethodsOk (compression filterMethod interlace : Nat) : Bool :=
  compression == 0 && filterMethod == 0 && (interlace == 0 || interlace == 1)

theorem pngIhdrMethodsOk_iff (compression filterMethod interlace : Nat) :
    pngIhdrMethodsOk compression filterMethod interlace = true ↔
      compression = 0 ∧ filterMethod = 0 ∧ (interlace = 0 ∨ interlace = 1) := by
  unfold pngIhdrMethodsOk
  simp only [Bool.and_eq_true, beq_iff_eq, Bool.or_eq_true, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩
    exact ⟨h1, h2, h3⟩
  · rintro ⟨h1, h2, h3⟩
    exact ⟨⟨h1, h2⟩, h3⟩

theorem pngIhdrMethodsOk_noninterlaced : pngIhdrMethodsOk 0 0 0 = true := by decide
theorem pngIhdrMethodsOk_interlaced : pngIhdrMethodsOk 0 0 1 = true := by decide
theorem pngIhdrMethodsOk_rejects_compression : pngIhdrMethodsOk 1 0 0 = false := by decide
theorem pngIhdrMethodsOk_rejects_filter : pngIhdrMethodsOk 0 1 0 = false := by decide
theorem pngIhdrMethodsOk_rejects_interlace : pngIhdrMethodsOk 0 0 2 = false := by decide

def pngEncodeFilterValid (f : Int) : Bool :=
  decide (-1 ≤ f) && decide (f ≤ 4)

theorem pngEncodeFilterValid_iff (f : Int) :
    pngEncodeFilterValid f = true ↔ -1 ≤ f ∧ f ≤ 4 := by
  unfold pngEncodeFilterValid
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem pngEncodeFilterValid_adaptive : pngEncodeFilterValid (-1) = true := by decide
theorem pngEncodeFilterValid_paeth : pngEncodeFilterValid 4 = true := by decide
theorem pngEncodeFilterValid_rejects_low : pngEncodeFilterValid (-2) = false := by decide
theorem pngEncodeFilterValid_rejects_high : pngEncodeFilterValid 5 = false := by decide

def pngEncodeInterlaceValid (interlace : Nat) : Bool :=
  interlace == 0 || interlace == 1

theorem pngEncodeInterlaceValid_iff (interlace : Nat) :
    pngEncodeInterlaceValid interlace = true ↔ interlace = 0 ∨ interlace = 1 := by
  unfold pngEncodeInterlaceValid
  simp

theorem pngEncodeInterlaceValid_two : pngEncodeInterlaceValid 2 = false := by decide

def pngFilterPredictor (filter left up upleft : Nat) : Nat :=
  if filter = 0 then 0
  else if filter = 1 then left
  else if filter = 2 then up
  else if filter = 3 then (left + up) / 2
  else if filter = 4 then (pngPaeth (left : Int) (up : Int) (upleft : Int)).toNat
  else 0

theorem pngFilterPredictor_zero (l u ul : Nat) :
    pngFilterPredictor 0 l u ul = 0 := by simp [pngFilterPredictor]
theorem pngFilterPredictor_sub (l u ul : Nat) :
    pngFilterPredictor 1 l u ul = l := by simp [pngFilterPredictor]
theorem pngFilterPredictor_up (l u ul : Nat) :
    pngFilterPredictor 2 l u ul = u := by simp [pngFilterPredictor]
theorem pngFilterPredictor_avg (l u ul : Nat) :
    pngFilterPredictor 3 l u ul = (l + u) / 2 := by simp [pngFilterPredictor]
theorem pngFilterPredictor_paeth (l u ul : Nat) :
    pngFilterPredictor 4 l u ul =
      (pngPaeth (l : Int) (u : Int) (ul : Int)).toNat := by simp [pngFilterPredictor]
theorem pngFilterPredictor_unknown (f l u ul : Nat) (h : 5 ≤ f) :
    pngFilterPredictor f l u ul = 0 := by
  unfold pngFilterPredictor
  have h0 : f ≠ 0 := by omega
  have h1 : f ≠ 1 := by omega
  have h2 : f ≠ 2 := by omega
  have h3 : f ≠ 3 := by omega
  have h4 : f ≠ 4 := by omega
  simp [h0, h1, h2, h3, h4]

theorem pngFilterPredictor_bound (filter left up upleft : Nat)
    (hf : filter ≤ 4) (hl : left < 256) (hu : up < 256) (hul : upleft < 256) :
    pngFilterPredictor filter left up upleft ≤ 255 := by
  have hf' : filter = 0 ∨ filter = 1 ∨ filter = 2 ∨ filter = 3 ∨ filter = 4 := by omega
  rcases hf' with rfl | rfl | rfl | rfl | rfl
  · simp [pngFilterPredictor]
  · simp [pngFilterPredictor]; omega
  · simp [pngFilterPredictor]; omega
  · simp [pngFilterPredictor]; omega
  · simp [pngFilterPredictor]
    have hb := pngPaeth_bound (left : Int) (up : Int) (upleft : Int)
      ⟨by omega, by omega⟩ ⟨by omega, by omega⟩ ⟨by omega, by omega⟩
    exact hb.2

def pngFilterResidual (value pred : Nat) : Nat :=
  (value + 256 - pred) % 256

theorem pngFilterResidual_lt256 (value pred : Nat) :
    pngFilterResidual value pred < 256 := by
  unfold pngFilterResidual
  exact Nat.mod_lt _ (show 0 < 256 by decide)

theorem pngFilterResidual_add_pred_mod (value pred : Nat)
    (hv : value < 256) (hp : pred < 256) :
    (pngFilterResidual value pred + pred) % 256 = value := by
  unfold pngFilterResidual
  have hstep : ((value + 256 - pred) % 256 + pred) % 256 =
      ((value + 256 - pred) + pred) % 256 := by
    rw [Nat.mod_add_mod]
  rw [hstep]
  have hsum : value + 256 - pred + pred = value + 256 * 1 := by omega
  rw [hsum, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hv]

theorem pngFilterEncodeDecode (filter value left up upleft : Nat)
    (hf : filter ≤ 4) (hv : value < 256)
    (hl : left < 256) (hu : up < 256) (hul : upleft < 256) :
    pngUnfilterByte filter
      (pngFilterResidual value (pngFilterPredictor filter left up upleft))
      left up upleft = some value := by
  have hpred := pngFilterPredictor_bound filter left up upleft hf hl hu hul
  have hres := pngFilterResidual_add_pred_mod value
    (pngFilterPredictor filter left up upleft) hv (by omega)
  have hf' : filter = 0 ∨ filter = 1 ∨ filter = 2 ∨ filter = 3 ∨ filter = 4 := by omega
  rcases hf' with rfl | rfl | rfl | rfl | rfl
  · have hp0 : pngFilterPredictor 0 left up upleft = 0 := by simp [pngFilterPredictor]
    have hr : pngFilterResidual value 0 = value := by
      unfold pngFilterResidual
      have hsum : value + 256 - 0 = value + 256 * 1 := by omega
      rw [hsum, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt hv]
    rw [hp0]
    simp [pngUnfilterByte, hr]
  · have h' : (pngFilterResidual value left + left) % 256 = value := by
      simpa [pngFilterPredictor] using hres
    simpa [pngUnfilterByte, pngFilterPredictor, h']
  · have h' : (pngFilterResidual value up + up) % 256 = value := by
      simpa [pngFilterPredictor] using hres
    simpa [pngUnfilterByte, pngFilterPredictor, h']
  · have h' : (pngFilterResidual value ((left + up) / 2) + (left + up) / 2) % 256 = value := by
      simpa [pngFilterPredictor] using hres
    simpa [pngUnfilterByte, pngFilterPredictor, h']
  · have h' : (pngFilterResidual value
        (pngPaeth (left : Int) (up : Int) (upleft : Int)).toNat +
        (pngPaeth (left : Int) (up : Int) (upleft : Int)).toNat) % 256 = value := by
      simpa [pngFilterPredictor] using hres
    simpa [pngUnfilterByte, pngFilterPredictor, h']

/-! ## GIF full-frame compositing, disposal, loop and LZW guard helpers -/

def gifGceDelayModel (lo hi : Nat) : Nat := lo % 256 + (hi % 256) * 256

theorem gifGceDelayModel_lt65536 (lo hi : Nat) :
    gifGceDelayModel lo hi < 65536 := by
  unfold gifGceDelayModel
  have hlo : lo % 256 < 256 := Nat.mod_lt lo (by decide)
  have hhi : hi % 256 < 256 := Nat.mod_lt hi (by decide)
  omega

theorem gifGceDelayModel_canonical (lo hi : Nat) (hl : lo < 256) (hh : hi < 256) :
    gifGceDelayModel lo hi = lo + hi * 256 := by
  unfold gifGceDelayModel
  rw [Nat.mod_eq_of_lt hl, Nat.mod_eq_of_lt hh]

theorem gifGceDelayModel_concrete : gifGceDelayModel 0x34 0x12 = 0x1234 := by decide

def gifLzwMinCodeValid (minCode : Nat) : Bool :=
  decide (2 ≤ minCode) && decide (minCode ≤ 8)

theorem gifLzwMinCodeValid_iff (m : Nat) :
    gifLzwMinCodeValid m = true ↔ 2 ≤ m ∧ m ≤ 8 := by
  unfold gifLzwMinCodeValid
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem gifLzwMinCodeValid_two : gifLzwMinCodeValid 2 = true := by decide
theorem gifLzwMinCodeValid_eight : gifLzwMinCodeValid 8 = true := by decide
theorem gifLzwMinCodeValid_one : gifLzwMinCodeValid 1 = false := by decide
theorem gifLzwMinCodeValid_nine : gifLzwMinCodeValid 9 = false := by decide

def gifComposePixel (tableLen : Nat) (transparent : Option Nat)
    (index frameColor canvasColor : Nat) : Nat :=
  if transparent = some index then canvasColor
  else if index < tableLen then frameColor
  else canvasColor

theorem gifComposePixel_transparent (tableLen index frameColor canvasColor : Nat)
    (transparent : Option Nat) (h : transparent = some index) :
    gifComposePixel tableLen transparent index frameColor canvasColor = canvasColor := by
  unfold gifComposePixel
  simp [h]

theorem gifComposePixel_opaque (tableLen index frameColor canvasColor : Nat)
    (transparent : Option Nat) (hn : transparent ≠ some index) (hi : index < tableLen) :
    gifComposePixel tableLen transparent index frameColor canvasColor = frameColor := by
  unfold gifComposePixel
  simp [hn, hi]

theorem gifComposePixel_out_of_range (tableLen index frameColor canvasColor : Nat)
    (transparent : Option Nat) (hi : tableLen ≤ index) :
    gifComposePixel tableLen transparent index frameColor canvasColor = canvasColor := by
  unfold gifComposePixel
  by_cases ht : transparent = some index
  · simp [ht]
  · have hlt : ¬ index < tableLen := by omega
    simp [ht, hlt]

theorem gifComposePixel_none_inside (tableLen index frameColor canvasColor : Nat)
    (hi : index < tableLen) :
    gifComposePixel tableLen none index frameColor canvasColor = frameColor := by
  apply gifComposePixel_opaque tableLen index frameColor canvasColor none
  · simp
  · exact hi

theorem gifComposePixel_other_transparent (tableLen index other frameColor canvasColor : Nat)
    (hne : other ≠ index) (hi : index < tableLen) :
    gifComposePixel tableLen (some other) index frameColor canvasColor = frameColor := by
  apply gifComposePixel_opaque tableLen index frameColor canvasColor (some other)
  · simp [hne]
  · exact hi

def gifRectContains (left top width height x y : Nat) : Bool :=
  decide (left ≤ x) && decide (x < left + width) &&
    decide (top ≤ y) && decide (y < top + height)

theorem gifRectContains_iff (left top width height x y : Nat) :
    gifRectContains left top width height x y = true ↔
      left ≤ x ∧ x < left + width ∧ top ≤ y ∧ y < top + height := by
  unfold gifRectContains
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩
    exact ⟨h1, h2, h3, h4⟩
  · rintro ⟨h1, h2, h3, h4⟩
    exact ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩

theorem gifRectContains_zero_width (left top height x y : Nat) :
    gifRectContains left top 0 height x y = false := by
  cases hb : gifRectContains left top 0 height x y with
  | false => rfl
  | true =>
      have h := (gifRectContains_iff left top 0 height x y).mp hb
      omega

theorem gifRectContains_inside (left top width height x y : Nat)
    (h : gifRectContains left top width height x y = true) :
    left ≤ x ∧ x < left + width ∧ top ≤ y ∧ y < top + height := by
  rwa [gifRectContains_iff] at h

def gifApplyDisposal (prevDisposal left top width height x y
    bgColor current saved : Nat) : Nat :=
  if prevDisposal = 2 then saved
  else if prevDisposal = 3 && gifRectContains left top width height x y then bgColor
  else current

theorem gifApplyDisposal_previous (left top width height x y bgColor current saved : Nat) :
    gifApplyDisposal 2 left top width height x y bgColor current saved = saved := by
  simp [gifApplyDisposal]

theorem gifApplyDisposal_background_inside (left top width height x y bgColor current saved : Nat)
    (h : gifRectContains left top width height x y = true) :
    gifApplyDisposal 3 left top width height x y bgColor current saved = bgColor := by
  simp [gifApplyDisposal, h]

theorem gifApplyDisposal_background_outside (left top width height x y bgColor current saved : Nat)
    (h : gifRectContains left top width height x y = false) :
    gifApplyDisposal 3 left top width height x y bgColor current saved = current := by
  simp [gifApplyDisposal, h]

theorem gifApplyDisposal_none (prevDisposal left top width height x y bgColor current saved : Nat)
    (h2 : prevDisposal ≠ 2) (h3 : prevDisposal ≠ 3) :
    gifApplyDisposal prevDisposal left top width height x y bgColor current saved = current := by
  unfold gifApplyDisposal
  simp [h2, h3]

theorem gifApplyDisposal_unspecified (left top width height x y bgColor current saved : Nat) :
    gifApplyDisposal 4 left top width height x y bgColor current saved = current := by
  simp [gifApplyDisposal]

def gifNetscapeCanonical (lo hi : Nat) : List Nat :=
  [78, 69, 84, 83, 67, 65, 80, 69, 50, 46, 48, 1, lo, hi]

def gifNetscapeLoopModel (data : List Nat) : Option Nat :=
  if 14 ≤ data.length ∧ data.take 11 = [78, 69, 84, 83, 67, 65, 80, 69, 50, 46, 48] ∧
      byteAt data 11 = 1 then
    some (byteAt data 12 + byteAt data 13 * 256)
  else none

theorem gifNetscapeLoopModel_short (data : List Nat) (h : data.length < 14) :
    gifNetscapeLoopModel data = none := by
  unfold gifNetscapeLoopModel
  have hnot : ¬ 14 ≤ data.length := by omega
  simp [hnot]

theorem gifNetscapeLoopModel_canonical (lo hi : Nat) :
    gifNetscapeLoopModel (gifNetscapeCanonical lo hi) =
      some (lo % 256 + (hi % 256) * 256) := by
  unfold gifNetscapeLoopModel gifNetscapeCanonical byteAt
  simp [List.getD]

theorem gifNetscapeLoopModel_bound (data : List Nat) (n : Nat)
    (h : gifNetscapeLoopModel data = some n) : n < 65536 := by
  unfold gifNetscapeLoopModel at h
  split at h
  · injection h with hn
    subst hn
    have h12 : byteAt data 12 < 256 := byteAt_lt256 data 12
    have h13 : byteAt data 13 < 256 := byteAt_lt256 data 13
    omega
  · simp at h

theorem gifNetscapeLoopModel_rejects_bad_id (data : List Nat)
    (h : data.take 11 ≠ [78, 69, 84, 83, 67, 65, 80, 69, 50, 46, 48]) :
    gifNetscapeLoopModel data = none := by
  unfold gifNetscapeLoopModel
  simp [h]

/-! ## JPEG restart-marker alignment, scan component lookup and segment guards -/

def jpegIsRestartMarker (b0 b1 : Nat) : Bool :=
  b0 == 255 && decide (208 ≤ b1) && decide (b1 ≤ 215)

theorem jpegIsRestartMarker_iff (b0 b1 : Nat) :
    jpegIsRestartMarker b0 b1 = true ↔ b0 = 255 ∧ 208 ≤ b1 ∧ b1 ≤ 215 := by
  unfold jpegIsRestartMarker
  simp only [Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩
    exact ⟨h1, h2, h3⟩
  · rintro ⟨h1, h2, h3⟩
    exact ⟨⟨h1, h2⟩, h3⟩

theorem jpegIsRestartMarker_d0 : jpegIsRestartMarker 255 208 = true := by decide
theorem jpegIsRestartMarker_d7 : jpegIsRestartMarker 255 215 = true := by decide
theorem jpegIsRestartMarker_d8 : jpegIsRestartMarker 255 216 = false := by decide
theorem jpegIsRestartMarker_cf : jpegIsRestartMarker 255 207 = false := by decide
theorem jpegIsRestartMarker_not_ff : jpegIsRestartMarker 254 208 = false := by decide

def jpegAlignRestartAux (data : List Nat) : Nat → Nat → Nat
  | pos, 0 => pos
  | pos, fuel + 1 =>
      if jpegIsRestartMarker (byteAt data pos) (byteAt data (pos + 1)) then
        jpegAlignRestartAux data (pos + 2) fuel
      else pos

def jpegAlignRestartPos (data : List Nat) (pos : Nat) : Nat :=
  jpegAlignRestartAux data pos 8

theorem jpegAlignRestartAux_ge (data : List Nat) (pos fuel : Nat) :
    pos ≤ jpegAlignRestartAux data pos fuel := by
  induction fuel generalizing pos with
  | zero => simp [jpegAlignRestartAux]
  | succ fuel ih =>
      unfold jpegAlignRestartAux
      split
      · have h := ih (pos + 2)
        omega
      · exact Nat.le_refl pos

theorem jpegAlignRestartAux_le (data : List Nat) (pos fuel : Nat) :
    jpegAlignRestartAux data pos fuel ≤ pos + 2 * fuel := by
  induction fuel generalizing pos with
  | zero => simp [jpegAlignRestartAux]
  | succ fuel ih =>
      unfold jpegAlignRestartAux
      split
      · have h := ih (pos + 2)
        omega
      · omega

theorem jpegAlignRestartAux_step_false (data : List Nat) (pos fuel : Nat)
    (h : jpegIsRestartMarker (byteAt data pos) (byteAt data (pos + 1)) = false) :
    jpegAlignRestartAux data pos (fuel + 1) = pos := by
  unfold jpegAlignRestartAux
  simp [h]

theorem jpegAlignRestartPos_ge (data : List Nat) (pos : Nat) :
    pos ≤ jpegAlignRestartPos data pos :=
  jpegAlignRestartAux_ge data pos 8

theorem jpegAlignRestartPos_le (data : List Nat) (pos : Nat) :
    jpegAlignRestartPos data pos ≤ pos + 16 := by
  have h := jpegAlignRestartAux_le data pos 8
  unfold jpegAlignRestartPos
  omega

theorem jpegAlignRestartPos_no_marker (data : List Nat) (pos : Nat)
    (h : jpegIsRestartMarker (byteAt data pos) (byteAt data (pos + 1)) = false) :
    jpegAlignRestartPos data pos = pos := by
  unfold jpegAlignRestartPos
  exact jpegAlignRestartAux_step_false data pos 7 h

theorem jpegAlignRestartPos_canonical :
    jpegAlignRestartPos [255, 208, 255, 209] 0 = 4 := by decide

theorem jpegAlignRestartPos_stops :
    jpegAlignRestartPos [255, 208, 255, 209, 1, 2] 4 = 4 := by decide

def jpegRestartDue (interval mcuIndex : Nat) : Bool :=
  decide (0 < interval) && decide (0 < mcuIndex) &&
    decide (mcuIndex % interval = 0)

theorem jpegRestartDue_iff (interval mcuIndex : Nat) :
    jpegRestartDue interval mcuIndex = true ↔
      0 < interval ∧ 0 < mcuIndex ∧ mcuIndex % interval = 0 := by
  unfold jpegRestartDue
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩
    exact ⟨h1, h2, h3⟩
  · rintro ⟨h1, h2, h3⟩
    exact ⟨⟨h1, h2⟩, h3⟩

theorem jpegRestartDue_interval_zero (mcuIndex : Nat) :
    jpegRestartDue 0 mcuIndex = false := by
  unfold jpegRestartDue
  simp

theorem jpegRestartDue_mcu_zero (interval : Nat) :
    jpegRestartDue interval 0 = false := by
  unfold jpegRestartDue
  simp

theorem jpegRestartDue_first (interval : Nat) (h : 0 < interval) :
    jpegRestartDue interval interval = true := by
  rw [jpegRestartDue_iff]
  exact ⟨h, h, Nat.mod_self interval⟩

theorem jpegRestartDue_periodic (interval k : Nat) (h : 0 < interval) (hk : 0 < k) :
    jpegRestartDue interval (k * interval) = true := by
  rw [jpegRestartDue_iff]
  refine ⟨h, Nat.mul_pos hk h, ?_⟩
  exact Nat.mul_mod_left k interval

theorem jpegRestartDue_not_before_first (interval : Nat) (h : 0 < interval) :
    jpegRestartDue interval (interval - 1) = false := by
  cases hd : jpegRestartDue interval (interval - 1) with
  | false => rfl
  | true =>
      rw [jpegRestartDue_iff] at hd
      rcases hd with ⟨_, hpos, hmod⟩
      have hlt : interval - 1 < interval := by omega
      rw [Nat.mod_eq_of_lt hlt] at hmod
      omega

def jpegResetPredictor (due : Bool) (prev : Nat) : Nat :=
  if due then 0 else prev

theorem jpegResetPredictor_true (prev : Nat) :
    jpegResetPredictor true prev = 0 := by simp [jpegResetPredictor]

theorem jpegResetPredictor_false (prev : Nat) :
    jpegResetPredictor false prev = prev := by simp [jpegResetPredictor]

def jpegFindComponentIndex : List Nat → Nat → Option Nat
  | [], _ => none
  | id :: rest, target =>
      if id = target then some 0
      else (jpegFindComponentIndex rest target).map (fun i => i + 1)

theorem jpegFindComponentIndex_nil (target : Nat) :
    jpegFindComponentIndex [] target = none := rfl

theorem jpegFindComponentIndex_head (id : Nat) (rest : List Nat) (target : Nat)
    (h : id = target) : jpegFindComponentIndex (id :: rest) target = some 0 := by
  simp [jpegFindComponentIndex, h]

theorem jpegFindComponentIndex_sound (ids : List Nat) (target : Nat) (i : Nat)
    (h : jpegFindComponentIndex ids target = some i) :
    i < ids.length ∧ ids.getD i 0 = target := by
  induction ids generalizing i with
  | nil => simp [jpegFindComponentIndex] at h
  | cons x xs ih =>
      unfold jpegFindComponentIndex at h
      by_cases hx : x = target
      · simp [hx] at h
        subst h
        simp [hx]
      · simp only [hx, if_false] at h
        cases hxs : jpegFindComponentIndex xs target with
        | none => simp [hxs] at h
        | some j =>
            simp [hxs] at h
            subst h
            have hs := ih j hxs
            refine ⟨by simp; omega, ?_⟩
            simpa [List.getD_cons_succ] using hs.2

theorem jpegFindComponentIndex_none (ids : List Nat) (target : Nat)
    (h : jpegFindComponentIndex ids target = none) : target ∉ ids := by
  induction ids with
  | nil => simp
  | cons x xs ih =>
      unfold jpegFindComponentIndex at h
      by_cases hx : x = target
      · simp [hx] at h
      · simp only [hx, if_false] at h
        cases hxs : jpegFindComponentIndex xs target with
        | none =>
            have hmem := ih hxs
            intro hm
            simp at hm
            rcases hm with hm | hm
            · exact hx hm.symm
            · exact hmem hm
        | some j => simp [hxs] at h

def jpegDriLengthOk (length : Nat) : Bool :=
  length == 4

theorem jpegDriLengthOk_iff (length : Nat) :
    jpegDriLengthOk length = true ↔ length = 4 := by
  unfold jpegDriLengthOk
  simp

theorem jpegDriLengthOk_four : jpegDriLengthOk 4 = true := by decide
theorem jpegDriLengthOk_three : jpegDriLengthOk 3 = false := by decide
theorem jpegDriLengthOk_five : jpegDriLengthOk 5 = false := by decide

def jpegSosLengthOk (length comps : Nat) : Bool :=
  decide (0 < comps) && decide (6 + 2 * comps ≤ length)

theorem jpegSosLengthOk_iff (length comps : Nat) :
    jpegSosLengthOk length comps = true ↔ 0 < comps ∧ 6 + 2 * comps ≤ length := by
  unfold jpegSosLengthOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem jpegSosLengthOk_rejects_zero_comps (length : Nat) :
    jpegSosLengthOk length 0 = false := by
  unfold jpegSosLengthOk
  simp

theorem jpegSosLengthOk_three_twelve : jpegSosLengthOk 12 3 = true := by decide
theorem jpegSosLengthOk_three_eleven : jpegSosLengthOk 11 3 = false := by decide

def jpegScanSelectorValid (tableLen selector : Nat) : Bool :=
  decide (selector < tableLen)

theorem jpegScanSelectorValid_iff (tableLen selector : Nat) :
    jpegScanSelectorValid tableLen selector = true ↔ selector < tableLen := by
  unfold jpegScanSelectorValid
  simp

theorem jpegScanSelectorValid_accepts : jpegScanSelectorValid 2 1 = true := by decide
theorem jpegScanSelectorValid_rejects : jpegScanSelectorValid 2 2 = false := by decide

def jpegSosSegmentOk (data : List Nat) (pos comps : Nat) : Bool :=
  jpegSosLengthOk (jpegU16BEAt data pos) comps &&
    decide (pos + jpegU16BEAt data pos ≤ data.length)

theorem jpegSosSegmentOk_spec (data : List Nat) (pos comps : Nat)
    (h : jpegSosSegmentOk data pos comps = true) :
    0 < comps ∧ 6 + 2 * comps ≤ jpegU16BEAt data pos ∧
      pos + jpegU16BEAt data pos ≤ data.length := by
  unfold jpegSosSegmentOk at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  rw [jpegSosLengthOk_iff] at h
  exact ⟨h.1.1, h.1.2, h.2⟩

theorem jpegSosSegmentOk_rejects_short (data : List Nat) (pos comps : Nat)
    (h : jpegU16BEAt data pos < 6 + 2 * comps) :
    jpegSosSegmentOk data pos comps = false := by
  unfold jpegSosSegmentOk
  have hnot : ¬ 6 + 2 * comps ≤ jpegU16BEAt data pos := by omega
  have hfalse : jpegSosLengthOk (jpegU16BEAt data pos) comps = false := by
    unfold jpegSosLengthOk
    simp [hnot]
  simp [hfalse]

theorem jpegSosSegmentOk_rejects_overrun (data : List Nat) (pos comps : Nat)
    (h : data.length < pos + jpegU16BEAt data pos) :
    jpegSosSegmentOk data pos comps = false := by
  unfold jpegSosSegmentOk
  have hnot : ¬ pos + jpegU16BEAt data pos ≤ data.length := by omega
  simp [hnot]

theorem jpegSosSegmentOk_component_reads (data : List Nat) (pos comps i : Nat)
    (h : jpegSosSegmentOk data pos comps = true) (hi : i < comps) :
    pos + 2 < data.length ∧ pos + 3 + i * 2 < data.length := by
  have hs := jpegSosSegmentOk_spec data pos comps h
  have h1 : 4 + i * 2 < 6 + 2 * comps := by omega
  omega

/-! ## Deepening pass: PNG CRC-32, Adler-32, zlib framing and chunk parsing

    Models the checksum primitives used by `image_png_crc`/`image_png_chunk`
    and the zlib header/stream framing in `compression.zlib_*`
    (`stdlib/core/data/hash.x`, `stdlib/ext/compression/compression.x`). -/

def pngCrc32Bit (crc : Nat) : Nat :=
  if crc &&& 1 = 1 then (crc >>> 1) ^^^ 3988292384 else crc >>> 1

theorem pngCrc32Bit_lt (crc : Nat) (h : crc < 4294967296) :
    pngCrc32Bit crc < 4294967296 := by
  unfold pngCrc32Bit
  have hshr : crc >>> 1 < 4294967296 := by
    rw [Nat.shiftRight_eq_div_pow]
    have hp : (2 : Nat) ^ 1 = 2 := by decide
    rw [hp]
    have hle := Nat.div_le_self crc 2
    omega
  by_cases hb : crc &&& 1 = 1
  · rw [if_pos hb]
    exact Nat.xor_lt_two_pow (n := 32) hshr (by decide)
  · rw [if_neg hb]
    exact hshr

def pngCrc32Bits : Nat → Nat → Nat
  | 0, c => c
  | k + 1, c => pngCrc32Bits k (pngCrc32Bit c)

theorem pngCrc32Bits_lt (k crc : Nat) (h : crc < 4294967296) :
    pngCrc32Bits k crc < 4294967296 := by
  induction k generalizing crc with
  | zero => exact h
  | succ k ih =>
      unfold pngCrc32Bits
      exact ih (pngCrc32Bit crc) (pngCrc32Bit_lt crc h)

def pngCrc32Byte (crc b : Nat) : Nat :=
  pngCrc32Bits 8 (crc ^^^ (b &&& 255))

theorem pngCrc32Byte_lt (crc b : Nat) (h : crc < 4294967296) :
    pngCrc32Byte crc b < 4294967296 := by
  unfold pngCrc32Byte
  apply pngCrc32Bits_lt
  exact Nat.xor_lt_two_pow (n := 32) h
    (by
      have ha := Nat.and_lt_two_pow b (y := 255) (n := 8) (by decide : 255 < 2 ^ 8)
      have hp : (2 : Nat) ^ 8 = 256 := by decide
      omega)

def pngCrc32Go (crc : Nat) : List Nat → Nat
  | [] => crc
  | b :: bs => pngCrc32Go (pngCrc32Byte crc b) bs

theorem pngCrc32Go_lt (bs : List Nat) :
    ∀ crc : Nat, crc < 4294967296 → pngCrc32Go crc bs < 4294967296 := by
  induction bs with
  | nil => intro crc hc; exact hc
  | cons b bs ih =>
      intro crc hc
      exact ih _ (pngCrc32Byte_lt crc b hc)

theorem pngCrc32Go_append (bs1 bs2 : List Nat) (crc : Nat) :
    pngCrc32Go crc (bs1 ++ bs2) = pngCrc32Go (pngCrc32Go crc bs1) bs2 := by
  induction bs1 generalizing crc with
  | nil => rfl
  | cons b bs ih =>
      simp only [List.cons_append, pngCrc32Go]
      exact ih (pngCrc32Byte crc b)

def pngCrc32 (bs : List Nat) : Nat :=
  pngCrc32Go 4294967295 bs ^^^ 4294967295

theorem pngCrc32_lt (bs : List Nat) : pngCrc32 bs < 4294967296 := by
  unfold pngCrc32
  exact Nat.xor_lt_two_pow (n := 32)
    (pngCrc32Go_lt bs 4294967295 (by decide)) (by decide)

theorem pngXorMask (x : Nat) : x ^^^ 4294967295 ^^^ 4294967295 = x := by
  rw [Nat.xor_assoc, Nat.xor_self, Nat.xor_zero]

theorem pngCrc32_append (bs1 bs2 : List Nat) :
    pngCrc32 (bs1 ++ bs2) =
      pngCrc32Go (pngCrc32 bs1 ^^^ 4294967295) bs2 ^^^ 4294967295 := by
  unfold pngCrc32
  rw [pngCrc32Go_append, pngXorMask]

theorem pngCrc32_nil : pngCrc32 [] = 0 := by
  unfold pngCrc32 pngCrc32Go
  exact Nat.xor_self 4294967295

set_option maxRecDepth 1000000 in
theorem pngCrc32_examples :
    pngCrc32 [] = 0 ∧
      pngCrc32 [0] = 3523407757 ∧
      pngCrc32 [49, 50, 51, 52, 53, 54, 55, 56, 57] = 3421780262 ∧
      pngCrc32 [73, 69, 78, 68] = 2923585666 := by
  decide

theorem pngCrc32_mod (bs : List Nat) : pngCrc32 bs % 4294967296 = pngCrc32 bs :=
  Nat.mod_eq_of_lt (pngCrc32_lt bs)

theorem pngChunkEncode_crc_field (kind content : List Nat) :
    u32BeAt (pngChunkEncode pngCrc32 kind content) (4 + (kind ++ content).length) =
      pngCrc32 (kind ++ content) := by
  rw [u32BeAt_pngChunk_crc, pngCrc32_mod]

theorem pngChunkEncode_crc_matches (kind content : List Nat) :
    (u32BeAt (pngChunkEncode pngCrc32 kind content) (4 + (kind ++ content).length) ==
      pngCrc32 (kind ++ content)) = true := by
  rw [pngChunkEncode_crc_field]
  simp

def pngAdlerStep (st : Nat × Nat) (x : Nat) : Nat × Nat :=
  let a := (st.1 + (x &&& 255)) % 65521
  (a, (st.2 + a) % 65521)

def pngAdlerGo (st : Nat × Nat) : List Nat → Nat × Nat
  | [] => st
  | x :: xs => pngAdlerGo (pngAdlerStep st x) xs

def pngAdlerState (bs : List Nat) : Nat × Nat := pngAdlerGo (1, 0) bs

def pngAdler32 (bs : List Nat) : Nat :=
  let st := pngAdlerState bs
  (st.2 <<< 16) ||| st.1

theorem pngAdlerStep_bounds (st : Nat × Nat) (x : Nat) :
    (pngAdlerStep st x).1 < 65521 ∧ (pngAdlerStep st x).2 < 65521 := by
  unfold pngAdlerStep
  constructor
  · exact Nat.mod_lt _ (by decide)
  · exact Nat.mod_lt _ (by decide)

theorem pngAdlerGo_bounds (bs : List Nat) :
    ∀ st : Nat × Nat, st.1 < 65521 → st.2 < 65521 →
      (pngAdlerGo st bs).1 < 65521 ∧ (pngAdlerGo st bs).2 < 65521 := by
  induction bs with
  | nil => intro st h1 h2; exact ⟨h1, h2⟩
  | cons x xs ih =>
      intro st h1 h2
      have hs := pngAdlerStep_bounds st x
      exact ih _ hs.1 hs.2

theorem pngAdlerGo_append (st : Nat × Nat) (bs1 bs2 : List Nat) :
    pngAdlerGo st (bs1 ++ bs2) = pngAdlerGo (pngAdlerGo st bs1) bs2 := by
  induction bs1 generalizing st with
  | nil => rfl
  | cons x xs ih => simp only [List.cons_append, pngAdlerGo, ih]

theorem pngAdlerState_bounds (bs : List Nat) :
    (pngAdlerState bs).1 < 65521 ∧ (pngAdlerState bs).2 < 65521 :=
  pngAdlerGo_bounds bs (1, 0) (by decide) (by decide)

theorem pngAdler_or_eq (a b : Nat) (ha : a < 65536) :
    (b <<< 16) ||| a = b * 65536 + a := by
  have h2 : a < 2 ^ 16 := by
    have hp : (2 : Nat) ^ 16 = 65536 := by decide
    omega
  have hsh := Nat.shiftLeft_add_eq_or_of_lt (i := 16) h2 b
  have hp : (2 : Nat) ^ 16 = 65536 := by decide
  calc
    (b <<< 16) ||| a = (b <<< 16) + a := hsh.symm
    _ = b * 65536 + a := by rw [Nat.shiftLeft_eq, hp]

theorem pngAdler32_eq_sum (bs : List Nat) :
    pngAdler32 bs = (pngAdlerState bs).2 * 65536 + (pngAdlerState bs).1 := by
  unfold pngAdler32
  have hb := pngAdlerState_bounds bs
  have ha : (pngAdlerState bs).1 < 65536 := by omega
  exact pngAdler_or_eq (pngAdlerState bs).1 (pngAdlerState bs).2 ha

theorem pngAdler32_lt (bs : List Nat) : pngAdler32 bs < 4294967296 := by
  rw [pngAdler32_eq_sum]
  have hb := pngAdlerState_bounds bs
  omega

theorem pngAdler32_nil : pngAdler32 [] = 1 := by
  unfold pngAdler32 pngAdlerState pngAdlerGo
  decide

theorem pngAdler32_examples :
    pngAdler32 [] = 1 ∧
      pngAdler32 [49, 50, 51, 52, 53, 54, 55, 56, 57] = 152961502 := by
  decide

theorem pngAdler32_mod (bs : List Nat) :
    pngAdler32 bs % 4294967296 = pngAdler32 bs :=
  Nat.mod_eq_of_lt (pngAdler32_lt bs)

def pngZlibFlevel (level : Nat) : Nat :=
  if level = 0 then 0
  else if level ≤ 3 then 1
  else if 7 ≤ level then 3
  else 2

theorem pngZlibFlevel_values (level : Nat) :
    pngZlibFlevel level = 0 ∨ pngZlibFlevel level = 1 ∨
      pngZlibFlevel level = 2 ∨ pngZlibFlevel level = 3 := by
  unfold pngZlibFlevel
  by_cases h0 : level = 0
  · simp [h0]
  · by_cases h3 : level ≤ 3
    · simp [h0, h3]
    · by_cases h7 : 7 ≤ level
      · simp [h0, h3, h7]
      · simp [h0, h3, h7]

def pngZlibFlgAt (fl : Nat) : Nat :=
  let flg0 := fl <<< 6
  let r := (120 * 256 + flg0) % 31
  if r = 0 then flg0 else flg0 + (31 - r)

def pngZlibFlg (level : Nat) : Nat := pngZlibFlgAt (pngZlibFlevel level)

theorem pngZlibFlgAt_values (fl : Nat) (h : fl = 0 ∨ fl = 1 ∨ fl = 2 ∨ fl = 3) :
    pngZlibFlgAt fl = 1 ∨ pngZlibFlgAt fl = 94 ∨
      pngZlibFlgAt fl = 156 ∨ pngZlibFlgAt fl = 218 := by
  rcases h with rfl | rfl | rfl | rfl <;> decide

theorem pngZlibFlg_values (level : Nat) :
    pngZlibFlg level = 1 ∨ pngZlibFlg level = 94 ∨
      pngZlibFlg level = 156 ∨ pngZlibFlg level = 218 :=
  pngZlibFlgAt_values _ (pngZlibFlevel_values level)

theorem pngZlibFlg_lt256 (level : Nat) : pngZlibFlg level < 256 := by
  rcases pngZlibFlg_values level with h | h | h | h <;> rw [h] <;> decide

theorem pngZlibFlg_mod31 (level : Nat) :
    (120 * 256 + pngZlibFlg level) % 31 = 0 := by
  rcases pngZlibFlg_values level with h | h | h | h <;> rw [h] <;> decide

theorem pngZlibFlg_preset_clear (level : Nat) :
    pngZlibFlg level &&& 32 = 0 := by
  rcases pngZlibFlg_values level with h | h | h | h <;> rw [h] <;> decide

def pngZlibHeaderOk (cmf flg : Nat) : Bool :=
  (cmf &&& 15 == 8) && decide (((cmf >>> 4) &&& 15) ≤ 7) &&
    ((cmf * 256 + flg) % 31 == 0) && ((flg &&& 32) == 0) &&
    decide (flg < 256)

theorem pngZlibHeaderOk_iff (cmf flg : Nat) :
    pngZlibHeaderOk cmf flg = true ↔
      cmf &&& 15 = 8 ∧ ((cmf >>> 4) &&& 15) ≤ 7 ∧
        (cmf * 256 + flg) % 31 = 0 ∧ flg &&& 32 = 0 ∧ flg < 256 := by
  unfold pngZlibHeaderOk
  simp only [Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩
    exact ⟨h1, h2, h3, h4, h5⟩
  · rintro ⟨h1, h2, h3, h4, h5⟩
    exact ⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩

theorem pngZlibCompressHeaderOk (level : Nat) :
    pngZlibHeaderOk 120 (pngZlibFlg level) = true := by
  rw [pngZlibHeaderOk_iff]
  exact ⟨by decide, by decide, pngZlibFlg_mod31 level,
    pngZlibFlg_preset_clear level, pngZlibFlg_lt256 level⟩

theorem pngZlibHeaderOk_rejects_method : pngZlibHeaderOk 121 1 = false := by decide
theorem pngZlibHeaderOk_rejects_window : pngZlibHeaderOk 136 1 = false := by decide
theorem pngZlibHeaderOk_rejects_check : pngZlibHeaderOk 120 2 = false := by decide
theorem pngZlibHeaderOk_rejects_preset : pngZlibHeaderOk 120 32 = false := by decide

def pngZlibStream (level : Nat) (data raw : List Nat) : List Nat :=
  [120, pngZlibFlg level] ++ (raw ++ appendU32Be [] (pngAdler32 data))

theorem pngZlibStream_length (level : Nat) (data raw : List Nat) :
    (pngZlibStream level data raw).length = raw.length + 6 := by
  unfold pngZlibStream
  simp [appendU32Be, List.length_append]

theorem pngZlibStream_header (level : Nat) (data raw : List Nat) :
    byteAt (pngZlibStream level data raw) 0 = 120 ∧
    byteAt (pngZlibStream level data raw) 1 = pngZlibFlg level := by
  unfold pngZlibStream
  have h := byteAt_append_left_img [120, pngZlibFlg level]
    (raw ++ appendU32Be [] (pngAdler32 data))
  constructor
  · rw [h 0 (by simp)]
    simp [byteAt, List.getD_cons_zero]
  · rw [h 1 (by simp), byteAt_cons_succ_img]
    show pngZlibFlg level % 256 = pngZlibFlg level
    exact Nat.mod_eq_of_lt (pngZlibFlg_lt256 level)

theorem pngZlibStream_header_ok (level : Nat) (data raw : List Nat) :
    pngZlibHeaderOk (byteAt (pngZlibStream level data raw) 0)
      (byteAt (pngZlibStream level data raw) 1) = true := by
  have h := pngZlibStream_header level data raw
  rw [h.1, h.2]
  exact pngZlibCompressHeaderOk level

theorem pngZlibStream_trailer (level : Nat) (data raw : List Nat) :
    u32BeAt (pngZlibStream level data raw) (2 + raw.length) = pngAdler32 data := by
  unfold pngZlibStream
  have h1 := u32BeAt_append_right_img [120, pngZlibFlg level]
    (raw ++ appendU32Be [] (pngAdler32 data)) raw.length
  have h2 : u32BeAt (raw ++ appendU32Be [] (pngAdler32 data)) raw.length =
      u32BeAt (appendU32Be [] (pngAdler32 data)) 0 := by
    simpa using u32BeAt_append_right_img raw (appendU32Be [] (pngAdler32 data)) 0
  have h3 := u32BeAt_appendU32Be [] (pngAdler32 data)
  have e : 2 + raw.length = [120, pngZlibFlg level].length + raw.length := by
    simp only [List.length_cons, List.length_nil]
  rw [e, h1, h2]
  have h3' : u32BeAt (appendU32Be [] (pngAdler32 data)) 0 = pngAdler32 data % 4294967296 := by
    simpa using h3
  rw [h3', pngAdler32_mod]

theorem pngZlibStream_body (level : Nat) (data raw : List Nat) :
    ((pngZlibStream level data raw).drop 2).take raw.length = raw := by
  unfold pngZlibStream
  have hdrop : ([120, pngZlibFlg level] ++ (raw ++ appendU32Be [] (pngAdler32 data))).drop 2
      = raw ++ appendU32Be [] (pngAdler32 data) := by
    rfl
  rw [hdrop, List.take_append_of_le_length (Nat.le_refl _), List.take_of_length_le (Nat.le_refl _)]

theorem pngZlibStream_len_ok (level : Nat) (data raw : List Nat) :
    6 ≤ (pngZlibStream level data raw).length := by
  rw [pngZlibStream_length]
  omega

/-- Chunk field extraction mirroring `image_png_parse` (`image.x:560-720`). -/
def pngChunkKindAt (data : List Nat) (pos : Nat) : List Nat :=
  pngRawFrom data (pos + 4) 4
def pngChunkContentAt (data : List Nat) (pos len : Nat) : List Nat :=
  pngRawFrom data (pos + 8) len
def pngChunkCrcAt (data : List Nat) (pos len : Nat) : Nat :=
  u32BeAt data (pos + 8 + len)
def pngChunkNext (pos len : Nat) : Nat := pos + 12 + len
def pngChunkFit (data : List Nat) (pos : Nat) : Bool :=
  decide (pos + 12 + u32BeAt data pos ≤ data.length)
def pngChunkCrcGood (data : List Nat) (pos : Nat) : Bool :=
  pngChunkCrcAt data pos (u32BeAt data pos) ==
    pngCrc32 (pngChunkKindAt data pos ++ pngChunkContentAt data pos (u32BeAt data pos))

theorem pngRawFrom_append_left (a b : List Nat) (hbytes : ∀ x ∈ a, x < 256) :
    pngRawFrom (a ++ b) 0 a.length = a := by
  induction a with
  | nil => rfl
  | cons x xs ih =>
      have hx : x < 256 := hbytes x (by simp)
      have hrest : ∀ y ∈ xs, y < 256 := by intro y hy; exact hbytes y (by simp [hy])
      show pngRawFrom (x :: (xs ++ b)) 0 (xs.length + 1) = x :: xs
      show byteAt (x :: (xs ++ b)) 0 :: pngRawFrom (x :: (xs ++ b)) 1 xs.length = x :: xs
      rw [byteAt_cons_zero_img, Nat.mod_eq_of_lt hx]
      rw [pngRawFrom_shift_cons x (xs ++ b) 0 xs.length]
      rw [ih hrest]

theorem pngRawFrom_drop_append (a b : List Nat) (off n : Nat) :
    pngRawFrom (a ++ b) (a.length + off) n = pngRawFrom b off n := by
  induction a generalizing off with
  | nil => simp
  | cons x xs ih =>
      show pngRawFrom (x :: (xs ++ b)) (xs.length + 1 + off) n = pngRawFrom b off n
      have h : xs.length + 1 + off = (xs.length + off) + 1 := by omega
      rw [h, pngRawFrom_shift_cons x (xs ++ b) (xs.length + off) n]
      exact ih off

theorem pngRawFrom_drop_left (a b : List Nat) (n : Nat) :
    pngRawFrom (a ++ b) a.length n = pngRawFrom b 0 n := by
  have h := pngRawFrom_drop_append a b 0 n
  simpa using h

theorem pngChunkKindAt_length (data : List Nat) (pos : Nat) :
    (pngChunkKindAt data pos).length = 4 :=
  pngRawFrom_length data _ 4

theorem pngChunkKindAt_get (data : List Nat) (pos i : Nat) (hi : i < 4) :
    byteAt (pngChunkKindAt data pos) i = byteAt data (pos + 4 + i) := by
  unfold pngChunkKindAt
  exact pngRawFrom_getD data (pos + 4) 4 i hi

theorem pngChunkFit_iff (data : List Nat) (pos : Nat) :
    pngChunkFit data pos = true ↔ pos + 12 + u32BeAt data pos ≤ data.length := by
  unfold pngChunkFit
  simp only [decide_eq_true_eq]

theorem pngChunkFit_progress (data : List Nat) (pos : Nat)
    (h : pngChunkFit data pos = true) :
    pos < pngChunkNext pos (u32BeAt data pos) ∧
      pngChunkNext pos (u32BeAt data pos) ≤ data.length := by
  rw [pngChunkFit_iff] at h
  unfold pngChunkNext
  omega

theorem pngChunkCrcGood_iff (data : List Nat) (pos : Nat) :
    pngChunkCrcGood data pos = true ↔
      pngChunkCrcAt data pos (u32BeAt data pos) =
        pngCrc32 (pngChunkKindAt data pos ++
          pngChunkContentAt data pos (u32BeAt data pos)) := by
  unfold pngChunkCrcGood
  simp

/-- Decoding a canonical 4-byte-kind chunk with content shorter than 2^32
    placed after any prefix: length, kind, content and CRC fields round-trip,
    fit holds and the CRC check passes. -/
theorem pngChunkDecode_canonical (kind content pre : List Nat)
    (hk : ∀ x ∈ kind, x < 256) (hc : ∀ x ∈ content, x < 256)
    (hk4 : kind.length = 4) (hclen : content.length < 4294967296) :
    let d := pre ++ pngChunkEncode pngCrc32 kind content
    u32BeAt d pre.length = content.length ∧
      pngChunkKindAt d pre.length = kind ∧
      pngChunkContentAt d pre.length (u32BeAt d pre.length) = content ∧
      pngChunkCrcAt d pre.length (u32BeAt d pre.length) = pngCrc32 (kind ++ content) ∧
      pngChunkFit d pre.length = true ∧ pngChunkCrcGood d pre.length = true := by
  intro d
  have henc : pngChunkEncode pngCrc32 kind content =
      appendU32Be [] content.length ++
        ((kind ++ content) ++ appendU32Be [] (pngCrc32 (kind ++ content))) := rfl
  have hprelen : (appendU32Be [] content.length).length = 4 := by simp [appendU32Be]
  have hsplit : d = (pre ++ appendU32Be [] content.length ++ kind) ++
      (content ++ appendU32Be [] (pngCrc32 (kind ++ content))) := by
    unfold d
    rw [henc]
    simp only [List.append_assoc]
  have hlen : u32BeAt d pre.length = content.length := by
    unfold d
    rw [henc]
    simp only [List.append_assoc]
    have h : u32BeAt (pre ++ (appendU32Be [] content.length ++
        (kind ++ (content ++ appendU32Be [] (pngCrc32 (kind ++ content)))))) pre.length =
        u32BeAt (appendU32Be [] content.length ++
          (kind ++ (content ++ appendU32Be [] (pngCrc32 (kind ++ content))))) 0 := by
      simpa using u32BeAt_append_right_img pre
        (appendU32Be [] content.length ++
          (kind ++ (content ++ appendU32Be [] (pngCrc32 (kind ++ content))))) 0
    rw [h]
    have hc : u32BeAt (appendU32Be [] content.length ++
        (kind ++ (content ++ appendU32Be [] (pngCrc32 (kind ++ content))))) 0 =
        u32BeAt (appendU32Be [] content.length) 0 :=
      u32BeAt_append_left_img (appendU32Be [] content.length)
        (kind ++ (content ++ appendU32Be [] (pngCrc32 (kind ++ content)))) 0
        (by rw [hprelen]; decide)
    rw [hc]
    have hb : u32BeAt (appendU32Be [] content.length) 0 = content.length % 4294967296 := by
      simpa using u32BeAt_appendU32Be [] content.length
    rw [hb, Nat.mod_eq_of_lt hclen]
  have hkind : pngChunkKindAt d pre.length = kind := by
    unfold pngChunkKindAt
    have hprefix : d = (pre ++ appendU32Be [] content.length) ++
        (kind ++ (content ++ appendU32Be [] (pngCrc32 (kind ++ content)))) := by
      rw [hsplit]
      simp only [List.append_assoc]
    rw [hprefix]
    have hmid : pre.length + 4 = (pre ++ appendU32Be [] content.length).length := by
      simp [List.length_append, hprelen]
    rw [hmid, pngRawFrom_drop_left, ← hk4]
    exact pngRawFrom_append_left kind
      (content ++ appendU32Be [] (pngCrc32 (kind ++ content))) hk
  have hcontent : pngChunkContentAt d pre.length (u32BeAt d pre.length) = content := by
    unfold pngChunkContentAt
    rw [hlen, hsplit]
    have hbase : (pre ++ appendU32Be [] content.length ++ kind).length = pre.length + 8 := by
      simp [List.length_append, hprelen, hk4]
    rw [← hbase, pngRawFrom_drop_left]
    exact pngRawFrom_append_left content
      (appendU32Be [] (pngCrc32 (kind ++ content))) hc
  have hcrc : pngChunkCrcAt d pre.length (u32BeAt d pre.length) = pngCrc32 (kind ++ content) := by
    unfold pngChunkCrcAt
    rw [hlen]
    have harr : d = (pre ++ appendU32Be [] content.length ++ kind ++ content) ++
        appendU32Be [] (pngCrc32 (kind ++ content)) := by
      rw [hsplit]
      simp only [List.append_assoc]
    rw [harr]
    have hbefore : (pre ++ appendU32Be [] content.length ++ kind ++ content).length =
        pre.length + 8 + content.length := by
      simp only [List.length_append, hprelen, hk4]
    have h := u32BeAt_appendU32Be
      (pre ++ appendU32Be [] content.length ++ kind ++ content)
      (pngCrc32 (kind ++ content))
    have hgoal : (pre ++ appendU32Be [] content.length ++ kind ++ content) ++
        appendU32Be [] (pngCrc32 (kind ++ content)) =
        appendU32Be (pre ++ appendU32Be [] content.length ++ kind ++ content)
          (pngCrc32 (kind ++ content)) := rfl
    rw [hgoal, ← hbefore]
    rw [h, Nat.mod_eq_of_lt (pngCrc32_lt (kind ++ content))]
  have hfit : pngChunkFit d pre.length = true := by
    rw [pngChunkFit_iff, hlen]
    have hd : d.length = pre.length + (kind.length + content.length + 8) := by
      unfold d; rw [List.length_append, pngChunkEncode_length]
    rw [hd, hk4]
    omega
  refine ⟨hlen, hkind, ?_, ?_, hfit, ?_⟩
  · show pngChunkContentAt d pre.length (u32BeAt d pre.length) = content
    exact hcontent
  · show pngChunkCrcAt d pre.length (u32BeAt d pre.length) = pngCrc32 (kind ++ content)
    exact hcrc
  · rw [pngChunkCrcGood_iff]
    show pngChunkCrcAt d pre.length (u32BeAt d pre.length) =
      pngCrc32 (pngChunkKindAt d pre.length ++
        pngChunkContentAt d pre.length (u32BeAt d pre.length))
    rw [hcrc, hkind, hcontent]

/-! ## Adaptive PNG filter cost selection and row encode/decode loops

    Models `image_png_filter_cost`, `image_png_append_filtered_row`,
    `image_png_unfilter_rows`, `image_png_read_sample` and
    `image_png_make_row` (`image.x:387-505, 1065-1125`). -/

/-- Residual cost contribution of one byte (`image_png_filter_cost`,
    `image.x:433-434`). -/
def pngCostTerm (residual : Nat) : Nat :=
  if residual < 128 then residual else 256 - residual

theorem pngCostTerm_le (r : Nat) (hr : r < 256) : pngCostTerm r ≤ 128 := by
  unfold pngCostTerm
  split <;> omega

theorem pngCostTerm_zero : pngCostTerm 0 = 0 := by decide

theorem pngCostTerm_nonneg (r : Nat) : 0 ≤ pngCostTerm r := Nat.zero_le _

theorem pngCostTerm_range (r : Nat) (hr : r < 256) :
    pngCostTerm r < 256 ∧ pngCostTerm r ≤ 128 := by
  unfold pngCostTerm
  split <;> omega

/-- Cost contribution at position `x` under filter `f` with the same
    neighbour rules as `image_png_filter_cost` / `image_png_unfilter_rows`. -/
def pngFilterCostRow (f bpp : Nat) (prev row : List Nat) (x : Nat) : Nat :=
  let value := byteAt row x
  let left := if bpp ≤ x then byteAt row (x - bpp) else 0
  let up := if x < prev.length then byteAt prev x else 0
  let upleft := if x < prev.length ∧ bpp ≤ x then byteAt prev (x - bpp) else 0
  pngCostTerm (pngFilterResidual value (pngFilterPredictor f left up upleft))

theorem pngFilterCostRow_le (f bpp : Nat) (prev row : List Nat) (x : Nat) :
    pngFilterCostRow f bpp prev row x ≤ 128 :=
  pngCostTerm_le _ (pngFilterResidual_lt256 _ _)

def pngFilterCost (f bpp : Nat) (prev row : List Nat) : Nat :=
  (List.range row.length).foldl (fun acc x => acc + pngFilterCostRow f bpp prev row x) 0

theorem pngFilterCost_fold_range (f bpp : Nat) (prev row : List Nat) (n : Nat) :
    (List.range n).foldl (fun acc x => acc + pngFilterCostRow f bpp prev row x) 0 =
      (List.range n).foldl (fun acc x => acc + pngFilterCostRow f bpp prev row x) 0 := rfl

theorem pngFilterCost_le (f bpp : Nat) (prev row : List Nat) :
    pngFilterCost f bpp prev row ≤ 128 * row.length := by
  unfold pngFilterCost
  have hfold : ∀ (l : List Nat) (acc : Nat),
      (l.foldl (fun a x => a + pngFilterCostRow f bpp prev row x) acc) =
        acc + (l.map (fun x => pngFilterCostRow f bpp prev row x)).sum := by
    intro l
    induction l with
    | nil => intro acc; rfl
    | cons a rest ih =>
        intro acc
        simp only [List.foldl_cons, List.map_cons, List.sum_cons]
        rw [ih (acc + pngFilterCostRow f bpp prev row a)]
        omega
  rw [hfold (List.range row.length) 0, Nat.zero_add]
  have hsumle : ∀ l : List Nat,
      (l.map (fun x => pngFilterCostRow f bpp prev row x)).sum ≤ 128 * l.length := by
    intro l
    induction l with
    | nil => simp
    | cons a rest ih =>
        simp only [List.map_cons, List.sum_cons, List.length_cons]
        have h1 := pngFilterCostRow_le f bpp prev row a
        omega
  simpa [List.length_range] using hsumle (List.range row.length)

/-- One adaptive selection step (`image_png_append_filtered_row`,
    `image.x:438-450`): compare this filter's cost against the running best,
    replacing only on a *strict* improvement. -/
def pngChooseStep (cost : Nat → Nat) (f bestCost bestF : Nat) : Nat × Nat :=
  if cost f < bestCost then (cost f, f) else (bestCost, bestF)

/-- Adaptive scan over `fuel` candidate filters starting at index `f`. -/
def pngChooseAux (cost : Nat → Nat) : Nat → Nat → Nat → Nat → Nat × Nat
  | 0, _, bestCost, bestF => (bestCost, bestF)
  | fuel + 1, f, bestCost, bestF =>
      pngChooseAux cost fuel (f + 1)
        (pngChooseStep cost f bestCost bestF).1
        (pngChooseStep cost f bestCost bestF).2

/-- The source scan `best = 0; for f in 1..4` starting from filter 0. -/
def pngAdaptiveChoice (cost : Nat → Nat) : Nat × Nat :=
  pngChooseAux cost 4 1 (cost 0) 0

def pngChooseFilter (cost : Nat → Nat) : Nat := (pngAdaptiveChoice cost).2
def pngChooseCost (cost : Nat → Nat) : Nat := (pngAdaptiveChoice cost).1

/-- `image_png_filter_cost` at given row parameters. -/
def pngRowCost (bpp : Nat) (prev row : List Nat) (f : Nat) : Nat :=
  pngFilterCost f bpp prev row

theorem pngChooseStep_cost_le (cost : Nat → Nat) (f bestCost bestF : Nat) :
    (pngChooseStep cost f bestCost bestF).1 ≤ bestCost := by
  unfold pngChooseStep
  split <;> omega

theorem pngChooseStep_cost_val (cost : Nat → Nat) (f bestCost bestF : Nat) :
    (pngChooseStep cost f bestCost bestF).1 = cost f ∨
      (pngChooseStep cost f bestCost bestF).1 = bestCost := by
  unfold pngChooseStep
  split
  · exact Or.inl rfl
  · exact Or.inr rfl

theorem pngChooseStep_choice_val (cost : Nat → Nat) (f bestCost bestF : Nat) :
    (pngChooseStep cost f bestCost bestF).2 = f ∨
      (pngChooseStep cost f bestCost bestF).2 = bestF := by
  unfold pngChooseStep
  split
  · exact Or.inl rfl
  · exact Or.inr rfl

theorem pngChooseStep_choice_bounds (cost : Nat → Nat) (f bestCost bestF : Nat)
    (hlt : bestF < f) :
    bestF ≤ (pngChooseStep cost f bestCost bestF).2 ∧
      (pngChooseStep cost f bestCost bestF).2 < f + 1 := by
  by_cases hclt : cost f < bestCost
  · have hstep : pngChooseStep cost f bestCost bestF = (cost f, f) := by
      unfold pngChooseStep; rw [if_pos hclt]
    rw [hstep]; omega
  · have hstep : pngChooseStep cost f bestCost bestF = (bestCost, bestF) := by
      unfold pngChooseStep; rw [if_neg hclt]
    rw [hstep]; exact ⟨Nat.le_refl bestF, by omega⟩

theorem pngChooseStep_cost_choice (cost : Nat → Nat) (f bestCost bestF : Nat)
    (h : bestCost = cost bestF) :
    (pngChooseStep cost f bestCost bestF).1 =
      cost (pngChooseStep cost f bestCost bestF).2 := by
  unfold pngChooseStep
  split
  · rfl
  · exact h

theorem pngChooseStep_spec (cost : Nat → Nat) (f bestCost bestF : Nat)
    (hc : bestCost = cost bestF) (hlt : bestF < f)
    (hprev : ∀ j, j < f → bestCost ≤ cost j)
    (hfirst : ∀ j, j < bestF → bestCost < cost j) :
    (pngChooseStep cost f bestCost bestF).1 = cost (pngChooseStep cost f bestCost bestF).2 ∧
      (∀ j, j < f + 1 → (pngChooseStep cost f bestCost bestF).1 ≤ cost j) ∧
      (∀ j, j < (pngChooseStep cost f bestCost bestF).2 →
        (pngChooseStep cost f bestCost bestF).1 < cost j) := by
  by_cases hclt : cost f < bestCost
  · have hstep : pngChooseStep cost f bestCost bestF = (cost f, f) := by
      unfold pngChooseStep; rw [if_pos hclt]
    rw [hstep]
    refine ⟨rfl, ?_, ?_⟩
    · intro j hj
      by_cases hjf : j = f
      · subst hjf; omega
      · have hle := hprev j (by omega); omega
    · intro j hj
      by_cases hjb : j < bestF
      · have h1 := hfirst j hjb; omega
      · have h1 := hprev j hj; omega
  · have hstep : pngChooseStep cost f bestCost bestF = (bestCost, bestF) := by
      unfold pngChooseStep; rw [if_neg hclt]
    rw [hstep]
    refine ⟨hc, ?_, ?_⟩
    · intro j hj
      by_cases hjf : j = f
      · subst hjf; omega
      · exact hprev j (by omega)
    · intro j hj
      exact hfirst j (by omega)

theorem pngChooseAux_cost_choice (cost : Nat → Nat) (fuel f bestCost bestF : Nat)
    (h : bestCost = cost bestF) :
    (pngChooseAux cost fuel f bestCost bestF).1 =
      cost (pngChooseAux cost fuel f bestCost bestF).2 := by
  induction fuel generalizing f bestCost bestF with
  | zero => exact h
  | succ fuel ih =>
      unfold pngChooseAux
      exact ih (f + 1) _ _ (pngChooseStep_cost_choice cost f bestCost bestF h)

theorem pngChooseAux_cost_le (cost : Nat → Nat) (fuel f bestCost bestF : Nat) :
    (pngChooseAux cost fuel f bestCost bestF).1 ≤ bestCost := by
  induction fuel generalizing f bestCost bestF with
  | zero => exact Nat.le_refl bestCost
  | succ fuel ih =>
      unfold pngChooseAux
      exact Nat.le_trans (ih (f + 1) _ _) (pngChooseStep_cost_le cost f bestCost bestF)

theorem pngChooseAux_min (cost : Nat → Nat) (fuel f bestCost bestF : Nat) :
    (pngChooseAux cost fuel f bestCost bestF).1 ≤ bestCost ∧
      ∀ j, f ≤ j → j < f + fuel →
        (pngChooseAux cost fuel f bestCost bestF).1 ≤ cost j := by
  induction fuel generalizing f bestCost bestF with
  | zero =>
      constructor
      · exact Nat.le_refl bestCost
      · intro j h1 h2; omega
  | succ fuel ih =>
      unfold pngChooseAux
      have hle := pngChooseStep_cost_le cost f bestCost bestF
      have hih := ih (f + 1) (pngChooseStep cost f bestCost bestF).1
        (pngChooseStep cost f bestCost bestF).2
      constructor
      · exact Nat.le_trans hih.1 hle
      · intro j hj1 hj2
        by_cases hjf : j = f
        · rw [hjf]
          have hstep_f : (pngChooseStep cost f bestCost bestF).1 ≤ cost f := by
            unfold pngChooseStep
            split <;> omega
          exact Nat.le_trans hih.1 hstep_f
        · have h2 : f + 1 ≤ j := by omega
          exact hih.2 j h2 (by omega)

theorem pngChooseAux_val (cost : Nat → Nat) (fuel f bestCost bestF : Nat) :
    (pngChooseAux cost fuel f bestCost bestF).1 = bestCost ∨
      ∃ j, f ≤ j ∧ j < f + fuel ∧
        (pngChooseAux cost fuel f bestCost bestF).1 = cost j := by
  induction fuel generalizing f bestCost bestF with
  | zero => exact Or.inl rfl
  | succ fuel ih =>
      unfold pngChooseAux
      have hih := ih (f + 1) (pngChooseStep cost f bestCost bestF).1
        (pngChooseStep cost f bestCost bestF).2
      rcases hih with h | ⟨j, hj1, hj2, hj3⟩
      · rcases pngChooseStep_cost_val cost f bestCost bestF with hv | hv
        · exact Or.inr ⟨f, by omega, by omega, by rw [h, hv]⟩
        · exact Or.inl (by rw [h, hv])
      · exact Or.inr ⟨j, by omega, by omega, hj3⟩

theorem pngChooseAux_choice_range (cost : Nat → Nat) (fuel f bestCost bestF : Nat)
    (hlt : bestF < f) :
    (pngChooseAux cost fuel f bestCost bestF).2 = bestF ∨
      (f ≤ (pngChooseAux cost fuel f bestCost bestF).2 ∧
        (pngChooseAux cost fuel f bestCost bestF).2 < f + fuel) := by
  induction fuel generalizing f bestCost bestF with
  | zero => exact Or.inl rfl
  | succ fuel ih =>
      unfold pngChooseAux
      have hstep_bounds := pngChooseStep_choice_bounds cost f bestCost bestF hlt
      have hih := ih (f + 1) (pngChooseStep cost f bestCost bestF).1
        (pngChooseStep cost f bestCost bestF).2
        (by omega : (pngChooseStep cost f bestCost bestF).2 < f + 1)
      rcases hih with h | ⟨h1, h2⟩
      · rcases pngChooseStep_choice_val cost f bestCost bestF with hv | hv
        · right
          rw [h, hv]
          exact ⟨by omega, by omega⟩
        · left
          rw [h, hv]
      · right
        exact ⟨by omega, by omega⟩

theorem pngAdaptiveChoice_cost_choice (cost : Nat → Nat) :
    pngChooseCost cost = cost (pngChooseFilter cost) :=
  pngChooseAux_cost_choice cost 4 1 (cost 0) 0 rfl

theorem pngChooseFilter_range (cost : Nat → Nat) :
    pngChooseFilter cost ≤ 4 := by
  unfold pngChooseFilter pngAdaptiveChoice
  have hr := pngChooseAux_choice_range cost 4 1 (cost 0) 0 (by omega)
  rcases hr with h | ⟨h1, h2⟩
  · rw [h]; omega
  · omega

theorem pngChooseFilter_mem (cost : Nat → Nat) :
    pngChooseFilter cost = 0 ∨ (1 ≤ pngChooseFilter cost ∧ pngChooseFilter cost ≤ 4) := by
  unfold pngChooseFilter pngAdaptiveChoice
  have hr := pngChooseAux_choice_range cost 4 1 (cost 0) 0 (by omega)
  rcases hr with h | ⟨h1, h2⟩
  · left; exact h
  · right; omega

theorem pngChooseCost_le_all (cost : Nat → Nat) (j : Nat) (hj : j ≤ 4) :
    pngChooseCost cost ≤ cost j := by
  unfold pngChooseCost pngAdaptiveChoice
  have hmin := pngChooseAux_min cost 4 1 (cost 0) 0
  by_cases h0 : j = 0
  · subst j
    exact hmin.1
  · exact hmin.2 j (by omega) (by omega)

theorem pngChooseCost_le_cost0 (cost : Nat → Nat) :
    pngChooseCost cost ≤ cost 0 :=
  pngChooseCost_le_all cost 0 (by decide)

theorem pngChooseAux_first_min (cost : Nat → Nat) (fuel f bestCost bestF : Nat)
    (hc : bestCost = cost bestF) (hlt : bestF < f)
    (hprev : ∀ j, j < f → bestCost ≤ cost j)
    (hfirst : ∀ j, j < bestF → bestCost < cost j) :
    (pngChooseAux cost fuel f bestCost bestF).1 = cost (pngChooseAux cost fuel f bestCost bestF).2 ∧
      (∀ j, j < f + fuel → (pngChooseAux cost fuel f bestCost bestF).1 ≤ cost j) ∧
      (∀ j, j < (pngChooseAux cost fuel f bestCost bestF).2 →
        (pngChooseAux cost fuel f bestCost bestF).1 < cost j) := by
  induction fuel generalizing f bestCost bestF with
  | zero => exact ⟨hc, hprev, hfirst⟩
  | succ fuel ih =>
      have hspec := pngChooseStep_spec cost f bestCost bestF hc hlt hprev hfirst
      have h := ih (f + 1) (pngChooseStep cost f bestCost bestF).1
        (pngChooseStep cost f bestCost bestF).2
        hspec.1
        (pngChooseStep_choice_bounds cost f bestCost bestF hlt).2
        (by intro j hj; exact hspec.2.1 j (by omega))
        hspec.2.2
      unfold pngChooseAux
      refine ⟨h.1, ?_, h.2.2⟩
      intro j hj
      exact h.2.1 j (by omega)

theorem pngChoose_first_min (cost : Nat → Nat) :
    pngChooseCost cost = cost (pngChooseFilter cost) ∧
      ∀ j, j < pngChooseFilter cost → pngChooseCost cost < cost j := by
  have hprev0 : ∀ j, j < 1 → cost 0 ≤ cost j := by
    intro j hj
    have h : j = 0 := by omega
    subst h
    exact Nat.le_refl _
  have hfirst0 : ∀ j, j < 0 → cost 0 < cost j := by intro j hj; omega
  have hmain := pngChooseAux_first_min cost 4 1 (cost 0) 0 rfl (by omega) hprev0 hfirst0
  refine ⟨?_, ?_⟩
  · unfold pngChooseCost pngChooseFilter pngAdaptiveChoice
    exact hmain.1
  · intro j hj
    have hj' : j < (pngAdaptiveChoice cost).2 := by simpa [pngChooseFilter] using hj
    unfold pngChooseCost pngAdaptiveChoice
    exact hmain.2.2 j hj' 

theorem pngChoose_tie_zero (cost : Nat → Nat)
    (hmin0 : ∀ j, j ≤ 4 → cost 0 ≤ cost j) :
    pngChooseFilter cost = 0 := by
  by_cases h0 : pngChooseFilter cost = 0
  · exact h0
  · have hle : pngChooseFilter cost ≤ 4 := pngChooseFilter_range cost
    have hgt : 0 < pngChooseFilter cost := by omega
    have hstrict := (pngChoose_first_min cost).2 0 hgt
    have hcost := (pngChoose_first_min cost).1
    have hmin := hmin0 (pngChooseFilter cost) hle
    omega

/-- Row encoding (`image_png_append_filtered_row`, `image.x:452-468`): the
    emitted bytes are the chosen filter byte followed by one residual per
    row byte. -/
def pngEncodeRowWith (chosen : Nat) (bpp : Nat) (prev row : List Nat) : List Nat :=
  chosen :: (List.range row.length).map (fun x =>
    let value := byteAt row x
    let left := if bpp ≤ x then byteAt row (x - bpp) else 0
    let up := if x < prev.length then byteAt prev x else 0
    let upleft := if x < prev.length ∧ bpp ≤ x then byteAt prev (x - bpp) else 0
    pngFilterResidual value (pngFilterPredictor chosen left up upleft))

def pngEncodeRow (mode : Int) (bpp : Nat) (prev row : List Nat) : List Nat :=
  if 0 ≤ mode ∧ mode ≤ 4 then
    pngEncodeRowWith mode.toNat bpp prev row
  else
    pngEncodeRowWith (pngChooseFilter (pngRowCost bpp prev row)) bpp prev row

theorem pngEncodeRowWith_length (chosen bpp : Nat) (prev row : List Nat) :
    (pngEncodeRowWith chosen bpp prev row).length = row.length + 1 := by
  unfold pngEncodeRowWith
  simp

theorem pngEncodeRowWith_head (chosen bpp : Nat) (prev row : List Nat)
    (hc : chosen < 256) :
    byteAt (pngEncodeRowWith chosen bpp prev row) 0 = chosen := by
  unfold pngEncodeRowWith byteAt
  simp [Nat.mod_eq_of_lt hc]

theorem pngEncodeRowWith_residuals_lt256 (chosen bpp : Nat) (prev row : List Nat)
    (hc : chosen < 256) (b : Nat) (hb : b ∈ pngEncodeRowWith chosen bpp prev row) :
    b < 256 := by
  unfold pngEncodeRowWith at hb
  simp only [List.mem_cons, List.mem_map, List.mem_range] at hb
  rcases hb with rfl | ⟨x, hx, rfl⟩
  · exact hc
  · exact pngFilterResidual_lt256 _ _

theorem pngEncodeRow_explicit (f : Nat) (hf : f ≤ 4) (bpp : Nat) (prev row : List Nat) :
    pngEncodeRow (f : Int) bpp prev row = pngEncodeRowWith f bpp prev row := by
  unfold pngEncodeRow
  have h1 : (0 : Int) ≤ (f : Int) := by omega
  have h2 : (f : Int) ≤ 4 := by omega
  rw [if_pos ⟨h1, h2⟩]
  rfl

theorem pngEncodeRow_adaptive (bpp : Nat) (prev row : List Nat) :
    pngEncodeRow (-1) bpp prev row =
      pngEncodeRowWith (pngChooseFilter (pngRowCost bpp prev row)) bpp prev row := by
  unfold pngEncodeRow
  have hnot : ¬ ((0 : Int) ≤ (-1) ∧ (-1) ≤ 4) := by decide
  rw [if_neg hnot]

theorem pngEncodeRow_adaptive_choice (bpp : Nat) (prev row : List Nat) :
    byteAt (pngEncodeRow (-1) bpp prev row) 0 =
      pngChooseFilter (pngRowCost bpp prev row) := by
  rw [pngEncodeRow_adaptive]
  apply pngEncodeRowWith_head
  have hr := pngChooseFilter_range (pngRowCost bpp prev row)
  omega

theorem pngEncodeRow_adaptive_optimal (bpp : Nat) (prev row : List Nat)
    (j : Nat) (hj : j ≤ 4) :
    pngFilterCost (pngChooseFilter (pngRowCost bpp prev row)) bpp prev row ≤
      pngFilterCost j bpp prev row := by
  have h := pngChooseCost_le_all (pngRowCost bpp prev row) j hj
  have hc := pngAdaptiveChoice_cost_choice (pngRowCost bpp prev row)
  unfold pngChooseCost at h hc
  rw [hc] at h
  exact h

theorem pngEncodeRow_adaptive_first_min (bpp : Nat) (prev row : List Nat)
    (j : Nat) (hj : j ≤ 4)
    (hle : j < pngChooseFilter (pngRowCost bpp prev row)) :
    pngFilterCost (pngChooseFilter (pngRowCost bpp prev row)) bpp prev row <
      pngFilterCost j bpp prev row := by
  have h := (pngChoose_first_min (pngRowCost bpp prev row)).2 j
  have hc := (pngChoose_first_min (pngRowCost bpp prev row)).1
  unfold pngChooseCost at h hc
  rw [hc] at h
  exact h hle

/-- Joint adaptive-filter law: minimum cost among filters 0..4 with the
    smallest-index tie break. -/
theorem pngChoose_filter_law (cost : Nat → Nat) :
    pngChooseCost cost = cost (pngChooseFilter cost) ∧
      (∀ j, j ≤ 4 → pngChooseCost cost ≤ cost j) ∧
      (∀ j, j < pngChooseFilter cost → pngChooseCost cost < cost j) :=
  ⟨(pngChoose_first_min cost).1, pngChooseCost_le_all cost, (pngChoose_first_min cost).2⟩

theorem pngEncodeRow_length (mode : Int) (bpp : Nat) (prev row : List Nat) :
    (pngEncodeRow mode bpp prev row).length = row.length + 1 := by
  unfold pngEncodeRow
  split
  · exact pngEncodeRowWith_length _ _ _ _
  · exact pngEncodeRowWith_length _ _ _ _

theorem pngEncodeRow_bytes_lt256 (mode : Int) (bpp : Nat) (prev row : List Nat)
    (b : Nat) (hb : b ∈ pngEncodeRow mode bpp prev row) : b < 256 := by
  unfold pngEncodeRow at hb
  by_cases hm : 0 ≤ mode ∧ mode ≤ 4
  · rw [if_pos hm] at hb
    exact pngEncodeRowWith_residuals_lt256 mode.toNat bpp prev row (by omega) b hb
  · rw [if_neg hm] at hb
    have hr : pngChooseFilter (pngRowCost bpp prev row) < 256 := by
      have := pngChooseFilter_range (pngRowCost bpp prev row)
      omega
    exact pngEncodeRowWith_residuals_lt256 _ bpp prev row hr b hb

theorem pngUnfilterRecon_of_filter (f value left up upleft : Nat) (hf : f ≤ 4)
    (out : Nat) (h : pngUnfilterByte f value left up upleft = some out) :
    pngUnfilterRecon f value left up upleft = out := by
  have hf' : f = 0 ∨ f = 1 ∨ f = 2 ∨ f = 3 ∨ f = 4 := by omega
  rcases hf' with rfl | rfl | rfl | rfl | rfl
  · rw [pngUnfilterByte_filter0] at h
    rw [Option.some.injEq] at h
    simp [pngUnfilterRecon, h]
  · rw [pngUnfilterByte_filter1] at h
    rw [Option.some.injEq] at h
    simp [pngUnfilterRecon, h]
  · rw [pngUnfilterByte_filter2] at h
    rw [Option.some.injEq] at h
    simp [pngUnfilterRecon, h]
  · rw [pngUnfilterByte_filter3] at h
    rw [Option.some.injEq] at h
    simp [pngUnfilterRecon, h]
  · rw [pngUnfilterByte_filter4] at h
    rw [Option.some.injEq] at h
    simp [pngUnfilterRecon, h]

/-- `byteAt` past the end of a list is zero. -/
theorem pngByteAt_ge (data : List Nat) (i : Nat) (hi : data.length ≤ i) :
    byteAt data i = 0 := by
  unfold byteAt
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_none hi]
  rfl

theorem pngByteAt_of_lt (data : List Nat) {i : Nat} (hi : i < data.length) :
    byteAt data i = data.getD i 0 % 256 := by
  unfold byteAt; rfl

/-- The residual byte emitted at column `x` by `pngEncodeRowWith` at filter
    `f` equals the filtered residual of the source row. -/
theorem pngEncodeRowWith_residual_getD (f bpp : Nat) (prev row : List Nat)
    (x : Nat) (hx : x < row.length) :
    (pngEncodeRowWith f bpp prev row).getD (x + 1) 0 =
      (pngFilterResidual (byteAt row x)
        (pngFilterPredictor f
          (if bpp ≤ x then byteAt row (x - bpp) else 0)
          (if x < prev.length then byteAt prev x else 0)
          (if x < prev.length ∧ bpp ≤ x then byteAt prev (x - bpp) else 0))) := by
  unfold pngEncodeRowWith
  rw [List.getD_cons_succ]
  rw [List.getD_eq_getElem?_getD, List.getElem?_map]
  have hxrange : (List.range row.length)[x]? = some x :=
    @List.getElem?_range x row.length hx
  rw [hxrange]
  simp only [Option.map_some, Option.getD_some]

theorem pngEncodeRowWith_residual_lt (f bpp : Nat) (prev row : List Nat)
    (x : Nat) (hx : x < row.length) :
    byteAt (pngEncodeRowWith f bpp prev row) (x + 1) =
      pngFilterResidual (byteAt row x)
        (pngFilterPredictor f
          (if bpp ≤ x then byteAt row (x - bpp) else 0)
          (if x < prev.length then byteAt prev x else 0)
          (if x < prev.length ∧ bpp ≤ x then byteAt prev (x - bpp) else 0)) := by
  have hlen : (pngEncodeRowWith f bpp prev row).length = row.length + 1 :=
    pngEncodeRowWith_length _ _ _ _
  have hlt : x + 1 < (pngEncodeRowWith f bpp prev row).length := by omega
  rw [pngByteAt_of_lt _ hlt]
  have hres := pngEncodeRowWith_residual_getD f bpp prev row x hx
  rw [hres]
  exact Nat.mod_eq_of_lt (pngFilterResidual_lt256 _ _)

/-- Row-level encode/decode agreement: for a previous row of the same stride,
    the residual bytes emitted by `pngEncodeRowWith` at filter `f` reconstruct
    the original row via `pngUnfilterRow`. -/
theorem pngEncodeDecodeRow (f bpp : Nat) (prev row : List Nat)
    (hf : f ≤ 4) (hbpp : 0 < bpp) (hbytes : ∀ x ∈ row, x < 256)
    (hprevlen : prev.length = row.length) :
    pngUnfilterRow f bpp row.length prev
      (pngRawFrom (pngEncodeRowWith f bpp prev row) 1 row.length) = row := by
  have hraw : ∀ x, x < row.length →
      byteAt (pngRawFrom (pngEncodeRowWith f bpp prev row) 1 row.length) x =
        pngFilterResidual (byteAt row x)
          (pngFilterPredictor f
            (if bpp ≤ x then byteAt row (x - bpp) else 0)
            (byteAt prev x)
            (if bpp ≤ x then byteAt prev (x - bpp) else 0)) := by
    intro x hx
    rw [pngRawFrom_getD _ 1 row.length x (by omega)]
    rw [show 1 + x = x + 1 by omega, pngEncodeRowWith_residual_lt f bpp prev row x hx]
    have hup : (if x < prev.length then byteAt prev x else 0) = byteAt prev x := by
      have : x < prev.length := by omega
      simp [this]
    have hul : (if x < prev.length ∧ bpp ≤ x then byteAt prev (x - bpp) else 0) =
        (if bpp ≤ x then byteAt prev (x - bpp) else 0) := by
      have hlt : x < prev.length := by omega
      by_cases hb : bpp ≤ x
      · simp [hb, hlt]
      · simp [hb]
    rw [hup, hul]
  suffices hmain : ∀ (x fuel : Nat) (out : List Nat),
      x ≤ row.length → row.length - x ≤ fuel → out.length = x →
      (∀ i, i < x → out.getD i 0 = row.getD i 0) →
      pngUnfilterRowAux f bpp row.length prev
        (pngRawFrom (pngEncodeRowWith f bpp prev row) 1 row.length) fuel x out =
        out ++ pngRawFrom row x (row.length - x) from by
    have h := hmain 0 row.length [] (Nat.zero_le _) (by omega) rfl (by intro i hi; omega)
    have hrow := pngRawFrom_eq_self row hbytes
    unfold pngUnfilterRow
    rw [h, List.nil_append]
    simpa using hrow
  intro x fuel
  induction fuel generalizing x with
  | zero =>
      intro out hx hfuel hlen hpref
      have hz : row.length - x = 0 := by omega
      rw [hz, pngRawFrom_zero, List.append_nil, pngUnfilterRowAux]
  | succ fuel ih =>
      intro out hx hfuel hlen hpref
      unfold pngUnfilterRowAux
      by_cases hlt : x < row.length
      · rw [if_pos hlt]
        dsimp only
        have hleft : (if bpp ≤ x then byteAt out (x - bpp) else 0) =
            (if bpp ≤ x then byteAt row (x - bpp) else 0) := by
          by_cases hb : bpp ≤ x
          · simp only [hb, if_true]
            have hlt' : x - bpp < x := by omega
            have hout := hpref (x - bpp) hlt'
            rw [show byteAt out (x - bpp) = out.getD (x - bpp) 0 % 256 from rfl,
                show byteAt row (x - bpp) = row.getD (x - bpp) 0 % 256 from rfl, hout]
          · simp [hb]
        have hrecon : pngUnfilterRecon f
            (byteAt (pngRawFrom (pngEncodeRowWith f bpp prev row) 1 row.length) x)
            (if bpp ≤ x then byteAt out (x - bpp) else 0) (byteAt prev x)
            (if bpp ≤ x then byteAt prev (x - bpp) else 0) = byteAt row x := by
          rw [hraw x hlt, hleft]
          have hle1 : (if bpp ≤ x then byteAt row (x - bpp) else 0) < 256 := by
            by_cases hb : bpp ≤ x
            · simp [hb]; exact byteAt_lt256 _ _
            · simp [hb]
          have hle2 : (if bpp ≤ x then byteAt prev (x - bpp) else 0) < 256 := by
            by_cases hb : bpp ≤ x
            · simp [hb]; exact byteAt_lt256 _ _
            · simp [hb]
          have hdec := pngFilterEncodeDecode f (byteAt row x)
            (if bpp ≤ x then byteAt row (x - bpp) else 0)
            (byteAt prev x)
            (if bpp ≤ x then byteAt prev (x - bpp) else 0)
            hf (byteAt_lt256 row x) hle1 (byteAt_lt256 prev x) hle2
          exact pngUnfilterRecon_of_filter f _ _ _ _ hf _ hdec
        have hout' := ih (x + 1) (out ++ [pngUnfilterRecon f
            (byteAt (pngRawFrom (pngEncodeRowWith f bpp prev row) 1 row.length) x)
            (if bpp ≤ x then byteAt out (x - bpp) else 0) (byteAt prev x)
            (if bpp ≤ x then byteAt prev (x - bpp) else 0)])
          (by omega) (by omega)
          (by simp; omega)
          (by
            intro i hi
            by_cases hix : i < x
            · have hpref' := hpref i hix
              have hl : (out ++ [pngUnfilterRecon f
                  (byteAt (pngRawFrom (pngEncodeRowWith f bpp prev row) 1 row.length) x)
                  (if bpp ≤ x then byteAt out (x - bpp) else 0) (byteAt prev x)
                  (if bpp ≤ x then byteAt prev (x - bpp) else 0)]).getD i 0 = out.getD i 0 := by
                rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
                    List.getElem?_append_left (by omega)]
              rw [hl, hpref']
            · have hix' : i = x := by omega
              rw [hix']
              have hxlen : x = out.length := by omega
              rw [List.getD_eq_getElem?_getD, List.getElem?_append_right (by omega)]
              have hsub : x - out.length = 0 := by omega
              rw [hsub]
              simp only [List.getElem?_cons_zero, Option.getD_some]
              have hrecon' : pngUnfilterRecon f
                  (byteAt (pngRawFrom (pngEncodeRowWith f bpp prev row) 1 row.length) x)
                  (if bpp ≤ x then byteAt out (x - bpp) else 0) (byteAt prev x)
                  (if bpp ≤ x then byteAt prev (x - bpp) else 0) = byteAt row x := hrecon
              rw [hrecon']
              have hrowg : row.getD x 0 % 256 = row.getD x 0 := by
                have hltrow : x < row.length := hlt
                have hmem : row.getD x 0 ∈ row := by
                  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hltrow]
                  exact List.getElem_mem hltrow
                have hb := hbytes (row.getD x 0) hmem
                exact Nat.mod_eq_of_lt hb
              exact hrowg)
        rw [hout']
        rw [List.append_assoc, hrecon]
        have hlen' : row.length - x = (row.length - (x + 1)) + 1 := by omega
        rw [hlen', pngRawFrom_succ]
        simp [List.append_assoc]
      · rw [if_neg hlt]
        have hxe : x = row.length := by omega
        subst hxe
        have hz : row.length - row.length = 0 := by omega
        rw [hz, pngRawFrom_zero, List.append_nil]

/-! ## PNG sample reading, pass coordinate mapping and color conversions

    Models `image_png_read_sample`, `image_png_gray_byte`, `image_png_pixel64`'s
    tRNS/PLTE lookups and `image_png_expected_raw` (`image.x:391-405, 766-860`). -/

/-- Grayscale sample extraction from a packed scanline byte
    (`image_png_read_sample` bit-depth `< 8` branch, `image.x:393-398`). -/
def pngReadPackedSample (row : List Nat) (rowOff px bitDepth : Nat) : Nat :=
  let bitpos := px * bitDepth
  let b := byteAt row (rowOff + bitpos / 8)
  let shift := 8 - bitDepth - (bitpos % 8)
  (b >>> shift) &&& ((1 <<< bitDepth) - 1)

/-- 8-bit sample extraction (`image.x:399-401`). -/
def pngReadSample8 (row : List Nat) (rowOff px channel channels : Nat) : Nat :=
  byteAt row (rowOff + px * channels + channel)

/-- 16-bit big-endian sample extraction (`image.x:402-404`). -/
def pngReadSample16 (row : List Nat) (rowOff px channel channels : Nat) : Nat :=
  if rowOff + (px * channels + channel) * 2 + 1 < row.length then
    ((byteAt row (rowOff + (px * channels + channel) * 2) <<< 8) |||
      byteAt row (rowOff + (px * channels + channel) * 2 + 1)) &&& 65535
  else
    ((byteAt row (rowOff + (px * channels + channel) * 2) <<< 8) |||
      byteAt row (rowOff + (px * channels + channel) * 2 + 1)) &&& 65535

/-- Unified sample reader (`image_png_read_sample`). -/
def pngReadSample (row : List Nat) (rowOff px channel channels bitDepth : Nat) : Nat :=
  if bitDepth < 8 then pngReadPackedSample row rowOff px bitDepth
  else if bitDepth = 8 then pngReadSample8 row rowOff px channel channels
  else pngReadSample16 row rowOff px channel channels

def pngGrayByte (r g b : Nat) : Nat :=
  ((19595 * r + 38470 * g + 7471 * b + 32768) / 65536) % 256

theorem pngReadPackedSample_lt (row : List Nat) (rowOff px bitDepth : Nat)
    (hb : 1 ≤ bitDepth) (hb8 : bitDepth ≤ 7) :
    pngReadPackedSample row rowOff px bitDepth < 2 ^ bitDepth := by
  unfold pngReadPackedSample
  have hp1 : 0 < 2 ^ bitDepth := Nat.pow_pos (by decide)
  have hlt : (1 <<< bitDepth) - 1 < 2 ^ bitDepth := by
    have h1 : (1 : Nat) <<< bitDepth = 2 ^ bitDepth := by
      rw [Nat.shiftLeft_eq, Nat.one_mul]
    omega
  exact Nat.and_lt_two_pow _ hlt

theorem pngReadSample8_lt (row : List Nat) (rowOff px channel channels : Nat) :
    pngReadSample8 row rowOff px channel channels < 256 :=
  byteAt_lt256 row _

theorem pngReadSample16_lt (row : List Nat) (rowOff px channel channels : Nat) :
    pngReadSample16 row rowOff px channel channels < 65536 := by
  unfold pngReadSample16
  have h65535 : 65535 < 2 ^ 16 := by decide
  have h65536 : (2 : Nat) ^ 16 = 65536 := by decide
  split
  · rw [← h65536]; exact Nat.and_lt_two_pow _ h65535
  · rw [← h65536]; exact Nat.and_lt_two_pow _ h65535

theorem pngReadSample_lt (row : List Nat) (rowOff px channel channels bitDepth : Nat)
    (hd : bitDepth = 1 ∨ bitDepth = 2 ∨ bitDepth = 4 ∨ bitDepth = 8 ∨ bitDepth = 16) :
    pngReadSample row rowOff px channel channels bitDepth < 2 ^ bitDepth := by
  unfold pngReadSample
  rcases hd with rfl | rfl | rfl | rfl | rfl
  · have h : 1 < 8 := by decide
    rw [if_pos h]
    exact pngReadPackedSample_lt row rowOff px 1 (by decide) (by decide)
  · have h : 2 < 8 := by decide
    rw [if_pos h]
    exact pngReadPackedSample_lt row rowOff px 2 (by decide) (by decide)
  · have h : 4 < 8 := by decide
    rw [if_pos h]
    exact pngReadPackedSample_lt row rowOff px 4 (by decide) (by decide)
  · have h : ¬ (8 < 8) := by decide
    rw [if_neg h, if_pos rfl]
    exact pngReadSample8_lt row rowOff px channel channels
  · have h : ¬ (16 < 8) := by decide
    have hne : ¬ (16 = 8) := by decide
    simp only [h, hne, if_false, pngReadSample16]
    have h65535 : 65535 < 2 ^ 16 := by decide
    have h65536 : (2 : Nat) ^ 16 = 65536 := by decide
    split
    · exact Nat.and_lt_two_pow _ h65535
    · exact Nat.and_lt_two_pow _ h65535

/-- Bit-depth `< 8` sample is extracted from the exact packed byte with the
    documented shift and mask. -/
theorem pngReadSample_packing (row : List Nat) (rowOff px bitDepth : Nat)
    (hb : 1 ≤ bitDepth) (hb7 : bitDepth ≤ 7) :
    pngReadSample row rowOff px 0 1 bitDepth =
      (byteAt row (rowOff + (px * bitDepth) / 8) >>> (8 - bitDepth - (px * bitDepth) % 8)) &&&
        ((1 <<< bitDepth) - 1) := by
  have h : bitDepth < 8 := by omega
  simp [pngReadSample, h, pngReadPackedSample]

theorem pngReadSample_8bit (row : List Nat) (rowOff px channel channels : Nat) :
    pngReadSample row rowOff px channel channels 8 =
      byteAt row (rowOff + px * channels + channel) := by
  simp [pngReadSample, pngReadSample8]

/-- `pngGrayByte` is exactly `jpegYFromRgb` (both use `... >> 16 & 255`). -/
theorem pngGrayByte_eq_jpegY (r g b : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256) :
    pngGrayByte r g b = jpegYFromRgb r g b := by
  unfold pngGrayByte jpegYFromRgb
  have hmax : 19595 * r + 38470 * g + 7471 * b + 32768 < 65536 * 256 := by omega
  rw [Nat.mod_eq_of_lt (by omega : (19595 * r + 38470 * g + 7471 * b + 32768) / 65536 < 256)]

theorem pngGrayByte_black : pngGrayByte 0 0 0 = 0 := by decide
theorem pngGrayByte_white : pngGrayByte 255 255 255 = 255 := by decide
theorem pngGrayByte_gray (k : Nat) (hk : k < 256) : pngGrayByte k k k = k := by
  rw [pngGrayByte_eq_jpegY k k k hk hk hk]
  exact jpegYFromRgb_gray k hk
theorem pngGrayByte_lt (r g b : Nat) : pngGrayByte r g b < 256 :=
  Nat.mod_lt _ (by decide)

/-- Palette lookup in `image_png_pixel64` (`image.x:820-828`): index must be
    below the PLTE entry count `plte.length / 3`; alpha comes from tRNS when
    the index is in range else 255. -/
def pngPixelPalette (plte trns : List Nat) (idx : Nat) : Option (Nat × Nat × Nat × Nat) :=
  let entries := plte.length / 3
  if idx < entries then
    let off := idx * 3
    let r := byteAt plte off
    let g := byteAt plte (off + 1)
    let b := byteAt plte (off + 2)
    let a := if idx < trns.length then byteAt trns idx else 255
    some (r * 257, g * 257, b * 257, a * 257)
  else none

theorem pngPixelPalette_out_of_range (plte trns : List Nat) (idx : Nat)
    (h : plte.length / 3 ≤ idx) : pngPixelPalette plte trns idx = none := by
  unfold pngPixelPalette
  have : ¬ idx < plte.length / 3 := by omega
  simp [this]

theorem pngPixelPalette_bounds (plte trns : List Nat) (idx : Nat) (out : Nat × Nat × Nat × Nat)
    (h : pngPixelPalette plte trns idx = some out) :
    out.1 < 65536 ∧ out.2.1 < 65536 ∧ out.2.2.1 < 65536 ∧ out.2.2.2 < 65536 := by
  unfold pngPixelPalette at h
  by_cases hlt : idx < plte.length / 3
  · simp only [hlt, if_true] at h
    by_cases ht : idx < trns.length
    · simp only [ht, if_true, Option.some.injEq] at h
      subst h
      have hr : byteAt plte (idx * 3) < 256 := byteAt_lt256 _ _
      have hg : byteAt plte (idx * 3 + 1) < 256 := byteAt_lt256 _ _
      have hb : byteAt plte (idx * 3 + 2) < 256 := byteAt_lt256 _ _
      have ha : byteAt trns idx < 256 := byteAt_lt256 _ _
      have hle : ∀ x : Nat, x < 256 → x * 257 < 65536 := by
        intro x hx
        calc x * 257 ≤ 255 * 257 := Nat.mul_le_mul_right 257 (by omega)
          _ = 65535 := by decide
          _ < 65536 := by decide
      exact ⟨hle _ hr, hle _ hg, hle _ hb, hle _ ha⟩
    · simp only [ht, if_false, Option.some.injEq] at h
      subst h
      have hr : byteAt plte (idx * 3) < 256 := byteAt_lt256 _ _
      have hg : byteAt plte (idx * 3 + 1) < 256 := byteAt_lt256 _ _
      have hb : byteAt plte (idx * 3 + 2) < 256 := byteAt_lt256 _ _
      have hle : ∀ x : Nat, x < 256 → x * 257 < 65536 := by
        intro x hx
        calc x * 257 ≤ 255 * 257 := Nat.mul_le_mul_right 257 (by omega)
          _ = 65535 := by decide
          _ < 65536 := by decide
      have ha : 255 * 257 = 65535 := by decide
      show byteAt plte (idx * 3) * 257 < 65536 ∧
        byteAt plte (idx * 3 + 1) * 257 < 65536 ∧
        byteAt plte (idx * 3 + 2) * 257 < 65536 ∧ 255 * 257 < 65536
      exact ⟨hle _ hr, hle _ hg, hle _ hb, by rw [ha]; decide⟩
  · simp only [hlt, if_false] at h
    simp at h

/-- tRNS equality check for a grayscale pixel (`image.x:796-803`): sample
    equal to big-endian 16-bit tRNS value gives alpha 0, else 65535. -/
def pngGrayTrnsAlpha (s : Nat) (trns : List Nat) : Nat :=
  if trns.length = 2 then
    let tv := byteAt trns 0 * 256 + byteAt trns 1
    if s = tv then 0 else 65535
  else 65535

theorem pngGrayTrnsAlpha_bounds (s : Nat) (trns : List Nat) :
    pngGrayTrnsAlpha s trns = 0 ∨ pngGrayTrnsAlpha s trns = 65535 := by
  unfold pngGrayTrnsAlpha
  by_cases hlen : trns.length = 2
  · simp only [hlen, if_true]
    by_cases heq : s = byteAt trns 0 * 256 + byteAt trns 1 <;> simp [heq]
  · simp [hlen]

/-- RGB tRNS equality check (`image.x:806-816`): all three samples must
    match the three big-endian 16-bit values. -/
def pngRgbTrnsAlpha (sr sg sb : Nat) (trns : List Nat) : Nat :=
  if trns.length = 6 then
    let tr := byteAt trns 0 * 256 + byteAt trns 1
    let tg := byteAt trns 2 * 256 + byteAt trns 3
    let tb := byteAt trns 4 * 256 + byteAt trns 5
    if sr = tr ∧ sg = tg ∧ sb = tb then 0 else 65535
  else 65535

theorem pngRgbTrnsAlpha_bounds (sr sg sb : Nat) (trns : List Nat) :
    pngRgbTrnsAlpha sr sg sb trns = 0 ∨ pngRgbTrnsAlpha sr sg sb trns = 65535 := by
  unfold pngRgbTrnsAlpha
  by_cases hlen : trns.length = 6
  · simp only [hlen, if_true]
    by_cases heq : sr = byteAt trns 0 * 256 + byteAt trns 1 ∧
        sg = byteAt trns 2 * 256 + byteAt trns 3 ∧
        sb = byteAt trns 4 * 256 + byteAt trns 5 <;> simp [heq]
  · simp [hlen]

/-- Adam7 pass coordinate mapping (`image.x:912-940`): pass pixel
    `(px, py)` maps to `(start_x + px*step_x, start_y + py*step_y)`. -/
def pngPassCoordX (w i px : Nat) : Nat :=
  pngAdam7SX.getD i 0 + px * pngAdam7STX.getD i 0

def pngPassCoordY (h i py : Nat) : Nat :=
  pngAdam7SY.getD i 0 + py * pngAdam7STY.getD i 0

theorem pngPassDim_mul_lt (length start step px : Nat) (hs : 0 < step)
    (h : px < pngPassDim length start step) :
    start + px * step < length := by
  unfold pngPassDim at h
  by_cases hle : length ≤ start
  · simp [hle] at h
  · simp only [hle, if_false] at h
    rw [Nat.lt_div_iff_mul_lt hs] at h
    omega

theorem pngPassCoordX_lt (w i px : Nat) (hi : i < 7)
    (hpx : px < pngAdam7Width w i) :
    pngPassCoordX w i px < w := by
  unfold pngPassCoordX
  have hstep : 0 < pngAdam7STX.getD i 0 := (pngAdam7_step_pos i hi).1
  have hmul := pngPassDim_mul_lt w (pngAdam7SX.getD i 0) (pngAdam7STX.getD i 0) px hstep hpx
  have e : pngAdam7SX.getD i 0 + px * pngAdam7STX.getD i 0 < w := hmul
  omega

theorem pngPassCoordY_lt (h i py : Nat) (hi : i < 7)
    (hpy : py < pngAdam7Height h i) :
    pngPassCoordY h i py < h := by
  unfold pngPassCoordY
  have hstep : 0 < pngAdam7STY.getD i 0 := (pngAdam7_step_pos i hi).2
  have hmul := pngPassDim_mul_lt h (pngAdam7SY.getD i 0) (pngAdam7STY.getD i 0) py hstep hpy
  omega

theorem pngPassCoordX_spec (w i px : Nat) (hi : i < 7) :
    pngPassCoordX w i px =
      pngAdam7SX.getD i 0 + px * pngAdam7STX.getD i 0 := rfl

theorem pngPassCoordX_4x4 :
    pngPassCoordX 4 0 0 = 0 ∧ pngPassCoordX 4 3 0 = 2 ∧
      pngPassCoordX 4 4 0 = 0 ∧ pngPassCoordX 4 5 1 = 3 := by decide

theorem pngPassCoordY_4x4 :
    pngPassCoordY 4 0 0 = 0 ∧ pngPassCoordY 4 1 0 = 0 ∧
      pngPassCoordY 4 2 0 = 4 ∧ pngPassCoordY 4 3 0 = 0 := by decide

/-- Expected raw scanline byte total for one non-interlaced pass
    (`image_png_expected_raw` non-interlaced branch, `image.x:768-775`). -/
def pngExpectedRawNI (width height colorType bitDepth : Nat) : Nat :=
  (pngRowBytes width bitDepth (pngChannels colorType) + 1) * height

/-- Interlaced expected raw total: sum over the 7 Adam7 passes where both
    pass dimensions are positive (`image.x:776-792`). -/
def pngPassRawBytes (width height colorType bitDepth i : Nat) : Nat :=
  let pw := pngAdam7Width width i
  let ph := pngAdam7Height height i
  if 0 < pw ∧ 0 < ph then
    (pngRowBytes pw bitDepth (pngChannels colorType) + 1) * ph
  else 0

def pngExpectedRawI (width height colorType bitDepth : Nat) : Nat :=
  pngPassRawBytes width height colorType bitDepth 0 +
    (pngPassRawBytes width height colorType bitDepth 1 +
      (pngPassRawBytes width height colorType bitDepth 2 +
        (pngPassRawBytes width height colorType bitDepth 3 +
          (pngPassRawBytes width height colorType bitDepth 4 +
            (pngPassRawBytes width height colorType bitDepth 5 +
              pngPassRawBytes width height colorType bitDepth 6)))))

theorem pngExpectedRawNI_positive (width height colorType : Nat)
    (hw : 0 < width) (hh : 0 < height) (hb : 0 < bitDepth)
    (hc : 0 < pngChannels colorType) :
    0 < pngExpectedRawNI width height colorType bitDepth := by
  unfold pngExpectedRawNI
  have hrb := pngRowBytes_pos width bitDepth (pngChannels colorType) hw hb hc
  have : 0 < pngRowBytes width bitDepth (pngChannels colorType) + 1 := by omega
  exact Nat.mul_pos this hh

theorem pngExpectedRawNI_8_1 (width height : Nat) :
    pngExpectedRawNI width height 0 8 = (width + 1) * height := by
  unfold pngExpectedRawNI
  rw [show pngChannels 0 = 1 from rfl, pngRowBytes_8_1]

theorem pngExpectedRawNI_8_4 (width height : Nat) :
    pngExpectedRawNI width height 6 8 = (width * 4 + 1) * height := by
  unfold pngExpectedRawNI
  rw [show pngChannels 6 = 4 from rfl, pngRowBytes_8_4]

theorem pngExpectedRawNI_16_4 (width height : Nat) :
    pngExpectedRawNI width height 6 16 = (width * 8 + 1) * height := by
  unfold pngExpectedRawNI
  rw [show pngChannels 6 = 4 from rfl, pngRowBytes_16_4]

theorem pngExpectedRawNI_1_1 (width height : Nat) :
    pngExpectedRawNI width height 0 1 = ((width + 7) / 8 + 1) * height := by
  unfold pngExpectedRawNI
  rw [show pngChannels 0 = 1 from rfl, pngRowBytes_1_1]

theorem pngPassRawBytes_zero_when_empty (width height colorType bitDepth i : Nat)
    (h : pngAdam7Width width i = 0 ∨ pngAdam7Height height i = 0) :
    pngPassRawBytes width height colorType bitDepth i = 0 := by
  unfold pngPassRawBytes
  rcases h with h | h <;> simp [h]

theorem pngPassRawBytes_pos (width height colorType bitDepth i : Nat)
    (hpw : 0 < pngAdam7Width width i) (hph : 0 < pngAdam7Height height i)
    (hb : 0 < bitDepth) (hc : 0 < pngChannels colorType) :
    0 < pngPassRawBytes width height colorType bitDepth i := by
  unfold pngPassRawBytes
  have hb' : 0 < pngRowBytes (pngAdam7Width width i) bitDepth (pngChannels colorType) :=
    pngRowBytes_pos _ bitDepth _ hpw hb hc
  simp [hpw, hph, show 0 < pngRowBytes (pngAdam7Width width i) bitDepth (pngChannels colorType) + 1 by omega,
    hph]

theorem pngExpectedRawI_4x4_rgba8 :
    pngExpectedRawI 4 4 6 8 = 71 := by
  unfold pngExpectedRawI pngPassRawBytes pngAdam7Width pngAdam7Height
  decide

/-! ## GIF LZW bit packing, decoder frame state, canvas compositing and disposal

    Models the LSB code-packing loop of `lzw_emit_code`/`lzw_read_code`
    (`stdlib/ext/compression/lzw.x:56-84, 277-298`), the per-frame decode
    state transitions of `gif_decode_full` (`gif.x:111-338`), and the
    frame-level canvas/disposal update laws. -/

/-- `lzw_emit_code` LSB state step (`lzw.x:277-285`): a `width`-bit code is
    shifted into the bit buffer at offset `bits`, the combined bit count is
    split into whole drained bytes and residual bits `< 8`. -/
def gifLzwEmitState (width bits : Nat) : Nat × Nat :=
  let bits' := bits + width
  (bits' % 8, bits' / 8)

theorem gifLzwEmitState_partition (width bits : Nat) :
    (gifLzwEmitState width bits).1 + 8 * (gifLzwEmitState width bits).2 = bits + width := by
  unfold gifLzwEmitState
  have h := Nat.div_add_mod (bits + width) 8
  dsimp only
  omega

theorem gifLzwEmitState_residue_lt (width bits : Nat) :
    (gifLzwEmitState width bits).1 < 8 := by
  unfold gifLzwEmitState
  exact Nat.mod_lt _ (by decide)

theorem gifLzwEmitState_examples :
    gifLzwEmitState 3 0 = (3, 0) ∧ gifLzwEmitState 3 5 = (0, 1) ∧
      gifLzwEmitState 3 7 = (2, 1) ∧ gifLzwEmitState 12 4 = (0, 2) := by decide

/-- `(1 <<< width) - 1` mask used by `lzw_emit_code`. -/
def gifLzwMask (width : Nat) : Nat := (1 <<< width) - 1

theorem gifLzwMask_lt (width : Nat) : gifLzwMask width < 2 ^ width := by
  unfold gifLzwMask
  rw [Nat.shiftLeft_eq, Nat.one_mul]
  have hp : 0 < (2 : Nat) ^ width := Nat.pow_pos (by decide : 0 < 2)
  exact Nat.sub_one_lt (Nat.ne_of_gt hp)

theorem gifLzwMask_eq (code width : Nat) (h : code < 2 ^ width) :
    code &&& gifLzwMask width = code := by
  unfold gifLzwMask
  rw [Nat.shiftLeft_eq, Nat.one_mul]
  have hfull := Nat.and_two_pow_sub_one_eq_mod code width
  rw [hfull, Nat.mod_eq_of_lt h]

/-- Combined bit buffer after `lzw_emit_code`: residual bits below `bits`
    occupy the low bits, the new `width`-bit code is shifted up by `bits`
    (equivalent to OR because the shifted code has zero low bits). -/
def gifLzwCombine (bitBuf width value bits : Nat) : Nat :=
  bitBuf + (value &&& gifLzwMask width) * 2 ^ bits

/-- Residual bits are unchanged: the newly shifted-in code starts at bit
    position `bits`, so the low `bits` bits survive the combination. -/
theorem gifLzwCombine_low (bitBuf width value bits : Nat) :
    gifLzwCombine bitBuf width value bits % 2 ^ bits = bitBuf % 2 ^ bits := by
  unfold gifLzwCombine
  have hc : (value &&& gifLzwMask width) * 2 ^ bits = 2 ^ bits * (value &&& gifLzwMask width) :=
    Nat.mul_comm _ _
  rw [hc]
  exact Nat.add_mul_mod_self_left bitBuf (2 ^ bits) (value &&& gifLzwMask width)

theorem gifLzwCombine_code (bitBuf width value bits : Nat)
    (hb : bitBuf < 2 ^ bits) (hv : value < 2 ^ width) :
    (gifLzwCombine bitBuf width value bits / 2 ^ bits) % 2 ^ width = value := by
  unfold gifLzwCombine
  rw [gifLzwMask_eq value width hv]
  have hdiv : (bitBuf + value * 2 ^ bits) / 2 ^ bits = value := by
    rw [Nat.add_mul_div_right bitBuf value (Nat.pow_pos (by decide : 0 < 2))]
    have h0 : bitBuf / 2 ^ bits = 0 := Nat.div_eq_of_lt hb
    rw [h0, Nat.zero_add]
  rw [hdiv, Nat.mod_eq_of_lt hv]

/-- Reading a `width`-bit code back out of a combined buffer (LSB-first,
    `lzw_read_code`, `lzw.x:56-84`): mask and shift back recover the input
    code when the buffer has `bits` low bits and `value < 2^width`. -/
theorem gifLzwReadBack (bitBuf width value bits : Nat)
    (hb : bitBuf < 2 ^ bits) (hv : value < 2 ^ width) :
    ((gifLzwCombine bitBuf width value bits / 2 ^ bits) &&& gifLzwMask width) = value := by
  have heq : gifLzwCombine bitBuf width value bits / 2 ^ bits = value := by
    unfold gifLzwCombine
    rw [gifLzwMask_eq value width hv]
    rw [Nat.add_mul_div_right bitBuf value (Nat.pow_pos (by decide : 0 < 2))]
    have h0 : bitBuf / 2 ^ bits = 0 := Nat.div_eq_of_lt hb
    rw [h0, Nat.zero_add]
  rw [heq]
  exact gifLzwMask_eq value width hv

theorem gifLzwCombine_zero_low (width value : Nat) (hv : value < 2 ^ width) :
    gifLzwCombine 0 width value 0 = value := by
  unfold gifLzwCombine
  rw [Nat.zero_add, Nat.pow_zero, Nat.mul_one, gifLzwMask_eq value width hv]

/-- After a code is drained, the residual bit buffer size after `n` writes
    is `(sum of widths + initial residual) % 8`, with byte output count
    `floor((sum widths + initial)/8)` — here one step form. -/
theorem gifLzwEmitState_add (width bits : Nat) :
    (gifLzwEmitState width bits).1 + 8 * (gifLzwEmitState width bits).2 = bits + width :=
  gifLzwEmitState_partition width bits

/-- `gif_lzw_encode` `gifLzwStep` never overflows 12 bits and the next-code
    counter never exceeds 4096; after reaching `width = 12` no further width
    growth occurs (`gif.x:327-334`). -/
theorem gifLzwStep_at_twelve (next : Nat) :
    (gifLzwStep 12 next).1 = 12 := by
  unfold gifLzwStep
  by_cases hn : next < 4096
  · simp only [hn, if_true]
    have hnot : ¬ (next + 1 = 1 <<< 12 ∧ 12 < 12) := by omega
    simp [hnot]
  · simp [hn]

/-- Once the literal counter reaches 4096 the state is frozen. -/
theorem gifLzwStep_frozen (width : Nat) (next : Nat) (h : ¬ next < 4096) :
    gifLzwStep width next = (width, next) := by
  unfold gifLzwStep
  rw [if_neg h]

/-- Monotonicity of the `next` counter across one step (`gif.x:331`). -/
theorem gifLzwStep_next_mono (width next : Nat) :
    next ≤ (gifLzwStep width next).2 := by
  unfold gifLzwStep
  by_cases hn : next < 4096
  · simp only [hn, if_true]
    split <;> omega
  · simp [hn]

/-- Decoder GCE state reset after emitting a frame
    (`gif.x:219-221`): disposal, transparent and delay return to defaults. -/
def gifFrameReset (delay : Nat) (disposal : Option Nat) (transparent : Option Nat) :
    Nat × Option Nat × Option Nat :=
  (0, some 0, none)

theorem gifFrameReset_delay :
    (gifFrameReset 100 (some 3) (some 5)).1 = 0 := rfl

theorem gifFrameReset_transparent :
    (gifFrameReset 100 (some 3) (some 5)).2.2 = none := rfl

/-- Per-frame decode state carried across frames (`gif.x:161-166, 306-320`):
    pending disposal/transparent/delay and previous-frame bookkeeping. -/
structure GifFrameCarry where
  disposal : Nat
  transparent : Option Nat
  delay : Nat
  loopCount : Nat
  prevDisposal : Nat
  prevLeft : Nat
  prevTop : Nat
  prevWidth : Nat
  prevHeight : Nat
  havePrev : Bool
  deriving Repr, DecidableEq

/-- State after drawing one frame (`gif.x:306-320`): previous frame's
    disposal and rectangle are remembered, current pending fields reset. -/
def gifFrameCarryNext (s : GifFrameCarry) (left top width height : Nat) : GifFrameCarry :=
  { disposal := 0, transparent := none, delay := 0,
    loopCount := s.loopCount,
    prevDisposal := s.disposal, prevLeft := left, prevTop := top,
    prevWidth := width, prevHeight := height, havePrev := true }

theorem gifFrameCarryNext_havePrev (s : GifFrameCarry) (l t w h : Nat) :
    (gifFrameCarryNext s l t w h).havePrev = true := rfl

theorem gifFrameCarryNext_prevDisposal (s : GifFrameCarry) (l t w h : Nat) :
    (gifFrameCarryNext s l t w h).prevDisposal = s.disposal := rfl

theorem gifFrameCarryNext_reset (s : GifFrameCarry) (l t w h : Nat) :
    (gifFrameCarryNext s l t w h).disposal = 0 ∧
      (gifFrameCarryNext s l t w h).transparent = none ∧
      (gifFrameCarryNext s l t w h).delay = 0 := by
  simp [gifFrameCarryNext]

theorem gifFrameCarryNext_loopCount (s : GifFrameCarry) (l t w h : Nat) :
    (gifFrameCarryNext s l t w h).loopCount = s.loopCount := rfl

theorem gifFrameCarryNext_prevRect (s : GifFrameCarry) (l t w h : Nat) :
    (gifFrameCarryNext s l t w h).prevLeft = l ∧
      (gifFrameCarryNext s l t w h).prevTop = t ∧
      (gifFrameCarryNext s l t w h).prevWidth = w ∧
      (gifFrameCarryNext s l t w h).prevHeight = h := by
  simp [gifFrameCarryNext]

/-- Canvas as a function from coordinates to colour indices.  Disposal
    selection for the *previous* frame before drawing the next
    (`gif.x:183-190`) applies pointwise via `gifApplyDisposal`. -/
def gifCanvasAfterDisposal (prevDisp left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) : Nat → Nat → Nat :=
  fun x y => gifApplyDisposal prevDisp left top width height x y bgColor
    (canvas x y) (saved x y)

theorem gifCanvasAfterDisposal_previous (left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) (x y : Nat) :
    gifCanvasAfterDisposal 2 left top width height bgColor canvas saved x y =
      saved x y :=
  gifApplyDisposal_previous left top width height x y bgColor (canvas x y) (saved x y)

theorem gifCanvasAfterDisposal_previous_eq (left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) :
    gifCanvasAfterDisposal 2 left top width height bgColor canvas saved = saved := by
  funext x y
  exact gifCanvasAfterDisposal_previous left top width height bgColor canvas saved x y

theorem gifCanvasAfterDisposal_bg_inside (left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) (x y : Nat)
    (h : gifRectContains left top width height x y = true) :
    gifCanvasAfterDisposal 3 left top width height bgColor canvas saved x y =
      bgColor :=
  gifApplyDisposal_background_inside left top width height x y bgColor
    (canvas x y) (saved x y) h

theorem gifCanvasAfterDisposal_bg_outside (left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) (x y : Nat)
    (h : gifRectContains left top width height x y = false) :
    gifCanvasAfterDisposal 3 left top width height bgColor canvas saved x y =
      canvas x y :=
  gifApplyDisposal_background_outside left top width height x y bgColor
    (canvas x y) (saved x y) h

theorem gifCanvasAfterDisposal_identity (prevDisp left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) (h2 : prevDisp ≠ 2) (h3 : prevDisp ≠ 3) :
    gifCanvasAfterDisposal prevDisp left top width height bgColor canvas saved = canvas := by
  funext x y
  exact gifApplyDisposal_none prevDisp left top width height x y bgColor
    (canvas x y) (saved x y) h2 h3

theorem gifCanvasAfterDisposal_bg_idem (left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) :
    gifCanvasAfterDisposal 3 left top width height bgColor
      (gifCanvasAfterDisposal 3 left top width height bgColor canvas saved) saved =
      gifCanvasAfterDisposal 3 left top width height bgColor canvas saved := by
  funext x y
  unfold gifCanvasAfterDisposal
  by_cases h : gifRectContains left top width height x y = true
  · simp [gifApplyDisposal, h]
  · have hf : gifRectContains left top width height x y = false := by
      cases hb : gifRectContains left top width height x y <;> simp_all
    simp [gifApplyDisposal, hf]

/-- Frame pixel compositing (`gif.x:199-213`): transparent index keeps the
    canvas, in-range colour index writes the frame colour, out-of-range
    keeps the canvas.  Pixel-level model applies `gifComposePixel`. -/
def gifCanvasDrawPixel (tableLen : Nat) (transparent : Option Nat)
    (canvasColor index frameColor : Nat) : Nat :=
  gifComposePixel tableLen transparent index frameColor canvasColor

theorem gifCanvasDrawPixel_transparent (tableLen index canvasColor frameColor : Nat) :
    gifCanvasDrawPixel tableLen (some index) canvasColor index frameColor =
      canvasColor :=
  gifComposePixel_transparent tableLen index frameColor canvasColor (some index) rfl

theorem gifCanvasDrawPixel_opaque (tableLen index canvasColor frameColor : Nat)
    (hi : index < tableLen) :
    gifCanvasDrawPixel tableLen none canvasColor index frameColor = frameColor :=
  gifComposePixel_none_inside tableLen index frameColor canvasColor hi

theorem gifCanvasDrawPixel_oob (tableLen index canvasColor frameColor : Nat)
    (h : tableLen ≤ index) :
    gifCanvasDrawPixel tableLen none canvasColor index frameColor = canvasColor :=
  gifComposePixel_out_of_range tableLen index frameColor canvasColor none h

/-- Applying a frame draw only touches pixels inside the frame rectangle
    `[left,left+width) × [top,top+height)`: outside that rectangle no
    `image_rgba_set` executes (`gif.x:204`). -/
def gifFrameDraw (tableLen : Nat) (transparent : Option Nat) (left top width height : Nat)
    (frameIndex : Nat → Nat → Nat) (frameColor : Nat → Nat → Nat)
    (canvas : Nat → Nat → Nat) : Nat → Nat → Nat :=
  fun x y =>
    if gifRectContains left top width height x y then
      gifCanvasDrawPixel tableLen transparent (canvas x y) (frameIndex x y) (frameColor x y)
    else canvas x y

theorem gifFrameDraw_outside (tableLen : Nat) (transparent : Option Nat)
    (left top width height : Nat) (frameIndex frameColor : Nat → Nat → Nat)
    (canvas : Nat → Nat → Nat) (x y : Nat)
    (h : gifRectContains left top width height x y = false) :
    gifFrameDraw tableLen transparent left top width height frameIndex frameColor canvas x y =
      canvas x y := by
  simp [gifFrameDraw, h]

theorem gifFrameDraw_inside_transparent (tableLen : Nat) (tIdx left top width height : Nat)
    (frameIndex frameColor : Nat → Nat → Nat) (canvas : Nat → Nat → Nat) (x y : Nat)
    (hin : gifRectContains left top width height x y = true)
    (ht : frameIndex x y = tIdx) :
    gifFrameDraw tableLen (some tIdx) left top width height frameIndex frameColor canvas x y =
      canvas x y := by
  simp [gifFrameDraw, hin, gifCanvasDrawPixel_transparent, ht]

theorem gifFrameDraw_inside_opaque (tableLen index left top width height : Nat)
    (frameIndex frameColor : Nat → Nat → Nat) (canvas : Nat → Nat → Nat) (x y : Nat)
    (hin : gifRectContains left top width height x y = true)
    (hi : frameIndex x y = index) (hlt : index < tableLen) :
    gifFrameDraw tableLen none left top width height frameIndex frameColor canvas x y =
      frameColor x y := by
  simp only [gifFrameDraw, hin, if_true]
  rw [hi]
  exact gifCanvasDrawPixel_opaque tableLen index (canvas x y) (frameColor x y) hlt

/-- Snapshot semantics for disposal 2 (`gif.x:195-197`): a saved canvas is
    captured before drawing the frame only when the frame's own disposal is
    2; the captured bytes are a copy of the canvas `pix`. -/
def gifNeedsSnapshot (disposal : Nat) : Bool :=
  disposal == 2

theorem gifNeedsSnapshot_true : gifNeedsSnapshot 2 = true := by decide
theorem gifNeedsSnapshot_three : gifNeedsSnapshot 3 = false := by decide
theorem gifNeedsSnapshot_iff (d : Nat) : gifNeedsSnapshot d = true ↔ d = 2 := by
  unfold gifNeedsSnapshot; simp

/-- Frame disposal after drawing to the next frame summary (`gif.x:183-190`):
    only disposal 2 restores previous snapshot and 3 clears the previous
    rectangle to the logical background; others leave the canvas. -/
theorem gifCanvasAfterDisposal_unspecified (left top width height bgColor : Nat)
    (canvas saved : Nat → Nat → Nat) (x y : Nat) :
    gifCanvasAfterDisposal 4 left top width height bgColor canvas saved x y =
      canvas x y := by
  unfold gifCanvasAfterDisposal
  exact gifApplyDisposal_unspecified left top width height x y bgColor
    (canvas x y) (saved x y)

/-- Logical-screen loop count decoding is preserved across frames: the
    per-frame carry keeps `loopCount` unchanged. -/
theorem gifFrameCarryNext_loopCount_eq (s : GifFrameCarry) (l t w h : Nat)
    (loopCount : Nat) (hs : s.loopCount = loopCount) :
    (gifFrameCarryNext s l t w h).loopCount = loopCount := by
  rw [gifFrameCarryNext_loopCount, hs]

/-- A frame's delay is recorded in the emitted `GIFImage` and then pending
    delay resets, so the next frame does not inherit it. -/
theorem gifFrameDelay_reset (s : GifFrameCarry) (l t w h : Nat) :
    (gifFrameCarryNext s l t w h).delay = 0 ∧
      (gifFrameCarryNext s l t w h).transparent = none := by
  simp [gifFrameCarryNext]

/-- Interlace row list has no duplicate rows: each pass advances by its
    positive step, so within a pass rows are strictly increasing and the
    four passes' residues mod 8 are disjoint. -/
def gifInterlacePassStrict (start step height fuel : Nat) : Bool :=
  match fuel with
  | 0 => true
  | fuel + 1 =>
      if start < height then
        (start + step < height) == false || gifInterlacePassStrict (start + step) step height fuel
      else true

/-- GIF LZW decoder's width growth (`lzw_decode_all`, `lzw.x:85-200`):
    after each decoded code the next-code counter bumps from `eoi` upward;
    at `hi >= overflow` the width grows unless it has reached 12, where it
    stays and `hi` is decremented (matching the source's `hi -= 1` at
    `width == 12`). -/
def gifLzwDecodeStep (width hi : Nat) (litWidth : Nat) : Nat × Nat :=
  let hi' := hi + 1
  let overflow := 1 <<< width
  if hi' ≥ overflow then
    if width = 12 then (width, hi' - 1) else (width + 1, hi')
  else (width, hi')

theorem gifLzwDecodeStep_lit_hi (minWidth : Nat) (hm : 2 ≤ minWidth) :
    let initHi := (1 <<< minWidth) + 1
    let r := gifLzwDecodeStep (minWidth + 1) initHi minWidth
    r = (minWidth + 1, initHi + 1) := by
  have h1 : (1 : Nat) <<< (minWidth + 1) = 2 * ((1 : Nat) <<< minWidth) := by
    rw [Nat.shiftLeft_eq, Nat.shiftLeft_eq, Nat.pow_succ]
    omega
  have hpos : 4 ≤ (1 : Nat) <<< minWidth := by
    rw [Nat.shiftLeft_eq, Nat.one_mul]
    have hle : (2 : Nat) ^ 2 ≤ 2 ^ minWidth := Nat.pow_le_pow_right (by decide) hm
    have h4 : (2 : Nat) ^ 2 = 4 := by decide
    rw [h4] at hle
    exact hle
  have hnot : ¬ ((1 <<< minWidth) + 1 + 1 ≥ 1 <<< (minWidth + 1)) := by
    rw [h1]
    intro h
    have h22 : (1 : Nat) <<< minWidth + (1 + 1) <
        (1 : Nat) <<< minWidth + (1 : Nat) <<< minWidth := by
      have : (1 + 1) < (1 : Nat) <<< minWidth := by omega
      exact Nat.add_lt_add_left this _
    have hr : (1 : Nat) <<< minWidth + (1 : Nat) <<< minWidth = 2 * ((1 : Nat) <<< minWidth) := by
      rw [Nat.two_mul]
    have he : (1 : Nat) <<< minWidth + 1 + 1 = (1 : Nat) <<< minWidth + (1 + 1) := by
      rw [Nat.add_assoc]
    rw [Nat.add_assoc] at h
    omega
  dsimp only
  unfold gifLzwDecodeStep
  simp only [hnot, if_false]

/-- After processing exactly the literals `0 .. clear-1` without a previous
    code the decoder builds one entry before bumping, so `hi` starts at
    `eoi + 1`; width is `lit_width + 1` until `hi` reaches `1 << width`. -/
theorem gifLzwDecodeStep_width_le (width hi litWidth : Nat)
    (hw : width ≤ 12) (hw_lt : 12 ≤ width ∨ width < 12) :
    width ≤ (gifLzwDecodeStep width hi litWidth).1 ∧
      (gifLzwDecodeStep width hi litWidth).1 ≤ 12 := by
  unfold gifLzwDecodeStep
  by_cases h : hi + 1 ≥ 1 <<< width
  · simp only [h, if_true]
    by_cases h12 : width = 12
    · simp [h12]
    · simp [h12]; omega
  · simp [h]; omega

theorem gifLzwDecodeStep_width_mono (width hi litWidth : Nat) (hw : width ≤ 12) :
    width ≤ (gifLzwDecodeStep width hi litWidth).1 :=
  (gifLzwDecodeStep_width_le width hi litWidth hw (by omega)).1

theorem gifLzwDecodeStep_width_le12 (width hi litWidth : Nat) (hw : width ≤ 12) :
    (gifLzwDecodeStep width hi litWidth).1 ≤ 12 :=
  (gifLzwDecodeStep_width_le width hi litWidth hw (by omega)).2

/-- At width 12 the counter never grows further: the source keeps hi
    below 4096 semantics via `hi -= 1` rather than widening past 12. -/
theorem gifLzwDecodeStep_twelve_hi (hi litWidth : Nat) (h : hi + 1 ≥ 4096) :
    gifLzwDecodeStep 12 hi litWidth = (12, hi) := by
  unfold gifLzwDecodeStep
  have h4096 : (1 : Nat) <<< 12 = 4096 := by decide
  simp [h, h4096]

/-- A full block-scanning step of `gif_decode_full` (`gif.x:127-136`):
    block byte `0x3B` stops, `0x21` enters an extension, `0x2C` enters an
    image descriptor, any other byte stops scanning. -/
inductive GifBlockKind where
  | trailer
  | extension
  | image
  | stop
  deriving Repr, DecidableEq

def gifBlockKind (b : Nat) : GifBlockKind :=
  if b = 0x3B then GifBlockKind.trailer
  else if b = 0x21 then GifBlockKind.extension
  else if b = 0x2C then GifBlockKind.image
  else GifBlockKind.stop

theorem gifBlockKind_trailer : gifBlockKind 0x3B = GifBlockKind.trailer := by decide
theorem gifBlockKind_extension : gifBlockKind 0x21 = GifBlockKind.extension := by decide
theorem gifBlockKind_image : gifBlockKind 0x2C = GifBlockKind.image := by decide
theorem gifBlockKind_stop (b : Nat) (h1 : b ≠ 0x3B) (h2 : b ≠ 0x21) (h3 : b ≠ 0x2C) :
    gifBlockKind b = GifBlockKind.stop := by
  unfold gifBlockKind
  simp [h1, h2, h3]

/-- A block scanner over a byte stream: consumes the leading block byte and
    delegates payload via fuel; tracker returns the number of bytes consumed
    before stop plus the kind seen.  This models the outer `while` loop's
    progress property. -/
def gifScanTrace (fuel : Nat) (data : List Nat) (pos : Nat) : List GifBlockKind :=
  match fuel with
  | 0 => []
  | fuel + 1 =>
      if pos < data.length then
        gifBlockKind (byteAt data pos) :: gifScanTrace fuel data (pos + 1)
      else []

theorem gifScanTrace_length_le (fuel : Nat) (data : List Nat) (pos : Nat) :
    (gifScanTrace fuel data pos).length ≤ fuel := by
  induction fuel generalizing pos with
  | zero => simp [gifScanTrace]
  | succ fuel ih =>
      unfold gifScanTrace
      split
      · simp [ih (pos + 1)]
      · simp

theorem gifScanTrace_pos_bounded (fuel : Nat) (data : List Nat) (pos : Nat) :
    (gifScanTrace fuel data pos).length ≤ data.length - pos ∨ pos + (gifScanTrace fuel data pos).length ≤ data.length := by
  induction fuel generalizing pos with
  | zero => simp [gifScanTrace]
  | succ fuel ih =>
      unfold gifScanTrace
      by_cases hp : pos < data.length
      · simp only [hp, if_true, List.length_cons]
        have := ih (pos + 1)
        omega
      · simp [hp]

/-- Frame-list extension: appending a completed frame (`frames.push`)
    increases the frame list length by exactly one and preserves existing
    entries. -/
def gifFramesAppend (frames : List α) (frame : α) : List α := frames.concat frame

theorem gifFramesAppend_length {α : Type} (frames : List α) (frame : α) :
    (gifFramesAppend frames frame).length = frames.length + 1 := by
  simp [gifFramesAppend]

theorem gifFramesAppend_head {α : Type} (frames : List α) (frame : α)
    (h : frames ≠ []) :
    (gifFramesAppend frames frame).getD 0 = frames.getD 0 := by
  cases frames with
  | nil => contradiction
  | cons x xs => rfl

/-- Frame copy invariant (`gif.x:306-318`): each stored `GIFImage` carries
    the current `loop_count` and `background_index`; later copies refresh
    `loop_count` from the final value.  Model `GIFImage` fields and the
    refresh map. -/
structure GifImageRec where
  backgroundIndex : Nat
  width : Nat
  height : Nat
  delay : Nat
  disposal : Nat
  loopCount : Nat
  deriving Repr, DecidableEq

def gifRefreshLoop (loopCount : Nat) (img : GifImageRec) : GifImageRec :=
  { img with loopCount := loopCount }

def gifRefreshAll (loopCount : Nat) (imgs : List GifImageRec) : List GifImageRec :=
  imgs.map (gifRefreshLoop loopCount)

theorem gifRefreshAll_length (loopCount : Nat) (imgs : List GifImageRec) :
    (gifRefreshAll loopCount imgs).length = imgs.length := by
  simp [gifRefreshAll]

theorem gifRefreshAll_loopCount (loopCount : Nat) (imgs : List GifImageRec)
    (img : GifImageRec) (h : img ∈ gifRefreshAll loopCount imgs) :
    img.loopCount = loopCount := by
  unfold gifRefreshAll at h
  simp only [List.mem_map] at h
  rcases h with ⟨x, _, rfl⟩
  rfl

theorem gifRefreshAll_delay (loopCount : Nat) (imgs : List GifImageRec)
    (img : GifImageRec) (h : img ∈ gifRefreshAll loopCount imgs) :
    ∃ x ∈ imgs, img.delay = x.delay ∧ img.disposal = x.disposal := by
  unfold gifRefreshAll at h
  simp only [List.mem_map] at h
  rcases h with ⟨x, hx, rfl⟩
  exact ⟨x, hx, rfl, rfl⟩

/-- Frame copy statistics: background index and dimensions are preserved
    by the refresh map. -/
theorem gifRefreshAll_geometry (loopCount : Nat) (imgs : List GifImageRec)
    (img : GifImageRec) (h : img ∈ gifRefreshAll loopCount imgs) :
    ∃ x ∈ imgs, img.width = x.width ∧ img.height = x.height ∧
      img.backgroundIndex = x.backgroundIndex := by
  unfold gifRefreshAll at h
  simp only [List.mem_map] at h
  rcases h with ⟨x, hx, rfl⟩
  exact ⟨x, hx, rfl, rfl, rfl⟩

/-- Interlace row order finishes with the pass rows covering distinct
    positions; the loop `row_index < height and row_index < order.length()`
    restricts drawing to the first `height` order entries. -/
def gifDrawnRows (order : List Nat) (height : Nat) : List Nat :=
  (order.take height)

theorem gifDrawnRows_length_le (order : List Nat) (height : Nat) :
    (gifDrawnRows order height).length ≤ height := by
  unfold gifDrawnRows
  rw [List.length_take]
  omega

theorem gifDrawnRows_length_le_order (order : List Nat) (height : Nat) :
    (gifDrawnRows order height).length ≤ order.length := by
  unfold gifDrawnRows
  rw [List.length_take]
  omega

/-- Transparent index handling (`gif.x:128-129, 137`): GCE flag byte bit 0
    enables transparency; without the flag `transparent = -1`, which no
    palette index (0..255) can equal. -/
def gifTransparentFromGce (packed transparentByte : Nat) : Int :=
  if packed &&& 1 ≠ 0 then (transparentByte % 256 : Int) else -1

theorem gifTransparentFromGce_none (packed byte : Nat) (h : packed &&& 1 = 0) :
    gifTransparentFromGce packed byte = -1 := by
  unfold gifTransparentFromGce
  rw [if_neg (by omega : ¬ packed &&& 1 ≠ 0)]

theorem gifTransparentFromGce_some (packed byte : Nat) (h : packed &&& 1 ≠ 0) :
    gifTransparentFromGce packed byte = (byte % 256 : Int) := by
  unfold gifTransparentFromGce
  rw [if_pos h]

theorem gifTransparentFromGce_range (packed byte : Nat) :
    -1 ≤ gifTransparentFromGce packed byte ∧
      gifTransparentFromGce packed byte ≤ 255 := by
  unfold gifTransparentFromGce
  by_cases h : packed &&& 1 ≠ 0
  · rw [if_pos h]
    have hm : byte % 256 < 256 := Nat.mod_lt _ (by decide)
    omega
  · rw [if_neg h]; omega

theorem gifTransparentFromGce_int_ne_index (packed byte index : Nat)
    (h : gifTransparentFromGce packed byte = (index : Int)) :
    packed &&& 1 ≠ 0 := by
  by_cases hf : packed &&& 1 ≠ 0
  · exact hf
  · rw [gifTransparentFromGce_none packed byte (by omega)] at h
    omega

/-- Transparent comparison in the draw loop uses integer `index != transparent`
    where `index` is a masked byte 0..255; hence `-1` never blocks a draw. -/
theorem gifTransparent_neg_never_matches (index : Int) (h0 : 0 ≤ index) (h255 : index ≤ 255) :
    index ≠ (-1 : Int) := by omega

/-- Loop extension detection condition (`gif.x:137-140`): application data
    at least 14 bytes, byte 11 equal to 1, and identifier bytes 0..10 equal
    `NETSCAPE2.0` or `ANIMEXTS1.0`.  The 11-byte identifier comparison is
    a dashed literal check. -/
def gifLoopExtOk (appData : List Nat) : Bool :=
  decide (14 ≤ appData.length) && (byteAt appData 11 == 1) &&
    (pngRawFrom appData 0 11 == [78, 69, 84, 83, 67, 65, 80, 69, 50, 46, 48] ||
      pngRawFrom appData 0 11 == [65, 78, 73, 77, 69, 88, 84, 83, 49, 46, 48])

theorem gifLoopExtOk_rejects_short (appData : List Nat) (h : appData.length < 14) :
    gifLoopExtOk appData = false := by
  unfold gifLoopExtOk
  have hle : ¬ 14 ≤ appData.length := by omega
  simp [hle]

theorem gifLoopExtOk_requires_subcode (appData : List Nat) (h : gifLoopExtOk appData = true) :
    14 ≤ appData.length ∧ byteAt appData 11 = 1 := by
  unfold gifLoopExtOk at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq] at h
  exact ⟨h.1.1, h.1.2⟩

theorem gifLoopExtOk_requires_id (appData : List Nat) (h : gifLoopExtOk appData = true) :
    (byteAt appData 11 = 1) ∧
      (pngRawFrom appData 0 11 = [78, 69, 84, 83, 67, 65, 80, 69, 50, 46, 48] ∨
        pngRawFrom appData 0 11 = [65, 78, 73, 77, 69, 88, 84, 83, 49, 46, 48]) := by
  unfold gifLoopExtOk at h
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, Bool.or_eq_true] at h
  exact ⟨h.1.2, h.2⟩

/-- Loop count read from validated application data is a little-endian pair
    `< 65536` (`gif.x:140`). -/
def gifLoopCountOf (appData : List Nat) : Nat :=
  byteAt appData 12 + byteAt appData 13 * 256

theorem gifLoopCountOf_lt (appData : List Nat) : gifLoopCountOf appData < 65536 := by
  unfold gifLoopCountOf
  have h1 := byteAt_lt256 appData 12
  have h2 := byteAt_lt256 appData 13
  omega

/-! ## JPEG bit reader/writer loops, block quantization, scan geometry and loops

    Models `jpeg_bit_fill` byte classification, `jpeg_write_bits` bit
    packing, `jpeg_encode_block` coefficient rounding and trailing-zero
    handling, and the decoder MCU/plane/upsample geometry
    (`jpeg.x:173-245, 560-700, 752-770, 845-905`). -/

inductive JpegByteClass where
  | data (b : Nat)
  | stuffed
  | restart
  | marker
  deriving Repr, DecidableEq

def jpegClassifyPair (b0 b1 : Nat) : JpegByteClass :=
  if b0 = 255 then
    if b1 = 0 then JpegByteClass.stuffed
    else if 208 ≤ b1 ∧ b1 ≤ 215 then JpegByteClass.restart
    else JpegByteClass.marker
  else JpegByteClass.data b0

theorem jpegClassifyPair_data (b1 b : Nat) (h : b ≠ 255) :
    jpegClassifyPair b b1 = JpegByteClass.data b := by
  unfold jpegClassifyPair; simp [h]

theorem jpegClassifyPair_stuffed : jpegClassifyPair 255 0 = JpegByteClass.stuffed := by
  decide

theorem jpegClassifyPair_restart (b1 : Nat) (h1 : 208 ≤ b1) (h2 : b1 ≤ 215) :
    jpegClassifyPair 255 b1 = JpegByteClass.restart := by
  unfold jpegClassifyPair; simp only [if_true, Nat.reduceEqDiff]
  rw [if_neg (by omega : b1 ≠ 0)]
  simp [h1, h2]

theorem jpegClassifyPair_marker (b1 : Nat) (h1 : b1 ≠ 0)
    (h2 : ¬ (208 ≤ b1 ∧ b1 ≤ 215)) :
    jpegClassifyPair 255 b1 = JpegByteClass.marker := by
  unfold jpegClassifyPair; simp [h1, h2]

/-- `jpeg_write_bits` bit-state step (`jpeg.x:752-769`): shift the `count`
    low bits of `value` into `buf`, add `count` to the bit counter, then
    emit whole bytes and keep the residual bits. -/
def jpegWriteBitsCount (cnt count : Nat) : Nat × Nat :=
  let total := cnt + count
  (total % 8, total / 8)

theorem jpegWriteBitsCount_partition (cnt count : Nat) :
    (jpegWriteBitsCount cnt count).1 + 8 * (jpegWriteBitsCount cnt count).2 = cnt + count := by
  unfold jpegWriteBitsCount
  have h := Nat.div_add_mod (cnt + count) 8
  dsimp only
  omega

theorem jpegWriteBitsCount_residue_lt (cnt count : Nat) :
    (jpegWriteBitsCount cnt count).1 < 8 := by
  unfold jpegWriteBitsCount
  exact Nat.mod_lt _ (by decide)

theorem jpegWriteBitsCount_exact (cnt : Nat) (hc : cnt < 8) :
    (jpegWriteBitsCount cnt (8 - cnt)).1 = 0 ∧
      (jpegWriteBitsCount cnt (8 - cnt)).2 = 1 := by
  unfold jpegWriteBitsCount
  have h : cnt + (8 - cnt) = 8 := by omega
  rw [h]
  decide

def jpegWriteBuffer (buf value count : Nat) : Nat :=
  buf * 2 ^ count + (value &&& ((1 <<< count) - 1))

theorem jpegWriteBuffer_mask_lt (buf value count : Nat) :
    (value &&& ((1 <<< count) - 1)) < 2 ^ count := by
  have hshift : (1 : Nat) <<< count = 2 ^ count := by rw [Nat.shiftLeft_eq, Nat.one_mul]
  rw [hshift]
  have hp : 0 < (2 : Nat) ^ count := Nat.pow_pos (by decide : 0 < 2)
  have hlt : (2 : Nat) ^ count - 1 < 2 ^ count := Nat.sub_one_lt (Nat.ne_of_gt hp)
  exact Nat.and_lt_two_pow value hlt

theorem jpegWriteBuffer_full_byte (buf value : Nat) :
    jpegWriteBuffer buf value 8 % 256 = (buf * 256 + value % 256) % 256 := by
  unfold jpegWriteBuffer
  have hmask : (value &&& ((1 : Nat) <<< 8 - 1)) = value % 256 := by
    have h := Nat.and_two_pow_sub_one_eq_mod value 8
    have h8 : (2 : Nat) ^ 8 - 1 = 255 := by decide
    rw [h8] at h
    have hsh : (1 : Nat) <<< 8 - 1 = 255 := by decide
    rw [hsh]
    exact h
  rw [hmask]

theorem jpegWriteBuffer_full_byte_mod (buf value : Nat) :
    jpegWriteBuffer buf value 8 % 256 = value % 256 := by
  rw [jpegWriteBuffer_full_byte]
  rw [Nat.add_mod]
  have h1 : buf * 256 % 256 = 0 := Nat.mul_mod_left buf 256
  rw [h1]
  simp only [Nat.zero_mod, Nat.zero_add, Nat.mod_mod]

/-- Stuffing in `jpeg_write_bits`: the emitted byte `value & 255` is pushed
    through `jpegStuffByte`, appending `0x00` after `0xFF`. -/
theorem jpegWriteBuffer_stuff_len (buf value : Nat) :
    (jpegStuffByte (jpegWriteBuffer buf value 8 % 256)).length =
      if jpegWriteBuffer buf value 8 % 256 = 255 then 2 else 1 := by
  unfold jpegStuffByte
  have hmod : jpegWriteBuffer buf value 8 % 256 % 256 = jpegWriteBuffer buf value 8 % 256 :=
    Nat.mod_mod _ _
  rw [hmod]
  by_cases h : jpegWriteBuffer buf value 8 % 256 = 255
  · rw [if_pos h, if_pos h, List.length_cons, List.length_cons, List.length_nil]
  · rw [if_neg h, if_neg h, List.length_cons, List.length_nil]

/-- `jpeg_encode_block` rounding (`jpeg.x:858-867`) for nonnegative real
    value `num/den` with positive denominator: round-to-nearest.  Model
    integer division-based rounding `(num + q/2) / q` for a quantized
    nonnegative coefficient of integer magnitude `num` and quant `q`. -/
def jpegQuantRound (num q : Nat) : Nat :=
  (num + q / 2) / q

theorem jpegQuantRound_le (num q : Nat) (hq : 0 < q) :
    jpegQuantRound num q ≤ num / q + 1 := by
  unfold jpegQuantRound
  have hdm := Nat.div_add_mod num q
  have hlt := Nat.mod_lt num hq
  have hq2 : q / 2 < q := by omega
  have hle : num + q / 2 < (num / q + 2) * q := by
    have hmul : (num / q + 2) * q = (num / q) * q + 2 * q := by rw [Nat.add_mul, Nat.two_mul]
    rw [hmul]
    have hcomm : q * (num / q) = (num / q) * q := Nat.mul_comm q (num / q)
    omega
  have h : (num + q / 2) / q < num / q + 2 := (Nat.div_lt_iff_lt_mul hq).mpr hle
  omega

theorem jpegQuantRound_zero (q : Nat) (hq : 0 < q) : jpegQuantRound 0 q = 0 := by
  unfold jpegQuantRound
  have h : q / 2 < q := by omega
  have h0 : (0 + q / 2) / q = 0 := by
    rw [Nat.zero_add]; exact Nat.div_eq_of_lt h
  exact h0

theorem jpegQuantRound_lt_quant (num q : Nat) (hq : 0 < q) (h : num < q) :
    jpegQuantRound num q ≤ 1 := by
  unfold jpegQuantRound
  have hle : num + q / 2 < q + q := by omega
  have hdiv : (num + q / 2) / q ≤ 1 := by
    apply Nat.le_of_lt_succ
    apply Nat.div_lt_of_lt_mul
    -- need num + q/2 < q * 2 ; use existence
    omega
  exact hdiv

/-- The DC difference in `jpeg_encode_block` (`jpeg.x:870`) is `coeffs[0]-prev`;
    its category is the amplitude bit length.  Encoded DC value after
    `jpeg_extend(amplitude_bits(d, c), c)` recovers the difference. -/
theorem jpegBlock_dc_roundtrip (diff : Int) :
    let c := jpegCategory diff
    jpegExtend (jpegAmplitudeBits diff c) c = diff := by
  intro c
  exact jpegAmplitudeExtend_roundtrip diff

/-- AC trailing-zero scan in `jpeg_encode_block` (`jpeg.x:875-879`): the
    loop `last_nonzero = 63; while coeffs[last] = 0 { last -= 1 }`
    returns the greatest index `≤ 63` with a nonzero coefficient, or 0
    if all AC coefficients vanish only exits at 0 (coeffs[0] is DC). -/
def jpegLastNonzeroAux (coeffs : List Nat) : Nat → Nat
  | 0 => 0
  | k + 1 =>
      if k < coeffs.length ∧ coeffs.getD k 0 ≠ 0 then k
      else jpegLastNonzeroAux coeffs k

theorem jpegLastNonzeroAux_le (coeffs : List Nat) (k : Nat) :
    jpegLastNonzeroAux coeffs k ≤ k := by
  induction k with
  | zero => simp [jpegLastNonzeroAux]
  | succ k ih =>
      unfold jpegLastNonzeroAux
      by_cases h : k < coeffs.length ∧ coeffs.getD k 0 ≠ 0
      · rw [if_pos h]; omega
      · rw [if_neg h]; omega

theorem jpegLastNonzeroAux_step_zero (coeffs : List Nat) (k : Nat)
    (h : ¬ (k < coeffs.length ∧ coeffs.getD k 0 ≠ 0)) :
    jpegLastNonzeroAux coeffs (k + 1) = jpegLastNonzeroAux coeffs k := by
  simp only [jpegLastNonzeroAux, h, if_false]

/-- If the coefficient at position `k` is nonzero and all positions above
    it up to `hi` are zero, a scan from `hi+1` lands on `k` (assuming
    `k` is in range of the list). -/
theorem jpegLastNonzeroAux_hit (coeffs : List Nat) (k : Nat)
    (hk : k < coeffs.length) (hkn : coeffs.getD k 0 ≠ 0) :
    jpegLastNonzeroAux coeffs (k + 1) = k := by
  unfold jpegLastNonzeroAux
  rw [if_pos (show k < coeffs.length ∧ coeffs.getD k 0 ≠ 0 from ⟨hk, hkn⟩)]

theorem jpegLastNonzeroAux_finds (coeffs : List Nat) (k hi : Nat)
    (hk : k < coeffs.length) (hkn : coeffs.getD k 0 ≠ 0)
    (hzero : ∀ i, k < i → i ≤ hi → coeffs.getD i 0 = 0) (hkh : k ≤ hi) :
    jpegLastNonzeroAux coeffs (hi + 1) = k := by
  induction hi with
  | zero =>
      have hk0 : k = 0 := by omega
      subst hk0
      exact jpegLastNonzeroAux_hit coeffs 0 hk hkn
  | succ hi ih =>
      by_cases heq : k = hi + 1
      · subst heq
        exact jpegLastNonzeroAux_hit coeffs (hi + 1) hk hkn
      · have hk_le : k ≤ hi := by omega
        have hstep : jpegLastNonzeroAux coeffs (hi + 2) =
            jpegLastNonzeroAux coeffs (hi + 1) := by
          apply jpegLastNonzeroAux_step_zero
          intro ⟨_, hnz⟩
          exact hnz (hzero (hi + 1) (by omega) (by omega))
        rw [hstep]
        exact ih (by intro i hi1 hi2; exact hzero i hi1 (by omega)) hk_le

theorem jpegLastNonzeroAux_all_zero (coeffs : List Nat) (k : Nat)
    (h : ∀ i, i ≤ k → coeffs.getD i 0 = 0) :
    jpegLastNonzeroAux coeffs (k + 1) = 0 := by
  induction k with
  | zero =>
      have h0 : jpegLastNonzeroAux coeffs 1 = jpegLastNonzeroAux coeffs 0 := by
        apply jpegLastNonzeroAux_step_zero
        intro ⟨_, hnz⟩
        exact hnz (h 0 (by omega))
      rw [h0]
      rfl
  | succ k ih =>
      have hstep : jpegLastNonzeroAux coeffs (k + 2) = jpegLastNonzeroAux coeffs (k + 1) := by
        apply jpegLastNonzeroAux_step_zero
        intro ⟨_, hnz⟩
        exact hnz (h (k + 1) (by omega))
      rw [hstep]
      exact ih (by intro i hi; exact h i (by omega))

/-- MCU grid geometry (`jpeg.x:588-590`): `mcus_x = ceil(width / mcu_w)`,
    `mcus_y = ceil(height / mcu_h)`.  Modelled as `(width + mcu_w - 1) /
    mcu_w`.  Proves nonempty coverage. -/
def jpegMcuCount (dim mcu : Nat) : Nat := (dim + mcu - 1) / mcu

theorem jpegMcuCount_zero (mcu : Nat) : jpegMcuCount 0 mcu = if mcu = 0 then 0 else (mcu - 1) / mcu := by
  unfold jpegMcuCount
  by_cases hm : mcu = 0
  · simp [hm]
  · have hpos : 0 < mcu := Nat.pos_of_ne_zero hm
    simp only [hm, if_false]
    congr 1
    omega

theorem jpegMcuCount_covers (dim mcu : Nat) (hm : 0 < mcu) :
    dim ≤ jpegMcuCount dim mcu * mcu := by
  unfold jpegMcuCount
  have hdm := Nat.div_add_mod (dim + mcu - 1) mcu
  have hlt := Nat.mod_lt (dim + mcu - 1) hm
  have hcomm : ((dim + mcu - 1) / mcu) * mcu = mcu * ((dim + mcu - 1) / mcu) :=
    Nat.mul_comm _ _
  rw [hcomm]
  omega

theorem jpegMcuCount_pos (dim mcu : Nat) (hd : 0 < dim) (hm : 0 < mcu) :
    0 < jpegMcuCount dim mcu := by
  unfold jpegMcuCount
  exact Nat.div_pos (by omega) hm

theorem jpegMcuCount_minimal (dim mcu k : Nat) (hm : 0 < mcu)
    (h : dim ≤ k * mcu) : jpegMcuCount dim mcu ≤ k := by
  unfold jpegMcuCount
  apply Nat.le_of_lt_succ
  rw [Nat.div_lt_iff_lt_mul hm]
  have hk : (k + 1) * mcu = k * mcu + mcu := by rw [Nat.add_mul, Nat.one_mul]
  rw [hk]
  omega

/-- Component downsample/upsample coordinates in `jpeg_decode`
    (`jpeg.x:718-735`): `sx = x * comp_h / mh`, then clamped to `pw - 1`
    when `pw > 0`.  Modeled directly as a function. -/
def jpegUpsampleX (x compH mh pw : Nat) : Nat :=
  let sx := x * compH / mh
  if sx < pw then sx else pw - 1

theorem jpegUpsampleX_lt (x compH mh pw : Nat) (hpw : 0 < pw) :
    jpegUpsampleX x compH mh pw < pw := by
  unfold jpegUpsampleX
  have h := Nat.mod_lt (x * compH / mh) hpw
  by_cases hb : x * compH / mh < pw
  · rw [if_pos hb]; exact hb
  · rw [if_neg hb]; omega

theorem jpegUpsampleX_same (x compH mh pw : Nat) (hpw : 0 < pw) (hmh : 0 < mh)
    (hfit : x * compH / mh < pw) :
    jpegUpsampleX x compH mh pw = x * compH / mh := by
  unfold jpegUpsampleX; rw [if_pos hfit]

theorem jpegUpsampleX_clamped (x compH mh pw : Nat) (hpw : 0 < pw)
    (h : pw ≤ x * compH / mh) :
    jpegUpsampleX x compH mh pw = pw - 1 := by
  unfold jpegUpsampleX
  have hnot : ¬ x * compH / mh < pw := by omega
  rw [if_neg hnot]

/-- Plane data indexing bound in `jpeg_decode`'s block write
    (`jpeg.x:632-648`): base `(mx*hcount+block_col)*8 + px` and
    `(my*vcount+block_row)*8 + py` are nonnegative and remain inside the
    plane dimension when block coordinates are inside. -/
theorem jpegBlockCoord_lt (base px bound : Nat) (hb : base + 8 ≤ bound) (hpx : px < 8) :
    base + px < bound := by omega

theorem jpegBlockCoord_base (mx hcount block_col px : Nat) (hpx : px < 8) :
    (mx * hcount + block_col) * 8 + px < (mx * hcount + block_col + 1) * 8 := by
  have h : (mx * hcount + block_col + 1) * 8 = (mx * hcount + block_col) * 8 + 8 := by
    rw [Nat.add_mul, Nat.one_mul]
  omega

/-- The decode MCU loop order (`jpeg.x:596-604`): `my` outer, `mx` inner, so
    linear MCU index `mcu_index = my * mcus_x + mx` increases by 1 each
    step within a row. -/
def jpegMcuIndex (mx my mcusX : Nat) : Nat := my * mcusX + mx

theorem jpegMcuIndex_lt (mx my mcusX mcusY : Nat) (hx : mx < mcusX) (hy : my < mcusY) :
    jpegMcuIndex mx my mcusX < mcusX * mcusY := by
  unfold jpegMcuIndex
  have : my * mcusX + mx < my * mcusX + mcusX := Nat.add_lt_add_left hx _
  have heq : my * mcusX + mcusX = (my + 1) * mcusX := by rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
  have hle : (my + 1) * mcusX ≤ mcusY * mcusX := Nat.mul_le_mul_right _ (by omega)
  have hcomm : mcusY * mcusX = mcusX * mcusY := Nat.mul_comm _ _
  omega

theorem jpegMcuIndex_step (mx my mcusX : Nat) :
    jpegMcuIndex (mx + 1) my mcusX = jpegMcuIndex mx my mcusX + 1 := by
  unfold jpegMcuIndex; omega

/-- ZRL and EOB detection on a symbol byte `rs` (< 256): `rs >>> 4`
    is the run and `rs &&& 15` the size (`jpeg.x:624-637`). -/
theorem jpegAcZRL (rs : Nat) (hr : rs < 256) :
    (rs >>> 4 = 15 ∧ rs &&& 15 = 0) ↔ rs = 240 := by
  have hshr : rs >>> 4 = rs / 2 ^ 4 := by rw [Nat.shiftRight_eq_div_pow]
  have h16 : (2 : Nat) ^ 4 = 16 := by decide
  rw [hshr, h16]
  have hand : rs &&& 15 = rs % 2 ^ 4 := by
    have := Nat.and_two_pow_sub_one_eq_mod rs 4
    have h15 : (2 : Nat) ^ 4 - 1 = 15 := by decide
    rw [h15] at this; exact this
  rw [hand]
  constructor
  · intro ⟨h1, h2⟩
    have hdiv := Nat.div_add_mod rs 16
    omega
  · intro h; subst h; decide

theorem jpegAcEOB (rs : Nat) (hr : rs < 256) :
    (rs >>> 4 = 0 ∧ rs &&& 15 = 0) ↔ rs = 0 := by
  have hshr : rs >>> 4 = rs / 2 ^ 4 := by rw [Nat.shiftRight_eq_div_pow]
  have h16 : (2 : Nat) ^ 4 = 16 := by decide
  rw [hshr, h16]
  have hand : rs &&& 15 = rs % 2 ^ 4 := by
    have := Nat.and_two_pow_sub_one_eq_mod rs 4
    have h15 : (2 : Nat) ^ 4 - 1 = 15 := by decide
    rw [h15] at this; exact this
  rw [hand]
  constructor
  · intro ⟨h1, h2⟩
    have hdiv := Nat.div_add_mod rs 16
    omega
  · intro h; subst h; decide

/-- `jpegScanComponentCount` from the SOS header (`jpeg.x:581`), non-zero
    check required by `jpegSosLengthOk`. -/
theorem jpegSos_length_component_count (data : List Nat) (lenPos comps : Nat)
    (h : jpegSosSegmentOk data lenPos comps = true) :
    0 < comps ∧ 6 + 2 * comps ≤ jpegU16BEAt data lenPos := by
  have hs := jpegSosSegmentOk_spec data lenPos comps h
  exact ⟨hs.1, hs.2.1⟩

/-- Plane size (`jpeg.x:590-594`): `pw = mcus_x * comp_h[c] * 8`, positive
    when `mcus_x > 0` and `comp_h[c] > 0`. -/
theorem jpegPlaneWidth_pos (mcusX h : Nat) (hm : 0 < mcusX) (hh : 0 < h) :
    0 < mcusX * h * 8 := by
  have : 0 < mcusX * h := Nat.mul_pos hm hh
  omega

/-- Blocks per MCU for a component: `hcount * vcount` block writes per
    component per MCU (`jpeg.x:600-606`). -/
def jpegBlocksPerMcu (hcount vcount : Nat) : Nat := hcount * vcount

theorem jpegBlocksPerMcu_pos (h v : Nat) (hh : 0 < h) (hv : 0 < v) :
    0 < jpegBlocksPerMcu h v :=
  Nat.mul_pos hh hv

/-- YCbCr 4:2:0 box filter in `jpeg_encode_impl` (`jpeg.x:934-938`):
    four subsample terms are summed and divided by 4. -/
def jpegAvg4 (a b c d : Int) : Int := (a + b + c + d) / 4

theorem jpegAvg4_same (a : Int) : jpegAvg4 a a a a = a := by
  unfold jpegAvg4
  have h : a + a + a + a = 4 * a := by omega
  rw [h]
  exact Int.mul_ediv_cancel_left a (by decide : (4 : Int) ≠ 0)

theorem jpegAvg4_le (a b c d m : Int) (ha : a ≤ m) (hb : b ≤ m) (hc : c ≤ m) (hd : d ≤ m) :
    jpegAvg4 a b c d ≤ m := by
  unfold jpegAvg4
  have hsum : a + b + c + d ≤ 4 * m := by omega
  have h4 : (0 : Int) < 4 := by decide
  have hsum' : a + b + c + d ≤ m * 4 := by omega
  have h4m : (a + b + c + d) / 4 ≤ (m * 4) / 4 := Int.ediv_le_ediv h4 hsum'
  have hmm : m * 4 / 4 = m := by
    rw [show m * 4 = 4 * m by omega]
    exact Int.mul_ediv_cancel_left m (by decide : (4 : Int) ≠ 0)
  rw [hmm] at h4m
  exact h4m

/-- `jpeg_scale_quant` outputs entries in `[1,255]`, so encoder quantization
    denominators are positive. -/
theorem jpegQuantPositive (base : List Nat) (q : Int) (i : Nat) (hi : i < 64) :
    let t := jpegScaleQuant base q
    0 < t.getD i 0 := by
  intro t
  have hm : t.getD i 0 ∈ t := by
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hi]
    exact List.getElem_mem hi
  have hb := jpegScaleQuant_mem_bounds base q (t.getD i 0) hm
  omega

theorem jpegScaleQuant_getD_bounds (base : List Nat) (q : Int) (i : Nat) (hi : i < 64) :
    let t := jpegScaleQuant base q
    1 ≤ t.getD i 0 ∧ t.getD i 0 ≤ 255 := by
  intro t
  have hm : t.getD i 0 ∈ t := by
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hi]
    exact List.getElem_mem hi
  exact jpegScaleQuant_mem_bounds base q (t.getD i 0) hm

theorem jpegEncodeBlock_zero_coeff (q : Nat) (hq : 0 < q) :
    jpegQuantRound 0 q = 0 := by
  unfold jpegQuantRound
  have h : q / 2 < q := by omega
  have h0 : (0 + q / 2) / q = 0 := by
    rw [Nat.zero_add]; exact Nat.div_eq_of_lt h
  exact h0

/-- Chroma raw values stay in the byte range for byte R, G, B inputs. -/
theorem jpegCbRaw_bounds (r g b : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256) :
    0 ≤ jpegCbRaw r g b ∧ jpegCbRaw r g b ≤ 256 := by
  unfold jpegCbRaw
  have hr' : 0 ≤ (r : Int) := Int.natCast_nonneg r
  have hg' : 0 ≤ (g : Int) := Int.natCast_nonneg g
  have hb' : 0 ≤ (b : Int) := Int.natCast_nonneg b
  have hrh : (r : Int) ≤ 255 := by omega
  have hgh : (g : Int) ≤ 255 := by omega
  have hbh : (b : Int) ≤ 255 := by omega
  have hnum_hi : -11056 * (r : Int) - 21712 * (g : Int) + 32768 * (b : Int) + 8421376 ≤
      32768 * 255 + 8421376 := by
    have h3 : 32768 * (b : Int) ≤ 32768 * 255 := by omega
    omega
  have hnum_lo : 0 ≤ -11056 * (r : Int) - 21712 * (g : Int) + 32768 * (b : Int) + 8421376 := by
    have h1 : 11056 * (r : Int) ≤ 11056 * 255 := by omega
    have h2 : 21712 * (g : Int) ≤ 21712 * 255 := by omega
    omega
  have h4 : (0 : Int) < (65536 : Int) := by decide
  have hdivhi : (-11056 * (r : Int) - 21712 * (g : Int) + 32768 * (b : Int) + 8421376) /
      (65536 : Int) ≤ ((32768 : Int) * 255 + 8421376) / (65536 : Int) :=
    Int.ediv_le_ediv h4 hnum_hi
  have hconst : ((32768 : Int) * 255 + 8421376) / (65536 : Int) = 256 := by decide
  rw [hconst] at hdivhi
  have hdivlo : (0 : Int) / 65536 ≤ (-11056 * (r : Int) - 21712 * (g : Int) + 32768 * (b : Int) + 8421376) / 65536 :=
    Int.ediv_le_ediv h4 hnum_lo
  have hzero : (0 : Int) / 65536 = 0 := by decide
  rw [hzero] at hdivlo
  exact ⟨hdivlo, hdivhi⟩

theorem jpegCrRaw_bounds (r g b : Nat) (hr : r < 256) (hg : g < 256) (hb : b < 256) :
    0 ≤ jpegCrRaw r g b ∧ jpegCrRaw r g b ≤ 256 := by
  unfold jpegCrRaw
  have hr' : 0 ≤ (r : Int) := Int.natCast_nonneg r
  have hg' : 0 ≤ (g : Int) := Int.natCast_nonneg g
  have hb' : 0 ≤ (b : Int) := Int.natCast_nonneg b
  have hrh : (r : Int) ≤ 255 := by omega
  have hgh : (g : Int) ≤ 255 := by omega
  have hbh : (b : Int) ≤ 255 := by omega
  have hnum_hi : 32768 * (r : Int) - 27440 * (g : Int) - 5328 * (b : Int) + 8421376 ≤
      32768 * 255 + 8421376 := by
    have h3 : 32768 * (r : Int) ≤ 32768 * 255 := by omega
    omega
  have hnum_lo : 0 ≤ 32768 * (r : Int) - 27440 * (g : Int) - 5328 * (b : Int) + 8421376 := by
    have h1 : 27440 * (g : Int) ≤ 27440 * 255 := by omega
    have h2 : 5328 * (b : Int) ≤ 5328 * 255 := by omega
    omega
  have h4 : (0 : Int) < (65536 : Int) := by decide
  have hdivhi : (32768 * (r : Int) - 27440 * (g : Int) - 5328 * (b : Int) + 8421376) /
      (65536 : Int) ≤ ((32768 : Int) * 255 + 8421376) / (65536 : Int) :=
    Int.ediv_le_ediv h4 hnum_hi
  have hconst : ((32768 : Int) * 255 + 8421376) / (65536 : Int) = 256 := by decide
  rw [hconst] at hdivhi
  have hdivlo : (0 : Int) / 65536 ≤ (32768 * (r : Int) - 27440 * (g : Int) - 5328 * (b : Int) + 8421376) / 65536 :=
    Int.ediv_le_ediv h4 hnum_lo
  have hzero : (0 : Int) / 65536 = 0 := by decide
  rw [hzero] at hdivlo
  exact ⟨hdivlo, hdivhi⟩

end XDesign.Stdlib.Image
