# Local 2-player co-op. Addresses and findings: NOTES.md, observations 7-9.
# actor: +0x490 role (0 lead, 1 partner), +0x4A8 status (+0x2C HP, +0x30 max HP),
#        +0x6D4 pad index, +0x1724 1 = in reserve
# manager 0x8BA7E0: +0x524 lead, +0x528 partner

@toggle coop   | Co-op para 2 jogadores | L2 em qualquer controle traz o parceiro. Cada controle move um personagem. | 2-player co-op | L2 on either controller calls the partner. Each controller moves one character.
@toggle revive | Reviver o parceiro com L2 | Se um morrer, o outro aperta L2 e ele volta com metade da vida. | Revive your partner with L2 | If one falls, the other presses L2 to bring them back at half health.
@toggle recall | Trazer o parceiro de volta | Se o parceiro ficar longe da câmera, volta sozinho para perto do titular. | Bring the partner back | A partner left far off camera returns to the lead on their own.
@toggle noheal | Parceiro em campo não se cura | Desligado, o parceiro recupera vida sozinho mesmo jogando. | No free healing on the field | When off, the partner regains health even while playing.

@var REVIVED        # 1 = brought back, but not on the field yet
@var DISMISS        # frames to wait before asking the partner to leave again

# Tag switch: the lead does not leave the field. t9 = the game's "leave" function.
@code LEAVE
    ifoff t7, coop, original
    jr   ra
    nop
original:
    jr   t9
    nop
@at 0x232B70
    jal  LEAVE
@at 0x233020
    jal  LEAVE

# Enter-the-field state FUN_00209e60, types 2 (tag) and 3 (lead was lost).
# s1 = character entering, s0 = current lead, s2 = state object. Must keep a0.
# Returns v0 = the role the caller stores in the lead.
@code JOIN
    ifoff t7, coop, original
    lw   t0, 0x70(s2)
    lbu  t0, 0(t0)
    li   t1, 2
    bne  t0, t1, swap
    li   v0, 1
    sb   v0, 0x490(s1)      # tag: the character entering stays partner
    lbu  t2, 0x6d4(s0)      # and reads the pad the lead is not using
    xori t2, t2, 1
    sb   t2, 0x6d4(s1)
    jr   ra
    li   v0, 0              # the lead stays lead
swap:
    jr   ra
    sb   zero, 0x490(s1)
original:
    li   v0, 1
    sb   zero, 0x6d4(s1)
    jr   ra
    sb   zero, 0x490(s1)
@at 0x20A08C
    jal  JOIN

# Every frame, in place of "v1 = pad 1 pressed" in FUN_002328f0. s2 = manager.
@code PADS
    lui  v0, 0x00a2
    lhu  v1, -0x364c(v0)    # 0xA1C9B4 pad 1 pressed
    lw   t0, 0x524(s2)
    lw   t1, 0x528(s2)
    beq  t0, zero, out
    nop
    beq  t1, zero, out
    nop
    ifoff t7, coop, off
    lhu  t2, -0x35ac(v0)    # 0xA1CA54 pad 2 pressed
    or   v1, v1, t2
    lw   t2, 0x1724(t1)
    bne  t2, zero, reserve
    nop
    swv  zero, REVIVED, t7
    ifoff t7, recall, out
    lui  t5, 0x0084
    lw   t2, 0x4a0(t0)      # position = 0x83A2E0 + index * 0x130
    sll  t3, t2, 8
    sll  t4, t2, 5
    addu t3, t3, t4
    sll  t4, t2, 4
    addu t3, t3, t4
    addu t3, t3, t5
    lw   t2, 0x4a0(t1)
    sll  t4, t2, 8
    sll  t6, t2, 5
    addu t4, t4, t6
    sll  t6, t2, 4
    addu t4, t4, t6
    addu t4, t4, t5
    lwc1 f0, -0x5d20(t3)
    lwc1 f1, -0x5d20(t4)
    sub.s f0, f0, f1
    mul.s f2, f0, f0
    lwc1 f0, -0x5d1c(t3)
    lwc1 f1, -0x5d1c(t4)
    sub.s f0, f0, f1
    mul.s f0, f0, f0
    add.s f2, f2, f0
    lwc1 f0, -0x5d18(t3)
    lwc1 f1, -0x5d18(t4)
    sub.s f0, f0, f1
    mul.s f0, f0, f0
    add.s f2, f2, f0
    lui  t2, 0x42a2         # 81.0 = 9 units, squared
    mtc1 t2, f0
    nop
    c.lt.s f0, f2
    nop
    bc1f out
    nop
    lhu  t2, -0x3508(v0)    # 0xA1CAF8 tag button: the partner re-enters beside the lead
    jr   ra
    or   v1, v1, t2
reserve:
    lw   t2, 0x4a8(t1)
    beq  t2, zero, out
    lw   t3, 0x4a8(t0)
    beq  t3, zero, out
    nop
    lw   t4, 0x2c(t3)
    bgtz t4, leadok
    nop
    swv  zero, REVIVED, t7
    b    out
    nop
leadok:
    lw   t4, 0x2c(t2)
    bgtz t4, alive
    nop
    ifoff t7, revive, out
    lhu  t5, -0x3508(v0)
    and  t5, v1, t5
    beq  t5, zero, out
    lw   t4, 0x30(t2)
    srl  t4, t4, 1
    sw   t4, 0x2c(t2)       # half life; the tag check right after this lets it in
    li   t4, 1
    swv  t4, REVIVED, t7
    b    out
    nop
alive:                      # e.g. after a retry: player 1 always starts as the lead
    lwv  t7, REVIVED
    bne  t7, zero, out
    nop
    sb   zero, 0x6d4(t0)
out:
    jr   ra
    nop
off:                        # co-op switched off: pad 1 leads, the partner leaves
    sb   zero, 0x6d4(t0)
    lw   t2, 0x1724(t1)
    bne  t2, zero, out
    lwv  t3, DISMISS
    blez t3, leave
    addiu t3, t3, -1
    swv  t3, DISMISS, t7
    b    out
    nop
leave:
    li   t3, 90
    swv  t3, DISMISS, t7
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    lw   t9, 0(t1)
    lw   t9, 0x204(t9)      # alive and free to leave?
    jalr t9
    move a0, t1
    andi v0, v0, 0xff
    beq  v0, zero, left
    lw   a0, 0x528(s2)
    lw   t9, 0(a0)
    lw   t9, 0x28c(t9)
    jalr t9
    nop
    beq  v0, zero, left
    lw   a0, 0x528(s2)
    sb   zero, 0(v0)        # exit type 0 keeps the roles
    lw   t9, 0(a0)
    lw   t9, 0x134(t9)
    jalr t9
    nop
left:
    ld   ra, 0(sp)
    lui  v1, 0x00a2
    lhu  v1, -0x364c(v1)
    jr   ra
    addiu sp, sp, 0x20
@at 0x232978
    jal  PADS
    nop

# End of FUN_002182b0 (did this character just die, and which way?). s0 = character,
# v0 = died, +0x1DC0 = 0 other one takes over, 1 mission failed, 2 revive.
# A partner dying while the lead lives must not fail the mission.
@code DECIDE
    beq  v0, zero, done
    nop
    ifoff t7, coop, done
    li   t1, 1
    lbu  t0, 0x490(s0)
    bne  t0, t1, done
    lbu  t0, 0x1dc0(s0)
    bne  t0, t1, done
    lui  t0, 0x008c
    lw   t0, -0x52fc(t0)    # lead
    beq  t0, zero, done
    nop
    beq  t0, s0, done
    lw   t1, 0x4a8(t0)
    beq  t1, zero, done
    nop
    lw   t1, 0x2c(t1)
    blez t1, done
    nop
    sb   zero, 0x1dc0(s0)
done:
    ld   ra, 0x20(sp)
    j    0x21848c
    nop
@at 0x218484
    j    DECIDE

# FUN_001fde10, "other one takes over". s2 = character that died.
# Partner died: only send it off the field (exit type 0 keeps the roles).
@code FALL
    lbu  t0, 0x490(s2)
    li   t1, 1
    beq  t0, t1, partner
    lui  v0, 0x008c
    lw   s1, -0x52f8(v0)
    j    0x1fded8
    nop
partner:
    lw   t9, 0(s2)
    lw   t9, 0x28c(t9)
    jalr t9
    move a0, s2
    sb   zero, 0(v0)
    lw   t9, 0(s2)
    lw   t9, 0x134(t9)
    jalr t9
    move a0, s2
    lui  a0, 0x0085
    jal  0x165d60
    addiu a0, a0, 0x1504
    j    0x1fe044
    nop
@at 0x1FDED0
    j    FALL
    nop

# HUD life gauge FUN_002df6a0: reserve healing countdown. s0 = gauge.
# Returns v0 = the new countdown; held at 180 while the partner is on the field.
@code NOHEAL
    ifoff t7, noheal, count
    lui  t0, 0x008c
    lw   t0, -0x52f8(t0)
    beq  t0, zero, count
    nop
    lw   t1, 0x1724(t0)
    bne  t1, zero, count
    nop
    jr   ra
    li   v0, 180
count:
    lw   v0, 0x40(s0)
    jr   ra
    addiu v0, v0, -1
@at 0x2DF96C
    jal  NOHEAL
    nop
