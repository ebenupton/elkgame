; display.s -- the next field's display parameters, from wx and wy (docs/DESIGN.md,
; "Screen geometry and memory" and "Horizontal fine scroll: the lead-in"), and the
; ring-address helpers.  Fixed length: run in the fixed work below the window (frame.s).
;
; Horizontally: t = (WIN_C - wx) & 7 characters of lead-in, and a screen start at the
; 8-character (64-byte) aligned column cb = wx - WIN_C + t: each window line starts in
; a 40-column mode and falls t characters behind, so that screen character WIN_C (16)
; shows map column wx.  Vertically: f = ((Y0 - wy) & 7) / 2 rows of 10-line text mode
; (MODE 6, MODE 3 on line 0) at the top push the rows below down by 2f lines.  There are
; always three rows above the window's first (f band rows and 3 - f MODE 4 rows: 10f +
; 8 (3 - f) + (wy & 7) = Y0 = 30), each 320 bytes (40 columns), so the screen start is
; the window's first row less 960.
	.if	Y0 < 16
ABOVE = 320			; one row above the window (Y0 = 8, wy a multiple of 8)
	.elseif	Y0 < 24
ABOVE = 640			; two rows above the window (Y0 = 16, wy a multiple of 8)
	.else
ABOVE = 960
	.endif
	.segment "CODE"
	.if	PF
; (The playfield bank: the host keeps pa0, the ring address of the window's first cell; the first fetched
; cell is 8 (WIN_C - t) bytes before it, round the ring.)
setup_frame:
	lda	wx
	and	#7
	tax
	lda	T_BY_X,x
	sta	tv
	lda	pa0
	sec
	sbc	CB8_BY_X,x
	sta	tmp
	lda	pa0+1
	sbc	#0
	tay
	lda	WRAPHI,y
	sta	tmp+1
	lda	#Y0
	sec
	sbc	wy
	and	#7
	lsr	a
	tax
	lda	TOPMODE,x
	sta	topmode
	lda	TOP2,x
	sta	ftop+1
	lda	W9TAB,x
	sta	fw9+1
	lda	W19TAB,x
	sta	fw19+1
	lda	tmp
	ldy	tmp+1
	.else
setup_frame:
	; t = (WIN_C - wx) & 7: the lead-in
	lda	wx
	and	#7
	tax
	lda	T_BY_X,x
	sta	tv
	; cb = wx - WIN_C + t (mod 2560); cb8 = 8 cb
	lda	wx
	sec
	sbc	#WIN_C
	sta	cb8
	lda	wx+1
	sbc	#0
	sta	cb8+1
	lda	cb8
	clc
	adc	tv
	sta	cb8
	lda	cb8+1
	adc	#0
	tax
	lda	MAPHI,x
	sta	cb8+1
	asl	cb8
	rol	cb8+1
	asl	cb8
	rol	cb8+1
	asl	cb8
	rol	cb8+1
	; f = ((Y0 - wy) & 7) >> 1: the mode of line 0 (the lock's), the band's from line 0,
	; S + 3 us (ftop), and lines 9 and 19's writes (the band's end, or no change)
	lda	#Y0
	sec
	sbc	wy
	and	#7
	lsr	a
	tax
	lda	TOPMODE,x
	sta	topmode
	lda	TOP2,x
	sta	ftop+1
	lda	W9TAB,x
	sta	fw9+1
	lda	W19TAB,x
	sta	fw19+1
	; the window's first row: wy >> 3
	lda	wy+1
	sta	tmp+1
	lda	wy
	lsr	tmp+1
	ror	a
	lsr	tmp+1
	ror	a
	lsr	tmp+1
	ror	a
	sta	tmp			; low; tmp+1 = high (0 or 1)
	jsr	rowaddr			; A:Y = &3000 + (576 row + cb8) mod &5000 (Y high)
	.endif
	; the screen start = that - 960 (>= &2C40: no wrap, and above &0800)
	sec
	sbc	#<(ABOVE + RTCSTART * 4160)	; (RTCSTART: and the thirteen MODE 4 rows of lines 0-103)
	sta	tmp
	tya
	sbc	#>(ABOVE + RTCSTART * 4160)
	sta	tmp+1
	; &FE02 = (start >> 1) & &E0, &FE03 = (start >> 9) & &3F
	lsr	a
	sta	fe03v
	lda	tmp
	ror	a
	and	#$E0
	sta	fe02v
	; the lead-in, by wx & 7: the palette line's variant and the window's, the blip's
	; mode value and the lead-in mode value
	lda	wx
	and	#7
	tax
	bit	tv			; (4 cycles, 3 bytes: the fixed work's length and layout kept)
	lda	VSP_BY_X,x
	sta	VVECP
	lda	VSPH_BY_X,x
	sta	VVECP+1
	lda	VS2_BY_X,x		; the window's variant (its set shares VX's page)
	sta	VJ
	lda	#>VX
	sta	VJ+1
	lda	VA_BY_X,x		; the blip in the window
	sta	vav
	lda	VC_BY_X,x		; the lead-in mode (the palette line's sty, the gadgets)
	sta	vcv
	sta	vcA+1
	sta	vcB+1
	rts

	.if	.not PF
; ---- rowaddr: A:Y <- &3000 + (576 * row + cb8) mod &5000 (Y high, ra low), row in
; tmp (low), tmp+1 (0 or 1).  Keeps X.  Both paths take the same time.
rowaddr:
	ldy	tmp
	lda	tmp+1
	bne	@hi
	lda	R576L,y
	clc
	adc	cb8
	sta	ra
	lda	R576H,y
	jmp	@sum
@hi:	nop				; (balances the jmp)
	lda	R576LT,y
	clc
	adc	cb8
	sta	ra
	lda	R576HT,y
@sum:	adc	cb8+1
	tay
	lda	RINGHI,y
	tay
	lda	ra
	rts

	.endif
; ---- ula_apply: the screen start and line 0's mode, for the next field ---------------
; Its three writes fall on line 311, below the displayed lines, so they take no video
; slot and the new screen start applies from the next field's line 0.
ula_apply:
	lda	fe02v
	sta	ULA_SA_L
	lda	fe03v
	sta	ULA_SA_H
	.if	RTCSTART
	lda	#M4			; (lines 0-103; frame_irq writes the top mode)
	.else
	lda	topmode
	.endif
	sta	ULA_MODE
	.if	PF
	jmp	frame_tail		; (the playfield bank: frame_irq's last step; its start-up writes these itself)
	.else
	rts
	.endif

	.if	.not PF
; ---- addrow: A:Y <- &3000 + (576 yt + ra) mod &5000 (Y high), yt 0..319 (yt, yt_hi),
; ra < &5000.  Both paths take the same time and neither touches main RAM (no stack
; use): a 1 MHz access's length depends on its cycle's phase, which would differ
; between the paths.
addrow:
	ldy	yt
	lda	yt_hi
	bne	@hi
	lda	R576L,y
	clc
	adc	ra
	sta	art
	lda	R576H,y
	jmp	@s
@hi:	nop				; (balances the jmp)
	lda	R576LT,y
	clc
	adc	ra
	sta	art
	lda	R576HT,y
@s:	adc	ra+1
	tay
	lda	RINGHI,y
	tay
	lda	art
	rts
	.endif
