ENTRY(_start)
SECTIONS {
    . = 0x100000;
    .text : {
        KEEP(*(.startup))
        *(.text*) *(.glue*)
        . = ALIGN(4);
    }
    . = ALIGN(4096);
    .rodata : { *(.rodata*) . = ALIGN(4); }
    . = ALIGN(4096);
    .data : {
        *(.data*) *(.got*)
        . = ALIGN(4);
        __init_array_start = .;
        KEEP(*(.init_array*))
        __init_array_end = .;
    }
    __bss_start__ = .;
    .bss (NOLOAD) : {
        *(.bss*) *(COMMON)
        . = ALIGN(8);
        __tls_start = .;
        __tdata_lma = .;
        __tdata_lma_end = .;
        __tls_end = .;
        . += 262144; /* main thread stack */
        __bss_end__ = .;
    }
    end = .;
    /DISCARD/ : { *(.ARM.exidx*) *(.ARM.extab*) *(.eh_frame*) }
}
