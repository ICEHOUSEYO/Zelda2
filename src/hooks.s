; Patches to the original fixed bank (bank 15 in the expanded ROM).
.include "z2.inc"
.import TD_Play
TD_BANK  = 8
td_inited = $7A0C          ; cleared whenever an area starts loading

; Mode table: $09 (load area) and $0B (side-view play). Mode $0A stays original: it places
; Link on the entry page ($3B/$4D), which the top-down engine then reads.
.segment "P15_C2FE_2"
    .word TrampLoad
.segment "P15_C302_2"
    .word TrampPlay

; Free space before RESET: $FF4C-$FF6F (the $FF at $FF4B is the high byte of a jmp)
.segment "P15_FF4C_24"
TrampLoad:
    lda #0
    sta td_inited
    jmp $CF3C               ; original mode $09
TrampPlay:
    lda #TD_BANK
    jsr SwitchBank
    jsr TD_Play
    jmp RestoreBank

; Far call from the engine bank into original code that expects the region bank at $8000.
; Calls (td_far) with CurBank mapped, then maps the engine bank back. A is not preserved.
; Free space $FEAA-$FECF in the original ($FEA9 is an rts).
td_far = $7A14
.export FarCall
.segment "P15_FEAA_1E"
FarCall:
    jsr RestoreBank
    jsr @ind
    lda #TD_BANK
    jmp SwitchBank
@ind:
    jmp (td_far)

; Read one byte from the current region bank (e.g. its door table) while bank 8 is mapped.
; ptr ($00) = address, Y = index. Returns A. Leaves bank 8 mapped.
.export ReadRegion
.segment "P15_D39A_30"
ReadRegion:
    jsr RestoreBank
    lda ($00),y
    pha
    lda #TD_BANK
    jsr SwitchBank
    pla
    rts

; Call bank 0 routine (td_far) from bank 8.
.export FarCall0
.segment "P15_D3A8_22"
FarCall0:
    jsr $FFC5               ; bank 0
    jsr @ind
    lda #TD_BANK
    jmp SwitchBank
@ind:
    jmp (td_far)
