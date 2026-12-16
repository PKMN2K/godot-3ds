.section .startup,"ax"
.global _start, __service_ptr, __apt_appid, __heap_size, __linear_heap_size, __system_arglist, __system_runflags
_start:
 b init
 .ascii "_prm"
__service_ptr: .word 0
__apt_appid: .word 0x300
__heap_size: .word 0x02000000
__linear_heap_size: .word 0x00400000
__system_arglist: .word 0
__system_runflags: .word 0
init:
 mov r4,lr
 ldr r0,=__bss_start__
 ldr r1,=__bss_end__
 mov r2,#0
clear:
 cmp r0,r1
 strlo r2,[r0],#4
 blo clear
 ldr sp,=__bss_end__
 ldr r0,=__system_retAddr
 str r4,[r0]
 bl main
 svc #3
