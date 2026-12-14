"""Execute the two compiled sample scripts from a .3dsx using Unicorn 2."""

import math
import struct
import sys
from pathlib import Path

from unicorn import UC_ARCH_ARM, UC_HOOK_CODE, UC_MODE_ARM, Uc
from unicorn.arm_const import (
    UC_ARM_REG_C1_C0_2,
    UC_ARM_REG_FPEXC,
    UC_ARM_REG_LR,
    UC_ARM_REG_PC,
    UC_ARM_REG_R0,
    UC_ARM_REG_R1,
    UC_ARM_REG_S0,
    UC_ARM_REG_SP,
)

rom = Path(sys.argv[1]).read_bytes()
begin = rom.index(b"GodotCTR-ARMv3!!") + 16
end = rom.index(b"GodotCTR-EndV3!!", begin)
assert end - begin == 65536
vm = Uc(UC_ARCH_ARM, UC_MODE_ARM)
vm.reg_write(UC_ARM_REG_C1_C0_2, 0xF << 20)
vm.reg_write(UC_ARM_REG_FPEXC, 1 << 30)
CODE, STATE, TABLE, SIN, COS, RETURN = 0x10000, 0x21000, 0x22000, 0x23000, 0x23004, 0x23008
vm.mem_map(CODE, 0x10000)
vm.mem_map(STATE, 0x4000)
vm.mem_write(CODE, rom[begin:end])
vm.mem_write(TABLE, struct.pack("<2I", SIN, COS))
vm.mem_write(SIN, bytes.fromhex("1eff2fe1") * 2)  # bx lr
vm.reg_write(UC_ARM_REG_SP, 0x25000)


def math_call(cpu, address, size, user):
    (x,) = struct.unpack("<f", struct.pack("<I", cpu.reg_read(UC_ARM_REG_S0)))
    value = math.sin(x) if address == SIN else math.cos(x)
    cpu.reg_write(UC_ARM_REG_S0, struct.unpack("<I", struct.pack("<f", value))[0])


vm.hook_add(UC_HOOK_CODE, math_call, begin=SIN, end=COS)
PLAYER = STATE + 512
vm.mem_write(PLAYER, struct.pack("<5f", -3.6, 0.49, 1.7, 0, 1))


def tick(x=0, z=0, run=False, hop=False):
    for addr in (STATE, PLAYER):
        keys = [max(0, -x), max(0, x), max(0, -z), max(0, z), 0, run, 0, 0]
        taps = [0, 0, 0, 0, hop, 0, 0, 0]
        vm.mem_write(addr + 20, struct.pack("<17f", 0.02, *keys, *taps))
    vm.reg_write(UC_ARM_REG_R0, STATE)
    vm.reg_write(UC_ARM_REG_R1, TABLE)
    vm.reg_write(UC_ARM_REG_LR, RETURN)
    vm.emu_start(CODE, RETURN, count=20000)
    assert vm.reg_read(UC_ARM_REG_PC) == RETURN
    assert vm.reg_read(UC_ARM_REG_SP) == 0x25000
    return struct.unpack("<4f", vm.mem_read(PLAYER, 16))


def near(actual, expected):
    assert abs(actual - expected) < 1e-5, (actual, expected)


x, y, z, angle = tick(x=1)
near(x, -3.54)
near(y, 0.49 + 0.025 * math.sin(0.12))
near(angle, math.pi / 2)
near(struct.unpack("<f", vm.mem_read(STATE, 4))[0], -1.68 + 0.62 * math.cos(0.036))
x, y, z, angle = tick(x=-1, run=True)
near(x, -3.64)
near(angle, -math.pi / 2)
x, y, z, angle = tick(z=-1)
near(z, 1.64)
near(angle, math.pi)
x, y, z, angle = tick(z=1, hop=True)
near(z, 1.7)
near(angle, 0)
for _ in range(9):
    x, y, z, angle = tick()
assert y > 1.03
for _ in range(13):
    x, y, z, angle = tick()
assert 0.46 < y < 0.52
print("Native ARM sample passed two actors, state, input, walking, running, facing, hop, sin and cos.")
