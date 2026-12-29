# Unlimited Retry Chips. Counter: signed byte at 0x656D00.

@toggle retry | Retry Chips infinitos | Tentar de novo não gasta Retry Chip, e nunca falta um. | Infinite Retry Chips | Retrying never uses up a Retry Chip, and you never run out.

# FUN_00508210, retry screen opening: v0 = chips left. With none, give one.
@code CHIPOPEN
    lui  t0, 0x0065
    ifoff t7, retry, count
    lb   v0, 0x6d00(t0)
    bne  v0, zero, count
    li   v0, 1
    sb   v0, 0x6d00(t0)
count:
    jr   ra
    lb   v0, 0x6d00(t0)
@at 0x508280
    jal  CHIPOPEN
    nop

# FUN_00507260, "Retry" confirmed. First: is this a chip bought from the lab (which is
# removed from the inventory)? v1 = lab chip index, v0 = chips left. 0x7F = no match.
@code CHIPITEM
    lui  t0, 0x0065
    ifoff t7, retry, count
    jr   ra
    li   v0, 0x7f
count:
    jr   ra
    lb   v0, 0x6d00(t0)
@at 0x507418
    jal  CHIPITEM
    lw   v1, -0x6730(gp)
    nop

# Then the count itself. Must keep v0. Returns v1 = the new count.
@code CHIPCOUNT
    lui  t0, 0x0065
    lb   v1, 0x6d00(t0)
    ifoff t7, retry, spend
    jr   ra
    nop
spend:
    jr   ra
    addiu v1, v1, -1
@at 0x507540
    jal  CHIPCOUNT
    nop
