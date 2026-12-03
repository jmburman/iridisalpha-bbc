\ Gilby's controls and animation, ported from the C64 routines in
\ c64/src/iridisalpha.asm:
\
\   UpdateCurrentGilbySprite                  -> gilby_animate
\   CheckJoystickInput and the state handlers -> gilby_joystick
\   CalculateGilbyVerticalPositionEarthBound  -> gilby_earthbound
\   CalculateGilbyVerticalPositionAirborne    -> gilby_airborne
\
\ The numbers (frame rates, animation indices, positions) are the C64's.
\ Positions are C64 raster lines; the sprite box top is at display line
\ g_y - 58 (our sky is one character row shorter than the C64's).
\ c_speed keeps the C64's sign: positive means moving left.
\
\ Keys stand in for the joystick: Z left, X right, @ (or : or ,) up,
\ / down, RETURN fire.

G_STAND      = 0        \ C64 gilbyCurrentState 0: standing on the ground
G_WALK       = 1        \ HORIZONTAL_MOVEMENT
G_LAUNCH     = 2        \ LAUNCHED_INTO_AIR
G_LANDING    = 3        \ LANDED (on the way down)
G_AIR        = 4        \ AIRBORNE

g_gate = &AC               \ zero page: the map char under Gilby (waves.asm looks for a warp gate)
YPOS_SURFACE = &6D
YPOS_TOP     = &38      \ C64 stops at &30; our sky is 8 lines shorter
GILBY_X      = 76       \ C64 sprite X &B0, in MODE 2 pixels

KEY_Z     = &9E         \ INKEY -98
KEY_X     = &BD         \ INKEY -67
KEY_AT    = &B8         \ @ (INKEY -72)
KEY_COLON = &B7         \ : (INKEY -73)
KEY_COMMA = &99         \ , (INKEY -103)
KEY_SLASH = &97         \ / (INKEY -105)
KEY_RET   = &B6         \ RETURN (INKEY -74)

J_UP = 1 : J_DOWN = 2 : J_LEFT = 4 : J_RIGHT = 8 : J_FIRE = 16

\ Once a frame, in the C64's order
.gilby_frame
    JSR gilby_animate
    DEC g_joy_rate
    BNE no_joy
    LDA #2 : STA g_joy_rate
.joy_call                       \ attract mode (title.asm) changes this call
    JSR read_joystick
    JSR planet_in
    JSR check_over_land
    JSR planet_out
    JSR gilby_joystick
.no_joy
    JSR gilby_earthbound
    JMP gilby_airborne

\ joy = keys pressed, as J_* bits (1 = pressed; the C64's are 0).
\ Reads the keyboard matrix through the System VIA rather than OSBYTE
\ &81, which is about ten times slower.
SYSVIA_ORB  = &FE40
SYSVIA_DDRA = &FE43
SYSVIA_ORA_NH = &FE4F

\ A = bit to set in joy if the key with INKEY code k is down
MACRO KEY_BIT k, bit
    LDA #(k EOR &FF) : STA SYSVIA_ORA_NH
    LDA SYSVIA_ORA_NH : BPL up
    LDA joy : ORA #bit : STA joy
.up
ENDMACRO

.read_joystick
{
    LDA #0 : STA joy
    SEI
    LDA #3 : STA SYSVIA_ORB     \ keyboard auto-scan off
    LDA #&7F : STA SYSVIA_DDRA
    { KEY_BIT KEY_AT, J_UP }
    { KEY_BIT KEY_COLON, J_UP }
    { KEY_BIT KEY_COMMA, J_UP }
    { KEY_BIT KEY_SLASH, J_DOWN }
    { KEY_BIT KEY_Z, J_LEFT }
    { KEY_BIT KEY_X, J_RIGHT }
    { KEY_BIT KEY_RET, J_FIRE }
    LDA #&0B : STA SYSVIA_ORB   \ auto-scan back on
    CLI
    RTS
}

\ The C64 looks at the character under Gilby on the planet's bottom row
\ (screen line 10, column 20): land is &41 or &43.
.check_over_land
{
    LDA #0 : STA g_over_land
    CLC
    LDA gwx : ADC #40 : STA yc
    LDA gwx+1 : ADC #0 : STA yc+1
    LDA yc+1 : CMP #HI(PLANET_BYTES) : BCC ok
    BNE wrap
    LDA yc : CMP #LO(PLANET_BYTES) : BCC ok
.wrap
    SEC
    LDA yc : SBC #LO(PLANET_BYTES) : STA yc
    LDA yc+1 : SBC #HI(PLANET_BYTES) : STA yc+1
.ok
    JSR map_ptr
    LDA mp+1 : CLC : ADC #12 : STA mp+1     \ layer 3, the bottom row
    LDY #0
    LDA (mp),Y : STA g_gate
    AND #&FD : CMP #&41 - &40 : BNE done        \ land: &41 or &43
    INC g_over_land
.done
    RTS

}

\ UpdateCurrentGilbySprite
.gilby_animate
{
    DEC g_rate
    BEQ step
.done
    RTS
.step
    LDA g_rate_init : STA g_rate
    LDA g_anim_type
    CMP #2 : BEQ done
    INC g_index
    LDA g_index
    CMP g_next
    BNE show
    LDA g_anim_type
    BEQ loop
    INC g_anim_type             \ a one-off sequence has finished
    RTS
.loop
    LDA g_backup : STA g_index
.show
    LDX g_index
    LDA gilby_sprites,X : STA g_sprite
    RTS
}

\ Set an animation: A = first index, X = index that ends it, Y = frame rate
.set_anim
    STA g_index : STA g_backup
    STX g_next
    STY g_rate_init : STY g_rate
    RTS

\ The joystick handlers for each state
.gilby_joystick
{
    \ every state handler starts with ProcessFireButtonPressed (waves.asm)
    LDA joy : EOR #&FF : STA joystickInput
    LDA g_y : STA gilbyVerticalPositionUpperPlanet
    JSR ProcessFireButtonPressed
    LDA g_state
    CMP #G_STAND : BNE not_stand
    JMP standing
.not_stand
    CMP #G_WALK : BNE not_walk
    JMP walking
.not_walk
    CMP #G_LAUNCH : BNE not_launch
    JMP launched
.not_launch
    CMP #G_LANDING : BNE airborne
    \ LANDED: once down on the surface, stand
    LDA g_y : CMP #YPOS_SURFACE : BNE rts1
    JMP stop_walking
.rts1
    RTS

.airborne
    LDA joy : AND #J_LEFT : BEQ air_not_left
    LDA g_sprite : CMP #IMG_GILBY_RIGHT : BNE no_turn_l
    LDA #1 : STA g_anim_type
    LDA #&1A : LDX #&1F : LDY #1 : JSR set_anim
.no_turn_l
    INC c_speed
    LDA c_speed : CMP gilbySpeedLimit : BNE rts2
    DEC c_speed
.rts2
    RTS
.air_not_left
    LDA joy : AND #J_RIGHT : BEQ decelerate
    LDA g_sprite : CMP #IMG_GILBY_LEFT : BNE no_turn_r
    LDA #1 : STA g_anim_type
    LDA #&1F : LDX #&24 : LDY #1 : JSR set_anim
.no_turn_r
    DEC c_speed
    LDA c_speed : CMP gilbySpeedLimit+1 : BNE rts2
    INC c_speed
    RTS
.decelerate
    \ DecelerateGilbyAndPossiblySetUpToLand
    LDA c_speed : BEQ halted
    BMI slower_neg
    DEC c_speed : RTS
.slower_neg
    INC c_speed : RTS
.halted
    LDA joy : AND #J_FIRE : BEQ rts2
    LDA g_over_land : BEQ rts2
    LDA #1 : STA g_earthbound
    LDA #IMG_GILBY_TAKEOFF4 : STA g_sprite
    JMP land_gilby

.launched
    \ LAUNCHED_INTO_AIR: once the take-off frames are done, a direction
    \ takes off for real; otherwise Gilby drops back and lands again
    LDA g_anim_type : CMP #2 : BNE rts2
    LDA joy : AND #J_LEFT : BEQ l_not_left
    LDA #IMG_GILBY_LEFT : BNE take_off
.l_not_left
    LDA joy : AND #J_RIGHT : BEQ l_none
    LDA #IMG_GILBY_RIGHT
.take_off
    STA g_sprite
    LDA #G_AIR : STA g_state
    LDA #0 : STA g_earthbound
    RTS
.l_none
    LDA g_yoff : CMP #2 : BEQ l_land
    RTS
.l_land
    JMP land_gilby

.standing
    LDA joy : AND #J_LEFT : BEQ s_not_left
    LDA #G_WALK : STA g_state
    LDA #1 : STA c_speed
    LDA #0 : STA g_anim_type
    LDA #0 : LDX #7 : LDY #4 : JSR set_anim
    JMP check_up
.s_not_left
    LDA joy : AND #J_RIGHT : BEQ check_up
    LDA #G_WALK : STA g_state
    LDA #&FF : STA c_speed
    LDA #0 : STA g_anim_type
    LDA #6 : LDX #&0D : LDY #4 : JSR set_anim
    JMP check_up

.walking
    \ Speed and stride trade off: the frame rate drops as speed builds
    LDA joy : AND #J_LEFT : BEQ w_not_left
    LDA c_speed : BPL w_left_faster
    INC g_rate_init
    INC c_speed
    BNE check_up
    JSR stop_walking
    JMP check_up
.w_left_faster
    INC c_speed
    DEC g_rate_init
    BNE check_up
    INC g_rate_init
    DEC c_speed
    JMP check_up
.w_not_left
    LDA joy : AND #J_RIGHT : BEQ check_up
    LDA c_speed : BMI w_right_faster
    INC g_rate_init
    DEC c_speed
    BNE check_up
    JSR stop_walking
    JMP check_up
.w_right_faster
    DEC c_speed
    DEC g_rate_init
    BNE check_up
    INC c_speed
    INC g_rate_init

.check_up
    \ Up on the surface: a hop over land, a take-off over the sea
    LDA joy : AND #J_UP : BEQ rts3
    LDA g_y : CMP #YPOS_SURFACE : BNE rts3
    LDA #&FA : STA g_yoff
    DEC g_y
    LDA g_over_land : BNE rts3
    LDA #1 : STA g_anim_type
    LDA #&11 : LDX #&16 : LDY #&0A : JSR set_anim
    LDA #G_LAUNCH : STA g_state
.rts3
    RTS
}

\ LandGilby: the landing frames, then G_LANDING until on the surface
.land_gilby
    LDA #1 : STA g_anim_type
    LDA #&15 : LDX #&1A : LDY #6 : JSR set_anim
    LDA #G_LANDING : STA g_state
    RTS

\ Standing still on the ground (the C64's b6FB7)
.stop_walking
    LDA #G_STAND : STA g_state
    LDA #0 : STA c_speed : STA g_anim_type
    LDA #&0D : LDX #&11 : LDY #6 : JMP set_anim

\ CalculateGilbyVerticalPositionEarthBound: falling (or hopping) with
\ gravity, every other frame
.gilby_earthbound
{
    DEC g_land_rate
    BEQ go
.done
    RTS
.go
    LDA #2 : STA g_land_rate
    LDA g_earthbound : BEQ done
    LDA g_y : CMP #YPOS_SURFACE : BEQ done
    DEC g_accel
    BNE move
    LDA #3 : STA g_accel
    INC g_yoff
    LDA g_yoff : CMP #8 : BNE move
    DEC g_yoff
.move
    LDA g_y : CLC : ADC g_yoff : STA g_y
    AND #&F0 : CMP #YPOS_SURFACE + 3
    BNE done
    LDA #YPOS_SURFACE : STA g_y
    RTS
}

\ CalculateGilbyVerticalPositionAirborne: two lines a frame
.gilby_airborne
{
    LDA g_state : CMP #G_AIR : BNE done
    LDA joy : AND #J_UP : BEQ not_up
    DEC g_y : DEC g_y
    LDA g_y : AND #&FE : CMP #YPOS_TOP : BNE done
    INC g_y : INC g_y
.done
    RTS
.not_up
    LDA joy : AND #J_DOWN : BEQ done
    INC g_y : INC g_y
    LDA g_y : AND #&F0 : CMP #&70 : BNE done
    DEC g_y : DEC g_y
    RTS
}

\ gilbySprites from the C64, as image numbers
.gilby_sprites
    EQUB IMG_GILBY_LAND1, IMG_GILBY_LAND2, IMG_GILBY_LAND3, IMG_GILBY_LAND4
    EQUB IMG_GILBY_LAND5, IMG_GILBY_LAND6, IMG_GILBY_LAND7, IMG_GILBY_LAND6
    EQUB IMG_GILBY_LAND5, IMG_GILBY_LAND4, IMG_GILBY_LAND3, IMG_GILBY_LAND2
    EQUB IMG_GILBY_LAND1, IMG_GILBY_LAND8, IMG_GILBY_LAND9, IMG_GILBY_LAND10
    EQUB IMG_GILBY_LAND11, IMG_GILBY_LAND11, IMG_GILBY_TAKEOFF1, IMG_GILBY_TAKEOFF2
    EQUB IMG_GILBY_TAKEOFF3, IMG_GILBY_TAKEOFF4, IMG_GILBY_TAKEOFF3, IMG_GILBY_TAKEOFF2
    EQUB IMG_GILBY_TAKEOFF1, IMG_GILBY_LAND11, IMG_GILBY_RIGHT, IMG_GILBY_TURNING
    EQUB IMG_GILBY_TAKEOFF4, IMG_GILBY_TAKEOFF5, IMG_GILBY_LEFT, IMG_GILBY_LEFT
    EQUB IMG_GILBY_TAKEOFF5, IMG_GILBY_TAKEOFF4, IMG_GILBY_TURNING, IMG_GILBY_RIGHT

\ The lower Gilby (drawn upside down) faces the other way in flight, so
\ left/right and the two turning frames swap. Indexed by image number.
.gilby_lower
    FOR i, 0, 14
        EQUB IMG_GILBY_LAND1 + i
    NEXT
    EQUB IMG_GILBY_TURNING          \ TAKEOFF5 ($D0)
    EQUB IMG_GILBY_RIGHT            \ LEFT
    EQUB IMG_GILBY_TAKEOFF5         \ TURNING ($D2)
    EQUB IMG_GILBY_LEFT             \ RIGHT

\ State, starting as the C64's does: airborne, facing right
.g_state      EQUB G_AIR
.g_sprite     EQUB IMG_GILBY_RIGHT
.g_y          EQUB &3F
.g_anim_type  EQUB 2
.g_index      EQUB &0D
.g_backup     EQUB &0D
.g_next       EQUB &11
.g_rate_init  EQUB 6
.g_rate       EQUB 6
.g_earthbound EQUB 0
.g_yoff       EQUB 1
.g_land_rate  EQUB 1
.g_accel      EQUB 3
.g_joy_rate   EQUB 1
.g_over_land  EQUB 0
.c_speed      EQUB 0
.joy          EQUB 0
