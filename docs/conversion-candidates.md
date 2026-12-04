# Conversion candidates (draft, December 2026)

Possible next C64 to BBC conversions after Iridis Alpha, from the sources Jools suggested.
Checked on 4 December 2026. "Already on the BBC" means a search of the Complete BBC Micro Games
Archive (https://www.bbcmicro.co.uk) found a release with that title; "not found" means it found
nothing, which is good evidence but not proof.

Every one of these is someone else's copyright. A free hobby release still needs the same care
as Iridis: credit, no sale, and ideally a word with the rights holder first.

## Ranking

| Rank | Game | Source | On the BBC? | Feasibility |
| --- | --- | --- | --- | --- |
| 1 | Hover Bovver (Llamasoft 1983) | henols/c64_games, rebuilt byte-identical | not found | high |
| 2 | Falcon Patrol (Virgin 1983) | henols/c64_games, rebuilt byte-identical | not found | high |
| 3 | The Castles of Dr. Creep (Broderbund 1984) | segrax/DrCreep, C++ reimplementation | not found | medium to high |
| 4 | Blue Max (Synapse 1983) | henols/c64_games, rebuilt byte-identical | not found | medium |
| 5 | Hagar the Horrible (Kingsoft 1992) | commercial-game-sources, original source | not found | unknown, probably low |
| - | Boulder Dash, Bruce Lee, Exploding Fist, Barbarian | henols/c64_games | yes | skip, or a Redux |

## 1. Hover Bovver

Jeff Minter's lawn-mowing game: Gordon mows his neighbours' lawns while the neighbour chases him
and the dog helps. henols' folder has a source that rebuilds byte for byte, documentation of the
main loop, the actors, all 16 lawn layouts and the tune player, and notes on a speed bug.

Why first: it's single-screen, so there's no scrolling to fight, and it's small (1983, written
to fit a C64 with room to spare). Most of what Iridis built carries straight over: the tools that
read C64 sprites and charsets, the SN sound path, the jsbeeb test harness, the instruction pages
and the title. It's also Minter, so the same rights conversation covers both games. My guess is
a few days of work to a playable disc on a Model B with sideways RAM, or even without it.

What we need from the source: the rebuilt source (we have it), the lawn data and the tune data.
Nothing else, I think.

## 2. Falcon Patrol

A two-way scrolling shoot'em up with a jet that hovers and lands, a radar, enemy waves and a
landscape map. Rebuilt byte-identical source, with documentation of the flight model and the
waves.

Why second: it's close to Iridis in shape (a horizontally scrolling landscape, sprites over it,
a panel), so the CRTC split and compiled-sprite code apply directly. Horizontal scrolling on the
BBC moves in whole bytes, so smoothness at slow speeds needs the same care as Iridis did.

What we need from the source: the landscape map format, the radar drawing and the wave tables.
All documented in the folder.

## 3. The Castles of Dr. Creep

A flip-screen puzzle platformer across many castles: doors, keys, lightning machines, trapdoors,
mummies and Frankenstein's monsters. Never on the BBC as far as the archive shows, and it has a
strong following.

The catch: segrax's repository is a C++ reimplementation (GPL-3.0), not 6502 source. It mirrors
the original closely (Ed Hobbs is quoted in its README on how hard that was), and it reads the
castle data from an original disc image, which it doesn't include. So the port would be:
castle data from a D64 we own, game logic translated from the C++ back to 6502, and the C++
version used as the reference to compare against. There's no scrolling, so screen speed matters
less; the work is the number of object types and the size of the castles. Probably a Master
game, for the memory.

What we need: an original D64 for the castles, and probably a disassembly of the C64 original as
well, because the C++ has been changed (Steam fixes, the castle builder).

## 4. Blue Max

A biplane over a diagonally scrolling landscape, with airfields, flak, a target city and a rank
screen. Byte-identical source with good notes.

Why lower: diagonal scrolling is the hard part on the BBC. Vertical moves by single scanlines
are possible with the rupture technique Paradroid and 1942 use, but horizontal moves are whole
bytes, so the diagonal will be steppier than the C64's. Paradroid's thread spent a lot of time
on exactly this. It's doable, but it's the most risky of the five.

What we need: the map rows and sections (documented), the enemy and flak logic, and a decision
on how coarse a horizontal step we accept.

## 5. Hagar the Horrible

Kingsoft's 1992 game. Here the source is the original developer source, released in 2021 and
extracted from Turbo Assembler format into plain text. That's rare and valuable. But it's a late
C64 game, and I don't know its gameplay or how hard it leans on C64 hardware. The repository has
no description of the game itself, and it's archived. The release's licence terms also aren't
stated in the repository, so that needs checking.

What we need: a first look at the code to see what it does (a day's study, no porting), and the
licence position.

## Already on the BBC

From henols' list, these have BBC releases in the archive: Boulder Dash (Tynesoft, and a 2025
Boulder Dash Compendium), Bruce Lee (U.S. Gold 1985, plus a Micro Power pre-release), The Way of
the Exploding Fist (Melbourne House 1985) and Barbarian (Superior/Acornsoft 1988, and Barbarian
II). A fresh port would compete with a real release. The Stryker's Run approach (rebuild the BBC
version and make it better) fits these better than a new port. Koala Painter is in the list
too, but it's a paint program, not a game.

## Watching Stardot for work in progress

The forum is "new projects in development: games",
https://stardot.org.uk/forums/viewforum.php?f=53. On 4 December 2026 its first page had, among
others, Q*Bert, River Raid, Star Raiders, Ms Pacman, Green Beret, Castle Master, Ant Attack,
Starquake, Head over Heels, Sword of Ianna, Moon Patrol, Dig Dug and Burger Time. None of the
five candidates above appear there. There's also a pinned "AI Guidelines for Stardot"
announcement (1 September 2026), which is worth reading before posting about the next port.

Ways to keep track:

1. Check the forum's first page before choosing a game, and search the archive for the title.
2. phpBB forums usually offer an Atom feed per forum (`feed.php?f=53`). I haven't checked that
   Stardot has it switched on. If it has, any feed reader can follow it.
3. I can check it on a schedule and post a short summary of new and updated threads here,
   for example once a week. This session can't reach stardot directly, so it would read the page
   through the browser on Jools's computer, which needs that computer to be on.

## Suggested next step

Pick between Hover Bovver (quick win, same author) and Falcon Patrol (closer to Iridis's tech),
then run the same plan as Iridis: feasibility check, a vertical slice, then the full port.
