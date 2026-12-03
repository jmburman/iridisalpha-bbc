\ The planet's attack wave records live in a fixed slot in HAZEL
\ (WAVEDATA_ORG, WAVEDATA_SIZE bytes), so the wave interpreter always finds
\ them at the same addresses whichever planet is showing. Planet 1's are
\ built into HAZEL; the others are on side 2 of the disc (WAVE2-5) and are
\ copied in at warp time. Records come from tools/make_wavedata.py.
\
\ Fixed layout inside the slot:
\   +0    levelDataPerPlanet: 20 x (hi, lo) record pointers
\   +40   attackWaveData
\   +80   planet1Level1Data2ndStage
\   +120  planet1Level1Data
WAVEDATA_SIZE = 2880
WAVEDATA_ORG  = HAZEL_GEN - WAVEDATA_SIZE
levelDataPerPlanet        = WAVEDATA_ORG
attackWaveData            = WAVEDATA_ORG + 40
planet1Level1Data2ndStage = WAVEDATA_ORG + 80
planet1Level1Data         = WAVEDATA_ORG + 120
