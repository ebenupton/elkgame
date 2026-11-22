; pfvars.s -- the engine's variables in the playfield bank's build (PF=1): only what the display code uses,
; and what the host hands it each field (wx, wy, pa0, cin0, cout0, hrow).
	.segment "VARS"
VVECP:	.res	2			; the palette line's lead-in variant
	NOWRAP	VVECP
k0:	.res	1			; the line after the first window line, within its row
VRET:	.res	2			; loop 2: the next line's block (set by each block)
VJ:	.res	2			; loop 2: the gadgets' jump: this field's variant, or VX
	NOWRAP	VRET
	NOWRAP	VJ
vav:	.res	1			; the blip's mode value (X through loop 2)
rows:	.res	1			; line-7 blocks until the exit is armed
hkprev:	.res	1			; the block (8 parity + line) whose hook the exit patched last field
cin0:	.res	2			; (host) the entering and leaving cells of the row of the window's first line
cout0:	.res	2
vcv:	.res	1			; the lead-in mode value (the palette line)
tv:	.res	1			; t, the lead-in in characters
topmode: .res	1			; the mode of lines 0 and 1
fe02v:	.res	1			; the screen start registers' values
fe03v:	.res	1
bank:	.res	1			; this bank's number
wx:	.res	1			; (host) the window's map column: its low three bits are the lead-in
wy:	.res	1			; (host) its scanline: bits 0-2 the line in the row, bit 3 the row's parity
pa0:	.res	2			; (host) the ring address of the window's first cell
fpar:	.res	1			; the field: 1 = the 313-line one
sched:	.res	1			; the lead-in schedule: 0 the FPGA ULA's, 8 the real ULA's
tmp:	.res	2
tmp2:	.res	1
