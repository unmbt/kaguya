///|
/// Pure MoonBit RV32IM CPU interpreter with flat little-endian memory and lazy
/// per-word decode cache (`ecall` dispatches to the host machine).
const OP_DECODE : Int32 = 0

///|
const OP_NOP : Int32 = 1

///|
const OP_LI : Int32 = 2

///|
const OP_MV : Int32 = 3

///|
const OP_ADDI : Int32 = 4

///|
const OP_SLLI : Int32 = 5

///|
const OP_SLTI : Int32 = 6

///|
const OP_SLTIU : Int32 = 7

///|
const OP_XORI : Int32 = 8

///|
const OP_SRLI : Int32 = 9

///|
const OP_SRAI : Int32 = 10

///|
const OP_ORI : Int32 = 11

///|
const OP_ANDI : Int32 = 12

///|
const OP_ADD : Int32 = 13

///|
const OP_SUB : Int32 = 14

///|
const OP_SLL : Int32 = 15

///|
const OP_SLT : Int32 = 16

///|
const OP_SLTU : Int32 = 17

///|
const OP_XOR : Int32 = 18

///|
const OP_SRL : Int32 = 19

///|
const OP_SRA : Int32 = 20

///|
const OP_OR : Int32 = 21

///|
const OP_AND : Int32 = 22

///|
const OP_MUL : Int32 = 23

///|
const OP_MULH : Int32 = 24

///|
const OP_MULHSU : Int32 = 25

///|
const OP_MULHU : Int32 = 26

///|
const OP_DIV : Int32 = 27

///|
const OP_DIVU : Int32 = 28

///|
const OP_REM : Int32 = 29

///|
const OP_REMU : Int32 = 30

///|
const OP_LB : Int32 = 31

///|
const OP_LH : Int32 = 32

///|
const OP_LW : Int32 = 33

///|
const OP_LBU : Int32 = 34

///|
const OP_LHU : Int32 = 35

///|
const OP_SB : Int32 = 36

///|
const OP_SH : Int32 = 37

///|
const OP_SW : Int32 = 38

///|
const OP_BEQ : Int32 = 39

///|
const OP_BNE : Int32 = 40

///|
const OP_BLT : Int32 = 41

///|
const OP_BGE : Int32 = 42

///|
const OP_BLTU : Int32 = 43

///|
const OP_BGEU : Int32 = 44

///|
const OP_JAL : Int32 = 45

///|
const OP_J : Int32 = 46

///|
const OP_JALR : Int32 = 47

///|
const OP_JR : Int32 = 48

///|
const OP_ECALL : Int32 = 49

///|
const OP_EBREAK : Int32 = 50

///|
const OP_FAULT : Int32 = 51

///|
let imm_ops : FixedArray[Int32] = [
  OP_ADDI,
  OP_SLLI,
  OP_SLTI,
  OP_SLTIU,
  OP_XORI,
  OP_SRLI,
  OP_ORI,
  OP_ANDI,
]

///|
let reg_ops : FixedArray[Int32] = [
  OP_ADD,
  OP_SLL,
  OP_SLT,
  OP_SLTU,
  OP_XOR,
  OP_SRL,
  OP_OR,
  OP_AND,
]

///|
let mul_ops : FixedArray[Int32] = [
  OP_MUL,
  OP_MULH,
  OP_MULHSU,
  OP_MULHU,
  OP_DIV,
  OP_DIVU,
  OP_REM,
  OP_REMU,
]

///|
let load_ops : FixedArray[Int32] = [
  OP_LB,
  OP_LH,
  OP_LW,
  OP_FAULT,
  OP_LBU,
  OP_LHU,
  OP_FAULT,
  OP_FAULT,
]

///|
let store_ops : FixedArray[Int32] = [
  OP_SB,
  OP_SH,
  OP_SW,
  OP_FAULT,
  OP_FAULT,
  OP_FAULT,
  OP_FAULT,
  OP_FAULT,
]

///|
let branch_ops : FixedArray[Int32] = [
  OP_BEQ,
  OP_BNE,
  OP_FAULT,
  OP_FAULT,
  OP_BLT,
  OP_BGE,
  OP_BLTU,
  OP_BGEU,
]

///|
pub struct Rv32 {
  mem : FixedArray[Byte]
  x : FixedArray[Int32]
  mut pc : Int32
  mut cycles : Int64
  mut halted : Bool
  mut yielded : Bool
  mut fault : String?
  code : FixedArray[Int32]
  host_call : (Rv32) -> Unit
}

///|
pub fn Rv32::new(
  size : Int32,
  code_end : Int32,
  host_call : (Rv32) -> Unit,
) -> Rv32 {
  let aligned_end = (code_end + 3) & -4
  let clamped_end = if aligned_end < 4 { 4 } else { aligned_end }
  {
    mem: FixedArray::make(size, b'\x00'),
    x: FixedArray::make(32, 0),
    pc: 0,
    cycles: 0L,
    halted: false,
    yielded: false,
    fault: None,
    code: FixedArray::make(clamped_end, OP_DECODE),
    host_call,
  }
}

///|
pub fn Rv32::reset(self : Rv32, entry : Int32) -> Unit {
  for i in 0..<32 {
    self.x[i] = 0
  }
  for i in 0..<self.code.length() {
    self.code[i] = OP_DECODE
  }
  self.pc = entry
  self.cycles = 0L
  self.halted = false
  self.yielded = false
  self.fault = None
}

///|
pub fn Rv32::load_bytes(self : Rv32, offset : Int32, data : Bytes) -> Unit {
  let len = data.length()
  let max_n = self.mem.length() - offset
  let count = if len < max_n { len } else { max_n }
  if offset < 0 || count <= 0 {
    return
  }
  for i in 0..<count {
    self.mem[offset + i] = data[i]
  }
}

///|
pub fn Rv32::read_u8(self : Rv32, addr : Int32) -> Int32 {
  let u = addr.reinterpret_as_uint()
  if u >= self.mem.length().reinterpret_as_uint() {
    return 0
  }
  self.mem[addr].to_int()
}

///|
pub fn Rv32::read_i8(self : Rv32, addr : Int32) -> Int32 {
  let b = self.read_u8(addr)
  b << 24 >> 24
}

///|
pub fn Rv32::read_u16(self : Rv32, addr : Int32) -> Int32 {
  let u = addr.reinterpret_as_uint()
  if u + 1U >= self.mem.length().reinterpret_as_uint() {
    return 0
  }
  self.mem[addr].to_int() | (self.mem[addr + 1].to_int() << 8)
}

///|
pub fn Rv32::read_i16(self : Rv32, addr : Int32) -> Int32 {
  let v = self.read_u16(addr)
  v << 16 >> 16
}

///|
pub fn Rv32::read_i32(self : Rv32, addr : Int32) -> Int32 {
  let u = addr.reinterpret_as_uint()
  if u + 3U >= self.mem.length().reinterpret_as_uint() {
    return 0
  }
  self.mem[addr].to_int() |
  (self.mem[addr + 1].to_int() << 8) |
  (self.mem[addr + 2].to_int() << 16) |
  (self.mem[addr + 3].to_int() << 24)
}

///|
pub fn Rv32::write_u8(self : Rv32, addr : Int32, val : Int32) -> Unit {
  let u = addr.reinterpret_as_uint()
  if u >= self.mem.length().reinterpret_as_uint() {
    return
  }
  self.mem[addr] = (val & 0xff).to_byte()
}

///|
pub fn Rv32::write_u16(self : Rv32, addr : Int32, val : Int32) -> Unit {
  let u = addr.reinterpret_as_uint()
  if u + 1U >= self.mem.length().reinterpret_as_uint() {
    return
  }
  self.mem[addr] = (val & 0xff).to_byte()
  self.mem[addr + 1] = ((val >> 8) & 0xff).to_byte()
}

///|
pub fn Rv32::write_i32(self : Rv32, addr : Int32, val : Int32) -> Unit {
  let u = addr.reinterpret_as_uint()
  if u + 3U >= self.mem.length().reinterpret_as_uint() {
    return
  }
  self.mem[addr] = (val & 0xff).to_byte()
  self.mem[addr + 1] = ((val >> 8) & 0xff).to_byte()
  self.mem[addr + 2] = ((val >> 16) & 0xff).to_byte()
  self.mem[addr + 3] = ((val >> 24) & 0xff).to_byte()
}

///|
fn Rv32::decode(self : Rv32, pc : Int32) -> Unit {
  let ins = self.read_i32(pc)
  let rd = (ins >> 7) & 31
  let rs1 = (ins >> 15) & 31
  let rs2 = (ins >> 20) & 31
  let funct3 = (ins >> 12) & 7
  let mut op = OP_FAULT
  let mut a = rd
  let mut b = rs1
  let mut c = 0
  match ins & 0x7f {
    0x13 => {
      c = ins >> 20
      op = if funct3 == 5 && (ins & 0x40000000) != 0 {
        OP_SRAI
      } else {
        imm_ops[funct3]
      }
      if funct3 == 1 || funct3 == 5 {
        c = c & 31
      }
      if funct3 == 0 && rs1 == 0 {
        op = OP_LI
      } else if funct3 == 0 && c == 0 {
        op = OP_MV
      }
      if rd == 0 {
        op = OP_NOP
      }
    }
    0x33 => {
      c = rs2
      let funct7 = (ins.reinterpret_as_uint() >> 25).reinterpret_as_int()
      if funct7 == 1 {
        op = mul_ops[funct3]
      } else if funct7 == 0x20 {
        op = if funct3 == 0 {
          OP_SUB
        } else if funct3 == 5 {
          OP_SRA
        } else {
          OP_FAULT
        }
      } else if funct7 == 0 {
        op = reg_ops[funct3]
      }
      if rd == 0 && op != OP_FAULT {
        op = OP_NOP
      }
    }
    0x03 => {
      c = ins >> 20
      op = load_ops[funct3]
      if rd == 0 && op != OP_FAULT {
        op = OP_NOP
      }
    }
    0x23 => {
      a = rs2
      c = (ins >> 25 << 5) | rd
      op = store_ops[funct3]
    }
    0x63 => {
      a = rs1
      b = rs2
      let off = (ins >> 31 << 12) |
        ((ins << 4) & 0x800) |
        ((ins >> 20) & 0x7e0) |
        ((ins >> 7) & 0x1e)
      c = pc + off
      op = branch_ops[funct3]
    }
    0x6f => {
      let off = (ins >> 31 << 20) |
        (ins & 0xff000) |
        ((ins >> 9) & 0x800) |
        ((ins >> 20) & 0x7fe)
      c = pc + off
      op = if rd == 0 { OP_J } else { OP_JAL }
    }
    0x67 => {
      c = ins >> 20
      op = if rd == 0 { OP_JR } else { OP_JALR }
    }
    0x37 => {
      b = 0
      c = ins & 0xfffff000
      op = if rd == 0 { OP_NOP } else { OP_LI }
    }
    0x17 => {
      b = 0
      c = pc + (ins & 0xfffff000)
      op = if rd == 0 { OP_NOP } else { OP_LI }
    }
    0x0f => op = OP_NOP
    0x73 =>
      if ins == 0x73 {
        op = OP_ECALL
      } else if ins == 0x100073 {
        op = OP_EBREAK
      }
    _ => ()
  }
  self.code[pc] = op
  self.code[pc + 1] = a
  self.code[pc + 2] = b
  self.code[pc + 3] = c
}

///|
/// Execute up to `budget` RV32IM instructions; returns the number of instructions run.
pub fn Rv32::run(self : Rv32, budget : Int32) -> Int32 {
  if self.halted || budget <= 0 {
    return 0
  }
  let x = self.x
  let code = self.code
  let code_len = code.length()
  let mut pc = self.pc
  let mut left = budget
  let mut mark = budget
  self.yielded = false

  while left > 0 {
    if pc < 0 || pc + 3 >= code_len || (pc & 3) != 0 {
      self.fault = Some("pc out of code bounds at 0x\{hex_u32(pc)}")
      break
    }
    left = left - 1
    let op = code[pc]
    if op == OP_DECODE {
      self.decode(pc)
      left = left + 1
      if self.fault is Some(_) {
        break
      }
      continue
    }
    match op {
      OP_NOP => pc = pc + 4
      OP_LI => {
        x[code[pc + 1]] = code[pc + 3]
        pc = pc + 4
      }
      OP_MV => {
        x[code[pc + 1]] = x[code[pc + 2]]
        pc = pc + 4
      }
      OP_ADDI => {
        x[code[pc + 1]] = x[code[pc + 2]] + code[pc + 3]
        pc = pc + 4
      }
      OP_SLLI => {
        x[code[pc + 1]] = x[code[pc + 2]] << code[pc + 3]
        pc = pc + 4
      }
      OP_SLTI => {
        x[code[pc + 1]] = if x[code[pc + 2]] < code[pc + 3] { 1 } else { 0 }
        pc = pc + 4
      }
      OP_SLTIU => {
        x[code[pc + 1]] = if x[code[pc + 2]].reinterpret_as_uint() <
          code[pc + 3].reinterpret_as_uint() {
          1
        } else {
          0
        }
        pc = pc + 4
      }
      OP_XORI => {
        x[code[pc + 1]] = x[code[pc + 2]] ^ code[pc + 3]
        pc = pc + 4
      }
      OP_SRLI => {
        x[code[pc + 1]] = (x[code[pc + 2]].reinterpret_as_uint() >> code[pc + 3]).reinterpret_as_int()
        pc = pc + 4
      }
      OP_SRAI => {
        x[code[pc + 1]] = x[code[pc + 2]] >> code[pc + 3]
        pc = pc + 4
      }
      OP_ORI => {
        x[code[pc + 1]] = x[code[pc + 2]] | code[pc + 3]
        pc = pc + 4
      }
      OP_ANDI => {
        x[code[pc + 1]] = x[code[pc + 2]] & code[pc + 3]
        pc = pc + 4
      }
      OP_ADD => {
        x[code[pc + 1]] = x[code[pc + 2]] + x[code[pc + 3]]
        pc = pc + 4
      }
      OP_SUB => {
        x[code[pc + 1]] = x[code[pc + 2]] - x[code[pc + 3]]
        pc = pc + 4
      }
      OP_SLL => {
        x[code[pc + 1]] = x[code[pc + 2]] << (x[code[pc + 3]] & 31)
        pc = pc + 4
      }
      OP_SLT => {
        x[code[pc + 1]] = if x[code[pc + 2]] < x[code[pc + 3]] { 1 } else { 0 }
        pc = pc + 4
      }
      OP_SLTU => {
        x[code[pc + 1]] = if x[code[pc + 2]].reinterpret_as_uint() <
          x[code[pc + 3]].reinterpret_as_uint() {
          1
        } else {
          0
        }
        pc = pc + 4
      }
      OP_XOR => {
        x[code[pc + 1]] = x[code[pc + 2]] ^ x[code[pc + 3]]
        pc = pc + 4
      }
      OP_SRL => {
        x[code[pc + 1]] = (x[code[pc + 2]].reinterpret_as_uint() >>
        (x[code[pc + 3]] & 31)).reinterpret_as_int()
        pc = pc + 4
      }
      OP_SRA => {
        x[code[pc + 1]] = x[code[pc + 2]] >> (x[code[pc + 3]] & 31)
        pc = pc + 4
      }
      OP_OR => {
        x[code[pc + 1]] = x[code[pc + 2]] | x[code[pc + 3]]
        pc = pc + 4
      }
      OP_AND => {
        x[code[pc + 1]] = x[code[pc + 2]] & x[code[pc + 3]]
        pc = pc + 4
      }
      OP_MUL => {
        x[code[pc + 1]] = x[code[pc + 2]] * x[code[pc + 3]]
        pc = pc + 4
      }
      OP_MULH => {
        let a = x[code[pc + 2]].to_int64()
        let b = x[code[pc + 3]].to_int64()
        x[code[pc + 1]] = ((a * b) >> 32).to_int()
        pc = pc + 4
      }
      OP_MULHSU => {
        let a = x[code[pc + 2]].to_int64()
        let b = x[code[pc + 3]]
          .reinterpret_as_uint()
          .to_uint64()
          .reinterpret_as_int64()
        x[code[pc + 1]] = ((a * b) >> 32).to_int()
        pc = pc + 4
      }
      OP_MULHU => {
        let a = x[code[pc + 2]].reinterpret_as_uint().to_uint64()
        let b = x[code[pc + 3]].reinterpret_as_uint().to_uint64()
        x[code[pc + 1]] = ((a * b) >> 32).to_int()
        pc = pc + 4
      }
      OP_DIV => {
        let a = x[code[pc + 2]]
        let b = x[code[pc + 3]]
        x[code[pc + 1]] = if b == 0 {
          -1
        } else if a == -2147483648 && b == -1 {
          a
        } else {
          a / b
        }
        pc = pc + 4
      }
      OP_DIVU => {
        let b = x[code[pc + 3]]
        x[code[pc + 1]] = if b == 0 {
          -1
        } else {
          (x[code[pc + 2]].reinterpret_as_uint() / b.reinterpret_as_uint()).reinterpret_as_int()
        }
        pc = pc + 4
      }
      OP_REM => {
        let a = x[code[pc + 2]]
        let b = x[code[pc + 3]]
        x[code[pc + 1]] = if b == 0 {
          a
        } else if a == -2147483648 && b == -1 {
          0
        } else {
          a % b
        }
        pc = pc + 4
      }
      OP_REMU => {
        let a = x[code[pc + 2]]
        let b = x[code[pc + 3]]
        x[code[pc + 1]] = if b == 0 {
          a
        } else {
          (a.reinterpret_as_uint() % b.reinterpret_as_uint()).reinterpret_as_int()
        }
        pc = pc + 4
      }
      OP_LB => {
        let at = x[code[pc + 2]] + code[pc + 3]
        x[code[pc + 1]] = self.read_i8(at)
        pc = pc + 4
      }
      OP_LBU => {
        let at = x[code[pc + 2]] + code[pc + 3]
        x[code[pc + 1]] = self.read_u8(at)
        pc = pc + 4
      }
      OP_LH => {
        let at = x[code[pc + 2]] + code[pc + 3]
        x[code[pc + 1]] = self.read_i16(at)
        pc = pc + 4
      }
      OP_LHU => {
        let at = x[code[pc + 2]] + code[pc + 3]
        x[code[pc + 1]] = self.read_u16(at)
        pc = pc + 4
      }
      OP_LW => {
        let at = x[code[pc + 2]] + code[pc + 3]
        x[code[pc + 1]] = self.read_i32(at)
        pc = pc + 4
      }
      OP_SB => {
        let at = x[code[pc + 2]] + code[pc + 3]
        self.write_u8(at, x[code[pc + 1]])
        pc = pc + 4
      }
      OP_SH => {
        let at = x[code[pc + 2]] + code[pc + 3]
        self.write_u16(at, x[code[pc + 1]])
        pc = pc + 4
      }
      OP_SW => {
        let at = x[code[pc + 2]] + code[pc + 3]
        self.write_i32(at, x[code[pc + 1]])
        pc = pc + 4
      }
      OP_BEQ =>
        pc = if x[code[pc + 1]] == x[code[pc + 2]] {
          code[pc + 3]
        } else {
          pc + 4
        }
      OP_BNE =>
        pc = if x[code[pc + 1]] != x[code[pc + 2]] {
          code[pc + 3]
        } else {
          pc + 4
        }
      OP_BLT =>
        pc = if x[code[pc + 1]] < x[code[pc + 2]] {
          code[pc + 3]
        } else {
          pc + 4
        }
      OP_BGE =>
        pc = if x[code[pc + 1]] >= x[code[pc + 2]] {
          code[pc + 3]
        } else {
          pc + 4
        }
      OP_BLTU =>
        pc = if x[code[pc + 1]].reinterpret_as_uint() <
          x[code[pc + 2]].reinterpret_as_uint() {
          code[pc + 3]
        } else {
          pc + 4
        }
      OP_BGEU =>
        pc = if x[code[pc + 1]].reinterpret_as_uint() >=
          x[code[pc + 2]].reinterpret_as_uint() {
          code[pc + 3]
        } else {
          pc + 4
        }
      OP_JAL => {
        x[code[pc + 1]] = pc + 4
        pc = code[pc + 3]
      }
      OP_J => pc = code[pc + 3]
      OP_JALR => {
        let to = (x[code[pc + 2]] + code[pc + 3]) & -4
        x[code[pc + 1]] = pc + 4
        pc = to
      }
      OP_JR => pc = (x[code[pc + 2]] + code[pc + 3]) & -4
      OP_ECALL => {
        pc = pc + 4
        self.pc = pc
        self.cycles = self.cycles + (mark - left).to_int64()
        mark = left
        (self.host_call)(self)
        x[0] = 0
        if self.halted || self.yielded {
          break
        }
      }
      OP_EBREAK => {
        pc = pc + 4
        self.pc = pc
        self.yielded = true
        self.fault = Some("ebreak at 0x\{hex_u32(pc - 4)}")
        break
      }
      _ => {
        let word = self.read_i32(pc)
        self.fault = Some(
          "illegal instruction 0x\{hex_u32(word)} at 0x\{hex_u32(pc)}",
        )
        break
      }
    }
  }

  if self.fault is Some(_) {
    self.halted = true
  }
  self.pc = pc
  self.cycles = self.cycles + (mark - left).to_int64()
  budget - left
}
