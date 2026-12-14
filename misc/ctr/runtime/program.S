/* SPDX-License-Identifier: MIT
 * The editor fills this fixed-size, relocation-free .text region during export.
 * Unfilled templates simply return. No code is loaded or modified at run time.
 */
#include "abi.h"
.syntax unified
.arm
.section .text.ctr_program,"ax",%progbits
.balign 16
.ascii CTR_SIGNATURE
.global ctr_process
.type ctr_process, %function
ctr_process:
    bx lr
    .space CTR_CODE_BYTES - 4, 0
.size ctr_process, . - ctr_process
.ascii CTR_END_SIGNATURE
.section .note.GNU-stack,"",%progbits
