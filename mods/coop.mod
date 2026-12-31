# Local 2-player co-op. Addresses and findings: NOTES.md, observations 7-9.
# actor: +0x490 role (0 lead, 1 partner), +0x4A8 status (+0x2C HP, +0x30 max HP),
#        +0x6D4 pad index, +0x1724 1 = in reserve
# manager 0x8BA7E0: +0x524 lead, +0x528 partner

@toggle coop   | Co-op para 2 jogadores | Cada controle move um personagem. L2 traz o parceiro; segurar L2 por 1 segundo troca os personagens. | 2-player co-op | Each controller moves one character. L2 calls the partner; hold L2 for 1 second to trade characters.
@toggle revive | Reviver o parceiro com L2 | Se um morrer, o outro aperta L2 e ele volta com metade da vida. | Revive your partner with L2 | If one falls, the other presses L2 to bring them back at half health.
@toggle recall | Trazer o parceiro de volta | Se o parceiro ficar longe da câmera, volta sozinho para perto do titular. | Bring the partner back | A partner left far off camera returns to the lead on their own.
@toggle noheal | Parceiro em campo não se cura | Desligado, o parceiro recupera vida sozinho mesmo jogando. | No free healing on the field | When off, the partner regains health even while playing.

@var REVIVED        # 1 = brought back, but not on the field yet
@var RESCUED        # 1 = freed from a grab: bring that character straight back
@var HOLD           # frames a player has held L2 with both on the field
@var FIELD          # 1 = the partner is on the field
@var DISMISS        # frames to wait before asking the partner to leave again
@var CAMX           # where the camera is moved right now, from its usual place
@var CAMY
@var CAMZ
@var COPY           # 1 = Axl leads only because of a body he copied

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
# On a bike or a flying ride (+0x491 = its slot) the vehicles are the ones that read the
# pads, get hit and leave, so t0/t1 become the two vehicles and t8 = 1.
@code PADS
    li   t9, 0x64           # a ride armor reads the pad of whoever is in it (+0x492), and
each:                       # Axl's copied body (kind 4) the pad of its owner (+0x49A)
    addu t0, s2, t9
    lw   t0, 0x544(t0)
    beq  t0, zero, next
    nop
    lbu  t1, 0x48c(t0)
    beq  t1, zero, next
    lbu  t1, 0x48d(t0)
    li   t2, 1
    beq  t1, t2, owner
    lb   t3, 0x492(t0)
    li   t2, 4
    bne  t1, t2, next
    lb   t3, 0x49a(t0)
owner:
    slti t4, t3, 0
    bne  t4, zero, next
    sll  t3, t3, 2
    addu t3, t3, s2
    lw   t3, 0x544(t3)
    beq  t3, zero, next
    nop
    lbu  t3, 0x6d4(t3)
    sb   t3, 0x6d4(t0)
next:
    addiu t9, t9, -4
    slti t4, t9, 0
    beq  t4, zero, each
    nop
    lui  v0, 0x00a2
    lhu  v1, -0x364c(v0)    # 0xA1C9B4 pad 1 pressed
    lw   t0, 0x524(s2)
    lw   t1, 0x528(s2)
    beq  t0, zero, out
    nop
    beq  t1, zero, alone
    li   t8, 0
    li   t4, -1
    lb   t2, 0x491(t0)
    beq  t2, t4, foot
    lb   t3, 0x491(t1)
    beq  t3, t4, foot
    li   t8, 1
    sll  t2, t2, 2
    sll  t3, t3, 2
    addu t2, t2, s2
    addu t3, t3, s2
    move t5, t0
    move t6, t1
    lw   t0, 0x524(t2)
    lw   t1, 0x524(t3)
    beq  t0, zero, out
    nop
    beq  t1, zero, out
    lbu  t2, 0x48d(t0)
    li   t3, 1
    beq  t2, t3, armor      # two ride armors work like two characters on foot
    lbu  t2, 0x48d(t1)
    beq  t2, t3, armor
    lbu  t2, 0x6d4(t0)      # the riders keep the same pads for when they get off
    sb   t2, 0x6d4(t5)
    lbu  t2, 0x6d4(t1)
    sb   t2, 0x6d4(t6)
    lw   t2, 0x7cc(t1)      # state: 34/3E enter, 35/3F leave, 36/40 in reserve, 3C/41 dead
    beq  t2, zero, out
    nop
    lbu  t2, 0xc(t2)
    li   t3, 0x36
    beq  t2, t3, state
    li   t4, 1
    li   t3, 0x40
    beq  t2, t3, state
    nop
    li   t3, 0x35
    beq  t2, t3, out
    li   t3, 0x3f
    beq  t2, t3, out
    li   t3, 0x3c
    beq  t2, t3, out
    li   t3, 0x41
    beq  t2, t3, out
    nop
    b    state
    li   t4, 0
armor:
    move t0, t5
    move t1, t6
foot:
    li   t8, 0
    lw   t2, 0x7cc(t0)      # one frame after a rescue the one leaving is still listed as lead
    beq  t2, zero, partner
    li   t3, 0x14
    lbu  t2, 0xc(t2)
    beq  t2, t3, out
    nop
partner:
    lw   t2, 0x7cc(t1)      # partner still leaving the field: wait
    beq  t2, zero, standing
    lw   t4, 0x1724(t1)
    lbu  t2, 0xc(t2)
    li   t3, 0x14
    beq  t2, t3, out
    nop
standing:
state:                      # t4 != 0: the partner is in reserve
    slt  t2, zero, t4
    xori t2, t2, 1
    swv  t2, FIELD, t7
    ifoff t7, coop, off
    lhu  t2, -0x35ac(v0)    # 0xA1CA54 pad 2 pressed
    or   v1, v1, t2
    bne  t4, zero, reserve
    nop
    swv  zero, REVIVED, t7
    swv  zero, RESCUED, t7
    lhu  t6, -0x3508(v0)    # 0xA1CAF8 tag button
    bne  t8, zero, trade
    li   t3, 0xff
    lbu  t2, 0x499(t1)      # partner = Axl in a body he copied: he leads until it is over, so that
    beq  t2, t3, nocopy     # the camera goes with him (he fits where the others do not)
    lbu  t2, 0x499(t0)
    bne  t2, t3, normal
    lw   t2, 0x7cc(t0)
    beq  t2, zero, normal
    nop
    lbu  t2, 0xc(t2)
    slti t2, t2, 0x13       # only from the plain states: entering, dying, grabbed... come after
    beq  t2, zero, normal
    li   t2, 1
    swv  t2, COPY, t7
    b    swap
    nop
nocopy:
    lwv  t2, COPY
    beq  t2, zero, normal
    lbu  t2, 0x499(t0)
    bne  t2, t3, normal
    lbu  t2, 0x48e(t0)
    li   t3, 2
    beq  t2, t3, copyover
    li   t3, 5
    beq  t2, t3, copyover
    nop
    swv  zero, COPY, t7     # he fell and the other one already leads
    b    normal
    nop
copyover:
    lw   t2, 0x7cc(t0)
    beq  t2, zero, normal
    lw   t3, 0x7cc(t1)
    beq  t3, zero, normal
    lbu  t2, 0xc(t2)
    lbu  t3, 0xc(t3)
    slti t2, t2, 0x13
    beq  t2, zero, normal
    slti t3, t3, 0x13
    beq  t3, zero, normal
    nop
    swv  zero, COPY, t7
swap:
    li   t3, 1
    sb   zero, 0x490(t1)
    sb   t3, 0x490(t0)
    sw   t1, 0x524(s2)
    sw   t0, 0x528(s2)
    b    out
    nop
normal:
    lw   t2, 0x764(t1)      # partner grabbed? The game only lets the partner free the lead,
    andi t2, t2, 2          # so the two trade roles first. The pads stay as they are.
    beq  t2, zero, trade
    and  t3, v1, t6
    beq  t3, zero, out
    lw   t2, 0x764(t0)
    andi t2, t2, 2
    bne  t2, zero, out
    li   t3, 1
    sb   zero, 0x490(t1)
    sb   t3, 0x490(t0)
    sw   t1, 0x524(s2)
    sw   t0, 0x528(s2)
    b    out
    nop
trade:                      # tag button held for 1 second: the players trade characters
    lhu  t2, -0x3650(v0)    # 0xA1C9B0 pad 1 held
    lhu  t3, -0x35b0(v0)    # 0xA1CA50 pad 2 held
    or   t2, t2, t3
    and  t2, t2, t6
    beq  t2, zero, idle
    nop
    lwv  t3, HOLD
    addiu t3, t3, 1
    swv  t3, HOLD, t7
    li   t2, 50
    bne  t3, t2, held
    nop
    lbu  t2, 0x6d4(t0)
    lbu  t3, 0x6d4(t1)
    beq  t2, t3, held
    nop
    sb   t3, 0x6d4(t0)
    sb   t2, 0x6d4(t1)
    b    held
    nop
idle:
    swv  zero, HOLD, t7
held:
    ifoff t7, recall, out
    bne  t8, zero, away
    lbu  t2, 0x499(t0)      # nor while Axl is somewhere else in a copied body
    li   t3, 0xff
    bne  t2, t3, out
    nop
away:
    lb   t2, 0x491(t1)      # not while driving a ride armor
    bne  t8, zero, far
    li   t3, -1
    bne  t2, t3, out
    nop
far:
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
    li   t2, 100            # the press that calls the partner must not count as a hold
    swv  t2, HOLD, t7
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
alive:
    lwv  t2, RESCUED
    bne  t2, zero, back
    nop
    lwv  t7, REVIVED
    bne  t7, zero, out
    nop
    sb   zero, 0x6d4(t0)    # e.g. after a retry: player 1 always starts as the lead
    b    out
    nop
back:                       # freed from a grab: press the tag button for that player
    lhu  t2, -0x3508(v0)
    or   v1, v1, t2
out:
    jr   ra
    nop
alone:                      # nobody else in the team (intro stage): either controller works
    ifoff t7, coop, out
    lhu  t2, -0x3650(v0)
    lhu  t3, -0x35b0(v0)
    bne  t2, zero, out
    sb   zero, 0x6d4(t0)
    beq  t3, zero, out
    li   t2, 1
    jr   ra
    sb   t2, 0x6d4(t0)
off:                        # co-op switched off: pad 1 leads, the partner leaves
    sb   zero, 0x6d4(t0)
    bne  t4, zero, out
    nop
    lwv  t3, DISMISS
    blez t3, leave
    addiu t3, t3, -1
    swv  t3, DISMISS, t7
    b    out
    nop
leave:
    li   t3, 90
    swv  t3, DISMISS, t7
    addiu sp, sp, -0x30
    sd   ra, 0(sp)
    sd   t1, 8(sp)
    sd   t8, 0x10(sp)
    lw   t9, 0(t1)
    lw   t9, 0x204(t9)      # alive and free to leave?
    jalr t9
    move a0, t1
    andi v0, v0, 0xff
    beq  v0, zero, left
    ld   a0, 8(sp)
    lw   t9, 0(a0)
    lw   t9, 0x28c(t9)
    jalr t9
    nop
    beq  v0, zero, left
    ld   a0, 8(sp)
    sd   v0, 0x18(sp)
    ld   t8, 0x10(sp)       # exit types that keep the roles: 0 on foot, 3 on a vehicle
    sll  t2, t8, 1
    addu t2, t2, t8
    sb   t2, 0(v0)
    lw   t9, 0(a0)
    lw   t9, 0x134(t9)
    jalr t9
    nop
    ld   t8, 0x10(sp)
    beq  t8, zero, left
    ld   v0, 0x18(sp)
    li   t2, 2
    sb   t2, 0(v0)          # back to the vehicle's usual exit
left:
    ld   ra, 0(sp)
    lui  v1, 0x00a2
    lhu  v1, -0x364c(v1)
    jr   ra
    addiu sp, sp, 0x30
@at 0x232978
    jal  PADS
    nop

# A vehicle entering, FUN_001f1940 (bike) and FUN_00343c00 (flying ride), types 2 and 3.
# v0 = partner, s1 = vehicle, s2 = state object. Must keep a0 and a1.
# The game makes the partner the lead here; in co-op a tag (2) only adds the vehicle.
@code JOINV
    ifoff t7, coop, original
    lw   t0, 0x70(s2)
    lbu  t0, 0(t0)
    li   t1, 2
    bne  t0, t1, original
    lui  t0, 0x008c
    lw   t1, -0x52fc(t0)    # lead, then its vehicle
    lb   t1, 0x491(t1)
    sll  t1, t1, 2
    addu t1, t1, t0
    lw   t1, -0x52fc(t1)
    lbu  t2, 0x6d4(t1)
    xori t2, t2, 1
    sb   t2, 0x6d4(s1)
    jr   ra
    sb   t2, 0x6d4(v0)
original:
    jr   ra
    sb   zero, 0x490(v0)
@at 0x1F1B88
    jal  JOINV
@at 0x343E58
    jal  JOINV

# "Did this vehicle just die, and which way?" (table +0x218). a0 = vehicle, v0 = died,
# +0x1360 (bike) or +0x1100 (flying ride) = 0 other one takes over, 1 mission failed.
# The partner's vehicle must not fail the mission while the lead's is running.
@code DECBIKE
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    jal  0x215f20
    sd   a0, 8(sp)
    ld   a0, 8(sp)
    j    DECIDEV
    addiu t9, a0, 0x1360
@code DECRIDE
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    jal  0x344370
    sd   a0, 8(sp)
    ld   a0, 8(sp)
    j    DECIDEV
    addiu t9, a0, 0x1100
@code DECIDEV
    beq  v0, zero, done
    nop
    ifoff t7, coop, done
    lbu  t0, 0(t9)
    beq  t0, zero, done
    lui  t0, 0x008c
    lw   t1, -0x52f8(t0)    # partner's vehicle: is it this one?
    beq  t1, zero, done
    lw   t2, -0x52fc(t0)    # lead's vehicle: still running?
    beq  t2, zero, done
    lb   t1, 0x491(t1)
    sll  t1, t1, 2
    addu t1, t1, t0
    lw   t1, -0x52fc(t1)
    bne  t1, a0, done
    lb   t2, 0x491(t2)
    sll  t2, t2, 2
    addu t2, t2, t0
    lw   t2, -0x52fc(t2)
    beq  t2, zero, done
    nop
    lw   t1, 0x4a8(t2)
    beq  t1, zero, done
    nop
    lw   t1, 0x2c(t1)
    bgtz t1, only
    subu t1, t9, a0
    addu t1, t1, t2
    lbu  t1, 0(t1)          # the lead's went down too: as "other one takes over"?
    bne  t1, zero, only
    lw   t2, 0x7cc(t2)
    beq  t2, zero, only
    li   t1, 0x3c
    lbu  t2, 0xc(t2)
    beq  t2, t1, wait
    li   t1, 0x41
    bne  t2, t1, only
    nop
wait:
    b    done               # then this one is about to be the lead: it falls next, as the last one
    li   v0, 0
only:
    sb   zero, 0(t9)
done:
    ld   ra, 0(sp)
    jr   ra
    addiu sp, sp, 0x20
@at 0x603948
    word DECBIKE
@at 0x608A28
    word DECRIDE

# Dead vehicle, every frame (FUN_001f0020 and FUN_003429d0). a0 = state, a1 = vehicle.
# "Other one takes over" for the partner's own vehicle: it only leaves the field.
@code FALLBIKE
    lui  t9, 0x001f
    j    FALLV
    addiu t9, t9, 0x0020
@code FALLRIDE
    lui  t9, 0x0034
    j    FALLV
    addiu t9, t9, 0x29d0
@code FALLV
    ifoff t7, coop, original
    lw   t0, 0x70(a0)
    lbu  t0, 0(t0)
    bne  t0, zero, original
    lui  t0, 0x008c
    lw   t1, -0x52f8(t0)
    beq  t1, zero, original
    nop
    lb   t1, 0x491(t1)
    sll  t1, t1, 2
    addu t1, t1, t0
    lw   t1, -0x52fc(t1)
    bne  t1, a1, original
    nop
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    sd   a1, 8(sp)
    lw   t9, 0(a1)
    lw   t9, 0x28c(t9)
    jalr t9
    move a0, a1
    sd   v0, 0x10(sp)
    li   t0, 3              # exit type 3 keeps the roles
    sb   t0, 0(v0)
    ld   a0, 8(sp)
    lw   t9, 0(a0)
    lw   t9, 0x134(t9)
    jalr t9
    nop
    ld   v0, 0x10(sp)
    li   t0, 2
    sb   t0, 0(v0)
    lui  a0, 0x0085
    jal  0x165d60
    addiu a0, a0, 0x1504
    ld   ra, 0(sp)
    jr   ra
    addiu sp, sp, 0x20
original:
    jr   t9
    nop
@at 0x5FDEDC
    word FALLBIKE
@at 0x60837C
    word FALLRIDE

# End of FUN_002182b0 (did this character just die, and which way?). s0 = character,
# v0 = died, +0x1DC0 = 0 other one takes over, 1 mission failed, 2 revive.
# Only the lead fails the mission.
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
    bgtz t1, only
    lbu  t1, 0x1dc0(t0)     # both fell together. Lead already leaving as "other one takes over"?
    bne  t1, zero, only
    lw   t1, 0x7cc(t0)
    beq  t1, zero, only
    li   t2, 0x19
    lbu  t1, 0xc(t1)
    bne  t1, t2, only
    nop
    b    done               # then this one is about to be the lead: it falls next, as the last one
    li   v0, 0
only:                       # never two failures: each locks the pause menu, one retry unlocks it once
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
    lwv  t1, FIELD
    beq  t1, zero, count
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

# End of the rescue FUN_002077b0: the freed lead leaves the field and the rescuer leads.
# Remember it, so each player keeps their own character. t9 = the game's "leave" function.
@code RESCUE
    ifoff t7, coop, go
    li   t6, 1
    swv  t6, RESCUED, t7
    swv  t6, REVIVED, t7
    lbu  t6, 0x6d4(s0)      # the rescuer reads the other pad, even if never on the field before
    xori t6, t6, 1
    sb   t6, 0x6d4(s1)
go:
    jr   t9
    nop
@at 0x207D5C
    jal  RESCUE

# "Can I board that ride?" FUN_002180e0, s0 = the ride: 3B (wrecked) = no.
# With two players somebody may already be in it.
@code BOARD
    ifoff t7, coop, original
    lb   t0, 0x492(a0)
    li   t1, -1
    beq  t0, t1, original
    nop
    jr   ra
    li   v0, 0x3b
original:
    j    0x19af60
    nop
@at 0x218158
    jal  BOARD

# Runs one of the game's "is the lead doing this?" routines twice: as it is, and then with the
# partner in the lead's place. t9 = routine, a0 = its object.
@code TWICE
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    sd   a0, 8(sp)
    jalr t9
    sd   t9, 0x10(sp)
    ifoff t7, coop, done
    lwv  t0, FIELD
    beq  t0, zero, done
    lui  t0, 0x008c
    lw   t1, -0x52fc(t0)
    lw   t2, -0x52f8(t0)
    beq  t1, zero, done
    nop
    beq  t2, zero, done
    nop
    sw   t2, -0x52fc(t0)
    sw   t1, -0x52f8(t0)
    ld   t9, 0x10(sp)
    jalr t9
    ld   a0, 8(sp)
    lui  t0, 0x008c
    lw   t1, -0x52fc(t0)
    lw   t2, -0x52f8(t0)
    sw   t2, -0x52fc(t0)
    sw   t1, -0x52f8(t0)
done:
    ld   ra, 0(sp)
    jr   ra
    addiu sp, sp, 0x20

# Ramps that throw a bike into the air (FUN_002c2650).
@code RAMP
    lui  t9, 0x002c
    j    TWICE
    addiu t9, t9, 0x2650
@at 0x2C29A4
    jal  RAMP

# Camera, in place of its own update call in FUN_0016d910. s0 = camera (+0x10 looks at,
# +0x20 stands at, +0x40 forward, +0x210 up, +0x220 right), a0 = its logic, t9 = the routine.
# With both players on vehicles it moves as far as needed to show the two. It is moved after
# its update and put back before the next one, because the game continues from the last place.
@code CAMERA
    lui  t0, 0x006e
    addiu t0, t0, -0x3d00   # only the camera of the game itself
    beq  t0, s0, main
    nop
    jr   t9
    nop
main:
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    lwcv f3, CAMX, t0
    lwcv f4, CAMY, t0
    lwcv f5, CAMZ, t0
    lwc1 f0, 0x10(s0)
    sub.s f0, f0, f3
    swc1 f0, 0x10(s0)
    lwc1 f0, 0x20(s0)
    sub.s f0, f0, f3
    swc1 f0, 0x20(s0)
    lwc1 f0, 0x14(s0)
    sub.s f0, f0, f4
    swc1 f0, 0x14(s0)
    lwc1 f0, 0x24(s0)
    sub.s f0, f0, f4
    swc1 f0, 0x24(s0)
    lwc1 f0, 0x18(s0)
    sub.s f0, f0, f5
    swc1 f0, 0x18(s0)
    lwc1 f0, 0x28(s0)
    sub.s f0, f0, f5
    jalr t9
    swc1 f0, 0x28(s0)
    mtc1 zero, f6           # wanted offset
    mtc1 zero, f7
    mtc1 zero, f8
    ifoff t7, coop, ease
    lwv  t0, FIELD
    beq  t0, zero, ease
    lui  t0, 0x008c
    lw   t1, -0x52fc(t0)
    beq  t1, zero, ease
    lw   t2, -0x52f8(t0)
    beq  t2, zero, ease
    li   t3, -1
    lb   t4, 0x491(t1)
    beq  t4, t3, ease
    lb   t5, 0x491(t2)
    beq  t5, t3, ease
    sll  t4, t4, 2
    addu t4, t4, t0
    lw   t1, -0x52fc(t4)
    beq  t1, zero, ease
    sll  t5, t5, 2
    addu t5, t5, t0
    lw   t2, -0x52fc(t5)
    beq  t2, zero, ease
    li   t3, 1
    lbu  t4, 0x48d(t1)      # ride armors: the usual camera
    beq  t4, t3, ease
    lui  t5, 0x0084
    lw   t3, 0x4a0(t1)
    sll  t4, t3, 8
    sll  t6, t3, 5
    addu t4, t4, t6
    sll  t6, t3, 4
    addu t4, t4, t6
    addu t4, t4, t5
    lw   t3, 0x4a0(t2)
    sll  t1, t3, 8
    sll  t6, t3, 5
    addu t1, t1, t6
    sll  t6, t3, 4
    addu t1, t1, t6
    addu t1, t1, t5
    # both rides as the camera sees them: right, up, forward
    lwc1 f0, -0x5d20(t4)
    lwc1 f3, 0x20(s0)
    sub.s f0, f0, f3
    lwc1 f1, -0x5d1c(t4)
    lwc1 f3, 0x24(s0)
    sub.s f1, f1, f3
    lwc1 f2, -0x5d18(t4)
    lwc1 f3, 0x28(s0)
    sub.s f2, f2, f3
    lwc1 f3, 0x220(s0)
    mul.s f3, f3, f0
    lwc1 f4, 0x224(s0)
    mul.s f4, f4, f1
    add.s f3, f3, f4
    lwc1 f4, 0x228(s0)
    mul.s f4, f4, f2
    add.s f10, f3, f4
    lwc1 f3, 0x210(s0)
    mul.s f3, f3, f0
    lwc1 f4, 0x214(s0)
    mul.s f4, f4, f1
    add.s f3, f3, f4
    lwc1 f4, 0x218(s0)
    mul.s f4, f4, f2
    add.s f11, f3, f4
    lwc1 f3, 0x40(s0)
    mul.s f3, f3, f0
    lwc1 f4, 0x44(s0)
    mul.s f4, f4, f1
    add.s f3, f3, f4
    lwc1 f4, 0x48(s0)
    mul.s f4, f4, f2
    add.s f12, f3, f4
    lwc1 f0, -0x5d20(t1)
    lwc1 f3, 0x20(s0)
    sub.s f0, f0, f3
    lwc1 f1, -0x5d1c(t1)
    lwc1 f3, 0x24(s0)
    sub.s f1, f1, f3
    lwc1 f2, -0x5d18(t1)
    lwc1 f3, 0x28(s0)
    sub.s f2, f2, f3
    lwc1 f3, 0x220(s0)
    mul.s f3, f3, f0
    lwc1 f4, 0x224(s0)
    mul.s f4, f4, f1
    add.s f3, f3, f4
    lwc1 f4, 0x228(s0)
    mul.s f4, f4, f2
    add.s f13, f3, f4
    lwc1 f3, 0x210(s0)
    mul.s f3, f3, f0
    lwc1 f4, 0x214(s0)
    mul.s f4, f4, f1
    add.s f3, f3, f4
    lwc1 f4, 0x218(s0)
    mul.s f4, f4, f2
    add.s f14, f3, f4
    lwc1 f3, 0x40(s0)
    mul.s f3, f3, f0
    lwc1 f4, 0x44(s0)
    mul.s f4, f4, f1
    add.s f3, f3, f4
    lwc1 f4, 0x48(s0)
    mul.s f4, f4, f2
    add.s f15, f3, f4
    # f5 = step back until the nearer one is 6 away, more when they are far apart
    lui  t0, 0x40c0
    mtc1 t0, f5
    sub.s f0, f10, f13
    sub.s f1, f13, f10
    max.s f0, f0, f1
    lui  t0, 0x3fd5
    mtc1 t0, f1
    mul.s f0, f0, f1
    max.s f5, f5, f0
    sub.s f0, f11, f14
    sub.s f1, f14, f11
    max.s f0, f0, f1
    lui  t0, 0x4048
    mtc1 t0, f1
    mul.s f0, f0, f1
    max.s f5, f5, f0
    min.s f0, f12, f15
    sub.s f5, f0, f5
    mtc1 zero, f9
    min.s f5, f5, f9
    lui  t0, 0xc160
    mtc1 t0, f0
    max.s f5, f5, f0
    sub.s f12, f12, f5
    sub.s f15, f15, f5
    lui  t0, 0x4040
    mtc1 t0, f0
    min.s f1, f12, f15
    c.lt.s f1, f0
    bc1f sides
    nop
    b    ease
    nop
sides:                      # then sideways and up, only as far as needed to show both
    lui  t0, 0x3e9a
    mtc1 t0, f0
    mul.s f1, f0, f12
    mul.s f2, f0, f15
    sub.s f3, f10, f1
    sub.s f4, f13, f2
    max.s f3, f3, f4
    add.s f0, f10, f1
    add.s f4, f13, f2
    min.s f4, f0, f4
    max.s f16, f9, f3
    min.s f16, f16, f4
    c.lt.s f4, f3
    bc1f fits0
    nop
    lui  t0, 0x3f00
    mtc1 t0, f0
    add.s f1, f3, f4
    mul.s f16, f1, f0
fits0:
    lui  t0, 0x3e24
    mtc1 t0, f0
    mul.s f1, f0, f12
    mul.s f2, f0, f15
    sub.s f3, f11, f1
    sub.s f4, f14, f2
    max.s f3, f3, f4
    add.s f0, f11, f1
    add.s f4, f14, f2
    min.s f4, f0, f4
    max.s f17, f9, f3
    min.s f17, f17, f4
    c.lt.s f4, f3
    bc1f fits1
    nop
    lui  t0, 0x3f00
    mtc1 t0, f0
    add.s f1, f3, f4
    mul.s f17, f1, f0
fits1:
    lwc1 f0, 0x220(s0)
    mul.s f0, f0, f16
    lwc1 f1, 0x210(s0)
    mul.s f1, f1, f17
    add.s f0, f0, f1
    lwc1 f1, 0x40(s0)
    mul.s f1, f1, f5
    add.s f6, f0, f1
    lwc1 f0, 0x224(s0)
    mul.s f0, f0, f16
    lwc1 f1, 0x214(s0)
    mul.s f1, f1, f17
    add.s f0, f0, f1
    lwc1 f1, 0x44(s0)
    mul.s f1, f1, f5
    add.s f7, f0, f1
    lwc1 f0, 0x228(s0)
    mul.s f0, f0, f16
    lwc1 f1, 0x218(s0)
    mul.s f1, f1, f17
    add.s f0, f0, f1
    lwc1 f1, 0x48(s0)
    mul.s f1, f1, f5
    add.s f8, f0, f1
ease:
    lui  t0, 0x3d80         # 1/16 of the difference each frame
    mtc1 t0, f9
    lwcv f3, CAMX, t0
    lwcv f4, CAMY, t0
    lwcv f5, CAMZ, t0
    sub.s f0, f6, f3
    mul.s f0, f0, f9
    add.s f3, f3, f0
    sub.s f0, f7, f4
    mul.s f0, f0, f9
    add.s f4, f4, f0
    sub.s f0, f8, f5
    mul.s f0, f0, f9
    add.s f5, f5, f0
    swcv f3, CAMX, t0
    swcv f4, CAMY, t0
    swcv f5, CAMZ, t0
    lwc1 f0, 0x10(s0)
    add.s f0, f0, f3
    swc1 f0, 0x10(s0)
    lwc1 f0, 0x20(s0)
    add.s f0, f0, f3
    swc1 f0, 0x20(s0)
    lwc1 f0, 0x14(s0)
    add.s f0, f0, f4
    swc1 f0, 0x14(s0)
    lwc1 f0, 0x24(s0)
    add.s f0, f0, f4
    swc1 f0, 0x24(s0)
    lwc1 f0, 0x18(s0)
    add.s f0, f0, f5
    swc1 f0, 0x18(s0)
    lwc1 f0, 0x28(s0)
    add.s f0, f0, f5
    swc1 f0, 0x28(s0)
    ld   ra, 0(sp)
    jr   ra
    addiu sp, sp, 0x20
@at 0x16D96C
    jal  CAMERA

# Going to the next area, FUN_00248730 throws away every ride armor the lead is not in.
# Keep the one the partner is in. a0 = manager, a1 = slot.
@code KEEPRIDE
    ifoff t7, coop, drop
    sll  t0, a1, 2
    addu t0, t0, a0
    lw   t0, 0x524(t0)
    beq  t0, zero, drop
    li   t2, -1
    lb   t1, 0x492(t0)
    beq  t1, t2, drop
    nop
    jr   ra
    nop
drop:
    j    0x232470
    nop
@at 0x248C3C
    jal  KEEPRIDE
@at 0x248C7C
    jal  KEEPRIDE
@at 0x248E60
    jal  KEEPRIDE
@at 0x248E74
    jal  KEEPRIDE

# Dr. Light's capsule waiting for X, FUN_002c7f80 (from a table). Only the lead counts, so when
# the partner is the one playing X, X is the lead while it looks, and stays so if it opens.
@code CAPSULE
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    ifoff t7, coop, plain
    lwv  t0, FIELD
    beq  t0, zero, plain
    lui  t0, 0x008c
    lw   t1, -0x52fc(t0)
    beq  t1, zero, plain
    lw   t2, -0x52f8(t0)
    beq  t2, zero, plain
    lbu  t3, 0x48e(t1)      # 0 = X
    beq  t3, zero, plain
    lbu  t3, 0x48e(t2)
    bne  t3, zero, plain
    li   t3, 1
    sb   t3, 0x490(t1)
    sb   zero, 0x490(t2)
    sw   t2, -0x52fc(t0)
    sw   t1, -0x52f8(t0)
    sd   a0, 8(sp)
    lh   t3, 0x234(a0)
    jal  0x2c7f80
    sd   t3, 0x10(sp)
    ld   a0, 8(sp)
    ld   t3, 0x10(sp)
    lh   t4, 0x234(a0)
    bne  t3, t4, done
    lui  t0, 0x008c
    lw   t1, -0x52f8(t0)
    lw   t2, -0x52fc(t0)
    li   t3, 1
    sb   zero, 0x490(t1)
    sb   t3, 0x490(t2)
    sw   t1, -0x52fc(t0)
    sw   t2, -0x52f8(t0)
    b    done
    nop
plain:
    jal  0x2c7f80
    nop
done:
    ld   ra, 0(sp)
    li   v0, 0
    jr   ra
    addiu sp, sp, 0x20
@at 0x5AD480
    word CAPSULE

# Leaving the capsule X is made again with the new armor (FUN_002c73c0): keep the player's pad.
@code NEWX
    addiu sp, sp, -0x20
    sd   ra, 0(sp)
    jal  0x2325b0
    nop
    ld   ra, 0(sp)
    ifoff t7, coop, done
    lwv  t0, FIELD
    beq  t0, zero, done
    lui  t0, 0x008c
    lw   t1, -0x52fc(t0)
    beq  t1, zero, done
    lw   t2, -0x52f8(t0)
    beq  t2, zero, done
    nop
    lbu  t2, 0x6d4(t2)
    xori t2, t2, 1
    sb   t2, 0x6d4(t1)
done:
    jr   ra
    addiu sp, sp, 0x20
@at 0x2C767C
    jal  NEWX

# The power Axl copies from an enemy (item functions 0x1b1080...0x1b12a0 -> FUN_001b10c0) goes to
# the lead, whoever took it. Give it to Axl (type 2 or 5) when he is the other player.
# a0 = character about to get it, a1 = copy.
@code DNA
    ifoff t7, coop, done
    lwv  t0, FIELD
    beq  t0, zero, done
    lui  t0, 0x008c
    lbu  t1, 0x48e(a0)
    li   t3, 2
    beq  t1, t3, done
    li   t4, 5
    beq  t1, t4, done
    lw   t2, -0x52f8(t0)
    beq  t2, zero, done
    nop
    lbu  t1, 0x48d(t2)
    bne  t1, zero, done
    lbu  t1, 0x48e(t2)
    beq  t1, t3, axl
    nop
    bne  t1, t4, done
    nop
axl:
    lbu  t1, 0x499(t2)
    li   t3, 0xff
    bne  t1, t3, done
    nop
    move a0, t2
done:
    j    0x1b1170
    nop
@at 0x1B1144
    jal  DNA

# Virtual trials of Troia Base (stage 1), FUN_002dbc80 steps 2 and 3. The game holds only the lead
# in the air (trial 1) and inside the room, and fails the trial if the lead is below -2. Somebody
# coming in with L2 is the lead for a moment, so the other one fell and both failed.
# Hold every player on the field. t9 = the step, a0 = stage.
@at 0x000FDF00
    word 0xc3f20000
    word 0xc3ea0000
    word 0xc3c88000
    word 0xc3c38000
    word 0xc3b68000
    word 0xc3b18000
    word 0xc3950000
    word 0xc38f0000
    word 0xc61c3c00
    word 0x461c3c00
    word 0xc61c3c00
    word 0xc3200000
    word 0xc61c3c00
    word 0x461c3c00
    word 0xc27c0000
    word 0xc2140000
@code TRIAL
    addiu sp, sp, -0x30
    sd   ra, 0(sp)
    sd   a0, 8(sp)
    sd   t9, 0x10(sp)
    sd   s0, 0x18(sp)
    sd   s1, 0x20(sp)
    ifoff t7, coop, done
    li   s0, 0
each:
    lui  t0, 0x008c
    sll  t1, s0, 2
    addu t0, t0, t1
    lw   s1, -0x52fc(t0)
    beq  s1, zero, next
    lui  t0, 0x009e
    lbu  t1, 0x48c(s1)
    beq  t1, zero, next
    lbu  t1, 0x1724(s1)     # in reserve
    bne  t1, zero, next
    lw   t2, -0x5410(t0)    # which trial
    slti t1, t2, 8
    beq  t1, zero, next
    li   t1, 1
    bne  t2, t1, sides
    mtc1 zero, f12
    mtc1 zero, f13
    lui  a0, 0x0075
    addiu a0, a0, -0x1330
    jal  0x178060           # no falling speed
    lw   a1, 0x4a0(s1)
sides:
    lui  t0, 0x009e
    lw   t2, -0x5410(t0)
    lw   t3, 0x4a0(s1)
    sll  t4, t3, 8
    sll  t6, t3, 5
    addu t4, t4, t6
    sll  t6, t3, 4
    addu t4, t4, t6
    lui  t5, 0x0084
    addu t4, t4, t5
    li   t1, 1
    bne  t2, t1, across
    lui  t1, 0x4040
    mtc1 t1, f0
    lwc1 f1, -0x5d1c(t4)
    max.s f1, f1, f0
    swc1 f1, -0x5d1c(t4)
across:
    lui  t5, 0x0010
    sll  t6, t2, 3
    addu t5, t5, t6
    lwc1 f0, -0x2100(t5)
    lwc1 f1, -0x20fc(t5)
    lwc1 f2, -0x5d20(t4)
    max.s f3, f2, f0
    min.s f3, f3, f1
    sub.s f4, f3, f2        # far away: not here yet
    sub.s f5, f2, f3
    max.s f4, f4, f5
    lui  t1, 0x41f0
    mtc1 t1, f5
    c.lt.s f4, f5
    bc1f next
    nop
    swc1 f3, -0x5d20(t4)
next:
    addiu s0, s0, 1
    slti t1, s0, 2
    bne  t1, zero, each
    nop
done:
    ld   ra, 0(sp)
    ld   a0, 8(sp)
    ld   t9, 0x10(sp)
    ld   s0, 0x18(sp)
    ld   s1, 0x20(sp)
    jr   t9
    addiu sp, sp, 0x30
@code TRIAL2
    lui  t9, 0x002e
    j    TRIAL
    addiu t9, t9, -0x4980
@code TRIAL3
    lui  t9, 0x002e
    j    TRIAL
    addiu t9, t9, -0x4bf0
@at 0x2DBCD8
    jal  TRIAL2
@at 0x2DBCE8
    jal  TRIAL3

# Intro stage (0): X, Zero and Axl come and go in scenes (stage +0x7618 = step), and the next area
# only loads whoever should be there. Two players could go through the door before the scene, and
# the game crashed. Going to the next area (FUN_00248730) without the scene, do what it would do.
@code STORY
    addiu sp, sp, -0xa0
    sd   ra, 0(sp)
    sd   s0, 8(sp)
    sd   s1, 0x10(sp)
    sd   s2, 0x18(sp)
    ifoff t7, coop, done
    lui  t0, 0x009e
    lb   t1, -0x5370(t0)    # stage
    bne  t1, zero, done
    lbu  t1, -0x536d(t0)    # 3 = starting again from the checkpoint
    li   t2, 3
    beq  t1, t2, done
    lui  t1, 0x0065
    lb   t1, 0x6cd8(t1)     # area it is going to
    slti t2, t1, 1
    bne  t2, zero, done
    slti t2, t1, 9
    beq  t2, zero, done
    li   s0, 2              # areas 1 and 2: Axl stays, X has left
    li   s1, 0
    slti t2, t1, 3
    bne  t2, zero, whose
    li   s2, 0x13
    li   s0, 1              # from area 3 on: Zero stays, Axl has left
    li   s1, 2
    li   s2, 0x2e
whose:
    lw   t1, 0x2308(t0)
    slt  t2, t1, s2
    beq  t2, zero, done
    addiu t1, t1, -1
round:                      # each scene has 9 steps, 1 to 6 with the game held
    slti t2, t1, 9
    bne  t2, zero, step
    nop
    b    round
    addiu t1, t1, -9
step:
    blez t1, quiet
    slti t2, t1, 7
    beq  t2, zero, quiet
    lui  a0, 0x00bf
    jal  0x2b0560           # close the talk
    addiu a0, a0, 0x3ba0
    lui  a0, 0x0065
    addiu a0, a0, 0x6790
    jal  0x165de0
    li   a1, 3
    lui  a0, 0x0065
    addiu a0, a0, 0x6790
    jal  0x165de0
    li   a1, 4
    lui  a0, 0x0065
    addiu a0, a0, 0x6790
    jal  0x165de0
    li   a1, 5
    lui  a0, 0x009e
    addiu a0, a0, -0x54c0
    jal  0x2a9bd0
    li   a1, 1
quiet:
    lui  a0, 0x008c
    addiu a0, a0, -0x5820
    jal  0x1f3970           # role of the one who stays
    move a1, s0
    andi v0, v0, 0xff
    beq  v0, zero, leaves
    lui  a0, 0x008c
    addiu a0, a0, -0x5820
    jal  0x1b0210           # not the lead: made again in the lead's place
    li   a1, 0
    sll  t1, v0, 8
    sll  t2, v0, 5
    addu t1, t1, t2
    sll  t2, v0, 4
    addu t1, t1, t2
    lui  t2, 0x0084
    addu t1, t1, t2
    sd   t1, 0x20(sp)
    addiu a1, t1, -0x5d20
    jal  0x10eb48
    addiu a0, sp, 0x30
    ld   t1, 0x20(sp)
    addiu a1, t1, -0x5d00
    jal  0x10eb58
    addiu a0, sp, 0x40
    lui  a0, 0x008c
    addiu a0, a0, -0x5820
    jal  0x2324e0
    move a1, s0
    lui  a0, 0x008c
    addiu a0, a0, -0x5820
    jal  0x232470
    li   a1, 0
    lui  a0, 0x008c
    addiu a0, a0, -0x5820
    jal  0x232470
    li   a1, 1
    lui  a0, 0x008c
    addiu a0, a0, -0x5820
    li   a1, 0
    move a2, s0
    addiu a3, sp, 0x30
    addiu t0, sp, 0x40
    li   t1, -1
    jal  0x2325b0
    li   t2, -1
    b    written
    nop
leaves:
    lui  a0, 0x008c
    addiu a0, a0, -0x5820
    jal  0x232470
    li   a1, 1
written:
    lui  t0, 0x009e
    sw   s2, 0x2308(t0)
done:
    lui  a0, 0x008c
    jal  0x249070
    addiu a0, a0, -0x5820
    ld   ra, 0(sp)
    ld   s0, 8(sp)
    ld   s1, 0x10(sp)
    ld   s2, 0x18(sp)
    jr   ra
    addiu sp, sp, 0xa0
@at 0x2489D8
    jal  STORY
