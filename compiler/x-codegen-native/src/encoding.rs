//! 机器码编码器
//!
//! 将汇编指令编码为机器码字节序列

use crate::arch::{TargetArch, X86Register};

// ============================================================================
// 编码器 trait
// ============================================================================

/// 机器码编码器 trait
pub trait MachineCodeEncoder {
    /// 获取目标架构
    fn arch(&self) -> TargetArch;

    /// 编码指令并返回字节序列
    fn encode(&mut self) -> Vec<u8>;
}

// ============================================================================
// x86-64 编码器
// ============================================================================

/// x86-64 机器码编码器
///
/// 支持基本指令的编码，遵循 Intel 64 和 AMD64 架构手册
pub struct X86_64Encoder {
    /// 输出缓冲区
    buffer: Vec<u8>,
    /// REX 前缀
    rex: Option<u8>,
    /// 是否需要 67 前缀（地址大小覆盖）
    address_size_override: bool,
    /// 是否需要 48 前缀（操作数大小覆盖）
    operand_size_override: bool,
}

impl X86_64Encoder {
    /// 创建新的 x86-64 编码器
    pub fn new() -> Self {
        Self {
            buffer: Vec::new(),
            rex: None,
            address_size_override: false,
            operand_size_override: false,
        }
    }

    /// 清空编码器状态
    pub fn clear(&mut self) {
        self.buffer.clear();
        self.rex = None;
        self.address_size_override = false;
        self.operand_size_override = false;
    }

    /// 获取编码结果
    pub fn result(&self) -> &[u8] {
        &self.buffer
    }

    /// 写入字节
    pub fn emit_byte(&mut self, b: u8) -> &mut Self {
        self.buffer.push(b);
        self
    }

    /// 写入字（16 位）
    pub fn emit_word(&mut self, w: u16) -> &mut Self {
        self.buffer.extend_from_slice(&w.to_le_bytes());
        self
    }

    /// 写入双字（32 位）
    pub fn emit_dword(&mut self, d: u32) -> &mut Self {
        self.buffer.extend_from_slice(&d.to_le_bytes());
        self
    }

    /// 写入四字（64 位）
    pub fn emit_qword(&mut self, q: u64) -> &mut Self {
        self.buffer.extend_from_slice(&q.to_le_bytes());
        self
    }

    /// 设置 REX 前缀
    pub fn set_rex(&mut self, w: bool, r: bool, x: bool, b: bool) -> &mut Self {
        let mut rex = 0x40; // REX 前缀基础值
        if w {
            rex |= 0x08; // REX.W
        }
        if r {
            rex |= 0x04; // REX.R
        }
        if x {
            rex |= 0x02; // REX.X
        }
        if b {
            rex |= 0x01; // REX.B
        }
        self.rex = Some(rex);
        self
    }

    /// 设置 REX.W 前缀（64 位操作数）
    pub fn set_rex_w(&mut self) -> &mut Self {
        self.set_rex(true, false, false, false)
    }

    /// 发射前缀
    pub fn emit_prefixes(&mut self) -> &mut Self {
        if self.operand_size_override {
            self.emit_byte(0x66);
        }
        if self.address_size_override {
            self.emit_byte(0x67);
        }
        // REX 是单指令状态：消费后复位，否则未显式 set_rex 的后续指令
        //（如条件式 set_rex 的 SSE 载入）会继承上一指令的扩展位。
        if let Some(rex) = self.rex.take() {
            self.emit_byte(rex);
        }
        self
    }

    /// 编码 ModR/M 字节
    ///
    /// ModR/M 字节格式：
    /// - Mod (2 bits): 寻址模式
    /// - Reg/Opcode (3 bits): 寄存器或操作码扩展
    /// - R/M (3 bits): 寄存器/内存操作数
    pub fn modrm(&self, mod_: u8, reg: u8, rm: u8) -> u8 {
        ((mod_ & 0x03) << 6) | ((reg & 0x07) << 3) | (rm & 0x07)
    }

    /// 编码 SIB 字节
    ///
    /// SIB 字节格式：
    /// - Scale (2 bits): 比例因子 (1, 2, 4, 8)
    /// - Index (3 bits): 索引寄存器
    /// - Base (3 bits): 基址寄存器
    pub fn sib(&self, scale: u8, index: u8, base: u8) -> u8 {
        let scale_bits = match scale {
            1 => 0,
            2 => 1,
            4 => 2,
            8 => 3,
            _ => 0,
        };
        ((scale_bits & 0x03) << 6) | ((index & 0x07) << 3) | (base & 0x07)
    }

    /// 内存操作数基址为 rsp/r12 时，ModR/M 的 r/m=100 要求附加 SIB 字节。
    /// SIB = scale=1、index=100（无索引）、base=100（rsp/r12）。
    fn emit_base_sib(&mut self, base_num: u8) {
        if base_num & 0x07 == 4 {
            self.emit_byte(self.sib(1, 4, 4));
        }
    }

    /// 发射 mod=00 形式的内存操作数 ModR/M（`reg_field` 为 ModR/M 的 reg 位）。
    ///
    /// base 低 3 位是 100（rsp/r12）时必须补 SIB 字节，否则解码器会把
    /// 后面指令的首字节当成 SIB；是 101（rbp/r13）时 mod=00 会被解释为
    /// RIP 相对，改用 mod=01 + disp8=0。
    fn emit_mem0_modrm(&mut self, reg_field: u8, base_num: u8) {
        let base_low = base_num & 0x07;
        if base_low == 5 {
            self.emit_byte(self.modrm(1, reg_field, base_low));
            self.emit_byte(0);
        } else {
            self.emit_byte(self.modrm(0, reg_field, base_low));
            if base_low == 4 {
                self.emit_byte(self.sib(1, 4, 4));
            }
        }
    }

    /// 获取 x86-64 寄存器编号 (0-15)
    pub fn reg_number(reg: X86Register) -> (u8, bool) {
        let (num, needs_rex) = match reg {
            X86Register::Rax | X86Register::Eax | X86Register::Ax | X86Register::Al => (0, false),
            X86Register::Rbx | X86Register::Ebx | X86Register::Bx | X86Register::Bl => (3, false),
            X86Register::Rcx | X86Register::Ecx | X86Register::Cx | X86Register::Cl => (1, false),
            X86Register::Rdx | X86Register::Edx | X86Register::Dx | X86Register::Dl => (2, false),
            X86Register::Rsi | X86Register::Esi | X86Register::Si | X86Register::Sil => (6, false),
            X86Register::Rdi | X86Register::Edi | X86Register::Di | X86Register::Dil => (7, false),
            X86Register::Rbp | X86Register::Ebp | X86Register::Bp | X86Register::Bpl => (5, false),
            X86Register::Rsp | X86Register::Esp | X86Register::Sp | X86Register::Spl => (4, false),
            X86Register::R8 | X86Register::R8d | X86Register::R8w | X86Register::R8b => (8, true),
            X86Register::R9 | X86Register::R9d | X86Register::R9w | X86Register::R9b => (9, true),
            X86Register::R10 | X86Register::R10d | X86Register::R10w | X86Register::R10b => {
                (10, true)
            }
            X86Register::R11 | X86Register::R11d | X86Register::R11w | X86Register::R11b => {
                (11, true)
            }
            X86Register::R12 | X86Register::R12d | X86Register::R12w | X86Register::R12b => {
                (12, true)
            }
            X86Register::R13 | X86Register::R13d | X86Register::R13w | X86Register::R13b => {
                (13, true)
            }
            X86Register::R14 | X86Register::R14d | X86Register::R14w | X86Register::R14b => {
                (14, true)
            }
            X86Register::R15 | X86Register::R15d | X86Register::R15w | X86Register::R15b => {
                (15, true)
            }
            _ => (0, false),
        };
        (num, needs_rex)
    }

    // ========================================================================
    // 基本指令编码
    // ========================================================================

    /// 编码 MOV r64, imm64
    ///
    /// 操作码: REX.W + B8+ rd
    pub fn mov_reg_imm64(&mut self, dest: X86Register, imm: u64) -> &mut Self {
        let (num, needs_rex) = Self::reg_number(dest);
        if needs_rex {
            self.set_rex(true, false, false, num >= 8);
        } else {
            self.set_rex_w();
        }
        self.emit_prefixes();
        self.emit_byte(0xB8 + (num & 0x07));
        self.emit_qword(imm);
        self
    }

    /// 编码 MOV r64, r64
    ///
    /// 操作码: REX.W + 89 /r
    pub fn mov_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _dest_rex) = Self::reg_number(dest);
        let (src_num, _src_rex) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// 编码 MOV r64, [r64 + disp32]
    ///
    /// 操作码: REX.W + 8B /r
    pub fn mov_reg_mem(&mut self, dest: X86Register, base: X86Register, disp: i32) -> &mut Self {
        let (dest_num, dest_rex) = Self::reg_number(dest);
        let (base_num, base_rex) = Self::reg_number(base);
        self.set_rex(true, dest_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x8B);
        self.emit_byte(self.modrm(2, dest_num & 0x07, base_num & 0x07));
        self.emit_base_sib(base_num);
        self.emit_dword(disp as u32);
        let _ = (dest_rex, base_rex);
        self
    }

    /// 编码 MOV [r64 + disp32], r64
    pub fn mov_mem_reg(&mut self, base: X86Register, disp: i32, src: X86Register) -> &mut Self {
        let (src_num, _) = Self::reg_number(src);
        let (base_num, _) = Self::reg_number(base);
        self.set_rex(true, src_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_byte(self.modrm(2, src_num & 0x07, base_num & 0x07));
        self.emit_base_sib(base_num);
        self.emit_dword(disp as u32);
        self
    }

    /// MOV r64, [base + index*8]：REX.W + 8B /r，SIB scale=8。
    ///
    /// 用于类型化列表的 8 字节元素读取。base 为 rbp/r13 时 mod=01 并用
    /// disp8=0，避免 mod=00 下 r/m=101 的 RIP 相对语义。
    pub fn mov_reg_mem_idx8(
        &mut self,
        dest: X86Register,
        base: X86Register,
        index: X86Register,
    ) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        let base_low = base_num & 0x07;
        let mod_ = if base_low == 5 { 1 } else { 0 };
        self.set_rex(true, dest_num >= 8, index_num >= 8, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x8B);
        self.emit_byte(self.modrm(mod_, dest_num & 0x07, 4));
        self.emit_byte(self.sib(8, index_num & 0x07, base_low));
        if mod_ == 1 {
            self.emit_byte(0);
        }
        self
    }

    /// MOV r64, [base + index*8 + disp32]：REX.W + 8B /r，SIB scale=8，mod=10。
    ///
    /// 把 `idx + k` 的下标常量折进寻址位移：编译器生成的下标通常是
    /// `i*3 + 1` 这样的形式，省去每次访问的 add。
    pub fn mov_reg_mem_idx8_disp(
        &mut self,
        dest: X86Register,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        self.set_rex(true, dest_num >= 8, index_num >= 8, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x8B);
        self.emit_byte(self.modrm(2, dest_num & 0x07, 4));
        self.emit_byte(self.sib(8, index_num & 0x07, base_num & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// MOV [base + index*8 + disp32], r64：REX.W + 89 /r，SIB scale=8，mod=10。
    pub fn mov_mem_idx8_disp_reg(
        &mut self,
        base: X86Register,
        index: X86Register,
        disp: i32,
        src: X86Register,
    ) -> &mut Self {
        let (src_num, _) = Self::reg_number(src);
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        self.set_rex(true, src_num >= 8, index_num >= 8, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_byte(self.modrm(2, src_num & 0x07, 4));
        self.emit_byte(self.sib(8, index_num & 0x07, base_num & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// MOVSD xmm, [base + index*8 + disp32] : F2 0F 10 /r，SIB scale=8，mod=10。
    ///
    /// 类型化双精度列表的无检查读取可以直接落进 XMM，避免 rax 中转。
    pub fn movsd_xmm_mem_idx8_disp(
        &mut self,
        xmm: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        self.emit_byte(0xF2);
        if xmm >= 8 || index_num >= 8 || base_num >= 8 {
            self.set_rex(false, xmm >= 8, index_num >= 8, base_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x10);
        self.emit_byte(self.modrm(2, xmm & 0x07, 4));
        self.emit_byte(self.sib(8, index_num & 0x07, base_num & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// MOVSD [base + index*8 + disp32], xmm : F2 0F 11 /r，SIB scale=8，mod=10。
    ///
    /// 类型化双精度列表的存储可以直接从 XMM（提升寄存器或暂存）写入，
    /// 省去 `movq r64,xmm` + GPR 存储的位模式搬运。
    pub fn movsd_mem_idx8_disp_xmm(
        &mut self,
        base: X86Register,
        index: X86Register,
        disp: i32,
        xmm: u8,
    ) -> &mut Self {
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        self.emit_byte(0xF2);
        if xmm >= 8 || index_num >= 8 || base_num >= 8 {
            self.set_rex(false, xmm >= 8, index_num >= 8, base_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x11);
        self.emit_byte(self.modrm(2, xmm & 0x07, 4));
        self.emit_byte(self.sib(8, index_num & 0x07, base_num & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// MOVSD xmm, [rip + disp32] : F2 0F 10 /r，mod=00，r/m=101。
    ///
    /// disp 由调用方登记 .rodata 的 PC32 重定位（常量池）。
    pub fn movsd_xmm_rip(&mut self, xmm: u8, disp: i32) -> &mut Self {
        self.emit_byte(0xF2);
        if xmm >= 8 {
            self.set_rex(false, xmm >= 8, false, false);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x10);
        self.emit_byte(self.modrm(0, xmm & 0x07, 5));
        self.emit_dword(disp as u32);
        self
    }

    /// MOV [base + index*8], r64：REX.W + 89 /r，SIB scale=8。
    pub fn mov_mem_idx8_reg(
        &mut self,
        base: X86Register,
        index: X86Register,
        src: X86Register,
    ) -> &mut Self {
        let (src_num, _) = Self::reg_number(src);
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        let base_low = base_num & 0x07;
        let mod_ = if base_low == 5 { 1 } else { 0 };
        self.set_rex(true, src_num >= 8, index_num >= 8, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_byte(self.modrm(mod_, src_num & 0x07, 4));
        self.emit_byte(self.sib(8, index_num & 0x07, base_low));
        if mod_ == 1 {
            self.emit_byte(0);
        }
        self
    }

    /// 编码 PUSH r64
    ///
    /// 操作码: 50+ rd
    pub fn push_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, needs_rex) = Self::reg_number(reg);
        if needs_rex {
            self.set_rex(false, false, false, true);
            self.emit_prefixes();
        }
        self.emit_byte(0x50 + (num & 0x07));
        self
    }

    /// 编码 POP r64
    ///
    /// 操作码: 58+ rd
    pub fn pop_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, needs_rex) = Self::reg_number(reg);
        if needs_rex {
            self.set_rex(false, false, false, true);
            self.emit_prefixes();
        }
        self.emit_byte(0x58 + (num & 0x07));
        self
    }

    /// 编码 ADD r64, r64
    ///
    /// 操作码: REX.W + 01 /r
    pub fn add_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x01);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// 编码 SUB r64, r64
    ///
    /// 操作码: REX.W + 29 /r
    pub fn sub_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x29);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// 编码 IMUL r64, r64
    ///
    /// 操作码: REX.W + 0F AF /r
    pub fn imul_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, dest_num >= 8, false, src_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0xAF);
        self.emit_byte(self.modrm(3, dest_num & 0x07, src_num & 0x07));
        self
    }

    /// 编码 IMUL r64, r64, imm32
    ///
    /// 操作码: REX.W + 69 /r id
    pub fn imul_reg_imm32(&mut self, dest: X86Register, src: X86Register, imm: i32) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, dest_num >= 8, false, src_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x69);
        self.emit_byte(self.modrm(3, dest_num & 0x07, src_num & 0x07));
        self.emit_dword(imm as u32);
        self
    }

    /// 编码 XOR r64, r64 (常用于清零)
    ///
    /// 操作码: REX.W + 31 /r
    pub fn xor_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x31);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// 编码 MOV r32, r32（无 REX.W）
    ///
    /// 32 位写入自动清零高半，`mov eax, eax` 即把 rax 零扩展为低 32 位。
    pub fn mov_r32_r32(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        if dest_num >= 8 || src_num >= 8 {
            self.set_rex(false, src_num >= 8, false, dest_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// 编码 POPCNT r64, r64
    ///
    /// 操作码: F3 REX.W + 0F B8 /r（POPCNT 需要 SSE4.2/POPCNT 特性位）
    pub fn popcnt_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.emit_byte(0xF3);
        self.set_rex(true, dest_num >= 8, false, src_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0xB8);
        self.emit_byte(self.modrm(3, dest_num & 0x07, src_num & 0x07));
        self
    }

    /// 编码 CMP r64, r64
    ///
    /// 操作码: REX.W + 39 /r
    pub fn cmp_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x39);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// 编码 CMP r64, imm32
    ///
    /// 操作码: REX.W + 83 /7 ib（imm8）或 81 /7 id（imm32）
    pub fn cmp_reg_imm32(&mut self, dest: X86Register, imm: i64) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        if (-128..=127).contains(&imm) {
            self.emit_byte(0x83);
            self.emit_byte(self.modrm(3, 7, num & 0x07));
            self.emit_byte(imm as u8);
        } else {
            self.emit_byte(0x81);
            self.emit_byte(self.modrm(3, 7, num & 0x07));
            self.emit_dword(imm as i32 as u32);
        }
        self
    }

    /// 编码 TEST r64, r64
    ///
    /// 操作码: REX.W + 85 /r
    pub fn test_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x85);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// 编码 CALL rel32
    ///
    /// 操作码: E8 cd
    pub fn call_rel32(&mut self, offset: i32) -> &mut Self {
        self.emit_byte(0xE8);
        self.emit_dword(offset as u32);
        self
    }

    /// 编码 CALL r64 (间接调用)
    ///
    /// 操作码: REX.W + FF /2
    pub fn call_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, needs_rex) = Self::reg_number(reg);
        if needs_rex {
            self.set_rex(false, false, false, num >= 8);
            self.emit_prefixes();
        }
        self.emit_byte(0xFF);
        self.emit_byte(self.modrm(3, 2, num & 0x07));
        self
    }

    /// 编码 RET
    ///
    /// 操作码: C3
    pub fn ret(&mut self) -> &mut Self {
        self.emit_byte(0xC3);
        self
    }

    /// 编码 NOP
    ///
    /// 操作码: 90
    pub fn nop(&mut self) -> &mut Self {
        self.emit_byte(0x90);
        self
    }

    /// 编码 LEA r64, [r64 + disp32]
    ///
    /// 操作码: REX.W + 8D /r
    pub fn lea_reg_mem(&mut self, dest: X86Register, base: X86Register, disp: i32) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        self.set_rex(true, dest_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x8D);
        self.emit_byte(self.modrm(2, dest_num & 0x07, base_num & 0x07));
        self.emit_base_sib(base_num);
        self.emit_dword(disp as u32);
        self
    }

    /// LEA r64, [base + index] : REX.W 8D /r，SIB scale=1，disp32=0。
    /// 两个寄存器相加一次完成（定长栈数组的双寄存器下标等）。
    pub fn lea_reg_base_idx(
        &mut self,
        dest: X86Register,
        base: X86Register,
        index: X86Register,
    ) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        self.set_rex(true, dest_num >= 8, index_num >= 8, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x8D);
        self.emit_byte(self.modrm(2, dest_num & 0x07, 4));
        self.emit_byte(self.sib(1, index_num & 0x07, base_num & 0x07));
        self.emit_dword(0);
        self
    }

    /// LEA r64, [base + index*2^scale + disp32]：REX.W 8D /r，SIB 显式给出
    /// 缩放因子。用于 `元素指针 + 下标*8` 一步求出块拷贝起址。
    pub fn lea_reg_base_idx_scaled(
        &mut self,
        dest: X86Register,
        base: X86Register,
        index: X86Register,
        scale: u8,
        disp: i32,
    ) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        self.set_rex(true, dest_num >= 8, index_num >= 8, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x8D);
        self.emit_byte(self.modrm(2, dest_num & 0x07, 4));
        self.emit_byte(self.sib(scale, index_num & 0x07, base_num & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// 编码条件跳转 (Jcc)
    ///
    /// 操作码: 0F 8x cd
    pub fn jcc(&mut self, cond: Condition, offset: i32) -> &mut Self {
        self.emit_byte(0x0F);
        self.emit_byte(0x80 | (cond as u8));
        self.emit_dword(offset as u32);
        self
    }

    /// 编码 JMP rel32
    ///
    /// 操作码: E9 cd
    pub fn jmp_rel32(&mut self, offset: i32) -> &mut Self {
        self.emit_byte(0xE9);
        self.emit_dword(offset as u32);
        self
    }

    /// 编码 SETcc r8
    ///
    /// 操作码: 0F 9x /r
    pub fn setcc(&mut self, cond: Condition, reg: X86Register) -> &mut Self {
        let (num, needs_rex) = Self::reg_number(reg);
        if needs_rex {
            self.set_rex(false, false, false, num >= 8);
            self.emit_prefixes();
        }
        self.emit_byte(0x0F);
        self.emit_byte(0x90 | (cond as u8));
        self.emit_byte(self.modrm(3, 0, num & 0x07));
        self
    }

    /// 编码 CMOVcc r64, r64
    ///
    /// 操作码: REX.W + 0F 4x /r
    pub fn cmovcc_reg_reg(
        &mut self,
        cond: Condition,
        dest: X86Register,
        src: X86Register,
    ) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, dest_num >= 8, false, src_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x40 | (cond as u8));
        self.emit_byte(self.modrm(3, dest_num & 0x07, src_num & 0x07));
        self
    }

    /// 编码 MOVZX r64, r8
    ///
    /// 操作码: REX.W + 0F B6 /r
    pub fn movzx_r64_r8(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, dest_num >= 8, false, src_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0xB6);
        self.emit_byte(self.modrm(3, dest_num & 0x07, src_num & 0x07));
        self
    }

    /// 编码 INC r64
    ///
    /// 操作码: REX.W + FF /0
    pub fn inc_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, _needs_rex) = Self::reg_number(reg);
        // 始终使用 REX.W 保证 64 位运算（否则 inc eax 会清零高 32 位）。
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xFF);
        self.emit_byte(self.modrm(3, 0, num & 0x07));
        self
    }

    /// 编码 DEC r64
    ///
    /// 操作码: REX.W + FF /1
    pub fn dec_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, _needs_rex) = Self::reg_number(reg);
        // 始终使用 REX.W 保证 64 位运算（否则 dec eax 会清零高 32 位）。
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xFF);
        self.emit_byte(self.modrm(3, 1, num & 0x07));
        self
    }

    /// 编码 NEG r64
    ///
    /// 操作码: REX.W + F7 /3
    pub fn neg_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, _needs_rex) = Self::reg_number(reg);
        // 始终使用 REX.W 保证 64 位运算（否则 neg eax 会清零高 32 位）。
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xF7);
        self.emit_byte(self.modrm(3, 3, num & 0x07));
        self
    }

    /// 编码 NOT r64
    ///
    /// 操作码: REX.W + F7 /2
    pub fn not_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, _needs_rex) = Self::reg_number(reg);
        // 始终使用 REX.W 保证 64 位运算。
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xF7);
        self.emit_byte(self.modrm(3, 2, num & 0x07));
        self
    }

    /// 编码 IDIV r64
    ///
    /// 操作码: REX.W + F7 /7
    pub fn idiv_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, _needs_rex) = Self::reg_number(reg);
        // 始终使用 REX.W：idiv r/m32 只用 edx:eax，会截断 64 位被除数。
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xF7);
        self.emit_byte(self.modrm(3, 7, num & 0x07));
        self
    }

    /// 编码 MUL r64（无符号乘，rdx:rax = rax * r/m64）
    ///
    /// 操作码: REX.W + F7 /4
    pub fn mul_reg(&mut self, reg: X86Register) -> &mut Self {
        let (num, _) = Self::reg_number(reg);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xF7);
        self.emit_byte(self.modrm(3, 4, num & 0x07));
        self
    }

    /// 编码 CQO (Convert Quadword to Octaword)
    ///
    /// 操作码: REX.W + 99
    pub fn cqo(&mut self) -> &mut Self {
        self.set_rex_w();
        self.emit_prefixes();
        self.emit_byte(0x99);
        self
    }

    // ========================================================================
    // 直出机器码所需的扩展指令形式
    // ========================================================================

    /// MOV r64, imm32（符号扩展）
    ///
    /// 操作码: REX.W + C7 /0 id
    pub fn mov_reg_imm32(&mut self, dest: X86Register, imm: i32) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xC7);
        self.emit_byte(self.modrm(3, 0, num & 0x07));
        self.emit_dword(imm as u32);
        self
    }

    /// 智能加载立即数：能放进 i32 用 C7（7 字节），否则 movabs（10 字节）
    pub fn mov_reg_imm(&mut self, dest: X86Register, imm: i64) -> &mut Self {
        if imm >= i32::MIN as i64 && imm <= i32::MAX as i64 {
            self.mov_reg_imm32(dest, imm as i32)
        } else {
            self.mov_reg_imm64(dest, imm as u64)
        }
    }

    /// ADD r64, imm32
    ///
    /// 操作码: REX.W + 81 /0 id
    pub fn add_reg_imm32(&mut self, dest: X86Register, imm: i32) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x81);
        self.emit_byte(self.modrm(3, 0, num & 0x07));
        self.emit_dword(imm as u32);
        self
    }

    /// SUB r64, imm32
    ///
    /// 操作码: REX.W + 81 /5 id
    pub fn sub_reg_imm32(&mut self, dest: X86Register, imm: i32) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x81);
        self.emit_byte(self.modrm(3, 5, num & 0x07));
        self.emit_dword(imm as u32);
        self
    }

    /// AND/OR/XOR r64, imm32（`ext` 分别是 /4、/1、/6）。
    fn logic_reg_imm32(&mut self, dest: X86Register, ext: u8, imm: i32) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x81);
        self.emit_byte(self.modrm(3, ext, num & 0x07));
        self.emit_dword(imm as u32);
        self
    }

    /// AND r64, imm32
    pub fn and_reg_imm32(&mut self, dest: X86Register, imm: i32) -> &mut Self {
        self.logic_reg_imm32(dest, 4, imm)
    }

    /// OR r64, imm32
    pub fn or_reg_imm32(&mut self, dest: X86Register, imm: i32) -> &mut Self {
        self.logic_reg_imm32(dest, 1, imm)
    }

    /// XOR r64, imm32
    pub fn xor_reg_imm32(&mut self, dest: X86Register, imm: i32) -> &mut Self {
        self.logic_reg_imm32(dest, 6, imm)
    }

    /// SHR/SAR r64, imm8（`ext` 分别是 /5、/7）。
    fn shift_reg_imm8(&mut self, dest: X86Register, ext: u8, imm: u8) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xC1);
        self.emit_byte(self.modrm(3, ext, num & 0x07));
        self.emit_byte(imm);
        self
    }

    /// SHR r64, imm8
    pub fn shr_reg_imm8(&mut self, dest: X86Register, imm: u8) -> &mut Self {
        self.shift_reg_imm8(dest, 5, imm)
    }

    /// SAR r64, imm8
    pub fn sar_reg_imm8(&mut self, dest: X86Register, imm: u8) -> &mut Self {
        self.shift_reg_imm8(dest, 7, imm)
    }

    /// AND r64, r64
    ///
    /// 操作码: REX.W + 21 /r
    pub fn and_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x21);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// OR r64, r64
    ///
    /// 操作码: REX.W + 09 /r
    pub fn or_reg_reg(&mut self, dest: X86Register, src: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (src_num, _) = Self::reg_number(src);
        self.set_rex(true, src_num >= 8, false, dest_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x09);
        self.emit_byte(self.modrm(3, src_num & 0x07, dest_num & 0x07));
        self
    }

    /// SHL r64, CL: REX.W + D3 /4
    pub fn shl_reg_cl(&mut self, dest: X86Register) -> &mut Self {
        self.shift_reg_cl(dest, 4)
    }

    /// SHR r64, CL: REX.W + D3 /5
    pub fn shr_reg_cl(&mut self, dest: X86Register) -> &mut Self {
        self.shift_reg_cl(dest, 5)
    }

    /// SAR r64, CL: REX.W + D3 /7
    pub fn sar_reg_cl(&mut self, dest: X86Register) -> &mut Self {
        self.shift_reg_cl(dest, 7)
    }

    fn shift_reg_cl(&mut self, dest: X86Register, ext: u8) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xD3);
        self.emit_byte(self.modrm(3, ext, num & 0x07));
        self
    }

    /// SHL r64, imm8: REX.W + C1 /4 ib
    pub fn shl_reg_imm8(&mut self, dest: X86Register, imm: u8) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, false, false, num >= 8);
        self.emit_prefixes();
        self.emit_byte(0xC1);
        self.emit_byte(self.modrm(3, 4, num & 0x07));
        self.emit_byte(imm);
        self
    }

    /// LEA r64, [rip + disp32]
    ///
    /// 操作码: REX.W + 8D /r，ModRM mod=00 rm=101 (RIP 相对)
    /// disp32 通常先填 0，由重定位/链接器修补。
    pub fn lea_reg_rip(&mut self, dest: X86Register, disp: i32) -> &mut Self {
        let (num, _) = Self::reg_number(dest);
        self.set_rex(true, num >= 8, false, false);
        self.emit_prefixes();
        self.emit_byte(0x8D);
        self.emit_byte(self.modrm(0, num & 0x07, 5));
        self.emit_dword(disp as u32);
        self
    }

    /// MOV r64, [base] (mod=00, disp=0；任意 GPR 基址)
    pub fn mov_reg_mem0(&mut self, dest: X86Register, base: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        self.set_rex(true, dest_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x8B);
        self.emit_mem0_modrm(dest_num & 0x07, base_num);
        self
    }

    /// MOV [base], r64 (mod=00, disp=0；任意 GPR 基址)
    pub fn mov_mem0_reg(&mut self, base: X86Register, src: X86Register) -> &mut Self {
        let (src_num, _) = Self::reg_number(src);
        let (base_num, _) = Self::reg_number(base);
        self.set_rex(true, src_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_mem0_modrm(src_num & 0x07, base_num);
        self
    }

    // ========================================================================
    // SSE2 标量双精度浮点（xmm 以编号 0..15 表示）
    // ========================================================================

    /// 通用：发射 [prefix?] [REX.W?] 0F op /r （reg=xmm_a, rm=xmm_b）
    fn sse_rr(&mut self, prefix: Option<u8>, rex_w: bool, op: u8, a: u8, b: u8) {
        if let Some(p) = prefix {
            self.emit_byte(p);
        }
        if rex_w || a >= 8 || b >= 8 {
            self.set_rex(rex_w, a >= 8, false, b >= 8);
            self.emit_prefixes();
        }
        self.emit_byte(0x0F);
        self.emit_byte(op);
        self.emit_byte(self.modrm(3, a & 0x07, b & 0x07));
    }

    /// MOVQ xmm, r64 : 66 REX.W 0F 6E /r
    pub fn movq_xmm_gpr(&mut self, xmm: u8, gpr: X86Register) -> &mut Self {
        let (g, _) = Self::reg_number(gpr);
        self.emit_byte(0x66);
        self.set_rex(true, xmm >= 8, false, g >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x6E);
        self.emit_byte(self.modrm(3, xmm & 0x07, g & 0x07));
        self
    }

    /// MOVQ r64, xmm : 66 REX.W 0F 7E /r
    pub fn movq_gpr_xmm(&mut self, gpr: X86Register, xmm: u8) -> &mut Self {
        let (g, _) = Self::reg_number(gpr);
        self.emit_byte(0x66);
        self.set_rex(true, xmm >= 8, false, g >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x7E);
        self.emit_byte(self.modrm(3, xmm & 0x07, g & 0x07));
        self
    }

    /// ADDSD xmm_a, xmm_b : F2 0F 58 /r
    pub fn addsd(&mut self, a: u8, b: u8) -> &mut Self {
        self.sse_rr(Some(0xF2), false, 0x58, a, b);
        self
    }
    /// SUBSD : F2 0F 5C /r
    pub fn subsd(&mut self, a: u8, b: u8) -> &mut Self {
        self.sse_rr(Some(0xF2), false, 0x5C, a, b);
        self
    }
    /// MULSD : F2 0F 59 /r
    pub fn mulsd(&mut self, a: u8, b: u8) -> &mut Self {
        self.sse_rr(Some(0xF2), false, 0x59, a, b);
        self
    }
    /// DIVSD : F2 0F 5E /r
    pub fn divsd(&mut self, a: u8, b: u8) -> &mut Self {
        self.sse_rr(Some(0xF2), false, 0x5E, a, b);
        self
    }
    /// SQRTSD : F2 0F 51 /r
    pub fn sqrtsd(&mut self, a: u8, b: u8) -> &mut Self {
        self.sse_rr(Some(0xF2), false, 0x51, a, b);
        self
    }
    /// UCOMISD xmm_a, xmm_b : 66 0F 2E /r
    pub fn ucomisd(&mut self, a: u8, b: u8) -> &mut Self {
        self.sse_rr(Some(0x66), false, 0x2E, a, b);
        self
    }
    /// UCOMISD xmm, m64 : 66 0F 2E /r —— 右操作数直接取自帧槽/静态内存，
    /// 省去装入 GPR 再移回 XMM 的位模式往返。
    pub fn ucomisd_mem(&mut self, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.emit_byte(0x66);
        if xmm >= 8 || b >= 8 {
            self.set_rex(false, xmm >= 8, false, b >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x2E);
        self.emit_byte(self.modrm(2, xmm & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }
    /// UCOMISD xmm, [base + index*8 + disp32] : 66 0F 2E /r，SIB scale=8。
    pub fn ucomisd_mem_idx8(
        &mut self,
        xmm: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (base_num, _) = Self::reg_number(base);
        let (index_num, _) = Self::reg_number(index);
        self.emit_byte(0x66);
        if xmm >= 8 || index_num >= 8 || base_num >= 8 {
            self.set_rex(false, xmm >= 8, index_num >= 8, base_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x2E);
        self.emit_byte(self.modrm(2, xmm & 0x07, 4));
        self.emit_byte(self.sib(8, index_num & 0x07, base_num & 0x07));
        self.emit_dword(disp as u32);
        self
    }
    /// XORPS xmm_a, xmm_b : 0F 57 /r （清零）
    pub fn xorps(&mut self, a: u8, b: u8) -> &mut Self {
        self.sse_rr(None, false, 0x57, a, b);
        self
    }
    /// CVTSI2SD xmm, r64 : F2 REX.W 0F 2A /r
    pub fn cvtsi2sd(&mut self, xmm: u8, gpr: X86Register) -> &mut Self {
        let (g, _) = Self::reg_number(gpr);
        self.emit_byte(0xF2);
        self.set_rex(true, xmm >= 8, false, g >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x2A);
        self.emit_byte(self.modrm(3, xmm & 0x07, g & 0x07));
        self
    }
    /// CVTTSD2SI r64, xmm : F2 REX.W 0F 2C /r
    pub fn cvttsd2si(&mut self, gpr: X86Register, xmm: u8) -> &mut Self {
        let (g, _) = Self::reg_number(gpr);
        self.emit_byte(0xF2);
        self.set_rex(true, g >= 8, false, xmm >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x2C);
        self.emit_byte(self.modrm(3, g & 0x07, xmm & 0x07));
        self
    }
    /// MOVSD xmm, [base+disp] : F2 0F 10 /r
    pub fn movsd_xmm_mem(&mut self, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.emit_byte(0xF2);
        if xmm >= 8 || b >= 8 {
            self.set_rex(false, xmm >= 8, false, b >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x10);
        self.emit_byte(self.modrm(2, xmm & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }
    /// MOVAPD xmm, xmm : 66 0F 28 /r (register-to-register copy)
    pub fn movapd_reg_reg(&mut self, dst: u8, src: u8) -> &mut Self {
        self.emit_byte(0x66);
        if dst >= 8 || src >= 8 {
            self.set_rex(false, dst >= 8, false, src >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x28);
        self.emit_byte(self.modrm(3, dst & 0x07, src & 0x07));
        self
    }

    /// MOVSD [base+disp], xmm : F2 0F 11 /r
    pub fn movsd_mem_xmm(&mut self, base: X86Register, disp: i32, xmm: u8) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.emit_byte(0xF2);
        if xmm >= 8 || b >= 8 {
            self.set_rex(false, xmm >= 8, false, b >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x11);
        self.emit_byte(self.modrm(2, xmm & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// MOVUPD xmm, [base+disp] : 66 0F 10 /r（未对齐 16 字节载入）
    pub fn movupd_xmm_mem(&mut self, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.emit_byte(0x66);
        if xmm >= 8 || b >= 8 {
            self.set_rex(false, xmm >= 8, false, b >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x10);
        self.emit_byte(self.modrm(2, xmm & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// MOVUPD [base+disp], xmm : 66 0F 11 /r（未对齐 16 字节存储）
    pub fn movupd_mem_xmm(&mut self, base: X86Register, disp: i32, xmm: u8) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.emit_byte(0x66);
        if xmm >= 8 || b >= 8 {
            self.set_rex(false, xmm >= 8, false, b >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0x11);
        self.emit_byte(self.modrm(2, xmm & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// 双精度算术的寄存器-内存形式：`op xmm, m64`（操作数顺序与 reg-reg
    /// 形式一致，源在内存）。用于浮点表达式深度超过暂存寄存器预算的
    /// 回退路径。
    fn sse_rm(&mut self, opcode: u8, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.emit_byte(0xF2);
        if xmm >= 8 || b >= 8 {
            self.set_rex(false, xmm >= 8, false, b >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(2, xmm & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// ADDSD xmm, m64 : F2 0F 58 /r
    pub fn addsd_mem(&mut self, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        self.sse_rm(0x58, xmm, base, disp)
    }
    /// SUBSD xmm, m64 : F2 0F 5C /r
    pub fn subsd_mem(&mut self, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        self.sse_rm(0x5C, xmm, base, disp)
    }
    /// MULSD xmm, m64 : F2 0F 59 /r
    pub fn mulsd_mem(&mut self, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        self.sse_rm(0x59, xmm, base, disp)
    }
    /// DIVSD xmm, m64 : F2 0F 5E /r
    pub fn divsd_mem(&mut self, xmm: u8, base: X86Register, disp: i32) -> &mut Self {
        self.sse_rm(0x5E, xmm, base, disp)
    }

    // ---- AVX（VEX）标量双精度编码 ----
    //
    // 三段式 VEX 前缀：`v<op>sd dest, src1, src2`。src1 经 vvvv 字段编码
    // （只能来自寄存器），src2 可以是寄存器或内存操作数，因此同一条指令
    // 可以完成「拷贝 + 运算」，避免 SSE 两操作数形式为保护源操作数而额外
    // 发出的 movapd。

    /// 写 VEX3 前缀。`r/x/b` 为 REX 语义位（寄存器编号 ≥8 时为 true），
    /// `vvvv` 是第一个源寄存器编号（未使用时传 0 → 字段全 1），`pp` 为
    /// 隐含前缀：0 无、1=66、2=F3、3=F2。`l` 置 1 表示 256 位操作数，
    /// `map` 为 opcode map：1=0F、2=0F38、3=0F3A。
    #[allow(
        clippy::too_many_arguments,
        reason = "parameters mirror the fields of a VEX3 prefix"
    )]
    fn vex3_full(
        &mut self,
        r: bool,
        x: bool,
        b: bool,
        w: bool,
        l: bool,
        map: u8,
        vvvv: u8,
        pp: u8,
    ) {
        self.emit_byte(0xC4);
        let r_bit = if r { 0 } else { 1 };
        let x_bit = if x { 0 } else { 1 };
        let b_bit = if b { 0 } else { 1 };
        self.emit_byte((r_bit << 7) | (x_bit << 6) | (b_bit << 5) | (map & 0x1F));
        let w_bit = if w { 1 } else { 0 };
        let l_bit = if l { 1 } else { 0 };
        self.emit_byte((w_bit << 7) | (((!vvvv) & 0x0F) << 3) | (l_bit << 2) | (pp & 0x03));
    }

    fn vex3(&mut self, r: bool, x: bool, b: bool, w: bool, vvvv: u8, pp: u8) {
        self.vex3_full(r, x, b, w, false, 1, vvvv, pp)
    }

    fn vex_sd_rr(&mut self, opcode: u8, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex3(dest >= 8, false, src2 >= 8, false, src1, 3);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(3, dest & 0x07, src2 & 0x07));
        self
    }

    fn vex_sd_rm(
        &mut self,
        opcode: u8,
        dest: u8,
        src1: u8,
        base: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3(dest >= 8, false, b >= 8, false, src1, 3);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(2, dest & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// `v<op>sd xmm, xmm, [base + index*8 + disp]`：SIB scale=8 的 VEX 形式。
    /// 定长栈数组按下标读取时可作为单条算术指令的内存操作数。
    fn vex_sd_rm_idx8(
        &mut self,
        opcode: u8,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3(dest >= 8, x >= 8, b >= 8, false, src1, 3);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(2, dest & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// `v<op>sd xmm, xmm, [rip+disp]`：常量池操作数。
    fn vex_sd_rip(&mut self, opcode: u8, dest: u8, src1: u8, disp: i32) -> &mut Self {
        self.vex3(dest >= 8, false, false, false, src1, 3);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(0, dest & 0x07, 0x05));
        self.emit_dword(disp as u32);
        self
    }

    /// VADDSD dest, src1, src2 : C4 .. F2 0F 58 /r
    pub fn vaddsd_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_sd_rr(0x58, dest, src1, src2)
    }
    /// VSUBSD
    pub fn vsubsd_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_sd_rr(0x5C, dest, src1, src2)
    }
    /// VMULSD
    pub fn vmulsd_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_sd_rr(0x59, dest, src1, src2)
    }
    /// VDIVSD
    pub fn vdivsd_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_sd_rr(0x5E, dest, src1, src2)
    }
    /// VADDSD dest, src1, [base+disp]
    pub fn vaddsd_rm(&mut self, dest: u8, src1: u8, base: X86Register, disp: i32) -> &mut Self {
        self.vex_sd_rm(0x58, dest, src1, base, disp)
    }
    /// VSUBSD dest, src1, [base+disp]
    pub fn vsubsd_rm(&mut self, dest: u8, src1: u8, base: X86Register, disp: i32) -> &mut Self {
        self.vex_sd_rm(0x5C, dest, src1, base, disp)
    }
    /// VMULSD dest, src1, [base+disp]
    pub fn vmulsd_rm(&mut self, dest: u8, src1: u8, base: X86Register, disp: i32) -> &mut Self {
        self.vex_sd_rm(0x59, dest, src1, base, disp)
    }
    /// VDIVSD dest, src1, [base+disp]
    pub fn vdivsd_rm(&mut self, dest: u8, src1: u8, base: X86Register, disp: i32) -> &mut Self {
        self.vex_sd_rm(0x5E, dest, src1, base, disp)
    }
    /// VADDSD dest, src1, [base + index*8 + disp]
    pub fn vaddsd_rm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_sd_rm_idx8(0x58, dest, src1, base, index, disp)
    }
    /// VSUBSD dest, src1, [base + index*8 + disp]
    pub fn vsubsd_rm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_sd_rm_idx8(0x5C, dest, src1, base, index, disp)
    }
    /// VMULSD dest, src1, [base + index*8 + disp]
    pub fn vmulsd_rm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_sd_rm_idx8(0x59, dest, src1, base, index, disp)
    }
    /// VDIVSD dest, src1, [base + index*8 + disp]
    pub fn vdivsd_rm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_sd_rm_idx8(0x5E, dest, src1, base, index, disp)
    }
    /// VADDSD dest, src1, [rip+disp]
    pub fn vaddsd_rip(&mut self, dest: u8, src1: u8, disp: i32) -> &mut Self {
        self.vex_sd_rip(0x58, dest, src1, disp)
    }
    /// VSUBSD dest, src1, [rip+disp]
    pub fn vsubsd_rip(&mut self, dest: u8, src1: u8, disp: i32) -> &mut Self {
        self.vex_sd_rip(0x5C, dest, src1, disp)
    }
    /// VMULSD dest, src1, [rip+disp]
    pub fn vmulsd_rip(&mut self, dest: u8, src1: u8, disp: i32) -> &mut Self {
        self.vex_sd_rip(0x59, dest, src1, disp)
    }
    /// VDIVSD dest, src1, [rip+disp]
    pub fn vdivsd_rip(&mut self, dest: u8, src1: u8, disp: i32) -> &mut Self {
        self.vex_sd_rip(0x5E, dest, src1, disp)
    }

    // ---- AVX（VEX）打包双精度编码 ----
    //
    // 两条同除数的标量除法可以合并成一条 128 位打包除法：每道的 IEEE 结果
    // 与标量 VDIVSD 逐位相同，除以器的吞吐只付一次。

    /// `v<op>pd dest, src1, src2`：VEX.128.66.0F 前缀、双精度打包操作数。
    fn vex_pd_xmm_rr(&mut self, opcode: u8, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex3(dest >= 8, false, src2 >= 8, false, src1, 1);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(3, dest & 0x07, src2 & 0x07));
        self
    }

    /// VDIVPD dest, src1, src2 : C4 .. 66 0F 5E /r
    pub fn vdivpd_xmm(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_xmm_rr(0x5E, dest, src1, src2)
    }
    /// VADDPD dest, src1, src2 : C4 .. 66 0F 58 /r
    pub fn vaddpd_xmm(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_xmm_rr(0x58, dest, src1, src2)
    }
    /// VSUBPD dest, src1, src2 : C4 .. 66 0F 5C /r
    pub fn vsubpd_xmm(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_xmm_rr(0x5C, dest, src1, src2)
    }
    /// VMULPD dest, src1, src2 : C4 .. 66 0F 59 /r
    pub fn vmulpd_xmm(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_xmm_rr(0x59, dest, src1, src2)
    }

    /// `v<op>pd xmm, xmm, [base + index*8 + disp]`：VEX.128.66.0F 的 SIB 形式。
    /// 相邻两道的列表元素可一次打包乘/加/减。
    fn vex_pd_rm_idx8(
        &mut self,
        opcode: u8,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3(dest >= 8, x >= 8, b >= 8, false, src1, 1);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(2, dest & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }
    /// VADDPD dest, src1, [base + index*8 + disp]
    pub fn vaddpd_xmm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_pd_rm_idx8(0x58, dest, src1, base, index, disp)
    }
    /// VSUBPD dest, src1, [base + index*8 + disp]
    pub fn vsubpd_xmm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_pd_rm_idx8(0x5C, dest, src1, base, index, disp)
    }
    /// VMULPD dest, src1, [base + index*8 + disp]
    pub fn vmulpd_xmm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_pd_rm_idx8(0x59, dest, src1, base, index, disp)
    }

    /// VMOVUPD xmm, [base + index*8 + disp] : VEX.128.66.0F 10 /r（未对齐）
    pub fn vmovupd_xmm_idx8(
        &mut self,
        xmm: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3(xmm >= 8, x >= 8, b >= 8, false, 0, 1);
        self.emit_byte(0x10);
        self.emit_byte(self.modrm(2, xmm & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }
    /// VMOVUPD [base + index*8 + disp], xmm : VEX.128.66.0F 11 /r（未对齐）
    pub fn vmovupd_idx8_mem(
        &mut self,
        base: X86Register,
        index: X86Register,
        disp: i32,
        xmm: u8,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3(xmm >= 8, x >= 8, b >= 8, false, 0, 1);
        self.emit_byte(0x11);
        self.emit_byte(self.modrm(2, xmm & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// VMOVHPD dest, src1, [base + disp] : VEX.128.66.0F 16 /r。
    /// 低 64 位取 src1，高 64 位从内存载入（打包一对道的第二个叶子）。
    pub fn vmovhpd_xmm_mem(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3(dest >= 8, false, b >= 8, false, src1, 1);
        self.emit_byte(0x16);
        self.emit_byte(self.modrm(2, dest & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// VMOVHPD dest, src1, [base + index*8 + disp]
    pub fn vmovhpd_xmm_idx8(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3(dest >= 8, x >= 8, b >= 8, false, src1, 1);
        self.emit_byte(0x16);
        self.emit_byte(self.modrm(2, dest & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// VMOVHPD dest, src1, [rip+disp]
    pub fn vmovhpd_xmm_rip(&mut self, dest: u8, src1: u8, disp: i32) -> &mut Self {
        self.vex3(dest >= 8, false, false, false, src1, 1);
        self.emit_byte(0x16);
        self.emit_byte(self.modrm(0, dest & 0x07, 5));
        self.emit_dword(disp as u32);
        self
    }
    /// VANDPD dest, src1, [rip+disp] : VEX.128.66.0F 54 /r，mod=00，r/m=101。
    /// VEX 内存操作数不要求 16 字节对齐（常量池按 8 字节对齐即可）。
    pub fn vandpd_xmm_rip(&mut self, dest: u8, src1: u8, disp: i32) -> &mut Self {
        self.vex3(dest >= 8, false, false, false, src1, 1);
        self.emit_byte(0x54);
        self.emit_byte(self.modrm(0, dest & 0x07, 5));
        self.emit_dword(disp as u32);
        self
    }
    /// VUNPCKLPD dest, src1, src2 : 取两源的 64 位低位拼成一对。
    pub fn vunpcklpd_xmm(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_xmm_rr(0x14, dest, src1, src2)
    }
    /// VUNPCKHPD dest, src1, src2 : 取两源的 64 位高位拼成一对。
    pub fn vunpckhpd_xmm(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_xmm_rr(0x15, dest, src1, src2)
    }
    /// VMOVDDUP dest, src : 把 64 位低位复制到两个 64 位道。
    pub fn vmovddup_xmm(&mut self, dest: u8, src: u8) -> &mut Self {
        self.vex3(dest >= 8, false, src >= 8, false, 0, 3);
        self.emit_byte(0x12);
        self.emit_byte(self.modrm(3, dest & 0x07, src & 0x07));
        self
    }
    /// VMOVDDUP dest, [base+disp] : 从 8 字节内存复制到两个 64 位道。
    pub fn vmovddup_mem(&mut self, dest: u8, base: X86Register, disp: i32) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3(dest >= 8, false, b >= 8, false, 0, 3);
        self.emit_byte(0x12);
        self.emit_byte(self.modrm(2, dest & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// VCMPSD dest, src1, src2, imm8 : VEX.128.F2.0F C2 /r ib。
    /// 谓词取有序比较：1 = LT_OS、2 = LE_OS（无序时为假）。
    pub fn vcmpsd_pred(&mut self, dest: u8, src1: u8, src2: u8, pred: u8) -> &mut Self {
        self.vex3(dest >= 8, false, src2 >= 8, false, src1, 3);
        self.emit_byte(0xC2);
        self.emit_byte(self.modrm(3, dest & 0x07, src2 & 0x07));
        self.emit_byte(pred);
        self
    }

    /// VMAXSD dest, src1, src2 : VEX.128.F2.0F 5F /r。
    /// 任一源为 NaN 时返回第二源。
    pub fn vmaxsd_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_sd_rr(0x5F, dest, src1, src2)
    }
    /// VMINSD dest, src1, src2 : VEX.128.F2.0F 5D /r。
    pub fn vminsd_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_sd_rr(0x5D, dest, src1, src2)
    }
    /// VBLENDVPD dest, src1, src2, mask : VEX.128.66.0F3A.W0 4B /r /is4。
    /// 掩码最高位为 1 的 64 位道取 src2，否则取 src1。
    pub fn vblendvpd_xmm(&mut self, dest: u8, src1: u8, src2: u8, mask: u8) -> &mut Self {
        self.vex3_full(dest >= 8, false, src2 >= 8, false, false, 3, src1, 1);
        self.emit_byte(0x4B);
        self.emit_byte(self.modrm(3, dest & 0x07, src2 & 0x07));
        self.emit_byte((mask & 0x0F) << 4);
        self
    }
    /// VSQRTSD dest, src1, src2 : C4 .. F2 0F 51 /r
    pub fn vsqrtsd_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_sd_rr(0x51, dest, src1, src2)
    }
    /// VCVTSI2SD xmm, xmm_merge, r64 : C4 .. F2 0F 2A /r
    pub fn vcvtsi2sd(&mut self, xmm: u8, merge: u8, gpr: X86Register) -> &mut Self {
        let (g, _) = Self::reg_number(gpr);
        self.vex3(xmm >= 8, false, g >= 8, true, merge, 3);
        self.emit_byte(0x2A);
        self.emit_byte(self.modrm(3, xmm & 0x07, g & 0x07));
        self
    }
    /// VUCOMISD xmm, [rip+disp] : C4 .. 66 0F 2E /r
    pub fn vucomisd_rip(&mut self, xmm: u8, disp: i32) -> &mut Self {
        self.vex3(xmm >= 8, false, false, false, 0, 1);
        self.emit_byte(0x2E);
        self.emit_byte(self.modrm(0, xmm & 0x07, 0x05));
        self.emit_dword(disp as u32);
        self
    }

    /// VZEROUPPER : VEX.128.0F.WIG 77，清空 ymm 上半状态，
    /// 避免随后执行的传统 SSE 指令触发 AVX-SSE 过渡惩罚。
    pub fn vzeroupper(&mut self) -> &mut Self {
        self.emit_byte(0xC5);
        self.emit_byte(0xF8);
        self.emit_byte(0x77);
        self
    }

    /// VBROADCASTSD ymm, m64 : VEX.256.66.0F38.W0 19 /r，`[base+index*8+disp]`
    pub fn vbroadcastsd_ymm_idx8(
        &mut self,
        dest: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3_full(dest >= 8, x >= 8, b >= 8, false, true, 2, 0, 1);
        self.emit_byte(0x19);
        self.emit_byte(self.modrm(2, dest & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// VBROADCASTSD ymm, m64 : VEX.256.66.0F38.W0 19 /r，`[base+disp]`
    pub fn vbroadcastsd_ymm_mem(&mut self, dest: u8, base: X86Register, disp: i32) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3_full(dest >= 8, false, b >= 8, false, true, 2, 0, 1);
        self.emit_byte(0x19);
        self.emit_byte(self.modrm(2, dest & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// 256 位 packed-double 的寄存器-寄存器算术：`op ymm, ymm, ymm`。
    fn vex_pd_rr(&mut self, opcode: u8, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex3_full(dest >= 8, false, src2 >= 8, false, true, 1, src1, 1);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(3, dest & 0x07, src2 & 0x07));
        self
    }

    /// VADDPD ymm, ymm, ymm : VEX.256.66.0F.WIG 58 /r
    pub fn vaddpd_ymm_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_rr(0x58, dest, src1, src2)
    }

    /// VMULPD ymm, ymm, ymm : VEX.256.66.0F.WIG 59 /r
    pub fn vmulpd_ymm_rr(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        self.vex_pd_rr(0x59, dest, src1, src2)
    }

    /// VMOVUPD ymm, [base+disp32] : VEX.256.66.0F.WIG 10 /r
    pub fn vmovupd_mem_ymm(&mut self, dest: u8, base: X86Register, disp: i32) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3_full(dest >= 8, false, b >= 8, false, true, 1, 0, 1);
        self.emit_byte(0x10);
        self.emit_byte(self.modrm(2, dest & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// VPERMPD ymm, m256, imm8 : VEX.256.66.0F3A.W1 01 /r ib
    ///
    /// 立即数每 2 位选择源的一个 64 位元素；0x00/0x55/0xAA/0xFF 分别把
    /// lane 0/1/2/3 广播到四个 lane。
    pub fn vpermpd_ymm_mem(
        &mut self,
        dest: u8,
        base: X86Register,
        disp: i32,
        imm: u8,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3_full(dest >= 8, false, b >= 8, true, true, 3, 0, 1);
        self.emit_byte(0x01);
        self.emit_byte(self.modrm(2, dest & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self.emit_byte(imm);
        self
    }

    /// 256 位 packed-double 的寄存器-内存算术：`op ymm, ymm, m256`。
    fn vex_pd_rm(
        &mut self,
        opcode: u8,
        dest: u8,
        src1: u8,
        base: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3_full(dest >= 8, false, b >= 8, false, true, 1, src1, 1);
        self.emit_byte(opcode);
        self.emit_byte(self.modrm(2, dest & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }
    /// VMULPD ymm, ymm, m256 : VEX.256.66.0F.WIG 59 /r
    pub fn vmulpd_ymm_mem(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_pd_rm(0x59, dest, src1, base, disp)
    }
    /// VADDPD ymm, ymm, m256 : VEX.256.66.0F.WIG 58 /r
    pub fn vaddpd_ymm_mem(
        &mut self,
        dest: u8,
        src1: u8,
        base: X86Register,
        disp: i32,
    ) -> &mut Self {
        self.vex_pd_rm(0x58, dest, src1, base, disp)
    }

    /// VMOVUPD ymm, [base+index*8+disp] : VEX.256.66.0F.WIG 10 /r
    pub fn vmovupd_ymm_idx8(
        &mut self,
        dest: u8,
        base: X86Register,
        index: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3_full(dest >= 8, x >= 8, b >= 8, false, true, 1, 0, 1);
        self.emit_byte(0x10);
        self.emit_byte(self.modrm(2, dest & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// VMOVUPD [base+index*8+disp], ymm : VEX.256.66.0F.WIG 11 /r
    pub fn vmovupd_idx8_ymm(
        &mut self,
        base: X86Register,
        index: X86Register,
        disp: i32,
        src: u8,
    ) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        let (x, _) = Self::reg_number(index);
        self.vex3_full(src >= 8, x >= 8, b >= 8, false, true, 1, 0, 1);
        self.emit_byte(0x11);
        self.emit_byte(self.modrm(2, src & 0x07, 4));
        self.emit_byte(self.sib(8, x & 0x07, b & 0x07));
        self.emit_dword(disp as u32);
        self
    }

    /// VMOVUPD [base+disp32], ymm : VEX.256.66.0F.WIG 11 /r
    pub fn vmovupd_ymm_mem(&mut self, base: X86Register, disp: i32, src: u8) -> &mut Self {
        let (b, _) = Self::reg_number(base);
        self.vex3_full(src >= 8, false, b >= 8, false, true, 1, 0, 1);
        self.emit_byte(0x11);
        self.emit_byte(self.modrm(2, src & 0x07, b & 0x07));
        self.emit_base_sib(b);
        self.emit_dword(disp as u32);
        self
    }

    /// MOVZX r64, byte [base] : 0F B6 /r
    pub fn movzx_r64_m8(&mut self, dest: X86Register, base: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        self.set_rex(true, dest_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0xB6);
        self.emit_mem0_modrm(dest_num & 0x07, base_num);
        self
    }

    /// MOVZX r64, byte [base + disp] : 0F B6 /r
    ///
    /// disp=0 时用 mod=00（base 为 rbp/r13 时退化为 mod=01 disp8=0）。
    pub fn movzx_r64_m8_disp(
        &mut self,
        dest: X86Register,
        base: X86Register,
        disp: i32,
    ) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        let base_low = base_num & 0x07;
        let (mod_, disp_bytes): (u8, Vec<u8>) = if disp == 0 && base_low != 5 {
            (0, Vec::new())
        } else if (-128..=127).contains(&disp) {
            (1, vec![disp as u8])
        } else {
            (2, disp.to_le_bytes().to_vec())
        };
        self.set_rex(true, dest_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0xB6);
        self.emit_byte(self.modrm(mod_, dest_num & 0x07, base_low));
        self.emit_base_sib(base_num);
        for b in disp_bytes {
            self.emit_byte(b);
        }
        self
    }

    /// MOVZX r64, word [base] : 0F B7 /r
    pub fn movzx_r64_m16(&mut self, dest: X86Register, base: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        self.set_rex(true, dest_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x0F);
        self.emit_byte(0xB7);
        self.emit_mem0_modrm(dest_num & 0x07, base_num);
        self
    }

    /// MOVSXD r64, dword [base] : REX.W 63 /r
    pub fn movsxd_r64_m32(&mut self, dest: X86Register, base: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        self.set_rex(true, dest_num >= 8, false, base_num >= 8);
        self.emit_prefixes();
        self.emit_byte(0x63);
        self.emit_mem0_modrm(dest_num & 0x07, base_num);
        self
    }

    /// MOV r32, dword [base] (零扩展到 r64) : 8B /r (无 REX.W)
    pub fn mov_r32_m32(&mut self, dest: X86Register, base: X86Register) -> &mut Self {
        let (dest_num, _) = Self::reg_number(dest);
        let (base_num, _) = Self::reg_number(base);
        if dest_num >= 8 || base_num >= 8 {
            self.set_rex(false, dest_num >= 8, false, base_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x8B);
        self.emit_mem0_modrm(dest_num & 0x07, base_num);
        self
    }

    /// MOV byte [base], r8 : 88 /r
    pub fn mov_mem0_reg8(&mut self, base: X86Register, src: X86Register) -> &mut Self {
        let (src_num, _) = Self::reg_number(src);
        let (base_num, _) = Self::reg_number(base);
        // 对 sil/dil/bpl/spl 需要 REX 前缀
        let need_rex = src_num >= 8
            || base_num >= 8
            || matches!(
                src,
                X86Register::Sil | X86Register::Dil | X86Register::Bpl | X86Register::Spl
            );
        if need_rex {
            self.set_rex(false, src_num >= 8, false, base_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x88);
        self.emit_mem0_modrm(src_num & 0x07, base_num);
        self
    }

    /// MOV word [base], r16 : 66 89 /r
    pub fn mov_mem0_reg16(&mut self, base: X86Register, src: X86Register) -> &mut Self {
        let (src_num, _) = Self::reg_number(src);
        let (base_num, _) = Self::reg_number(base);
        self.emit_byte(0x66);
        if src_num >= 8 || base_num >= 8 {
            self.set_rex(false, src_num >= 8, false, base_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_mem0_modrm(src_num & 0x07, base_num);
        self
    }

    /// MOV dword [base], r32 : 89 /r (无 REX.W)
    pub fn mov_mem0_reg32(&mut self, base: X86Register, src: X86Register) -> &mut Self {
        let (src_num, _) = Self::reg_number(src);
        let (base_num, _) = Self::reg_number(base);
        if src_num >= 8 || base_num >= 8 {
            self.set_rex(false, src_num >= 8, false, base_num >= 8);
        }
        self.emit_prefixes();
        self.emit_byte(0x89);
        self.emit_mem0_modrm(src_num & 0x07, base_num);
        self
    }
}

impl Default for X86_64Encoder {
    fn default() -> Self {
        Self::new()
    }
}

impl MachineCodeEncoder for X86_64Encoder {
    fn arch(&self) -> TargetArch {
        TargetArch::X86_64
    }

    fn encode(&mut self) -> Vec<u8> {
        self.buffer.clone()
    }
}

// ============================================================================
// 条件码
// ============================================================================

/// x86 条件码
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum Condition {
    /// 等于 (ZF=1) / 零标志
    E = 0x04,
    /// 不等于 (ZF=0) / 非零标志
    NE = 0x05,
    /// 小于 (SF!=OF)
    L = 0x0C,
    /// 小于等于 (ZF=1 or SF!=OF)
    LE = 0x0E,
    /// 大于 (ZF=0 and SF=OF)
    G = 0x0F,
    /// 大于等于 (SF=OF)
    GE = 0x0D,
    /// 无符号小于 (CF=1)
    B = 0x02,
    /// 无符号小于等于 (CF=1 or ZF=1)
    BE = 0x06,
    /// 无符号大于 (CF=0 and ZF=0)
    A = 0x07,
    /// 无符号大于等于 (CF=0)
    AE = 0x03,
    /// 符号标志
    S = 0x08,
    /// 非符号标志
    NS = 0x09,
    /// 溢出标志
    O = 0x00,
    /// 非溢出标志
    NO = 0x01,
}

// ============================================================================
// AArch64 编码器（简化实现）
// ============================================================================

/// AArch64 机器码编码器
pub struct AArch64Encoder {
    buffer: Vec<u8>,
}

impl AArch64Encoder {
    pub fn new() -> Self {
        Self { buffer: Vec::new() }
    }

    /// 获取编码结果
    pub fn result(&self) -> &[u8] {
        &self.buffer
    }

    /// 发射 32 位指令
    pub fn emit_instruction(&mut self, instr: u32) -> &mut Self {
        self.buffer.extend_from_slice(&instr.to_le_bytes());
        self
    }

    /// 编码 ADD Xd, Xn, Xm
    pub fn add_x(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        let instr = 0x8B00_0000 | ((src2 as u32) << 16) | ((src1 as u32) << 5) | (dest as u32);
        self.emit_instruction(instr)
    }

    /// 编码 SUB Xd, Xn, Xm
    pub fn sub_x(&mut self, dest: u8, src1: u8, src2: u8) -> &mut Self {
        let instr = 0xCB00_0000 | ((src2 as u32) << 16) | ((src1 as u32) << 5) | (dest as u32);
        self.emit_instruction(instr)
    }

    /// 编码 MOV Xd, Xm (ORR Xd, XZR, Xm)
    pub fn mov_x(&mut self, dest: u8, src: u8) -> &mut Self {
        let instr = 0xAA00_03E0 | ((src as u32) << 16) | (dest as u32);
        self.emit_instruction(instr)
    }

    /// 编码 `LDR Xt, [Xn, #imm]`
    pub fn ldr_x(&mut self, dest: u8, base: u8, offset: u16) -> &mut Self {
        let instr =
            0xF940_0000 | ((offset as u32 / 8) << 10) | ((base as u32) << 5) | (dest as u32);
        self.emit_instruction(instr)
    }

    /// 编码 `STR Xt, [Xn, #imm]`
    pub fn str_x(&mut self, src: u8, base: u8, offset: u16) -> &mut Self {
        let instr = 0xF900_0000 | ((offset as u32 / 8) << 10) | ((base as u32) << 5) | (src as u32);
        self.emit_instruction(instr)
    }

    /// 编码 BL (带链接的分支)
    pub fn bl(&mut self, offset: i32) -> &mut Self {
        let imm26 = (offset / 4) as u32 & 0x03FF_FFFF;
        let instr = 0x9400_0000 | imm26;
        self.emit_instruction(instr)
    }

    /// 编码 RET
    pub fn ret(&mut self) -> &mut Self {
        self.emit_instruction(0xD65F_03C0)
    }

    /// 编码 NOP
    pub fn nop(&mut self) -> &mut Self {
        self.emit_instruction(0xD503_201F)
    }
}

impl Default for AArch64Encoder {
    fn default() -> Self {
        Self::new()
    }
}

impl MachineCodeEncoder for AArch64Encoder {
    fn arch(&self) -> TargetArch {
        TargetArch::AArch64
    }

    fn encode(&mut self) -> Vec<u8> {
        self.buffer.clone()
    }
}

// ============================================================================
// 单元测试
// ============================================================================

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_x86_64_encoder_creation() {
        let encoder = X86_64Encoder::new();
        assert!(encoder.result().is_empty());
    }

    #[test]
    fn test_mov_reg_imm64() {
        let mut encoder = X86_64Encoder::new();
        encoder.mov_reg_imm64(X86Register::Rax, 0x1234567890ABCDEF);
        let result = encoder.result();

        // REX.W + B8 + imm64
        assert_eq!(result[0], 0x48); // REX.W
        assert_eq!(result[1], 0xB8); // MOV rax, imm64 opcode
    }

    #[test]
    fn test_inc_dec_idiv_are_64_bit() {
        // 低寄存器编号没有 REX.B，也必须带 REX.W，否则 inc/dec/idiv 会按
        // 32 位操作数编码并截断高 32 位（指针递增会直接崩）。
        let cases: Vec<(Vec<u8>, &[u8])> = vec![
            (
                {
                    let mut e = X86_64Encoder::new();
                    e.inc_reg(X86Register::Rax);
                    e.result().to_vec()
                },
                &[0x48, 0xFF, 0xC0],
            ),
            (
                {
                    let mut e = X86_64Encoder::new();
                    e.inc_reg(X86Register::R11);
                    e.result().to_vec()
                },
                &[0x49, 0xFF, 0xC3],
            ),
            (
                {
                    let mut e = X86_64Encoder::new();
                    e.dec_reg(X86Register::Rcx);
                    e.result().to_vec()
                },
                &[0x48, 0xFF, 0xC9],
            ),
            (
                {
                    let mut e = X86_64Encoder::new();
                    e.dec_reg(X86Register::R8);
                    e.result().to_vec()
                },
                &[0x49, 0xFF, 0xC8],
            ),
            (
                {
                    let mut e = X86_64Encoder::new();
                    e.idiv_reg(X86Register::Rcx);
                    e.result().to_vec()
                },
                &[0x48, 0xF7, 0xF9],
            ),
            (
                {
                    let mut e = X86_64Encoder::new();
                    e.idiv_reg(X86Register::R9);
                    e.result().to_vec()
                },
                &[0x49, 0xF7, 0xF9],
            ),
        ];
        for (encoded, expected) in cases {
            assert_eq!(&encoded[..], expected, "encoded {encoded:02X?}");
        }
    }

    #[test]
    fn test_mov_reg_reg() {
        let mut encoder = X86_64Encoder::new();
        encoder.mov_reg_reg(X86Register::Rax, X86Register::Rbx);
        let result = encoder.result();

        assert_eq!(result[0], 0x48); // REX.W
        assert_eq!(result[1], 0x89); // MOV opcode
    }

    #[test]
    fn test_vandpd_xmm_rip() {
        // VEX.128.66.0F 54 /r，mod=00、r/m=101（RIP 相对）+ disp32
        let mut encoder = X86_64Encoder::new();
        encoder.vandpd_xmm_rip(1, 1, 0);
        assert_eq!(
            encoder.result(),
            &[0xC4, 0xE1, 0x71, 0x54, 0x0D, 0x00, 0x00, 0x00, 0x00]
        );
    }

    #[test]
    fn test_rsp_base_memory_operand_emits_sib() {
        let mut encoder = X86_64Encoder::new();
        encoder.mov_mem_reg(X86Register::Rsp, 16, X86Register::Rax);
        // REX.W 89 /r [SIB] disp32：modrm=10 000 100，SIB=00 100 100
        assert_eq!(
            encoder.result(),
            &[0x48, 0x89, 0x84, 0x24, 0x10, 0x00, 0x00, 0x00]
        );

        let mut encoder = X86_64Encoder::new();
        encoder.mov_reg_mem(X86Register::Rax, X86Register::R12, 8);
        // r12 同样需要 SIB；REX.B 由基址寄存器编号置位
        assert_eq!(
            encoder.result(),
            &[0x49, 0x8B, 0x84, 0x24, 0x08, 0x00, 0x00, 0x00]
        );

        let mut encoder = X86_64Encoder::new();
        encoder.movsd_mem_xmm(X86Register::Rsp, 16, 0);
        // F2 0F 11 /r [SIB] disp32：modrm=10 000 100，SIB=00 100 100
        assert_eq!(
            encoder.result(),
            &[0xF2, 0x0F, 0x11, 0x84, 0x24, 0x10, 0x00, 0x00, 0x00]
        );

        let mut encoder = X86_64Encoder::new();
        encoder.movsd_xmm_mem(1, X86Register::R12, 8);
        // F2 REX.B 0F 10 /r [SIB] disp32
        assert_eq!(
            encoder.result(),
            &[0xF2, 0x41, 0x0F, 0x10, 0x8C, 0x24, 0x08, 0x00, 0x00, 0x00]
        );
    }

    #[test]
    fn test_mem0_forms_emit_sib_and_avoid_rip_relative() {
        // mod=00 且 base=r12（r/m=100）必须补 SIB 字节，否则解码器会把
        // 下一条指令的首字节当成 SIB。提升家指向全局变量（`lea home,
        // [rip+g]; mov home,[home]`）时正是这个形态。
        let mut e = X86_64Encoder::new();
        e.mov_reg_mem0(X86Register::R12, X86Register::R12);
        assert_eq!(e.result(), &[0x4D, 0x8B, 0x24, 0x24]);

        let mut e = X86_64Encoder::new();
        e.mov_mem0_reg(X86Register::Rsp, X86Register::Rax);
        assert_eq!(e.result(), &[0x48, 0x89, 0x04, 0x24]);

        // base=rbp/r13（r/m=101）在 mod=00 下是 RIP 相对，改用 mod=01 + disp8=0。
        let mut e = X86_64Encoder::new();
        e.mov_reg_mem0(X86Register::Rax, X86Register::Rbp);
        assert_eq!(e.result(), &[0x48, 0x8B, 0x45, 0x00]);

        let mut e = X86_64Encoder::new();
        e.mov_mem0_reg32(X86Register::R13, X86Register::Rax);
        assert_eq!(e.result(), &[0x41, 0x89, 0x45, 0x00]);

        let mut e = X86_64Encoder::new();
        e.movzx_r64_m8(X86Register::Rax, X86Register::R12);
        assert_eq!(e.result(), &[0x49, 0x0F, 0xB6, 0x04, 0x24]);
    }

    #[test]
    fn test_push_pop() {
        let mut encoder = X86_64Encoder::new();
        encoder.push_reg(X86Register::Rbp);
        encoder.pop_reg(X86Register::Rbp);
        let result = encoder.result();

        assert_eq!(result[0], 0x55); // PUSH rbp
        assert_eq!(result[1], 0x5D); // POP rbp
    }

    #[test]
    fn test_imul_reg_imm32() {
        let mut encoder = X86_64Encoder::new();
        encoder.imul_reg_imm32(X86Register::Rcx, X86Register::Rcx, 24);
        let r = encoder.result();
        // REX.W 69 /r id
        assert_eq!(r[0], 0x48);
        assert_eq!(r[1], 0x69);
        assert_eq!(r[2], 0xC9); // modrm: 11 001 001
        assert_eq!(&r[3..7], &24i32.to_le_bytes());
    }

    #[test]
    fn test_sized_loads() {
        let mut e = X86_64Encoder::new();
        e.movzx_r64_m8(X86Register::Rax, X86Register::Rax);
        assert_eq!(&e.result()[..3], &[0x48, 0x0F, 0xB6]);

        let mut e = X86_64Encoder::new();
        e.movzx_r64_m16(X86Register::Rax, X86Register::Rax);
        assert_eq!(&e.result()[..3], &[0x48, 0x0F, 0xB7]);

        let mut e = X86_64Encoder::new();
        e.movsxd_r64_m32(X86Register::Rax, X86Register::Rax);
        assert_eq!(&e.result()[..2], &[0x48, 0x63]);
    }

    #[test]
    fn test_sized_stores() {
        let mut e = X86_64Encoder::new();
        e.mov_mem0_reg8(X86Register::Rax, X86Register::Rcx);
        assert_eq!(e.result()[0], 0x88); // MOV byte [rax], cl

        let mut e = X86_64Encoder::new();
        e.mov_mem0_reg16(X86Register::Rax, X86Register::Rcx);
        assert_eq!(e.result()[0], 0x66); // operand-size prefix
        assert_eq!(e.result()[1], 0x89);

        let mut e = X86_64Encoder::new();
        e.mov_mem0_reg32(X86Register::Rax, X86Register::Rcx);
        assert_eq!(e.result()[0], 0x89); // no REX.W
    }

    #[test]
    fn test_sse_ops() {
        let mut e = X86_64Encoder::new();
        e.movq_xmm_gpr(0, X86Register::Rax);
        // 66 48 0F 6E C0
        assert_eq!(&e.result()[..3], &[0x66, 0x48, 0x0F]);
        assert_eq!(e.result()[3], 0x6E);

        let mut e = X86_64Encoder::new();
        e.addsd(0, 1);
        assert_eq!(&e.result()[..3], &[0xF2, 0x0F, 0x58]);

        let mut e = X86_64Encoder::new();
        e.ucomisd(0, 1);
        assert_eq!(&e.result()[..3], &[0x66, 0x0F, 0x2E]);

        let mut e = X86_64Encoder::new();
        e.cvtsi2sd(0, X86Register::Rax);
        assert_eq!(&e.result()[..4], &[0xF2, 0x48, 0x0F, 0x2A]);

        let mut e = X86_64Encoder::new();
        e.cvttsd2si(X86Register::Rax, 0);
        assert_eq!(&e.result()[..4], &[0xF2, 0x48, 0x0F, 0x2C]);
    }

    #[test]
    fn test_ret() {
        let mut encoder = X86_64Encoder::new();
        encoder.ret();
        assert_eq!(encoder.result(), &[0xC3]);
    }

    #[test]
    fn test_nop() {
        let mut encoder = X86_64Encoder::new();
        encoder.nop();
        assert_eq!(encoder.result(), &[0x90]);
    }

    #[test]
    fn test_xor_reg_reg() {
        let mut encoder = X86_64Encoder::new();
        encoder.xor_reg_reg(X86Register::Rax, X86Register::Rax);
        let result = encoder.result();

        assert_eq!(result[0], 0x48); // REX.W
        assert_eq!(result[1], 0x31); // XOR opcode
    }

    #[test]
    fn test_add_sub() {
        let mut encoder = X86_64Encoder::new();
        encoder.add_reg_reg(X86Register::Rax, X86Register::Rbx);
        let add_result = encoder.result().to_vec();

        encoder.clear();
        encoder.sub_reg_reg(X86Register::Rax, X86Register::Rbx);
        let sub_result = encoder.result().to_vec();

        assert_eq!(add_result[1], 0x01); // ADD opcode
        assert_eq!(sub_result[1], 0x29); // SUB opcode
    }

    #[test]
    fn test_call_jmp() {
        let mut encoder = X86_64Encoder::new();
        encoder.call_rel32(0x100);
        let call_result = encoder.result().to_vec();

        encoder.clear();
        encoder.jmp_rel32(0x200);
        let jmp_result = encoder.result().to_vec();

        assert_eq!(call_result[0], 0xE8); // CALL opcode
        assert_eq!(jmp_result[0], 0xE9); // JMP opcode
    }

    #[test]
    fn test_jcc() {
        let mut encoder = X86_64Encoder::new();
        encoder.jcc(Condition::E, 0x100);
        let result = encoder.result();

        assert_eq!(result[0], 0x0F);
        assert_eq!(result[1], 0x84); // JE opcode
    }

    #[test]
    fn test_setcc() {
        let mut encoder = X86_64Encoder::new();
        encoder.setcc(Condition::E, X86Register::Al);
        let result = encoder.result();

        assert_eq!(result[0], 0x0F);
        assert_eq!(result[1], 0x94); // SETE opcode
    }

    #[test]
    fn test_cmovcc_reg_reg() {
        // CMOVNE rbx, rax: REX.W + 0F 45 /r（reg=rbx=3, rm=rax=0）
        let mut encoder = X86_64Encoder::new();
        encoder.cmovcc_reg_reg(Condition::NE, X86Register::Rbx, X86Register::Rax);
        assert_eq!(encoder.result(), &[0x48, 0x0F, 0x45, 0xD8]);

        // CMOVE r14, rcx: REX.W + REX.R/B + 0F 44 F1
        let mut encoder = X86_64Encoder::new();
        encoder.cmovcc_reg_reg(Condition::E, X86Register::R14, X86Register::Rcx);
        assert_eq!(encoder.result(), &[0x4C, 0x0F, 0x44, 0xF1]);
    }

    #[test]
    fn test_reg_number() {
        assert_eq!(X86_64Encoder::reg_number(X86Register::Rax), (0, false));
        assert_eq!(X86_64Encoder::reg_number(X86Register::Rbx), (3, false));
        assert_eq!(X86_64Encoder::reg_number(X86Register::R8), (8, true));
        assert_eq!(X86_64Encoder::reg_number(X86Register::R15), (15, true));
    }

    #[test]
    fn test_modrm() {
        let encoder = X86_64Encoder::new();
        // Mod = 3 (register), Reg = 0 (rax), R/M = 3 (rbx)
        let modrm = encoder.modrm(3, 0, 3);
        assert_eq!(modrm, 0b11_000_011);
    }

    #[test]
    fn test_aarch64_encoder() {
        let mut encoder = AArch64Encoder::new();
        encoder.ret();
        let result = encoder.result();

        // RET 指令应该是 4 字节
        assert_eq!(result.len(), 4);
    }

    #[test]
    fn test_aarch64_add() {
        let mut encoder = AArch64Encoder::new();
        encoder.add_x(0, 1, 2); // ADD X0, X1, X2
        let result = encoder.result();

        assert_eq!(result.len(), 4);
    }

    #[test]
    fn test_condition_values() {
        assert_eq!(Condition::E as u8, 0x04);
        assert_eq!(Condition::NE as u8, 0x05);
        assert_eq!(Condition::L as u8, 0x0C);
        assert_eq!(Condition::G as u8, 0x0F);
    }

    #[test]
    fn test_full_function() {
        // 编码一个简单的函数：返回 42
        let mut encoder = X86_64Encoder::new();
        encoder
            .push_reg(X86Register::Rbp) // push rbp
            .mov_reg_reg(X86Register::Rbp, X86Register::Rsp) // mov rbp, rsp
            .mov_reg_imm64(X86Register::Rax, 42) // mov rax, 42
            .pop_reg(X86Register::Rbp) // pop rbp
            .ret(); // ret

        let result = encoder.result();
        assert!(!result.is_empty());

        // 验证最后的 ret 指令
        assert_eq!(*result.last().unwrap(), 0xC3);
    }
}
