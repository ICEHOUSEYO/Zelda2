; Addresses in the original Zelda II (USA) code and RAM used by the top-down engine.
; Fixed bank ($C000-$FFFF) routines
SwitchBank      = $FFCC   ; A = PRG bank to map at $8000
RestoreBank     = $FFC9   ; maps CurBank
SetChrBank      = $FFB1   ; A = CHR bank (MMC1 $A000, 8 KB mode: value/2)

; RAM
GameMode        = $0736   ; in-game mode, dispatched through the table at $C2EC
CurBank         = $0769   ; PRG bank the current region's code/data lives in
ChrBankVar      = $076E
RenderOff       = $0726   ; nonzero: NMI keeps rendering disabled
PpuCtrl         = $FF     ; $2000 shadow
PpuMask         = $FE     ; $2001 shadow
ScrollX         = $FD
ScrollY         = $FC
NtSelect        = $0747   ; nametable bits ORed into PpuCtrl by the NMI
JoyPressed      = $F5     ; player 1, newly pressed this frame
JoyHeld         = $F7     ; player 1, held
LinkPage        = $3B     ; side-view: screen page Link is on (used by the area-exit logic)
LinkXLo         = $4D
AreaIndex       = $0561
RegionIndex     = $0707
WorldIndex      = $0706
AreaLastPage    = $0717   ; last page index of the current side-view area
EntryPage       = $072A   ; page Link enters on (set by the original mode $0A)
OamBuf          = $0200
FrameCount      = $12     ; incremented every NMI

BTN_A     = $80
BTN_B     = $40
BTN_SEL   = $20
BTN_START = $10
BTN_UP    = $08
BTN_DOWN  = $04
BTN_LEFT  = $02
BTN_RIGHT = $01

MODE_AREA_EXIT  = $10
MODE_SIDEVIEW   = $0B
MODE_DOOR       = $16
DialogState     = $074C   ; >= 2 while a text box is active
MenuOpen        = $0524     ; nonzero while the Start spell menu is up
NmiTick         = $0729   ; side-view sets this each frame so the next NMI runs per-frame work (dialogue)
