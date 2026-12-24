// Self-contained general signed arbitrary-precision integer implementation.
//
// Numbers use sign + magnitude with little-endian base 10^9 limbs.  The
// implementation provides decimal parsing/formatting, comparison, addition,
// subtraction, negation, absolute value, schoolbook multiplication, and
// truncating division/remainder using Knuth's algorithm D.

use std::cmp::Ordering;
use std::fmt;
use std::ops::{Add, Div, Mul, Neg, Rem, Sub};
use std::str::FromStr;

const BASE: u64 = 1_000_000_000;

#[derive(Clone, Debug, Eq, PartialEq)]
pub struct BigInt {
    negative: bool,
    limbs: Vec<u32>,
}

fn trim_vec(limbs: &mut Vec<u32>) {
    while limbs.len() > 1 && *limbs.last().unwrap() == 0 {
        limbs.pop();
    }
    if limbs.is_empty() {
        limbs.push(0);
    }
}

fn is_zero_limbs(limbs: &[u32]) -> bool {
    limbs.len() == 1 && limbs[0] == 0
}

fn cmp_mag(a: &[u32], b: &[u32]) -> Ordering {
    if a.len() != b.len() {
        return a.len().cmp(&b.len());
    }
    for i in (0..a.len()).rev() {
        if a[i] != b[i] {
            return a[i].cmp(&b[i]);
        }
    }
    Ordering::Equal
}

fn add_mag(a: &[u32], b: &[u32]) -> Vec<u32> {
    let n = a.len().max(b.len());
    let mut out = Vec::with_capacity(n + 1);
    let mut carry = 0u64;
    for i in 0..n {
        let av = a.get(i).copied().unwrap_or(0) as u64;
        let bv = b.get(i).copied().unwrap_or(0) as u64;
        let sum = av + bv + carry;
        out.push((sum % BASE) as u32);
        carry = sum / BASE;
    }
    if carry > 0 {
        out.push(carry as u32);
    }
    out
}

fn sub_mag(a: &[u32], b: &[u32]) -> Vec<u32> {
    // Requires |a| >= |b|.
    let mut out = Vec::with_capacity(a.len());
    let mut borrow = 0u64;
    for i in 0..a.len() {
        let av = a[i] as u64;
        let bv = b.get(i).copied().unwrap_or(0) as u64 + borrow;
        if av >= bv {
            out.push((av - bv) as u32);
            borrow = 0;
        } else {
            out.push((av + BASE - bv) as u32);
            borrow = 1;
        }
    }
    trim_vec(&mut out);
    out
}

fn mul_mag(a: &[u32], b: &[u32]) -> Vec<u32> {
    if is_zero_limbs(a) || is_zero_limbs(b) {
        return vec![0];
    }
    let mut out = vec![0u32; a.len() + b.len()];
    for (i, &ad) in a.iter().enumerate() {
        let mut carry = 0u64;
        for (j, &bd) in b.iter().enumerate() {
            let cur = out[i + j] as u64 + ad as u64 * bd as u64 + carry;
            out[i + j] = (cur % BASE) as u32;
            carry = cur / BASE;
        }
        let mut k = i + b.len();
        while carry > 0 {
            if k < out.len() {
                let cur = out[k] as u64 + carry;
                out[k] = (cur % BASE) as u32;
                carry = cur / BASE;
                k += 1;
            } else {
                out.push((carry % BASE) as u32);
                carry /= BASE;
            }
        }
    }
    trim_vec(&mut out);
    out
}

fn mul_limbs_limb(limbs: &[u32], factor: u64) -> (Vec<u32>, u32) {
    let mut out = Vec::with_capacity(limbs.len() + 1);
    let mut carry = 0u64;
    for &digit in limbs {
        let cur = digit as u64 * factor + carry;
        out.push((cur % BASE) as u32);
        carry = cur / BASE;
    }
    (out, carry as u32)
}

fn div_limbs_limb(limbs: &[u32], divisor: u64) -> (Vec<u32>, u32) {
    let mut quotient = vec![0u32; limbs.len()];
    let mut rem = 0u64;
    for i in (0..limbs.len()).rev() {
        let cur = rem * BASE + limbs[i] as u64;
        quotient[i] = (cur / divisor) as u32;
        rem = cur % divisor;
    }
    (quotient, rem as u32)
}

fn divmod_abs(u: &[u32], v: &[u32]) -> (Vec<u32>, Vec<u32>) {
    if is_zero_limbs(v) {
        panic!("division by zero");
    }
    if cmp_mag(u, v) == Ordering::Less {
        return (vec![0], u.to_vec());
    }
    if v.len() == 1 {
        let (mut quotient, rem) = div_limbs_limb(u, v[0] as u64);
        trim_vec(&mut quotient);
        return (quotient, vec![rem]);
    }

    let n = v.len();
    let m = u.len() - n;
    let scale = BASE / (v[n - 1] as u64 + 1);

    let (mut un, un_carry) = mul_limbs_limb(u, scale);
    if un_carry > 0 {
        un.push(un_carry);
    }
    while un.len() < u.len() + 1 {
        un.push(0);
    }

    let (mut vn, vn_carry) = mul_limbs_limb(v, scale);
    if vn_carry > 0 {
        vn.push(vn_carry);
    }
    vn.resize(n, 0);

    let mut quotient = vec![0u32; m + 1];
    for j in (0..=m).rev() {
        let numerator = un[j + n] as u64 * BASE + un[j + n - 1] as u64;
        let mut qhat = numerator / vn[n - 1] as u64;
        let mut rhat = numerator % vn[n - 1] as u64;
        loop {
            let too_big = qhat >= BASE
                || (n >= 2
                    && qhat.saturating_mul(vn[n - 2] as u64)
                        > BASE
                            .saturating_mul(rhat)
                            .saturating_add(un[j + n - 2] as u64));
            if !too_big {
                break;
            }
            qhat -= 1;
            rhat += vn[n - 1] as u64;
            if rhat >= BASE {
                break;
            }
        }

        let mut borrow = 0u64;
        for i in 0..n {
            let p = qhat * vn[i] as u64 + borrow;
            let sub = p % BASE;
            borrow = p / BASE;
            let cur = un[j + i] as u64;
            if cur < sub {
                un[j + i] = (cur + BASE - sub) as u32;
                borrow += 1;
            } else {
                un[j + i] = (cur - sub) as u32;
            }
        }
        let top = un[j + n] as i64 - borrow as i64;
        if top < 0 {
            qhat -= 1;
            let mut carry = 0u64;
            for i in 0..n {
                let sum = un[j + i] as u64 + vn[i] as u64 + carry;
                if sum >= BASE {
                    un[j + i] = (sum - BASE) as u32;
                    carry = 1;
                } else {
                    un[j + i] = sum as u32;
                    carry = 0;
                }
            }
            un[j + n] = (top + carry as i64) as u32;
        } else {
            un[j + n] = top as u32;
        }
        quotient[j] = qhat as u32;
    }
    trim_vec(&mut quotient);

    let mut remainder = un[..n].to_vec();
    trim_vec(&mut remainder);
    if scale != 1 {
        let (mut scaled, _) = div_limbs_limb(&remainder, scale);
        trim_vec(&mut scaled);
        remainder = scaled;
    }
    (quotient, remainder)
}

impl BigInt {
    pub fn zero() -> Self {
        BigInt {
            negative: false,
            limbs: vec![0],
        }
    }

    pub fn from_i64(value: i64) -> Self {
        let mut magnitude = value.unsigned_abs();
        let mut limbs = Vec::new();
        while magnitude > 0 {
            limbs.push((magnitude % BASE) as u32);
            magnitude /= BASE;
        }
        BigInt::from_mag(limbs, value < 0)
    }

    fn from_mag(mut limbs: Vec<u32>, negative: bool) -> Self {
        trim_vec(&mut limbs);
        let is_zero = is_zero_limbs(&limbs);
        BigInt {
            negative: negative && !is_zero,
            limbs,
        }
    }

    pub fn parse(text: &str) -> Option<Self> {
        let bytes = text.as_bytes();
        if bytes.is_empty() {
            return None;
        }
        let mut negative = false;
        let mut index = 0usize;
        if bytes[0] == b'+' || bytes[0] == b'-' {
            negative = bytes[0] == b'-';
            index = 1;
        }
        if index >= bytes.len() {
            return None;
        }
        let digits = &text[index..];
        if !digits.bytes().all(|byte| byte.is_ascii_digit()) {
            return None;
        }
        let mut limbs = Vec::new();
        let mut end = digits.len();
        while end > 0 {
            let start = end.saturating_sub(9);
            let chunk: u32 = digits[start..end].parse().ok()?;
            limbs.push(chunk);
            end = start;
        }
        Some(BigInt::from_mag(limbs, negative))
    }

    pub fn is_zero(&self) -> bool {
        is_zero_limbs(&self.limbs)
    }

    pub fn is_negative(&self) -> bool {
        self.negative && !self.is_zero()
    }

    pub fn sign(&self) -> i32 {
        if self.is_zero() {
            0
        } else if self.negative {
            -1
        } else {
            1
        }
    }

    pub fn abs(&self) -> Self {
        BigInt {
            negative: false,
            limbs: self.limbs.clone(),
        }
    }

    pub fn negate(&self) -> Self {
        if self.is_zero() {
            return self.clone();
        }
        BigInt {
            negative: !self.negative,
            limbs: self.limbs.clone(),
        }
    }

    pub fn to_i64(&self) -> Option<i64> {
        let mut magnitude: i128 = 0;
        for &digit in self.limbs.iter().rev() {
            magnitude = magnitude
                .checked_mul(BASE as i128)?
                .checked_add(digit as i128)?;
        }
        let signed = if self.negative { -magnitude } else { magnitude };
        if signed < i64::MIN as i128 || signed > i64::MAX as i128 {
            None
        } else {
            Some(signed as i64)
        }
    }

    fn add_signed(&self, other: &Self, flip_other: bool) -> Self {
        let other_negative = if flip_other && !other.is_zero() {
            !other.negative
        } else {
            other.negative
        };
        if self.is_zero() {
            return BigInt::from_mag(other.limbs.clone(), other_negative);
        }
        if other.is_zero() {
            return self.clone();
        }
        if self.negative == other_negative {
            return BigInt::from_mag(add_mag(&self.limbs, &other.limbs), self.negative);
        }
        match cmp_mag(&self.limbs, &other.limbs) {
            Ordering::Equal => BigInt::zero(),
            Ordering::Greater => {
                BigInt::from_mag(sub_mag(&self.limbs, &other.limbs), self.negative)
            }
            Ordering::Less => {
                BigInt::from_mag(sub_mag(&other.limbs, &self.limbs), other_negative)
            }
        }
    }

    pub fn add(&self, other: &Self) -> Self {
        self.add_signed(other, false)
    }

    pub fn sub(&self, other: &Self) -> Self {
        self.add_signed(other, true)
    }

    pub fn mul(&self, other: &Self) -> Self {
        if self.is_zero() || other.is_zero() {
            return BigInt::zero();
        }
        let limbs = mul_mag(&self.limbs, &other.limbs);
        BigInt::from_mag(limbs, self.negative != other.negative)
    }

    pub fn divmod(&self, other: &Self) -> (Self, Self) {
        if other.is_zero() {
            panic!("division by zero");
        }
        let (quotient_limbs, remainder_limbs) = divmod_abs(&self.limbs, &other.limbs);
        let quotient = BigInt::from_mag(
            quotient_limbs,
            self.negative != other.negative,
        );
        let remainder = BigInt::from_mag(remainder_limbs, self.negative);
        (quotient, remainder)
    }

    pub fn div(&self, other: &Self) -> Self {
        self.divmod(other).0
    }

    pub fn rem(&self, other: &Self) -> Self {
        self.divmod(other).1
    }
}

impl Ord for BigInt {
    fn cmp(&self, other: &Self) -> Ordering {
        if self.negative != other.negative {
            return if self.negative {
                Ordering::Less
            } else {
                Ordering::Greater
            };
        }
        let order = cmp_mag(&self.limbs, &other.limbs);
        if self.negative {
            order.reverse()
        } else {
            order
        }
    }
}

impl PartialOrd for BigInt {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl fmt::Display for BigInt {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        if self.negative {
            write!(f, "-")?;
        }
        let highest = self.limbs.len() - 1;
        write!(f, "{}", self.limbs[highest])?;
        for i in (0..highest).rev() {
            write!(f, "{:09}", self.limbs[i])?;
        }
        Ok(())
    }
}

impl FromStr for BigInt {
    type Err = ();

    fn from_str(text: &str) -> Result<Self, Self::Err> {
        BigInt::parse(text).ok_or(())
    }
}

impl From<i64> for BigInt {
    fn from(value: i64) -> Self {
        BigInt::from_i64(value)
    }
}

impl Add for &BigInt {
    type Output = BigInt;

    fn add(self, rhs: &BigInt) -> BigInt {
        BigInt::add(self, rhs)
    }
}

impl Sub for &BigInt {
    type Output = BigInt;

    fn sub(self, rhs: &BigInt) -> BigInt {
        BigInt::sub(self, rhs)
    }
}

impl Mul for &BigInt {
    type Output = BigInt;

    fn mul(self, rhs: &BigInt) -> BigInt {
        BigInt::mul(self, rhs)
    }
}

impl Div for &BigInt {
    type Output = BigInt;

    fn div(self, rhs: &BigInt) -> BigInt {
        BigInt::div(self, rhs)
    }
}

impl Rem for &BigInt {
    type Output = BigInt;

    fn rem(self, rhs: &BigInt) -> BigInt {
        BigInt::rem(self, rhs)
    }
}

impl Neg for &BigInt {
    type Output = BigInt;

    fn neg(self) -> BigInt {
        BigInt::negate(self)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn arithmetic_samples() {
        let a = BigInt::parse("123456789012345678901234567890").unwrap();
        let b = BigInt::parse("-987654321098765432109876543210").unwrap();
        assert_eq!(a.add(&b).to_string(), "-864197532086419753208641975320");
        assert_eq!(
            a.mul(&b).to_string(),
            "-121932631137021795226185032733622923332237463801111263526900"
        );
        let c = BigInt::parse("123456789012345678901").unwrap();
        let d = BigInt::parse("1000000007").unwrap();
        let (q, r) = c.divmod(&d);
        assert_eq!(q.to_string(), "123456788148");
        assert_eq!(r.to_string(), "148161865");
        assert_eq!(q.mul(&d).add(&r), c);
        assert_eq!(
            BigInt::from_i64(-7).div(&BigInt::from_i64(3)).to_string(),
            "-2"
        );
        assert_eq!(
            BigInt::from_i64(-7).rem(&BigInt::from_i64(3)).to_string(),
            "-1"
        );
    }
}
