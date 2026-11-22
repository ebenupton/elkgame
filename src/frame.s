; frame.s -- the bottom of the frame: everything between the window's last line and
; the next field's raster lock (docs/DESIGN.md, "The bottom of the frame").
;
; Entered from the window's exit block (VX), which leaves MODE 4 from line 200: a
; graphics mode, so display end comes at line 255, and a 40-column one, so main RAM is
; uncontended.  In order:
;   variable length (must end before line 255):
;     the field parity, the schedule keys, the keyboard (kbd.s), the trajectory
;     (logic.s), the vertical step's plan (notch.s: vstep); then a poll for display
;     end, which absorbs the variation;
;   fixed length (calibrated in cal.inc, every path padded to the same time):
;     the vertical step's stores (notch.s: nstore, a step or not); the column step's
;     edge rows (colop.s) -- for a commit, for the behind field of a 2-column step, or
;     a pad for an idle field; spare time (CAL_SPARE, 676 cycles); the next field's
;     display parameters (display.s: setup_frame, then ula_apply, whose writes fall on
;     line 311); and a counted delay (frame_tail) to the lock read in line 0.
; (The strip for the next field is built above its window: raster.s, strip.s.)
; The lock read's position still varies by about 21 us from field to field (the fixed
; work's 1 MHz accesses take 2 or 3 cycles by phase, and the display-end poll has its
; own granularity); the lock absorbs that.
; The "bit ULA_STAT" reads are markers: harmless status reads whose raster positions
; the emulator's I/O log records (the soak finds the variable work's end by them).
	.segment "CODE"
	.if	PF
; The playfield bank (PF=1, port/pf): the host's display-end interrupt pages the bank and calls its pf_frame,
; which calls frame_irq: the bank's fixed-length slot (its JSR and RTS included: all the time there is
; between the interrupt and the lock), the next field's display parameters, the delay to the lock
; (frame_tail's own version below), the window; the window's exit returns to pf_frame (work).  The lock is
; the one read in line 0 (raster.s): the bank's burns and CAL_PFREM put it at h 232-424 of the line's
; fetches (0-648).
work:	rts
frame_irq:
	lda	fpar			; the field parity alternates
	eor	#1
	sta	fpar
pfslot_j:	jsr	$FFFF		; (port/pf/mkpf.py: the bank's slot)
	jsr	setup_frame
	jmp	ula_apply		; (which goes on to frame_tail: no return, so no main-RAM access between the
					; top mode's write, just before line 0, and the lock read in it: a stack
					; access after line 0 had begun would stall as the lock read is meant to)
	.else
	.if	HOSTED
; Hosted (HOSTED=1): a game runs from the window's exit (line 200) to display end (line 255),
; whose interrupt brings it here: the host's handler clears the interrupt, pages this bank
; and calls frame_irq, which does the bottom of the frame's fixed work and the next field's
; window, and returns at the window's exit (VX's jmp work).  The variable work (keys,
; trajectory, the vertical step's plan) is not done: the host sets wx, wy and mx (= wx)
; between fields, and the plan stays the dummy page's.  The interrupt's entry takes CAL_HOST
; cycles more than the demo's poll: they come out of the spare delay.
	.if	RTCSTART
; RTCSTART: the engine is entered not at display end but at the RTC interrupt (line 99, at the
; line's start in one field and its middle in the other).  Lines 0-103 are MODE 4, black:
; thirteen rows of 320 bytes, so line 104 starts a row, as line 0 does, with the address 4,160
; bytes on (display.s starts the screen that much earlier).  frame_irq writes the top mode
; between lines 103 and 104 and goes to frame_top: the lock, the band, the window, all 104
; lines later than the display-end build's.  The window's exit returns to the host (work), which
; then calls frame_fixed for the fixed work: with no lock after it, it needs no padding.
work:	rts
frame_irq:
	lda	fpar			; the field parity alternates
	eor	#1
	sta	fpar
	.if	CAL_RPAR
	bne	:+
	.else
	beq	:+
	.endif
	DELAY	65			; (half a line: 64 cycles and the branch)
:	LDELAY	CAL_RT1
	lda	topmode
	sta	ULA_MODE
	DELAY	CAL_RT2
	lda	ULA_STAT		; marker: where the lock read is issued
	jmp	frame_top
frame_fixed:				; (without the notch's stores: the host has no plan for them)
	jmp	wk_fixed2
	.else
work:	rts
frame_irq:
	lda	fpar			; the field parity alternates
	eor	#1
	sta	fpar
	jmp	wk_fixed
	.endif
	.else
work:					; ---- variable length: must end before line 255 ----
	.endif
work_demo:
	bit	ULA_STAT		; marker: the bottom of the frame begins
	lda	fpar			; the field parity alternates
	eor	#1
	sta	fpar
	lda	bank
	ora	#$30			; clear RTC and display end; keep the bank
	sta	ULA_PAGE
	; the schedule: comma selects the FPGA ULA's lead-ins (sched = 0), full stop the
	; real ULA's (sched = 8), on the key's press
	lda	KEYS
	eor	kprev			; newly pressed
	and	KEYS
	tax
	lda	KEYS
	sta	kprev
	lda	sched
	and	SCHKEEP,x
	ora	SCHSET,x
	sta	sched
	jsr	KBD			; the keys, for the next field's logic and schedule
	.if	.not HOSTBUF
	jsr	logic			; this field's dy, and hnew: the commit two fields on
	jsr	vstep
	.endif
	bit	ULA_STAT		; marker: the variable work's end
wk_de:	lda	ULA_STAT
	and	#DE_BIT
	beq	wk_de
	; ---- fixed length from here to the lock: every path padded to the same time ----
wk_fixed:
	bit	ULA_STAT
	.if	HSLOT			; (the host's fixed-length work: CAL_HSLOT cycles exactly; the host
hslot_j:	jsr	hslot_idle	; patches the JSR's operand to its own routine, in main RAM)
	.else
	jsr	nstore			; the vertical step's stores (or the dummy page's)
	.endif
wk_fixed2:
	.if	HOSTBUF			; (hosted buffer: the strip and the window's steps are the host's: none of
	DELAY	CAL_HB			; the engine's own commits, their edge rows or their behind fields)
	.else
	lda	cnext
	bne	:+			; (a jmp: a long branch here would cross a page in some layouts)
	jmp	wk_noc
:	; a commit (shown next field): the ahead column's edge rows now; the strip will
	; store its window lines ahead of the beam
	ldx	#1
	and	#$80
	beq	:+
	ldx	#$FF
	DELAY	CAL_CM			; (the two directions' edge rows differ in length: each
	jmp	:++			; is padded so that both paths take the same time)
:	nop
	DELAY	CAL_CP
:	stx	cdir
	lda	#1
	sta	cen
	sta	ctb
	sta	smode
	jsr	colop			; (leaves sxin, sxout)
	jsr	mx_step
	lda	cnext			; the window shown moves
	clc
	adc	wx
	sta	wx
	lda	cnext
	and	#$80
	beq	:+
	lda	#$FF
:	adc	wx+1
	tax
	lda	MAPHI,x
	sta	wx+1
	lda	wy
	clc
	adc	#1
	and	#7
	sta	k0
	jmp	wk_pl
wk_noc:	ldx	cnext2			; a 2-column commit the field after next?
	lda	BEH,x
	bne	wk_beh
	lda	#0			; idle: no edge rows, no strip; the same time
	.if	HOSTBUF			; (hosted buffer: the strip is the host's -- its slot, just run,
	bit	smode			; has set smode for this field: so only the same bytes and time)
	.else
	sta	smode
	.endif
	.if	.not (RTCSTART .or HSLOT)
	LDELAY	CAL_NOC1 - HOSTED * CAL_HOST2	; (hosted: the host's handler does more before frame_irq)
	LDELAY	CAL_NOC2 - (Y0 < 16) * 960	; (less the strip build, when it is done here)
	LDELAY	CAL_NOC3
	LDELAY	CAL_NOC
	.endif
	jmp	wk_pl
wk_beh:	sta	cdir			; the behind field of a 2-column step: its first column's
					; edge rows (hidden lines only), and a strip behind the beam
	bmi	:+			; (going right is the shorter: pad it)
	DELAY	CAL_BP
:
	lda	#1
	sta	cen
	lda	#0
	sta	ctb
	lda	#2
	sta	smode
	jsr	colop
	jsr	mx_step
	lda	wy
	and	#7
	sta	k0
	LDELAY	CAL_BEH
	.endif
wk_pl:	bit	ULA_STAT		; marker
	.if	.not HOSTBUF
	lda	cnext2
	sta	cnext
	lda	hnew
	sta	cnext2
	.endif
	.if	.not RTCSTART
	LDELAY	CAL_SPARE - HOSTED * CAL_HOST	; spare time, kept as a delay so that the lock read
					; stays where it is (free for a game's fixed-length work)
	.endif
	bit	ULA_STAT		; marker
	.if	Y0 < 16			; (the strip for the next field's window: no room above it)
	jsr	build
	.endif
	jsr	setup_frame
	jsr	ula_apply
	.if	RTCSTART
	rts
	.else
	jmp	frame_tail
	.endif

	.if	HSLOT .and (Y0 < 16)
; ---- htop_idle: the host's slot above the window, when the host has not taken it ----------
CAL_HTOP = CAL_TA + CAL_TB + CAL_TC + 954 - (30 - Y0) * 128
htop_idle:
	LDELAY	CAL_HTOP - 12
	rts
	.endif
	.if	HSLOT .and (Y0 >= 24)
; ---- the host's three slots above the window, when the host has not taken them -----------
hta_idle:
	LDELAY	CAL_TA - 12
	rts
htb_idle:
	LDELAY	CAL_TB - 12
	rts
htc_idle:
	LDELAY	CAL_TC - (30 - Y0) * 128 - 12
	rts
	.endif
	.if	HSLOT
; ---- hslot_idle: the host's slot when the host has not taken it: CAL_HSLOT cycles ------
hslot_idle:
	LDELAY	1296
	LDELAY	1296
	LDELAY	1296
	.if	CAL_HSLOT - 12 - 3 * 1296 > 1296
	LDELAY	1296
	LDELAY	CAL_HSLOT - 12 - 4 * 1296
	.else
	LDELAY	CAL_HSLOT - 12 - 3 * 1296
	.endif
	rts
	.endif

	.if	.not HOSTBUF
; ---- mx_step: mx += cdir (mod 2560) --------------------------------------------------
mx_step:
	lda	cdir
	clc
	adc	mx
	sta	mx
	lda	cdir
	and	#$80
	beq	:+
	lda	#$FF
:	adc	mx+1
	tax
	lda	MAPHI,x
	sta	mx+1
	rts

	.endif

	.endif
; ---- the delay to the lock -----------------------------------------------------------
; Counts to the next field's line 0: (312 + F) lines from frame_top, F = fpar = 1 in the
; 313-line field, less what the fixed-length work has spent.  Each pass of taild is 64
; cycles (63 the last); fpar adds two, one line.  The lock read then lands at h 152-488
; of line 0 (soak), inside its fetches.
	.segment "TAILS"
	.if	PF
; (The playfield bank: no pass in the 312-line field, so that the bank's slot has the time; a line more, 128
; cycles, in the 313-line one.  CAL_PFREM trims the lock read's place by cycles; the slot's burns place it
; by microseconds: port/pf/pf.6502.)
frame_tail:
	bit	ULA_STAT		; marker
	lda	fpar
	beq	ft_short			; (3 cycles taken, 2 and the delay's 129 not: 128 more)
	DELAY	129
ft_short:	DELAY	CAL_PFREM
	lda	ULA_STAT		; marker: the last status read before the lock read
	jmp	frame_top
	.else
frame_tail:
	bit	ULA_STAT		; marker
	lda	fpar
	asl	a
	clc
	adc	#CAL_N64
	tax
taild:	DELAY	59
	dex
	bne	taild
	DELAY	CAL_REM
	lda	ULA_STAT		; marker: the last status read before the lock read, which
	jmp	frame_top		; the soak takes as the lock read's position
	.endif

	.assert	>boot_sync = >*, error, "the tails must sit in one page"
