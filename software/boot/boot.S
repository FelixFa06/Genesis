# Minimal RV32I smoke program. This ROM needs no initialized data RAM.
.option norvc
.section .text
.global _start
_start:
    lui  s0, 0x20000          # text aperture
    lui  s1, 0x10000          # key latch
    li   s2, 2100
    add  s2, s0, s2
    mv   t0, s0
clear:
    sb   zero, 0(t0)
    addi t0, t0, 1
    bltu t0, s2, clear

    # Exercise SRAM and a load-use dependency before drawing the greeting.
    li   t1, 'H'
    sw   t1, 0(zero)
    lw   t2, 0(zero)
    sb   t2, 0(s0)
    li   t1, 'e'
    sb   t1, 1(s0)
    li   t1, 'l'
    sb   t1, 2(s0)
    li   t1, 'l'
    sb   t1, 3(s0)
    li   t1, 'o'
    sb   t1, 4(s0)
    li   t1, 32
    sb   t1, 5(s0)
    li   t1, 'W'
    sb   t1, 6(s0)
    li   t1, 'o'
    sb   t1, 7(s0)
    li   t1, 'r'
    sb   t1, 8(s0)
    li   t1, 'l'
    sb   t1, 9(s0)
    li   t1, 'd'
    sb   t1, 10(s0)
    li   t1, '!'
    sb   t1, 11(s0)
restart_line:
    addi t0, s0, 70
poll:
    lw   t1, 0(s1)
    beqz t1, poll
    sw   zero, 0(s1)
    sb   t1, 0(t0)
    addi t0, t0, 1
    bgeu t0, s2, restart_line
    j    poll
