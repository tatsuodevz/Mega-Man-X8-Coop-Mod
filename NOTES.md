# Mega Man X8 (PS2) co-op: working notes

`local/` is a private test folder and is not in this repository.

Playbook: cranebeaker/coop-anything (AGENTS.md, playbook/console-emulators.md, Route B:
memory-sync co-op with two emulators and a RAM bridge).

## Game identity (verified 2026-11-22)

| Field | Value |
|---|---|
| Release | Mega Man X8, Europe, PAL-M5 (En/Fr/De/Es/It) |
| Serial | SLES-52988 (from SYSTEM.CNF `BOOT2 = cdrom0:\SLES_529.88;1`) |
| Disc version | 1.00 (SYSTEM.CNF `VER`) |
| Video | PAL (SYSTEM.CNF `VMODE`) |
| PCSX2 CRC | AA3F4F82 (XOR of ELF words; matches PCSX2 log "CRC: AA3F4F82") |
| SHA-256 ISO | cc6d0da3109b9eaa14d0dafe9c3a9e501555c1700224c65350714a8d66e91021 |
| SHA-256 SLES_529.88 | 6ea782a7d0563b53676d071ce80b6451b13c5e67e50aaaf8927a770c365c6bf2 |
| ELF | entry 0x00100008; PT_LOAD va 0x100000 filesz 0x51a500 memsz 0xc93680 |
| Emulator | PCSX2 v1.7.5416 (Qt), Windows 10 |
| GameIndex | SLES-52988 present; gsHWFixes autoFlush 2, roundSprite 1 |

Other regions not checked: NTSC-U, NTSC-J (Rockman X8). Addresses below are for SLES-52988 only.

## Observations (things that actually ran)

1. PINE does not work on this PCSX2 build here. `logs/emulog.txt` shows
   `PINE: Error while binding to socket! Shutting down...` at startup and at VM start.
   The port was free: Python bound 127.0.0.1:28011 fine, also from an exe inside the
   workspace and from an exe named pcsx2-qt.exe; 28011 is not in Windows'
   excluded port ranges. Cause unknown.
2. Workaround that works: pcsx2-qt.exe exports `EEmem` (RVA 0x1685520), `IOPmem`,
   `VUmem`. Reading the pointer gives the host address of the 32 MB EE RAM.
   `bridge/procmem.py` uses ReadProcessMemory/WriteProcessMemory there.
   Check: first 0x1000 bytes at EE 0x100000 equal the ELF's first PT_LOAD bytes.
3. Snapshot scans (tools/ramscan.py) while walking X right 1 s, idle, left 0.5 s,
   right 0.2 s:
   - 0x6dc310..0x6dc3ff: camera-like block (two vec4 points, a direction vector,
     values 600 / 2048 like FOV and screen constants). Tracks X with lag.
   - 0x633f60 and 0x83bbd0/0x83bbe0: vec4 (4.426, 1.241, 0.114, 1) followed by a 3x3
     rotation and a (1,1,1,1) scale. Writing +4 to x at either address changed RAM but
     **did not move X on screen**, and after X stepped right all three read 2.878
     (lower, while walking right). So these are a render/transform copy, maybe in a
     local or camera-relative space, not the gameplay position.
   - Many 0x7a9xxx / 0x7cexxx / 0x7d0xxx floats follow the camera (depth / sort keys).

4. Ghidra 12.2 + EE extension, headless auto-analysis of SLES_529.88: succeeded in
   162 s (decompiler-based analyzers skipped, see the path problem above).
   `tools/ghidra/FindRefs.java` found **no direct code references** into
   0x633e00-0x634100, 0x83bb40-0x83bd00 or 0x6dc300-0x6dc400. So the game reaches these
   objects through pointers (object pools, `$gp`-relative bases), not fixed addresses.

5. **Player position found and verified (2026-11-22, SLES-52988, Noah's Park).**
   PCSX2 debugger write breakpoint on 0x633f60 (Debug > Abrir Debugger > Pontos de
   Interrupcao > Novo, Memoria, Gravacao only, size 4) hit at PC 0x10EB4C while X walked.
   Call chain (Ghidra names): FUN_0010eb48 (vec4 copy) <- FUN_0015bbd0 <- FUN_0015c580
   <- FUN_001aa4e0 <- FUN_004c1f10 <- FUN_004c1550 <- FUN_0020dd10.
   - 0x633f10 is an **effect pool**: 0x68 slots x 0x120 bytes (FUN_0015c580 loops
     `iVar6*0x120 + 0x633f10`, `iVar6 < 0x68`). The "transform" at 0x633f60 was a walking
     dust effect, which is why writing it did nothing.
   - FUN_004c1550(actor, ...) spawns that effect; switch on byte actor+0x570, passes
     `actor[+0x4a0]*0x130 + 0x83a300`.
   - **X actor = 0x8BAD90** (saved s0 in every frame of the chain). actor+0x4a0 = 2.
     Facing fields flip +-1 with direction: +0x508, +0x520, +0x550, +0x560, +0x910,
     +0x920, +0xdb0 (from snapshot scans).
   - **X world position = 0x83A540** (vec4 x, y, z, 1); previous-frame copy 0x83A550.
     Rotation matrix starts 0x83A560 (sign flips with facing). Camera target 0x6DC310
     follows it.
   - Test 1: wrote x += 3 at 0x83A540 -> X moved right on screen, prev copy updated,
     camera x became 3.502.
   - Test 2: wrote y += 3 -> y read 4.01, 3.75, 3.04, 1.88, 0.99, 1.01 at 0.1 s steps
     (gravity, lands back on the ground at 1.01).

6. **Tag partner (Axl) checked (2026-11-22).** Tag switch = **L2** (keyboard D on copy A).
   - Model/position slots: pos(idx) = 0x83A2E0 + idx*0x130 (vec4), prev = +0x10,
     rotation from +0x20. Slot 1 = Axl, slot 2 = X. Slots 3-5 hold screen-space values
     (HUD), slot 0/6/7/8 other objects.
   - After L2, Axl appeared at X's position: slot 1 read (3.502, 1.01, 0), X's old spot.
     Walking Axl right moved slot 1 to 7.866 and the camera (0x6DC310) followed it;
     slot 2 (X) stayed frozen off screen at 3.026. **Both characters' models stay
     loaded at the same time.**
   - **Axl actor = 0x8C1170** (+0x4a0 = 1, type word 0x005FFE30; X's is 0x006000F0).
     Found by layout fingerprint: actor+0x2C == self+0x40 and actor+0x30 == self+0xD4.
     Only two objects in EE RAM match (X and Axl). 0x8C3650 shares X's type word but
     has +0x4a0 = -1 (unknown object, not Axl).
   - Fields that swap between X and Axl when the active character changes
     (value active / inactive): +0x24 0xFFF0/0; +0x488 0x15/0; +0x490 low byte 0/1;
     +0x4E4 1.0f/0.0f; +0x704..+0x718 and +0x730..+0x73C 0/1; +0xC34 low byte 1/0;
     +0x1724 0/1. Slot 1 word +0xC8 went 0x1 -> 0x101 after Axl was first shown.
   - Tests with X active (each followed by a screenshot): writing Axl's position next
     to X was kept by the game but Axl was **not drawn**. Clearing +0x704..+0x73C:
     values stayed, no visible change. Setting +0x24 = 0xFFF0: stayed, no visible
     change. Setting +0x4E4 = 1.0: **reset to 0.0 by the game every frame**.
   - Savestate slot 1 reloaded afterwards to undo the test writes.

7. **Both characters on screen at once (2026-11-22).**
   - Write breakpoint on Axl+0x4E4 (0x8C1654) hits every frame at PC 0x17A238 in
     FUN_0017a230 (sets a vec4 to (0,0,0,1)). Chain: FUN_0023b1c0 (per-actor update,
     resets actor+0x4E0, then FUN_0018c0d0(0x74ECD0, modelIdx, actor+0x4E0) refills it
     from the model manager) <- FUN_002328f0 (player manager update) <- FUN_0018f3a0 <-
     FUN_00165e20 <- FUN_00167250 (main loop).
   - **Player manager = 0x8BA7E0** (X actor = mgr+0x5B0). mgr+0x524 = active character,
     mgr+0x528 = partner, rewritten every frame from FUN_001fea30(mgr, 0..7). Per-actor
     update FUN_0023b1c0 runs for the 0x1A actors in mgr+0x544[] whose +0x48C == 1.
   - **Tag switch** (in FUN_002328f0): when `*(0xA1C9B4) & *(0xA1CAF8)` (pad 1 new
     presses & tag-button mask) and checks pass, calls FUN_00231a80(mgr, partner,
     active), then active->vtable[+0x134] (exit) and partner->vtable[+0x130] (enter).
     The exit calls are the `jalr t9` at 0x232B70 and 0x233020 (word 0x0320F809).
   - **Pad structs**: FUN_00167250 loops over 2 structs of 0xA0 bytes at 0xA1C9A0 (pad 1)
     and 0xA1CA40 (pad 2). 0xA1C9B4 = pad 1 "pressed this frame" (used by the switch).
     Layout: see observation 8.
   - **Patch test** (`tools/coop-test-keep-active.pnach`, installed only in
     local/pcsx2-a/cheats as SLES-52988_AA3F4F82.pnach, EnableCheats=true on copy A):
     `patch=1,EE,00232b70,word,00000000` and `patch=1,EE,00233020,word,00000000`.
     RAM showed 0x0 at both addresses after boot. Loaded savestate, pressed L2:
     **Axl entered and X stayed on screen**; after walking right both were drawn side by
     side (X 4.522, Axl 4.888). mgr+0x524 = Axl, mgr+0x528 = X. Both actors then had the
     "active" values (+0x24 0xFFF0, +0x488 0x15, +0x4E4 1.0, +0x704 0); only +0x490 low
     byte differs (Axl 0, X 1). **Both walked with pad 1**, so both read the same input.

8. **Pads (2026-12-26).** Struct +0x10 u16 held (Right 0x0020, Left 0x0080, Cross 0x4000,
   Square 0x8000, L2 0x0100), +0x12 lagging copy, +0x14 pressed this frame, +0x1A
   press/repeat pulse. Driver FUN_00255600 <- FUN_002555b0. Tag button mask: 0xA1CAF8.
   - A PCSX2 read breakpoint only showed the driver, and Ghidra has no references into the
     structs, because the game indexes them (`index * 0xA0 + 0xA1C9B0`). Searching the
     decompiled text found 182 functions (`tools/ghidra/DecompileAll.java`, then grep).
   - **actor+0x6D4 (byte) = pad index.** FUN_0023b1c0 passes it to FUN_0023d550, which
     copies that pad into actor+4. Setting Axl's to 1: pad 2 moved only Axl, pad 1 only X.
   - actor+0x1E = 1 makes the actor use the buttons at actor+0x20 instead of a pad (seen
     in code only, not tested). Candidate for network input.
   - Corrected: an object in FUN_002991c0 also writes 1 at +0x6D4, but it is another class.

9. **Local 2-player patch (2026-12-26)**: now `mods/*.mod` + `launcher/modkit.py` -> `mod/*.pnach`.
   Code caves from 0xF0000 (0x950F0-0x100000 was all zero in gameplay).
   - Enter state FUN_00209e60, type 2 (tag) and 3 (lead lost), swaps roles (+0x490).
     Type 2 now keeps roles and sets the pad indexes.
   - Death: FUN_002182b0 picks +0x1DC0 (0 other takes over, 1 mission failed, 2 revive) by
     asking whether role 1 is alive, so a dying partner always failed the mission. Fixed.
   - Reserve healing: HUD gauge 0xC5FB40, FUN_002df6a0, 180-frame countdown at +0x40.
     Held while the partner is on the field.
   - actor+0x1724 = 1 in reserve, 0 on the field (also 0 while hurt; +0x24 is not usable
     for this, it drops to 0 during damage).
   - Status object *(actor+0x4A8): +0x2C HP, +0x30 max HP (18 here).

   Tests, Noah's Park, copy A. Bot input written to the pad structs unless noted:

   | Test | Result |
   |---|---|
   | Partner joins from pad 1 or pad 2, lead keeps role | pass |
   | Each pad moves only its own character; both jump | pass |
   | Pad 2 through PCSX2 (keyboard N, L) | pass |
   | Lead X + partner Axl, and lead Axl + partner X | pass |
   | Both take damage | pass |
   | Partner dies: lead plays on, L2 does not bring the dead one back | pass |
   | Lead dies: partner takes over, still on pad 2 | pass |
   | Both die: retry screen, stage restarts, lead back on pad 1 | pass |
   | Healing: works in reserve, stops on the field | pass |
   | Recall: stays at 7.5 units, returns at 12 (limit 9) | pass |

10. **Mods, switches and launcher (2026-12-26, build a80d9b38).**
   - PCSX2 keeps compiled copies of game code, so changing code in RAM from outside is
     not reliable (not measured; design choice). Each mod reads a switch word instead:
     0xFF010 + 4*n, 0 = on. 0xFF000 magic, 0xFF004 build id.
   - Retry Chips: signed byte 0x656D00. Checked in FUN_00508210 (retry screen opens),
     spent in FUN_00507260.
   - Revive: L2 with a dead partner in reserve writes half the max HP; the normal tag
     check right after lets it in. The one entering gets the pad the lead is not using.

   | Test | Result |
   |---|---|
   | Chips: on 2->2, on 0->1 and usable, off 2->1 | pass |
   | Revive dead partner; revive dead lead, players keep their pads | pass |
   | Co-op off while both are on the field: partner leaves, normal switch works; on again | pass |
   | Launcher: detects game, flips switches live, re-applies them, keeps choices, backs up a foreign file | pass |
   | Launcher window: real clicks | pass |
   | `Abrir Launcher.bat` opens the window | pass |
   | "Escolher PCSX2" dialog | not tested |
   | Cold boot without savestate: patch and default switches present | pass |
   | Partner below the floor: auto recall returns it; with recall off, L2 does | pass |

11. **Boss and stage end (2026-12-26), Troia Base / Optic Sunflower, X + Zero.**
   - Stage manager 0x9DAB40: stage 0x9DAC90, area 0x9DAC91, retry area 0x9DAC98, retry
     position 0x9DACA0, retry index 0x9DACC0, Troia room 0x9DABF0. Retry positions per
     stage: table 0x5ABF40, counts 0x5ABF70. Boss status 0x658BA0 (+0x2C HP, 64).
   - Area change: FUN_00248490(manager, area, kind). Kind 3 + area 11 = stage end.
   - Test shortcut: visit areas 1-4 (each loads the next one's scenery), then retry with
     room 9, area 4, position 9. The stage itself was not played through.

   | Test | Result |
   |---|---|
   | Zero as partner, own pad | pass |
   | Partner on the field while the lead opens the boss door; fight starts | pass |
   | Partner left outside the closed door: L2 brings it in | pass |
   | L2 during the boss dialogue is refused, nothing breaks | pass |
   | Partner alone damages the boss (64 -> 56) | pass |
   | Partner dies in the fight, also during the boss's freeze move: fight goes on | pass |
   | Both alive, boss dies: MISSION COMPLETE, results CLEAR, lab, stage select | pass |
   | Noah's Park ended by calling the stage end with both on the field | pass |

   - Boss HP was lowered to 2 by the test and player HP was refilled; the last hit was real.
   - Seen and explained: controls staying locked after the dialogue. It happens the same
     with co-op off when the test lowers the boss HP during the dialogue. Not a mod bug.
   - Jumping straight into a stage scene hangs, with and without the mod. One invalid
     jump to an area that was not loaded closed the emulator.

12. **One controller moving both characters (reported by a player, 2026-12-26).**
   - Their Pad2 had every button bound as `SDL-1/x & SDL-0/x`. SDL lists two separate
     controllers, SDL-0 and SDL-1, so it is not one controller seen twice.
   - Reproduced on a test copy with keys: Pad2 Right = `8 & 7`, Pad1 Right = `7`. Key 7
     alone reaches both pads (0x20, 0x20) and moves X and Axl. With Pad2 Right = `8`,
     key 7 reaches pad 1 only. On this build either half of an `&` binding is enough.
   - Fix: Pad2 must use only the second controller. Not yet confirmed with physical controllers.
13. **Free camera (2026-12-26, `mods/voo.mod`, build 602bb407).**
   - Camera object 0x6DC300 (index * 0x290): +0x10 target, +0x20 eye, +0x40 unit direction,
     +0x60 field of view, +0xC0 view * projection, +0x100 view matrix.
   - FUN_0016e080 updates it each frame: FUN_0016d910 runs the game's camera logic (it
     rewrites the direction), then FUN_0016d880 builds the matrices from eye and direction.
     The mod wraps the second call (0x16E0FC) and puts the game's values back afterwards.
   - Pads: FUN_002555b0 reads both (called at 0x257E28 and 0x257E50). +0x1C..0x1F = sticks
     LX LY RX RY, signed, right/down positive, idle -1. L3 2, R3 4, L1 0x400, R1 0x800.
   - Freeze: 17 categories at 0x6570E4 + 8 * i = {bit mask, count}; FUN_0018ef50 applies them
     each frame. A second set at 0x657324 also stops drawing (from the code, not tried).
   - sinf 0x4FC150, cosf 0x4FC3F0 (from the code, not called by the mod).
   - Position record 0x83A2E0 + index * 0x130: +0x40 = facing, 1 right, -1 left.

   | Test | Result |
   |---|---|
   | R3 in and out; move, look, up/down, fast (R2), slow (L2), d-pad, stick drift ignored | pass |
   | Freeze: 0 objects move, no HP lost; X stays in mid-air and lands after leaving | pass |
   | Boss fight, also inside the boss's special: frozen, fight continues afterwards | pass |
   | Both players on the field: both stay still, both move again afterwards | pass |
   | Switched off in the launcher's switch while flying: game is released | pass |
   | Both characters dead while flying (before the freeze existed): flight ends, retry works | pass |
   | R3, left stick, look left and R1 through the emulator's own bindings (keys) | pass |
   | Words of the older mods unchanged by this build | pass |

   - Scenery exists only where the normal camera looks; outside there is sky or black. Some
     ground pieces also vanish when the camera is very close to them.
   - Test trap: posting S or A to every PCSX2 window opens its menus and swallows later keys.
   - Not tested: a physical controller, other stages, ride stages, cutscenes, mission clock.

14. **Launcher as one .exe (2026-12-29).** `tools/build_exe.ps1` packs `launcher/launcher.pyw`
   with PyInstaller 6.22.3 (kept in `local/venv`). `tools/make_art.ps1 <image>` draws the
   background, cards, buttons and icon. The .exe reads `mods` beside it and unpacks its own copy
   when that folder is missing; settings go to `launcher/config.json` here, or beside the .exe.
   It replaces `Abrir Launcher.bat`. It speaks Portuguese when Windows does and English
   otherwise; the PT | EN button changes it and saves the choice (`--pt` / `--en` force one). `@toggle` takes optional English name and description.

   | Test | Result |
   |---|---|
   | Opens with no Python on PATH, alone in an empty folder | pass, 1 to 2 s |
   | Each of the 6 switches, real mouse clicks: game, settings and cheat file all change | pass |
   | Install writes the cheat file; Reload keeps the switches; keyboard (Tab, Space) | pass |
   | Portuguese by default on this PC, English with `--en`: window and install message | pass |
   | PT / EN button: 200 clicks inside the program, keyboard, reopening; mods stay as they were | pass |
   | Same button in the .exe with the game running | pass; 2 of 21 missed while someone moved the mouse |

   - Not tested: a Windows set to another language, another PC, other Windows versions, display scaling above 100%, antivirus.

15. **Update notice (2026-12-29, launcher 1.1).** `launcher/update.py` reads the address GitHub gives for
   the latest release; its tag must be the new `VERSION`, or nobody is told. The packed .exe also puts
   its own mods in `mods` once per version (`mods/version.txt`); a file that was different is kept as .bak.
   To release: change `VERSION`, build, publish a GitHub release whose tag is the same number.

16. **Grabs, trading, two vehicles (2026-12-30, launcher 1.2).** From players' reports.
   - Cause of the swap after a grab: the rescuer becomes the lead and the freed character goes to
     reserve; the mod then gave the lead pad 1. Now the rescuer gets the other pad and the freed one
     is called back by itself (RESCUE at 0x207D5C, `RESCUED`).
   - Holding the tag button 50 frames with both on the field swaps `+0x6D4` (`HOLD`, `FIELD`).
   - Vehicles are actors too. Rider `+0x491` = index in the manager table 0x8BA7E0+0x524 (-1 on foot).
     State id = byte at `*(actor+0x7CC)+0xC`: bike 0x34 enter, 0x35 leave, 0x36 reserve, 0x3C dead;
     flying ride 0x3E, 0x3F, 0x40, 0x41; on foot 0x13 enter, 0x14 leave, 0x15 reserve, 0x18 grabbed.
     Bike = stage 6 (vtable 0x603730), flying ride = stage 4 (vtable 0x608810).
   - Patches: join 0x1F1B88 and 0x343E58; vehicle death through table words 0x603948 and 0x608A28;
     falls through 0x5FDEDC and 0x60837C. In 1.1 the recall mod could lose the partner in these stages.

   | Test (simulated pads, two emulator copies) | Result |
   |---|---|
   | Lead grabbed, partner grabbed: both back on the field, same pads, each pad moves its own | pass (grab forced on a normal hit) |
   | Old 1.1 in the same test | shows the reported bug |
   | Both stages: L2 brings the second vehicle, each pad moves its own | pass |
   | Partner dies: mission goes on, L2 revives; lead dies: partner takes over; both dead: Retry screen | pass |
   | Trade and trade back; co-op off, original tag, co-op on again; vehicles and on foot | pass |
   | Snow stage: Retry, then L2 brings the second bike | pass |
   | On foot: call, revive both ways, far partner returns | pass |

   - Not tested: getting off the vehicles by playing (the test jumps do not load the scenery), a vehicle
     falling in a real pit, a real enemy's grab, either stage from start to end.
   - PCSX2 closed by itself once (APPCRASH, in recompiled code) when a test forced a jump to area 4 with
     two bikes; the same sequence did not repeat it in 3 more tries. Cause unknown.
   - Camera: objects at 0x6DC300 + 0x290*i, active index at 0x61A594. FUN_0017b0a0 draws the frame once,
     with the active camera, and over 200 functions read that camera. Split screen would need that whole
     draw twice in half-screen areas, and scenery for a partner who is far from the lead. Not attempted.
   The first time a new version opens, the launcher shows `launcher/news.py` over the cards (`seen` in
   `config.json`); clicking the version number brings it back. Add an entry there with each release.

17. **Self-update (2026-12-30, launcher 1.2).** Clicking the notice makes `launcher/update.py` read the
   latest release from GitHub's API, download its .zip, compare the SHA-256 GitHub gives, rename the
   running .exe to `.old`, put the new one in its place, open it and close. The new one deletes `.old`.
   Each release must have exactly one .zip with exactly one .exe inside.

   | Test | Result |
   |---|---|
   | Real packed 1.2 replaced itself with a fake 1.3 from a local server; folder with accent and `&`; choices kept | pass, 4 s |
   | Damaged file, no SHA-256, other address, two zips, no .exe, server error, no internet, locked file, Windows refusing the new .exe | pass, old .exe intact |
   | Download of the published release from GitHub | pass |

   - Not tested: antivirus, another PC, a folder that needs administrator rights.

18. **Second round of player reports (2026-12-31, launcher 1.3).** A player finished the game on 1.2 and
   listed what broke. Actor ids in the manager table +0x544: 0 X, 1 Zero, 2 Axl, 6-11 bikes, 12-13 ride
   armors, 14-19 flying rides, 20-24 the forms Axl copies.
   - Camera (stages 4, 6 and ride armors) followed the lead only: CAMERA at 0x16D96C moves it as far as
     needed to show both. Ramps looked at the lead only: RAMP at 0x2C29A4.
   - Ride Armor: "can I board?" and the area change only knew the lead: BOARD, KEEPRIDE.
   - Axl's copy went to the lead, the light capsule only saw the lead: DNA, CAPSULE, NEWX.
   - Trials of stage 1 hold only the lead in the air: TRIAL at 0x2DBCD8 and 0x2DBCE8 hold every player.
   - Intro: leaving an area before the story scene left the wrong team, and the next room crashed the
     emulator. STORY at 0x2489D8 does what the scene would have done. When one character is alone, either
     controller moves them (label `alone` in PADS).
   - Pause menu: it opens only when the lock counter at 0x851504 is 0. When both players fell in the same
     frame both failed the mission, which locked it twice, and Retry unlocks it once. Now only the lead
     fails (DECIDE, DECIDEV). The report was about Lumine's second form; it was reproduced in stage 8, and
     that boss was not played, so the link to that fight is a guess.
   - New assembler instructions: `max.s`, `min.s`.

   | Test (simulated pads, two emulator copies on a hidden desktop) | Result |
   |---|---|
   | Old build: both fall together, Retry, Start | pause does not open (the reported bug) |
   | New build: same frame three times, 17, 34 and 500 ms apart, both orders; bikes; flying rides | pause opens |
   | Partner and lead die and are revived in turns; the lead dies while the partner returns | pause opens |
   | Double Attack with the partner in reserve and on the field (hit forced) | pass; the partner goes to reserve, L2 calls them |
   | Intro, four ways through the doors (no scene, middle of it, traded characters, first area) | right team, no crash |
   | Trial with floating (second one), L2 in the middle | both float, each pad moves its own |
   | Ride Armor: both board, move, get out (up + jump), swap, one destroyed, next area, both die, Retry | pass |
   | Copy power with player 2 | pass |
   | Light capsule with player 2 | only the talk was tested; putting the armor on froze, see 19 |
   | Camera on flying rides, photos in 4 directions; bikes; ramps with either or both players | pass |
   | Earlier tests: call, revive, trade, co-op off and on, grab of the lead (forced) | pass |

   - Not tested this round: grab of the partner (the test could not get an enemy to do it; it passed in 1.2),
     finishing a trial with two players, the other trials with two players, Lumine, any stage from start to end.

19. **Armor freeze and Axl's camera (2026-12-31, launcher 1.3.1).** Reported by the same player.
   - 1.3 froze when X put on any armor, with co-op on or off. Cause: NEWX saved `ra` in the delay slot of
     its own call, so it returned to itself forever. The 1.3 test had stopped when Dr. Light's talk ended
     (capsule state 7) and never walked X in (states 8 to 15): the "pass" in 18 was wrong.
     `modkit.py` now refuses a call whose next instruction uses `ra`.
   - While Axl is in a copied body (`+0x499` is not -1) he is the lead, so the camera goes with him, and
     nobody is brought back for being far (`COPY`). The pads do not change. The roles go back at the end.

   | Test (simulated pads, two emulator copies on a hidden desktop) | Result |
   |---|---|
   | 1.3 in the full capsule scene | freezes at state 9 (the reported bug); 1.2 does not |
   | Full scene: X on pad 1 and on pad 2, partner idle and partner moving, jumping, pressing L2 | pass, X armored, each pad moves its own |
   | Capsule kinds 0, 1, 3, 6, 7 forced in stage 3 | no freeze; with 6 both landed on the wrong floor, a kind that belongs to another stage |
   | X with Axl: only the moment that froze, forced in the intro stage | pass; X is not drawn there, the same with co-op off |
   | X armored dies, L2 revives him; X alone in the capsule, then L2; pause menu | pass |
   | Copy walks 10 units away: camera follows; ends by L2 and by time; copy dies; X dies meanwhile | roles, pads and pause menu right |

   - Checked again with this version, all pass: trade on bikes and flying rides, Ride Armor, both dying,
     intro, Sunflower trial 1, ramps, copy power, grabbed lead, grabbed partner (roles swapped by the test).
   - Not tested: a capsule in its own room, kinds 2, 4, 5 and 8, the complete armor sets, the places only a copy fits in.

## Derived (reasoning, not tested)

- Overlapping characters are pushed apart to 0.989 units (seen once): probably body collision.
- The screen shows about 6 units to each side of the lead (measured on one screenshot).
- A partner falling in a pit should leave the field instead of failing the mission (same
  code path as death). Not tested. The lead in a pit still fails it, as in the original.

## Unknowns

- Only one boss tested. Other bosses, mid-bosses, real bottomless pits, other armors: none tested.
- No stage was played from start to end with the mod.
- Two physical controllers, and any remote-play program: not tested.
- Why PINE fails to bind on v1.7.5416.
