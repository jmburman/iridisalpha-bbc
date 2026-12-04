# Steps 5 to 9: from slice to a playable game

Status 2026-12-03. Disc: `iridis-step14b.ssd` (branch `claude/project-thread-svw3ps`).

The disc now boots like a finished game: the title picture appears as the loading screen, then the title screen plays
its music until you press RETURN (or, after four tunes, it runs the attract mode demo). A game runs on planet 1 with
three Gilbies, the full control panel, energy, score and sound. Losing a Gilby shows the C64's "you blew that one"
screen, and losing the last one shows the final score and goes back to the title, which keeps it as "last Gilby hit".

## What each step added

| Step | What | Where |
|---|---|---|
| 5 | Every planet 1 ship, through a data-driven sprite plotter | `objects.asm`, `tools/make_sprites.py` |
| 6a | A 25-row screen like the C64's, with room for the panel | `split.asm`, `split_defs.asm` |
| 6 | The control panel, energy bars, core, score, level numbers | `panel.asm`, `tools/make_panel.py` |
| 8a | Gilby's death, explosion and background flash, lives, the restart and game over screens | `panel.asm`, `flow.asm` |
| 7 | Sound effects | `sound.asm`, `sn.asm`, `tools/make_sound.py` |
| 9 | Title screen and music, loading screen, attract mode | `title.asm`, `title_music.asm`, `tools/make_title.py` |
| 13 | Title logo in colour (MODE 2 top, MODE 1 text), the lower Gilby shown while that planet sleeps | `title.asm`, `tools/make_title.py` |
| 12 | Gilby coloured by energy (the other one blue), the moving starfield (`hazel.asm`) | `hazel.asm`, `waves.asm` |
| 10 | Entropy (the neglected planet decays, storm alarm flash, death by entropy) and the speed points multiplier ("#n" in the panel) | `panel.asm`, `waves.asm` |

## How faithful it is

Ported line for line from the C64 source, with the C64's labels: GilbyDied, ProcessGilbyExplosion, PlayerKilled's
messages, DisplayGameOver's final score (the two planets' scores added, as AnimateFinalScoreTally does), the whole
sound effect player and its records, the procedural title music, and GenerateJoystickInputForAttractMode.

Changed for the BBC:

- **Sound.** The C64 player writes SID registers. Here it writes the same values into `soundEffectBuffer` (which the
  C64 keeps too), and `sn_update` plays them on the SN76489 every frame: each SID voice on a tone channel at the same
  pitch, on while its gate is on, at the master volume. SID envelopes and filters are not modelled. The game's effects
  mostly use long decays with instant releases, so a gate is close to an on/off switch, and the fades (PLAY_LOOP on
  the volume register) still fade. Noise voices use the noise channel. The title music plays straight onto the chip at
  exact pitches (tools/make_title.py works them out from the C64's note table).
- **Between lives.** The C64 clears the play area and prints over it with the panel still showing. Here the split
  screen stops and the messages appear on a MODE 1 screen in the C64 font, without the panel, then the next life
  rebuilds the screen.
- **Title screen.** The picture is TITLE2 on the disc. Its top 12 character rows (the stripes and the six letters)
  are MODE 2, so the stripes have the C64's seven colours (orange is red and yellow lines alternating) and each
  letter has its own colour, which cycle as the C64's sprites do. `title_frame` (title.asm) switches the ULA to
  MODE 2 at the vsync and back to MODE 1 at line 96 for the alpha and the text, timed by the User VIA, so
  TITLE_SPLIT is a measured number (7964 microseconds from the vsync flag). It has to land in a line's blanking
  (the last 24 of its 64 microseconds), or the mode change leaves red dashes, and in the black band the picture
  keeps between the stripes (line 93) and the alpha (line 98). The alpha is 12 lines lower than the C64's so it
  sits wholly in the MODE 1 part. The loading screen (!BOOT) is the old
  all-MODE 1 picture, TITLE. The jumping Gilbies and the stars aren't there. The text lines name the BBC keys, and
  "SPACE EASY/HARD", F1 pause and Q quit are left out because they aren't ported.
- **Starfield.** The C64 shows one sprite as 15 dashes down the whole screen, behind the planets. The planets scroll
  here, so a star can't sit in one: the 7 upper stars share the sky above the upper planet and the 4 lower ones the
  sky below the lower one. They move, wrap and lengthen with Gilby's speed as the C64's do, in three shades for its
  three speeds. The 15th star and the ones in the gap between the planets are left out. Cost: about 1.2ms a frame.
- **Attract mode** uses planet 1 at level 1 with both planets awake. The C64 also picks random planets and levels.

## What is still missing

- **Warping and the other four planets** (the old plan's step 8b). This is the big one, and it is a memory problem
  before it is a code problem. Planet 1 alone fills the machine: its surface takes 6K of bank 7, its ships' sprite
  routines fill banks 5, 6 and the rest of 7 (under 300 bytes free across the three), the wave code and data fill
  bank 4, and main RAM has 39 bytes free. Each other planet needs its own surface, ship sprites and wave records,
  about 40K. The likely design is to load a planet's files from disc at each warp, while the screen shows the
  C64's warp sequence, which takes roughly 10 seconds on a real DFS and is far slower than the C64. A second option
  is to make the sprite routines smaller (fewer pre-shifted copies, slower drawing), which would cost frame time.
  Either way it needs a decision before work starts.
- Hard mode, and with it dying by hitting the landscape (C64 CheckForLandscapeCollisionAndWarpThenProcessJoystickInput
  only kills Gilby when difficultySetting is hard). It needs the C64's sprite-to-background collision, done in
  software.
- The bonus phase, the progress display screen, pause modes (Made in France, DNA), easy/hard, quitting with Q.
- The level entry sequence (the planet surface appearing byte by byte).

## Memory now

| Where | Free |
|---|---|
| Main RAM (&1A00-&2FFF) | 39 bytes |
| Bank 4 GAME (&8340-&97FF) | 97 bytes |
| Bank 4 WAVES (&9E00-&BFFF) | 119 bytes |
| HAZEL (&C600-&D8FF) | 4,670 bytes |
| Banks 5, 6, 7 (sprites) | 64, 12 and 182 bytes |

HAZEL (step 11, `hazel.asm`): the Master's filing system RAM at &C000-&DFFF. The DFS keeps its workspace in
&C000-&C5FF and the MOS in &D900-&DFFF, so &C600-&D8FF is ours. It's paged in for the whole of play (ACCCON bit 3),
which hides the MOS's VDU code, so it's paged out again before anything prints. In jsbeeb, filling &C600-&D8FF with
junk didn't stop TITLE reloading, and no MOS code below &E000 runs during play. The entropy and scoring rate code
live there now. Not yet checked in BeebEm.

Space was found for steps 7 and 9 by drawing the dormant planet's text with the panel's glyphs (768 bytes of
pre-expanded font gone) and by working out panel cell addresses instead of tabling them (480 bytes).

## Testing

`tools/profile.mjs` now presses RETURN at the title screen to start a game, and takes `SNDLOG=1` to print the sound
chip's state each frame. With the scripted run, the average frame is 12.7ms and 23 frames in 1,250 go over 20ms;
the game catches up on the next frame, so its speed stays the C64's.

### Step 13c: the debris in the sky

Once the lower planet woke, ships entering from below the play area (lines past the bottom sky) drew into the spare page at &0900, and their width spilled over &0A00-&0B90, where five of the ships' save blocks lived. A corrupted block restored junk bytes on the next erase, which showed up as flashing multicoloured dashes. The five blocks now sit at the end of HAZEL (HAZEL_GEN in objects.asm), and the spare page has nothing else in it.

### Step 14: original or enhanced, a new loading screen, a livelier title

- E toggles original and enhanced during play (a yellow E in the panel shows enhanced). Enhancements are our changes to what the C64 does; original is the C64. So far one: the panel isn't greyed while Gilby is high. `enhanced` is in hazel.asm, which also reads the key.
- The loading screen is the box art (assets/boxart.png) in MODE 1 with red, blue and white, ordered-dithered (tools/make_loading.py, file LOADING); !BOOT sets logical colour 2 to blue.
- Title screen: four credit lines below the text; a starfield (the C64's stars below the stripes, drawn into empty bytes only); a caterpillar of five hopping Gilbies (C64 jumping Gilby positions, small 16 x 12 pixel versions). The code is TITLEX at &0400 (the title loads it each time, as the game uses that space for ship save blocks), its pictures TITLEG at &0F00 (bank 4 had no room). The caterpillar is drawn right after the mode split and erased once the beam has passed (T2 high byte &E5, 15ms after the vsync), so it doesn't tear. The bottom palette (logical 1 cycles through the rainbow) is written entry by entry, logical 0's first, so the first line after the split stays black.
