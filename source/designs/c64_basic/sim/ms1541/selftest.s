; Self-test ROM of the Multi-Speeder in drive A (sim/ms1541/run.sh): Frank Eggen's 1541FPGA test/selftest.s (b5822a5) with
; its tests 6 (SO) and 7 (IRQ) - they need the bench's stand-ins of the 1541 board - replaced by the hidden VIA mirrors
; and VIA 1 on the cable. The rest is his, comments included.
;
; 1541FPGA - Selbsttest-ROM fuer die Simulation (und spaeter die Hardware).
; 64-KB-Bank, laeuft in einer Bank 5-8 (PIA-Modus).
;
; Ergebnis in $0000: $AA = alles in Ordnung, sonst Nummer des fehlgeschlagenen
; Tests. $0010 = von Port A gelesener Wert. Danach wird "n@RNROM" abgesetzt:
;   Port A = $C4: wie beim echten DOS ueber das Loeschen des Befehlspuffers
;                 (ATmega-Verfahren), Bank 3
;   sonst:        durch Schreiben in den Befehlspuffer, Bank 2

.setcpu "6502"

PIA_PA   = $5000
PIA_CRA  = $5001
PIA_PB   = $5002
PIA_CRB  = $5003
CMDBUF   = $0200

.segment "EXT"                  ; $2000
        .byte $12
.segment "EXT38"                ; $3800
        .byte $78
.segment "LOW"                  ; $8000
        .byte $34
.segment "MID"                  ; $A000
        .byte $56

.segment "CODE"                 ; $C000
reset:  sei
        cld
        ldx #$ff
        txs
        lda #0
        sta $00
        sta $11

; --- 1: RAM der 1541-Platine --------------------------------------------
        lda #$5a
        sta $0300
        lda #$a5
        sta $0301
        lda $0300
        cmp #$5a
        bne f1
        lda $0301
        cmp #$a5
        beq t2
f1:     lda #1
        jmp fail

; --- 2: 64 RAM-Baenke ueber DDRB (Verfahren von DolphinDos26) ------------
t2:     ldx #0
@wr:    stx PIA_PB              ; CRB Bit 2 = 0: Datenrichtungsregister
        txa
        eor #$a5
        sta $6000
        stx $7fff
        inx
        cpx #64
        bne @wr
        ldx #0
@rd:    stx PIA_PB
        txa
        eor #$a5
        cmp $6000
        bne f2
        cmp $4000               ; Spiegel von $6000
        bne f2
        cpx $7fff
        bne f2
        inx
        cpx #64
        bne @rd
        beq t3
f2:     lda #2
        jmp fail

; --- 3: RAM-Bank ueber ORB, Port B zuruecklesen ---------------------------
t3:     lda #$3f
        sta PIA_PB              ; DDRB = $3F
        lda #4
        sta PIA_CRB             ; ab jetzt ORB
        lda #$3f
        sta PIA_PB              ; physische Bank 63 = logische 0
        lda $6000
        cmp #$a5
        bne f3
        lda #0
        sta PIA_PB              ; physische Bank 0 = logische 63
        lda $6000
        cmp #$9a
        bne f3
        lda PIA_PB
        cmp #$c0                ; PB6/PB7 Eingang = 1
        beq t4
f3:     lda #3
        jmp fail

; --- 4: ROM-Bereiche, ROM ist schreibgeschuetzt ---------------------------
t4:     lda $2000
        cmp #$12
        bne f4
        lda $8000
        cmp #$34
        bne f4
        lda $a000
        cmp #$56
        bne f4
        lda #$ff
        sta $2000
        sta $8000
        lda $2000
        cmp #$12
        bne f4
        lda $8000
        cmp #$34
        beq t5
f4:     lda #4
        jmp fail

; --- 5: Port A, CA2, CA1 --------------------------------------------------
t5:     lda #$ff
        sta PIA_PA              ; DDRA = $FF
        lda #4
        sta PIA_CRA
        lda #$5a
        sta PIA_PA              ; Ausgabe $5A
        ldx #20
@w:     dex
        bne @w
        lda PIA_PA              ; Ausgaenge zuruecklesen
        cmp #$5a
        bne f5
        lda #0
        sta PIA_CRA
        sta PIA_PA              ; DDRA = 0
        lda #$34
        sta PIA_CRA             ; CA2 = 0
        ldx #20
@w2:    dex
        bne @w2
        lda PIA_PA
        sta $10                 ; Wert der Gegenstelle
        lda #$3c
        sta PIA_CRA             ; CA2 = 1
@ca1:   bit PIA_CRA             ; auf die fallende Flanke an CA1 warten
        bpl @ca1
        lda PIA_PA              ; loescht das Flag
        bit PIA_CRA
        bpl t6j
f5:     lda #5
        jmp fail
t6j:    jmp t6

; --- 6: the VIA mirrors above $2000 are hidden (MBA15): ROM and RAM there ---
t6:     lda $3800               ; VIA 1 on a stock 1541, the bank's ROM here
        cmp #$78
        bne f6
        lda #$c3
        sta $5c00               ; VIA 2 on a stock 1541; here the PIA's range (RS = 0)
        lda #$99
        sta $7c00               ; VIA 2 mirror on a stock 1541, RAM here
        lda $7c00
        cmp #$99
        beq t7
f6:     lda #6
        jmp fail

; --- 7: VIA 1 port A on the cable (SpeedDOS) --------------------------------
t7:     lda #0
        sta $1803               ; DDRA = 0
        lda $1801
        cmp $10                 ; the same counterpart the PIA saw
        beq ok
        lda #7
        jmp fail
ok:
        lda #$aa
        sta $00

; --- Bankumschaltung ------------------------------------------------------
        lda #$55
        sta $01                 ; Marke fuer die Testbench: ab hier laeuft die Zeit
        lda $10
        cmp #$c4
        beq legacy
        ldx #0
@f:     lda str2,x              ; "2@RNROM" in den Befehlspuffer schreiben
        sta CMDBUF,x
        inx
        cpx #7
        bne @f
        lda $10
        cmp #$c5                ; $C5: Puffer nicht loeschen (Ersatzzeit T_FALLBACK)
        beq hang
        ldy #2                  ; der Befehl "laeuft" noch etwa 2,5 ms ...
        ldx #0
@d:     dex
        bne @d
        dey
        bne @d
        lda #0                  ; ... dann loescht das DOS den Puffer: erst jetzt
        sta CMDBUF              ; darf die Umschaltung beginnen
hang:   jmp hang

legacy: ldx #6                  ; "3@RNROM" von hinten ablegen ...
@l:     lda str3,x
        sta CMDBUF,x
        dex
        bpl @l
        ldy #$29                ; ... und den Puffer wie das DOS loeschen
        lda #0
@c:     sta CMDBUF,y
        dey
        bpl @c
        jmp hang

fail:   sta $00
        jmp hang

irq:    rti

str2:   .byte "2@RNROM"
str3:   .byte "3@RNROM"

.segment "VECTORS"
        .word hang
        .word reset
        .word irq
