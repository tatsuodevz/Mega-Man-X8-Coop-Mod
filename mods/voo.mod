# Free camera. Addresses and findings: NOTES.md, observation 13.
# camera 0x6DC300: +0x10 target, +0x20 eye, +0x40 unit direction
# pad 1 0xA1C9A0: +0x10 held, +0x1C..0x1F sticks LX LY RX RY (signed, up = negative)

@toggle voo | Câmera livre | R3 no controle 1 pausa o jogo e solta a câmera; R3 de novo volta. Analógicos voam e olham. | Free camera | R3 on controller 1 pauses the game and frees the camera; R3 again returns. Sticks fly and look.

@var FLYING         # 1 = flying now
@var FLYNEW         # 1 = take the starting point from the game's camera
@var FLYPREV        # pad 1 buttons of the last read
@var FLYBTN
@var FLYSTK
@var FROZEN         # 1 = the freeze below is ours
@var EX             # eye
@var EY
@var EZ
@var HX             # horizontal unit direction
@var HZ
@var PC             # cosine and sine of the look up/down angle
@var PS

# After the game reads the pads: R3 starts/stops; while flying, pad 1 only moves the camera.
@code FLYPAD
    addiu sp, sp, -0x10
    sd   ra, 0(sp)
    jal  0x2555b0
    nop
    ifoff t7, voo, stop
    lui  t0, 0x008c
    lw   t0, -0x52fc(t0)    # no lead = menu, loading or retry screen
    beq  t0, zero, stop
    lui  t0, 0x00a2
    addiu t0, t0, -0x3660   # 0xA1C9A0
    lhu  t1, 0x10(t0)
    lwv  t2, FLYPREV
    swv  t1, FLYPREV, t7
    lwv  t3, FLYING
    andi t4, t1, 4
    beq  t4, zero, same
    andi t4, t2, 4
    bne  t4, zero, same
    nop
    xori t3, t3, 1
    swv  t3, FLYING, t7
    swv  t3, FLYNEW, t7
same:
    beq  t3, zero, done
    lw   t2, 0x1c(t0)
    swv  t1, FLYBTN, t7
    swv  t2, FLYSTK, t7
    li   t2, -1
    sw   t2, 0x1c(t0)
    sw   zero, 0x10(t0)
    sw   zero, 0x14(t0)
    sw   zero, 0x18(t0)
    sw   zero, 0x30(t0)
    sw   zero, 0x34(t0)
    sw   zero, 0x38(t0)
    sw   zero, 0x3c(t0)
    sw   zero, 0x60(t0)
    sw   zero, 0x64(t0)
    sh   zero, 0x68(t0)
    sh   zero, 0x7a(t0)
    sw   zero, 0x7c(t0)
    sw   zero, 0x80(t0)
    b    done
    nop
stop:
    swv  zero, FLYING, t7
done:
    ld   ra, 0(sp)
    jr   ra
    addiu sp, sp, 0x10
@at 0x257E28
    jal  FLYPAD
@at 0x257E50
    jal  FLYPAD

# The game's own freeze: 17 categories, each {bit mask, count} at 0x6570E4 + 8 * i. Any
# count above zero freezes that category; bosses use it too, so only add and remove one.
@code FREEZE
    lwv  t0, FLYING
    lwv  t1, FROZEN
    beq  t0, t1, kept
    nop
    swv  t0, FROZEN, t7
    lui  t2, 0x0065
    addiu t2, t2, 0x70e4
    li   t3, 17
each:
    lw   t4, 0(t2)
    lw   t5, 4(t2)
    beq  t0, zero, release
    li   t6, 1
    sllv t6, t6, t5
    or   t4, t4, t6
    addiu t5, t5, 1
    b    store
    nop
release:
    blez t5, next           # already cleared by the game, e.g. a new stage
    nop
    addiu t5, t5, -1
    sllv t6, t6, t5
    or   t4, t4, t6
    xor  t4, t4, t6
store:
    sw   t4, 0(t2)
    sw   t5, 4(t2)
next:
    addiu t3, t3, -1
    bgtz t3, each
    addiu t2, t2, 8
kept:
    jr   ra
    nop

# After the game's camera logic, before it builds the view matrices. a0 = 0x6DC300. The game's own eye,
# target and direction are put back afterwards, so its camera logic never notices.
@code FLYCAM
    addiu sp, sp, -0x10
    sd   ra, 0(sp)
    jal  FREEZE
    nop
    ld   ra, 0(sp)
    addiu sp, sp, 0x10
    lwv  t0, FLYING
    bne  t0, zero, fly
    nop
    j    0x16d880
    nop
fly:
    addiu sp, sp, -0x40
    sd   ra, 0(sp)
    lui  t8, 0x006e
    addiu t8, t8, -0x3d00   # 0x6DC300
    lui  t1, 0x3f80
    mtc1 t1, f10            # 1.0
    lwv  t0, FLYNEW
    beq  t0, zero, look
    nop
    swv  zero, FLYNEW, t7
    lwc1 f0, 0x20(t8)
    swcv f0, EX, t7
    lwc1 f0, 0x24(t8)
    swcv f0, EY, t7
    lwc1 f0, 0x28(t8)
    swcv f0, EZ, t7
    lwc1 f0, 0x40(t8)
    lwc1 f1, 0x48(t8)
    mul.s f2, f0, f0
    mul.s f3, f1, f1
    add.s f2, f2, f3
    lui  t1, 0x3c24         # 0.01: looking straight up or down has no heading
    mtc1 t1, f3
    nop
    c.lt.s f2, f3
    nop
    bc1f heading
    nop
    lui  t1, 0xbf80
    sw   zero, 0x20(sp)
    lwc1 f0, 0x20(sp)
    mtc1 t1, f1
    mul.s f2, f10, f10
heading:
    sqrt.s f2, f2
    div.s f0, f0, f2
    div.s f1, f1, f2
    swcv f0, HX, t7
    swcv f1, HZ, t7
    swcv f2, PC, t7
    lwc1 f0, 0x44(t8)
    swcv f0, PS, t7
look:
    lwv  t0, FLYSTK
    lwv  t1, FLYBTN
    sll  t2, t0, 24         # t2 LX, t3 LY, t4 RX, t5 RY as signed numbers
    sra  t2, t2, 24
    sll  t3, t0, 16
    sra  t3, t3, 24
    sll  t4, t0, 8
    sra  t4, t4, 24
    sra  t5, t0, 24
    addiu t6, t2, 24        # dead zone: -24..24 counts as zero
    slti t6, t6, 49
    beq  t6, zero, lxok
    slti t6, t2, -24
    bne  t6, zero, lxok
    nop
    li   t2, 0
lxok:
    addiu t6, t3, 24
    slti t6, t6, 49
    beq  t6, zero, lyok
    slti t6, t3, -24
    bne  t6, zero, lyok
    nop
    li   t3, 0
lyok:
    addiu t6, t4, 24
    slti t6, t6, 49
    beq  t6, zero, rxok
    slti t6, t4, -24
    bne  t6, zero, rxok
    nop
    li   t4, 0
rxok:
    addiu t6, t5, 24
    slti t6, t6, 49
    beq  t6, zero, ryok
    slti t6, t5, -24
    bne  t6, zero, ryok
    nop
    li   t5, 0
ryok:
    andi t6, t1, 0x80       # the d-pad works like the left stick
    beq  t6, zero, noleft
    andi t6, t1, 0x20
    li   t2, -127
noleft:
    beq  t6, zero, noright
    andi t6, t1, 0x10
    li   t2, 127
noright:
    beq  t6, zero, noup
    andi t6, t1, 0x40
    li   t3, -127
noup:
    beq  t6, zero, nodown
    nop
    li   t3, 127
nodown:
    lui  t6, 0x3992         # look speed, radians per frame per stick step
    mtc1 t6, f11
    lwcv f4, HX, t7
    lwcv f5, HZ, t7
    lwcv f6, PC, t7
    lwcv f7, PS, t7
    mtc1 t4, f0             # turn: H += angle * right
    nop
    cvt.s.w f0, f0
    mul.s f0, f0, f11
    mul.s f1, f0, f5
    mul.s f2, f0, f4
    sub.s f4, f4, f1
    add.s f5, f5, f2
    mul.s f1, f4, f4
    mul.s f2, f5, f5
    add.s f1, f1, f2
    sqrt.s f1, f1
    div.s f4, f4, f1
    div.s f5, f5, f1
    swcv f4, HX, t7
    swcv f5, HZ, t7
    subu t5, zero, t5       # look up/down
    mtc1 t5, f0
    nop
    cvt.s.w f0, f0
    mul.s f0, f0, f11
    mul.s f1, f0, f7
    mul.s f2, f0, f6
    sub.s f1, f6, f1        # new cosine
    add.s f2, f7, f2        # new sine
    mul.s f3, f1, f1
    mul.s f8, f2, f2
    add.s f3, f3, f8
    sqrt.s f3, f3
    div.s f1, f1, f3
    div.s f2, f2, f3
    lui  t6, 0x3e00         # 0.125: stop before straight up or down
    mtc1 t6, f3
    nop
    c.lt.s f3, f1
    nop
    bc1f move
    nop
    add.s f6, f1, f1
    sub.s f6, f6, f1
    add.s f7, f2, f2
    sub.s f7, f7, f2
    swcv f6, PC, t7
    swcv f7, PS, t7
move:
    lui  t6, 0x3b00         # 1/512: 0.25 units per frame at full stick
    andi t0, t1, 0x200      # R2: 4x
    beq  t0, zero, nofast
    andi t0, t1, 0x100      # L2: 1/4
    lui  t6, 0x3c00
nofast:
    beq  t0, zero, noslow
    nop
    lui  t6, 0x3a00
noslow:
    mtc1 t6, f11
    mtc1 t2, f0
    nop
    cvt.s.w f0, f0
    mul.s f0, f0, f11       # sideways step
    subu t3, zero, t3
    mtc1 t3, f1
    nop
    cvt.s.w f1, f1
    mul.s f1, f1, f11       # forward step
    li   t0, 0
    andi t6, t1, 0x800      # R1 up
    beq  t6, zero, noclimb
    andi t6, t1, 0x400      # L1 down
    li   t0, 127
noclimb:
    beq  t6, zero, nodive
    nop
    addiu t0, t0, -127
nodive:
    mtc1 t0, f2
    nop
    cvt.s.w f2, f2
    mul.s f2, f2, f11       # climb step
    mul.s f8, f4, f6        # forward vector f8, f7, f9
    mul.s f9, f5, f6
    lwcv f12, EX, t7
    lwcv f13, EY, t7
    lwcv f14, EZ, t7
    mul.s f3, f1, f8
    add.s f12, f12, f3
    mul.s f3, f0, f5
    sub.s f12, f12, f3
    mul.s f3, f1, f7
    add.s f13, f13, f3
    add.s f13, f13, f2
    mul.s f3, f1, f9
    add.s f14, f14, f3
    mul.s f3, f0, f4
    add.s f14, f14, f3
    swcv f12, EX, t7
    swcv f13, EY, t7
    swcv f14, EZ, t7
    ld   t0, 0x40(t8)       # keep the game's direction, target and eye
    ld   t1, 0x48(t8)
    sd   t0, 0x28(sp)
    sd   t1, 0x30(sp)
    ld   t0, 0x10(t8)
    ld   t1, 0x18(t8)
    ld   t2, 0x20(t8)
    ld   t3, 0x28(t8)
    sd   t0, 8(sp)
    sd   t1, 0x10(sp)
    sd   t2, 0x18(sp)
    sd   t3, 0x20(sp)
    swc1 f12, 0x20(t8)
    swc1 f13, 0x24(t8)
    swc1 f14, 0x28(t8)
    swc1 f8, 0x40(t8)       # the view is built from eye and direction
    swc1 f7, 0x44(t8)
    swc1 f9, 0x48(t8)
    lui  t6, 0x4120         # target 10 units ahead
    mtc1 t6, f3
    nop
    mul.s f8, f8, f3
    mul.s f7, f7, f3
    mul.s f9, f9, f3
    add.s f8, f8, f12
    add.s f7, f7, f13
    add.s f9, f9, f14
    swc1 f8, 0x10(t8)
    swc1 f7, 0x14(t8)
    swc1 f9, 0x18(t8)
    jal  0x16d880
    move a0, t8
    lui  t8, 0x006e
    addiu t8, t8, -0x3d00
    ld   t0, 8(sp)
    ld   t1, 0x10(sp)
    ld   t2, 0x18(sp)
    ld   t3, 0x20(sp)
    sd   t0, 0x10(t8)
    sd   t1, 0x18(t8)
    sd   t2, 0x20(t8)
    sd   t3, 0x28(t8)
    ld   t0, 0x28(sp)
    ld   t1, 0x30(sp)
    sd   t0, 0x40(t8)
    sd   t1, 0x48(t8)
    ld   ra, 0(sp)
    jr   ra
    addiu sp, sp, 0x40
@at 0x16E0FC
    jal  FLYCAM
