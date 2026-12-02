# Step 3: vertical slice write-up

Status 2026-12-02: done. Disc: `iridis-slice7.ssd` (built from commit af085b8).

## What works

Planet 1 scrolls in both halves of the screen at 50fps, using CRTC split-screen hardware scrolling. The upper planet and its mirror image below it move together, and a 2-row panel sits at the bottom.

Gilby is a port of the C64 land Gilby code, not a rewrite. It covers the joystick states (standing, walking, launching, landing, airborne), the earth-bound gravity and the airborne climb, plus the C64's 36-entry animation table. Gilby turns through the C64's turning frames, walks on land, hops, lands with RETURN when stopped over land, and takes off over the sea. On the lower planet the same sprite routines draw upside down.

Seven cyan saucers fly over both halves as stand-ins for enemies.

Controls: Z and X move left and right. @, comma, : and ; go up, / goes down, and RETURN lands.

## How it's built

Double-buffering uses Master shadow RAM. Each buffer keeps its own band scroll offsets, and the hidden one is brought up to date and then shown at vsync along with its split start addresses.

Each band is a twin ring of 640 columns, with every column drawn twice, 2560 bytes apart, so the scroll wraps with no full redraw. The cost is screen height: 24 character rows in total, and only 8 of them in the bottom section.

Sprites are compiled into straight-line 6502 by `tools/make_sprites.py`, with one routine per image and pixel shift. They live in sideways RAM banks 4 and 5. Saucers erase by zeroing their bytes. Gilby uses save-under, because it sits on top of the planet surface.

## Measurements (jsbeeb)

| | |
|---|---|
| Worst frame | 19.6ms of the 20ms budget, no dropped frames over 2,140 frames |
| Band sync to the hidden buffer | up to 6.3ms |
| Sprite drawing | up to 6.8ms |
| Sprite erase | about 4ms (was 7ms before unrolling) |
| Band line tables | about 1.9ms |
| Game update and key reads | about 2ms |
| Boot (load planet and sprites) | about 31s |

## Known limits and step 4 work

The frame budget is nearly used up, so step 4 has to find time before adding more. The obvious targets are the band sync (copy only what changed), reading the keyboard directly instead of through OSBYTE, and erasing only the bytes a sprite really covered.

Twenty-four rows is fewer than the C64 has. The fix is to move the panel's memory somewhere else, which can wait until the panel design is settled.

Boot takes 31s because every sprite routine is loaded from disc. Packing the routines tighter, or generating the shifted copies at load time, would cut that down.

Missing so far: real enemy waves and their movement, collisions, bullets, the panel and score, sound, and the other planets.
