///|
/// RV32IM disassembler with ABI register names and standard pseudo-instructions.
pub let register_names : FixedArray[String] = [
  "zero", "ra", "sp", "gp", "tp", "t0", "t1", "t2", "s0", "s1", "a0", "a1", "a2",
  "a3", "a4", "a5", "a6", "a7", "s2", "s3", "s4", "s5", "s6", "s7", "s8", "s9", "s10",
  "s11", "t3", "t4", "t5", "t6",
]

///|
let disasm_imm : FixedArray[String] = [
  "addi", "slli", "slti", "sltiu", "xori", "srli", "ori", "andi",
]

///|
let disasm_reg : FixedArray[String] = [
  "add", "sll", "slt", "sltu", "xor", "srl", "or", "and",
]

///|
let disasm_mul : FixedArray[String] = [
  "mul", "mulh", "mulhsu", "mulhu", "div", "divu", "rem", "remu",
]

///|
let disasm_load : FixedArray[String] = [
  "lb", "lh", "lw", "", "lbu", "lhu", "", "",
]

///|
let disasm_store : FixedArray[String] = ["sb", "sh", "sw", "", "", "", "", ""]

///|
let disasm_branch : FixedArray[String] = [
  "beq", "bne", "", "", "blt", "bge", "bltu", "bgeu",
]

///|
let hex_digits : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'a', 'b', 'c', 'd', 'e', 'f',
]

///|
pub fn hex_u32(value : Int32, digits~ : Int32 = 8) -> String {
  let u = value.reinterpret_as_uint()
  let buf = StringBuilder()
  let mut i = digits - 1
  while i >= 0 {
    let shift = i * 4
    let nib = if shift >= 32 {
      0
    } else {
      ((u >> shift) & 0xFU).reinterpret_as_int()
    }
    buf.write_char(hex_digits[nib])
    i = i - 1
  }
  buf.to_string()
}

///|
pub fn format_commas(value : Int64) -> String {
  let neg = value < 0L
  let s = if neg { (-value).to_string() } else { value.to_string() }
  let len = s.length()
  if len <= 3 {
    return if neg { "-\{s}" } else { s }
  }
  let buf = StringBuilder()
  if neg {
    buf.write_char('-')
  }
  let mut i = 0
  for ch in s {
    if i > 0 && (len - i) % 3 == 0 {
      buf.write_char(',')
    }
    buf.write_char(ch)
    i = i + 1
  }
  buf.to_string()
}

///|
pub fn format_size(bytes : Int32) -> String {
  if bytes >= 1048576 {
    let tenths = ((bytes.to_int64() * 10L + 524288L) / 1048576L).to_int()
    let whole = tenths / 10
    let frac = tenths % 10
    "\{whole}.\{frac} MB"
  } else {
    let kb = (bytes + 512) / 1024
    let shown = if kb < 1 && bytes > 0 { 1 } else { kb }
    "\{shown} KB"
  }
}

///|
fn reg_name(index : Int32) -> String {
  register_names[index & 31]
}

///|
fn disasm_word(ins : Int32) -> String {
  ".word 0x\{hex_u32(ins)}"
}

///|
/// Disassemble RV32IM instruction word `ins` at byte address `pc`.
pub fn disassemble(ins : Int32, pc : Int32) -> String {
  let rd = reg_name(ins >> 7)
  let rs1 = reg_name(ins >> 15)
  let rs2 = reg_name(ins >> 20)
  let funct3 = (ins >> 12) & 7
  let imm = ins >> 20
  match ins & 0x7f {
    0x13 => {
      if ins == 0x13 {
        return "nop"
      }
      if funct3 == 0 && rs1 == "zero" {
        return "li \{rd}, \{imm}"
      }
      if funct3 == 0 && imm == 0 {
        return "mv \{rd}, \{rs1}"
      }
      if funct3 == 1 {
        return "slli \{rd}, \{rs1}, \{imm & 31}"
      }
      if funct3 == 5 {
        let mn = if (ins & 0x40000000) != 0 { "srai" } else { "srli" }
        return "\{mn} \{rd}, \{rs1}, \{imm & 31}"
      }
      "\{disasm_imm[funct3]} \{rd}, \{rs1}, \{imm}"
    }
    0x33 => {
      let funct7 = (ins.reinterpret_as_uint() >> 25).reinterpret_as_int()
      let name = if funct7 == 1 {
        disasm_mul[funct3]
      } else if funct7 == 0x20 {
        if funct3 == 0 {
          "sub"
        } else if funct3 == 5 {
          "sra"
        } else {
          ""
        }
      } else if funct7 == 0 {
        disasm_reg[funct3]
      } else {
        ""
      }
      if name.length() > 0 {
        "\{name} \{rd}, \{rs1}, \{rs2}"
      } else {
        disasm_word(ins)
      }
    }
    0x03 => {
      let name = disasm_load[funct3]
      if name.length() > 0 {
        "\{name} \{rd}, \{imm}(\{rs1})"
      } else {
        disasm_word(ins)
      }
    }
    0x23 => {
      let name = disasm_store[funct3]
      if name.length() > 0 {
        let off = (ins >> 25 << 5) | ((ins >> 7) & 31)
        "\{name} \{rs2}, \{off}(\{rs1})"
      } else {
        disasm_word(ins)
      }
    }
    0x63 => {
      let name = disasm_branch[funct3]
      if name.length() > 0 {
        let to = pc +
          (
            (ins >> 31 << 12) |
            ((ins << 4) & 0x800) |
            ((ins >> 20) & 0x7e0) |
            ((ins >> 7) & 0x1e)
          )
        "\{name} \{rs1}, \{rs2}, \{hex_u32(to, digits=6)}"
      } else {
        disasm_word(ins)
      }
    }
    0x6f => {
      let to = pc +
        (
          (ins >> 31 << 20) |
          (ins & 0xff000) |
          ((ins >> 9) & 0x800) |
          ((ins >> 20) & 0x7fe)
        )
      if rd == "zero" {
        "j \{hex_u32(to, digits=6)}"
      } else {
        "jal \{rd}, \{hex_u32(to, digits=6)}"
      }
    }
    0x67 =>
      if ins == 0x8067 {
        "ret"
      } else if rd == "zero" {
        "jr \{imm}(\{rs1})"
      } else {
        "jalr \{rd}, \{imm}(\{rs1})"
      }
    0x37 => {
      let upper = (ins.reinterpret_as_uint() >> 12).reinterpret_as_int()
      "lui \{rd}, 0x\{hex_u32(upper, digits=5)}"
    }
    0x17 => {
      let upper = (ins.reinterpret_as_uint() >> 12).reinterpret_as_int()
      "auipc \{rd}, 0x\{hex_u32(upper, digits=5)}"
    }
    0x0f => "fence"
    0x73 =>
      if ins == 0x73 {
        "ecall"
      } else if ins == 0x100073 {
        "ebreak"
      } else {
        disasm_word(ins)
      }
    _ => disasm_word(ins)
  }
}
