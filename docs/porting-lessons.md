# Porting lessons from Stardot (December 2026)

Notes from three Stardot threads about AI-assisted BBC Micro ports, checked against what this
port already does. Each section says where the idea came from, whether Iridis already does it,
and which part of Iridis it could help.

Sources (read in full on 4 December 2026):

- [T1] "[AI] Starting a Paradroid port", kieranhj, Aug to Sep 2026, 93 posts:
  https://stardot.org.uk/forums/viewtopic.php?t=33437
- [T2] "[AI] Stryker's Run: Master Enhanced Redux", kieranhj, Oct 2026, 36 posts:
  https://stardot.org.uk/forums/viewtopic.php?t=33735
- [T3] "[AI] BBC Micro and C64 games porting - Galaforce, Codename Droid", MrChocky, Oct to Nov 2026:
  https://stardot.org.uk/forums/viewtopic.php?t=33772
- [KIT] beeb-port-kit, linked from T1 (MIT licence). It's the method, measured facts and shared
  code from Paradroid, Edge Grinder, 1942 and Stryker's Run, written for an agent to read:
  https://github.com/kieranhj/beeb-port-kit (its `docs/gotchas.md` is quoted below)

## 1. The open bonus-phase bugs

These come first because reading the threads turned up two real bugs in our code. Both are
fixed in step20d.

### 1a. Screeching sound and bottom-of-screen glitches: the mirror sat on the MOS sound workspace

Status: confirmed in jsbeeb and fixed in step20d.

`bbc/src/bonus.asm` put the C64 screen mirror at `&0400`, 32 rows of 40 bytes, so it ran to
`&08FF`, and filled it with `&20`. Page `&08` is the MOS's sound workspace: channel queues,
channel state and envelopes. The bonus phase doesn't take over IRQ1V. It keeps the MOS interrupt
running and listens for the vsync event (`bp_ev_on`). So every 10 ms the MOS sound code read our
mirror bytes as sound state and wrote its own updates back into the mirror.

What jsbeeb showed with a write watch on `&0800-&08FF` over 36 seconds of the bonus phase: about
4,000 writes from MOS code (`&F421` and others in `&F4xx-&F6xx`), all landing in the mirror's
last rows, and 11 SN76489 writes from the MOS on top of our own. Both reported symptoms fit:
the MOS's writes garble rows 26 to 31 when they're redrawn, and the sound chip gets notes we
never asked for.

The kit records the same bug class in Paradroid. Its `docs/gotchas.md`, section 9, says the
charset there sits on `&0800-&08FF`, "safe only while the game owns IRQ1V". T1 also lists "Fixed
an audio bug in the frontend as we're trampling ENVELOPE workspace" in the 26 August update.

The fix: the mirror now lives at `&1E00-&22FF`, beside the face panel at `&1900`. That RAM
belongs to SLICE, which the warp code reloads after every bonus phase anyway. After the change
the MOS still writes to page `&08`, but only to its own workspace.

### 1b. Start delay: *SRLOAD is slow

Status: measured in jsbeeb and fixed in step20d.

`flow_bonus` ran `*SRLOAD BONUS 8000 5 Q`. From pressing B to the bonus code starting took
16.6 seconds in jsbeeb, for a 16,161-byte file. A plain `*LOAD BONUS 4000` of the same file takes
3.7 seconds. My guess is that SRLOAD's Q mode reads through a small buffer in main RAM and pays
a disc revolution or a seek per chunk, but I haven't traced it.

The fix: blank the palette, `*LOAD` the file into the screen at `&4000`, and copy 64 pages
into bank 5 from the TRAMP page before jumping to it. Breakout loads the same way. Kieran's ports
go further and compress every file (T1, 22 August: "'We' compressed all the SWRAM banks with zx0
which is fast to decompress on the 2MHz 6502"); the kit has since moved to ZX02, which it
measured at "half the code and twice the speed for +0.11% on size" against ZX0.

Warps had the same problem, and step20e fixes them the same way. `tools/make_warp.py` now turns
each `*SRLOAD` into a table entry (bank, destination page, file name), and `wload` in
`bbc/src/warp.asm` `*LOAD`s the file to `&3000` and copies it into its bank. The "warping"
message is drawn on the shadow screen, which stays on show while the loads go into main RAM.
Warp times in jsbeeb dropped from 34 to 43 seconds to between 9.1 and 10.1 seconds for every
planet, including the warp back after a bonus phase. ZX02 compression would shorten them again,
at the cost of a resident depacker.

The boot got the same treatment in step20f. `tools/make_bload.py` turns the `*SRLOAD` lines in
`build/boot.txt` into a table, and `!BOOT` runs `BLOAD` (`bbc/src/bload.asm`, at `&0900`), which
first copies the loading screen into shadow RAM and shows it from there, then `*LOAD`s each file
to `&3000` and copies it into its bank. Boot time in jsbeeb, from leaving the instruction pages
to the title, dropped from 44.95 to 11.75 seconds.

Two lessons from step20f, both found by Jools in BeebEm and then reproduced in jsbeeb. First,
copy exactly the file's length. BLOAD first copied whole pages, so GAME (&8340, &14BF bytes)
wrote 64 bytes of stale buffer over the start of SPRITES at &9800, and the attract mode hit a BRK
in a broken sprite routine. Second, the bonus phase's vsync flip state (step v0.9) had been
placed at &0BF0, on top of the 7-digit bounty kept at &0BF0-&0BF6, so the bounty screen printed
control codes and the screen went black. A list of who owns each byte of pages &09-&0B would
have caught both.

### 1c. Tearing (already fixed)

The kit's rule (gotchas, section 7): "CRTC shape registers change in the interrupt that owns the
timing, at VSync, never from the main loop". We reached the same rule on our own in step20c, when
the bonus flip moved into the vsync event. The main game's `split.asm` already writes registers
from its timer interrupt. Nothing to add here, which is reassuring.

## 2. Techniques worth adding to Iridis

### 2a. A RAM hunt with a written brief

Iridis is out of room: SLICE ends at `&3000`, bank 4 is full and HAZEL has about 43 bytes left.
Independent top and bottom planets were dropped for lack of about 20K, and the rainbow Gilbies
for lack of sprite slots.

T1 (19 August) quotes the prompt Kieran used for this, and the answer it got. It asked for a
region-by-region account of where the bytes go, which buffers are bigger than the C64's and why,
what can be overlaid because it's never in use at the same time, and options grouped by cost, aiming
for 4K to 8K. The result was "+6,085 bytes across seven commits, no cycle cost, no behaviour
change". The kit turns this into a skill (`skills/`, "a RAM hunt").

For Iridis this is the obvious next step before any big feature. Candidates I'd check first:
code that only runs at boot (it could sit where the game later overwrites it), copies of the
same data in more than one bank, and title-only data that stays resident during play.

### 2b. A memory map generated by the build

The kit says to keep the memory map "generated from the build, not written by hand". Ours lives in
memory notes and comments, and it has drifted before (the `&0D00` NMI area and the SRLOAD damage
from `&1900` were both found the hard way). A small Python step after BeebAsm that reads the
symbols (`tools/make_syms.py` already exists) and prints every region, owner and spare byte count
would catch overlaps like 1a at build time. It could also fail the build when two regions
overlap, or when anything lands on `&0800-&08FF`, `&0D00-&0DFF` or DFS workspace.

### 2c. Sound conversion as a planned job

T1 (21 and 31 August): Claude analysed how the C64 effects work, inventoried every trigger, mapped
SID to SN76489, ran the driver on the interrupt, converted the effects offline in the build, then
did "about 12 rounds of iteration" with Kieran by ear. Effects with a lot of content under about
122 Hz, which the SN can't play, were shifted up an octave or moved to periodic noise. The kit
ships `py/sfx50.py` and `lib/sfx50.6502` for "sound effects at 50 Hz for a game that owns IRQ1V".

Iridis's `sound.asm` ignores SID envelopes. A short sound pass, done the same way with Jools
listening, would probably lift the game more than most graphics work. My guess is the main-game
laser and explosions would gain the most.

### 2d. Disposable tools for taste calls

T1, 18 August: Kieran had Claude build a deck viewer with a palette editor so he could pick Beeb
colours against the C64 original. In his words, it "becomes essentially free to create very
custom, disposable tools".

Iridis has an open question that fits this exactly: pink on worlds 3 and 5 (magenta or a redder
shade). A small HTML page showing each planet with switchable palettes would let Jools decide
in a minute, instead of waiting for builds.

### 2e. Dithering to soften the palette

Paradroid dithered its deck backgrounds (T1, 24 August), and Stryker's Run added "subtle
dithering to the mountains" (T2, 23 October). Testers liked both. For Iridis this could be an
Enhanced-mode option for the planet surfaces or the bonus-phase grid. It's cheap to try in
`make_planet.py`, but it costs nothing in code only if the dithered tiles fit the same bytes.

### 2f. Build stamp and release flag

The kit puts an INFO file on every disc naming the build and every debug flag, which the boot
shows and `*TYPE INFO` reads back. With Stardot users now testing v0.9 on real machines, a stamp
would make every bug report say which build it was from. Small job: write it in `make_dsd.py`.

### 2g. Redefine keys

Paradroid shipped with fixed emulator-friendly keys and then promised a redefine option after
tester requests (T1, 30 August). Iridis has fixed keys too. Expect the same request from Stardot.

### 2h. A Model B version, later

Stryker's Run got a "Redux Lite" for a Model B with 64K of sideways RAM (T2, 25 October). With no
shadow RAM it can't double-buffer, so sprites are raster-timed instead, with "a little bit of
flicker". Iridis depends on shadow RAM and HAZEL, so this would be a large job. I'd only consider
it after the Master version is finished.

### 2i. Ideas I'd skip

- The CRTC R3 trick for finer horizontal scrolling. T1 says it "doesn't work with modern LCD
  screens AFAIK, or most of the RGB SCART => HDMI adapters". Our scroll doesn't need it.
- Abstraction layers over the original hardware. Kieran tried one early and "binned" it (T1,
  14 August). MrChocky's layered approach (T3) is aimed at many targets at once, which isn't our goal.

### 2j. From the 1942 release page

Source: https://bitshifters.github.io/posts/prods/bs-1942.html (Kieran's arcade port, Master
128, also written with Claude Code).

- Streaming from disc during play. Each of the 32 stages' maps and scripts load as the player
  reaches them, "with the music playing on", and the bomber's break-up loads mid-flight. The kit
  says this uses its own WD1770 driver (`lib/qdisc*.6502`, derived from scarybeasts' quicdisc)
  for loading after the filing system is gone. For Iridis this is the long-term answer to the
  warp delay: a warp could load the next planet behind the "warping" screen with sound running,
  or even in the background. It's a big job, and 1942's page warns it needs a real floppy drive
  or a Gotek; SD-card storage isn't supported.
- Checked against the original frame by frame. Enemy scripts and flight paths were converted from
  the ROM and compared against MAME. Our equivalent would be comparing wave movement against
  VICE traces of the C64 game, which we've only done by eye so far.
- Front-end conventions players expect: CTRL+P pause, CTRL+R redefine keys, CTRL+Q sound toggle,
  CTRL+cursor volume. Iridis uses F1, M and S. Worth a look before v1.0, since Stardot players
  are moving between these games.
- Dithered graphics with black-outlined sprites in MODE 1. Same idea as 2e.

## 3. Hardware and emulator notes

- Real hardware finds what emulators hide. Stryker's Run had Econet-specific colour and loading
  failures (T2, 26 and 31 October), most likely from the NMI area. We already avoid `&0D00`, but
  a Stardot tester with Econet fitted is worth asking.
- BeebEm's sideways RAM "write-through" setting broke Paradroid's sideways RAM detection on a
  Model B (T1, 14 to 18 September). Iridis is Master-only with fixed banks, so it isn't affected,
  but a Model B build would be.
- The kit says R7 sitting at the tail's VSync row during a filing-system call hung Paradroid's
  8271 poll. Our disc loads happen with the split stopped, which should avoid it.

## 4. Process lessons for this and future ports

What Iridis already does, matching the threads: one layer or step at a time, each with a
playable disc; the agent builds and tests its own work in jsbeeb; a human plays every build and
owns taste calls; compiled sprites in sideways RAM to stand in for hardware sprites.

What I'd add:

1. A `CLAUDE.md` at the repo root, short, pointing at the plan, the memory map and the rules
   (bank paging, workspace no-go areas, build command). Kieran's point (T1, 14 August) is that
   this file is "what tells it where to start", and the kit gives it a size budget because it's
   loaded every session.
2. A `BUGS.md` that records what was ruled out as well as what was wrong. The kit says the second
   port repeated "a striking number of the first port's mistakes" before reading the first
   port's notes.
3. A decisions log with a status column (proposed, agreed, landed). Our decisions are spread
   over memory notes and thread messages.
4. A doc pass at each release, because documentation drifts (T1, 14 August). `docs/roadmap.md`
   was stale on hard mode at v0.9, which caused a wrong status report.
5. A coverage check against the C64 source. Kieran built Paradroid bottom-up, as we did, and
   found "gameplay features were just missing because the code hadn't been copied" (T1, 22
   September). A list of every C64 routine with its BBC equivalent or a note of why it's absent
   would catch those for us. The rainbow Gilbies and the C64 pause mini-games are known gaps;
   there may be others.
6. Verify against screen memory, not screenshots. The kit: "Screenshots said 'fine' when it was
   not, more than once." A jsbeeb script that compares the bonus ring's screen bytes against what
   the mirror says they should be would have caught 1a.
7. Keep human-facing writing separate. Kieran found long AI-written docs tiring and kept the
   kit "100% for coding agent consumption" (T1, 22 September). For Iridis, the README, release
   notes and Stardot posts should stay short and in Jools's voice, with the detail in agent docs.

## 5. Suggested order

1. Done in step20d: the bonus mirror and the bonus load (1a, 1b).
2. Done in step20e: warps use `*LOAD` and a copy (1b).
3. Add the build stamp (2f) before the next Stardot disc.
4. Add `CLAUDE.md`, `BUGS.md` and a generated memory map with overlap checks (section 4, 2b).
5. RAM hunt (2a), then the sound pass (2c) or the rainbow Gilbies, depending on what it frees.
