# bp_timing.py - Roscoe backplane: timing model for the memory-card cycles and DMA (exploration, 6 Dec 2026)
# The write-up is docs/BackplaneTiming.md; its figures come from this script's output.
#
# Run it with any Python 3 (standard library only):
#   python bp_timing.py           every case: 8 and 4 slots, LVT and LVC drivers, both SIMMs, all four DRAM drives
#   python bp_timing.py summary   the figures behind the doc's Section 1 tables: 8 and 4 slots, LVT
#   python bp_timing.py dma       DMA transfers and turns (the doc's Section 10): 8 and 4 slots, LVT
# skew_sens.py, next to this file, reruns the model at other clock skews and CPLD minimum delays.
#
# Worst-case, data-sheet style, built the way V4's roscoe_timing.xdc is: maxima for every part, buffer
# delays = the 50 pF maximum plus the whole edge at the real load at the drive the sheet guarantees.
# Times are ns. t = 0 is the rising CPU clock edge that starts S0, at the 68030's CLK pin.
# Edges: R(k) = kT; F(k) = kT + T/2 + d, where d is the duty-cycle error (45-55 %: |d| <= 0.05 T).
# Every check is run at d = -0.05T and at d = +0.05T. A card's schedule is fixed, so every card edge it
# uses is chosen to work at both corners ("joint"), and the fixed window length N must work at both.
import math

# ---------------------------------------------------------------- 68030, 1991 data sheet pp. 37-40
GRADE = {
    '20': dict(t6=25.0, t9=20.0, t12=20.0, t18=25.0, t23=25.0, t25=10.0, t27=4.0, t30=12.0,
               t47a=4.0, t60=4.0, t61=12.0),
    '25': dict(t6=20.0, t9=18.0, t12=18.0, t18=20.0, t23=20.0, t25=7.0, t27=2.0, t30=8.0,
               t47a=2.0, t60=2.0, t61=8.0),
}
T30_33 = 6.0          # the 33 MHz grade's data-in hold, for the burst hold check

# ---------------------------------------------------------------- the CPU card (V4's FPGA and buffers)
LVC541 = 5.1          # 74LVC541A (U_IN1-6, card receivers), max at 50 pF
LVC244 = 5.9          # 74LVC244A (U_CPU: DSACK, STERM, CBACK)
BUF_MIN = 1.0         # every LVC/LVT buffer's minimum
WIRE, WIRE_MIN = 1.0, 0.2
PIN2PIN, PIN2PIN_MIN = 9.4, 3.0   # FPGA pin to pin, combinational (V4: AS to the card selects); min assumed
FPGA = {  # clock pin -> output pin (reg = fabric flop + AS cut, as V4's selects; iob = IOB flop, as DSACK)
    False: dict(reg=12.0, iob=10.5, omin=4.0, in_req=+1.0, dec_req=-1.7, in_hold=3.0),   # no MMCM (V4 at 16 MHz)
    True:  dict(reg=7.5,  iob=6.0,  omin=1.0, in_req=-3.5, dec_req=-6.2, in_hold=0.0),   # MMCM deskew (needed above 16 MHz)
}
# in_req: an input must be at the FPGA pin by (FPGA clock edge + in_req): 4.5 ns insertion without the
# MMCM, minus about 3.5 ns of input buffer, one LUT, routing and setup.
# dec_req: the same for an input that feeds the decode into the R1 registers, as AS and the address do in V4.
# V4's AS -> R1 path met R1 with +1.34 ns at 16 MHz without the MMCM (Roscoe_FPGA_Redesign.md 16): that leaves
# 1.7 ns for the path, net of the clock's insertion delay, and the MMCM takes the 4.5 ns insertion away.
# in_hold: an input must stay at its pin until (FPGA clock edge + in_hold): without the MMCM, the insertion
# delay less about 1.5 ns of minimum input path; with it, about 0. An estimate.
C_CPUBUS = 70.0       # the CPU card's local data bus (V4's estimate); the local address bus is taken as the same

# ---------------------------------------------------------------- driver families on the backplane
FAM = {
    'LVT': dict(xcvr=4.0, buf=4.0, ten=5.5, tdis=5.5, isrc=32.0, isnk=64.0, vtop=3.6),
    'LVC': dict(xcvr=6.3, buf=5.1, ten=8.5, tdis=7.5, isrc=24.0, isnk=24.0, vtop=3.6),
}
VIH, VIL = 2.0, 0.8   # TTL levels on the bus and at the 68030

def edge(f, c, vih=VIH):
    """The whole edge at load c (pF) at the guaranteed drive: the worse of rise and fall."""
    return max(c * vih / f['isrc'], c * (f['vtop'] - VIL) / f['isnk'])

def local(f, c, part='xcvr'):
    return f[part] + edge(f, c)

# ---------------------------------------------------------------- the backplane line
def line(nslots, cslot=12.0, pitch=20.32, z0=50.0, tpd0=7.0):
    L = (nslots - 1) * pitch                 # slot 0 to the last slot, mm
    c0 = tpd0 / z0                           # pF/mm (ps/mm over ohms)
    cd = cslot / pitch                       # the cards' load, spread along the line
    k = math.sqrt(1 + cd / c0)
    return dict(n=nslots, cslot=cslot, L=L, zl=z0 / k, tpdl=tpd0 * k, flight=tpd0 * k * L / 1000.0,
                ctot=nslots * cslot + c0 * L)

def bus(f, ln, part='xcvr'):
    """Driver input to the far slot settled: 50 pF max + whole edge at the line's load + loaded flight."""
    return f[part] + edge(f, ln['ctot']) + ln['flight']

RAD_FLIGHT, RAD_FLIGHT_MIN = 1.4, 0.3   # radial lines (SEL*, BCLK): to slot 7 / slot 1, plus card trace

# ---------------------------------------------------------------- the cards
SKEW = 0.5            # each slot's BCLK against the 68030's CLK (see the budget)
CPLD = dict(tpd=10.0, tco=7.0, tsu=7.0, tpd_min=2.0, tco_min=2.0)   # ATF1504AS/1508AS -10, fast slew; mins assumed
SRAM = dict(taa=12.0, tace=12.0, toe=6.0, toh=3.0, twp=8.0, tdw=6.0, tdh=0.0)   # R1RP0416D-12
C_SRAM_ADDR = 70.0    # a card address line to 8 SRAMs
SIMM = {
    '-70 FPM (TMS417400A)': dict(trac=70.0, tcac=18.0, taa=35.0, trah=10.0, tdh=15.0, tcas=18.0, twch=15.0,
                                 trp=50.0, tras=70.0, trsh=18.0, edo=False, tdoh=0.0, tcp=10.0, tcpa=40.0),
    '-6 EDO (KM44C16104B)': dict(trac=60.0, tcac=15.0, taa=30.0, trah=10.0, tdh=10.0, tcas=10.0, twch=10.0,
                                 trp=40.0, tras=60.0, trsh=15.0, edo=True, tdoh=5.0, tcp=10.0, tcpa=35.0),
}
# Both keep their output on while CAS is low, whatever RAS does (FPM: tOFF is from CAS; KM44C16104B: "If RAS
# goes high before CAS high going, the open circuit condition of the output is achieved by CAS high going").
# AS negated (#12 min 0) -> CAS/WE rise at the DRAM card, earliest: FPGA input buffer and wire, the AS cut
# pin to pin, the select buffer, radial flight, the card's CPLD, its driver
SEL_NEG_MIN = BUF_MIN + WIRE_MIN + PIN2PIN_MIN + BUF_MIN + RAD_FLIGHT_MIN + CPLD['tpd_min'] + BUF_MIN

def lvt(c):
    """An LVT buffer into c pF at a 5 V DRAM's TTL inputs (VIH 2.4): 50 pF max + the whole edge."""
    return 4.0 + max(c * 2.4 / 32, c * 2.8 / 64)

# The DRAM card's drive to its SIMMs. 'row' = address in -> SIMM pins through the muxes, 'col' = mux
# select -> SIMM pins, rx = the receiver in front of the muxes (0 = muxes fed straight from the backplane).
DRV = [
    dict(name='V4 drivers', ras=14.2, cas=21.7, col=31.0, row=29.2, we=35.7, lsb=29.2, rx=LVC541),
    dict(name='LVT CAS+LSBs', ras=14.2, cas=lvt(142), col=31.0, row=29.2, we=35.7, lsb=lvt(198), rx=LVC541),
    dict(name='LVT, muxes on bus', ras=14.2, cas=lvt(142), col=31.0, row=29.2, we=35.7, lsb=lvt(198), rx=0.0),
    dict(name='LVT split, muxes on bus', ras=14.2, cas=lvt(71), col=31.0, row=29.2, we=35.7, lsb=lvt(99), rx=0.0),
]
C_DQ = 86.0

CASES = [
    dict(name='16 MHz', T=62.5, grade='20', mmcm=False, uclk=(1.0, 4.0)),
    dict(name='20 MHz', T=50.0, grade='20', mmcm=True,  uclk=(1.0, 4.0)),
    dict(name='25 MHz', T=40.0, grade='25', mmcm=True,  uclk=(-0.5, 0.5)),
]

# ---------------------------------------------------------------- edges
def R(k, T, d): return k * T
def F(k, T, d): return k * T + T / 2 + d
def te(e, T, d): return R(e // 2, T, d) if e % 2 == 0 else F(e // 2, T, d)   # edge index: 2k = R(k), 2k+1 = F(k)
def en(e): return ('F%d' if e % 2 else 'R%d') % (e // 2)
def rel(e, base):   # name of edge e relative to the latch F(k) at index base
    k = e // 2 - base // 2
    return ('F' if e % 2 else 'R') + ('(k)' if k == 0 else '(k%+d)' % k)
def corners(T): return (-0.05 * T, +0.05 * T)
def omin(t): return t - SKEW + CPLD['tco_min'] + BUF_MIN       # a card output: earliest change after its edge at t
def omax(t, drv): return t + SKEW + CPLD['tco'] + drv           # ... latest, settled at its load

def first_joint(T, e0, ok):
    """The first card edge (index >= e0) at which ok(t, d) holds at both duty-cycle corners."""
    e = e0
    while not all(ok(te(e, T, d), d) for d in corners(T)):
        e += 1
        if e > 60:
            raise RuntimeError('no edge')
    return e

def as_pin(case, d):
    """The 68030's AS* at the FPGA's pin, latest: #9 after F0, then U_IN and the wire."""
    T, g = case['T'], GRADE[case['grade']]
    return F(0, T, d) + g['t9'] + LVC541 + WIRE

def basics(case, f, ln, dma=None):
    """The CPU card's side of a cycle. R1 = T.
    A 68030 cycle's SEL* is the decode registered at R1, gated by the AS* pin: the 68030 may drive an address
    and then abort the cycle before AS* (MC68030UM 7.1.1), and above 16 MHz AS* reaches the FPGA too late for
    R1, so the gate can set SEL*'s leading edge. For a DMA transfer (dma = dict(addr_max=...)), R1 stands for
    E, the edge where the FPGA starts the transfer with AS* already registered, and the address is the card's."""
    T, g, fp = case['T'], GRADE[case['grade']], FPGA[case['mmcm']]
    umin, umax = case['uclk']
    R1 = T
    if dma is None:
        sel_pin = max(R1 + umax + fp['reg'], as_pin(case, +0.05 * T) + PIN2PIN)
        addr_max = g['t6'] + bus(f, ln, 'buf')
    else:
        sel_pin = R1 + umax + fp['reg']
        addr_max = dma['addr_max']
    return dict(R1=R1, sel_pin=sel_pin,
                sel_max=sel_pin + f['buf'] + RAD_FLIGHT,
                sel_reg=R1 + umax + fp['reg'] + f['buf'] + RAD_FLIGHT,
                sel_min=R1 + umin + fp['omin'] + BUF_MIN + RAD_FLIGHT_MIN,
                addr_max=addr_max,
                cpu_rx=local(f, C_CPUBUS) + WIRE, cpu_rx_min=BUF_MIN + WIRE_MIN,
                onto_bus=edge(f, ln['ctot']) + ln['flight'])

def reg_edge(case, f, ln, dma=None):
    """The card's first edge at which SEL* is registered, at both corners."""
    b = basics(case, f, ln, dma)
    return first_joint(case['T'], 2, lambda t, d: t - SKEW >= b['sel_max'] + CPLD['tsu'])

def sram_on_bus(f, b):
    """SRAM card, single read: CE and OE from SEL* through the card's CPLD; data via its 245s, settled at
    the far slot."""
    sram_out = max(b['sel_max'] + CPLD['tpd'] + SRAM['tace'], b['sel_max'] + CPLD['tpd'] + SRAM['toe'],
                   b['addr_max'] + local(f, C_SRAM_ADDR, 'buf') + SRAM['taa'])
    return max(sram_out + f['xcvr'], b['sel_max'] + CPLD['tpd'] + f['ten']) + b['onto_bus']

# ---------------------------------------------------------------- one corner (one value of d)
def corner(case, f, ln, d, e_reg):
    T, g, fp = case['T'], GRADE[case['grade']], FPGA[case['mmcm']]
    umin, umax = case['uclk']
    b = basics(case, f, ln)
    R1, sel_max, sel_min, addr_max = b['R1'], b['sel_max'], b['sel_min'], b['addr_max']
    cpu_rx, cpu_rx_min, onto_bus = b['cpu_rx'], b['cpu_rx_min'], b['onto_bus']
    r = dict(sel_max=sel_max - R1, sel_min=sel_min - R1, sel_reg=b['sel_reg'] - R1, addr_max=addr_max,
             cpu_rx=cpu_rx, bus=bus(f, ln))

    # AS* into a register at R1 (V4 does this at 16 MHz) or at F1 (for STERM at R2)
    r['as_r1'] = R1 + umin + fp['dec_req'] - as_pin(case, d)
    r['as_f1'] = F(1, T, d) + umin + fp['dec_req'] - as_pin(case, d)

    def due(m):  # read data settled at slot 0's connector, for a latch at F(m)
        return F(m, T, d) - g['t27'] - cpu_rx

    r['budget'] = {m + 1: due(m) - sel_max for m in range(1, 7)}
    r['dsack'] = (F(1, T, d) - g['t47a']) - (R1 + umax + fp['iob'] + LVC244 + WIRE)
    r['sterm'] = (R(2, T, d) - g['t60']) - (F(1, T, d) + umax + fp['iob'] + LVC244 + WIRE)
    reg_t = te(e_reg, T, d)
    r['sel_reg_m'] = reg_t - SKEW - (sel_max + CPLD['tsu'])

    # ---- SRAM card, single read
    on_bus = sram_on_bus(f, b)
    r['sram_rd'] = on_bus
    r['sram_rd_at_cpu'] = on_bus + cpu_rx - R1

    # ---- SRAM card, single write: WE timed by the card, falling at its first edge with SEL* registered,
    #      rising at F(N-1), the edge where the 68030 ends the cycle.
    wd_max = R1 + g['t23'] + bus(f, ln) + local(f, 30.0)
    def sram_wr(N):
        rise = F(N - 1, T, d)
        hold_end = rise + g['t25'] + BUF_MIN + RAD_FLIGHT_MIN + BUF_MIN
        hold = hold_end - SRAM['tdh'] - (rise + SKEW + CPLD['tco'])
        dw = (rise - SKEW + CPLD['tco_min']) - (wd_max + SRAM['tdw'])
        wp = (rise - SKEW + CPLD['tco_min']) - (reg_t + SKEW + CPLD['tco']) - SRAM['twp']
        return dict(hold=hold, dw=dw, wp=wp)
    r['sram_wr'] = sram_wr
    r['wr_spread'] = (b['sel_pin'] - R1 + bus(f, ln, 'buf') + CPLD['tpd']) - \
                     (umin + fp['omin'] + BUF_MIN + RAD_FLIGHT_MIN + CPLD['tpd_min'])

    # ---- SRAM burst beats
    beat_card = SKEW + CPLD['tco'] + 1.0 + SRAM['taa'] + f['xcvr'] + onto_bus + cpu_rx
    r['beat1_card'] = T - g['t27'] - beat_card                                   # F(k) -> F(k+1)
    r['beat_hold_min'] = -SKEW + CPLD['tco_min'] + SRAM['toh'] + BUF_MIN + RAD_FLIGHT_MIN + cpu_rx_min
    r['beat2_card'] = (F(2, T, d) - g['t27']) - (R(1, T, d) + beat_card)          # R(k+1) -> F(k+2)
    beat_fpga = umax + fp['iob'] + bus(f, ln, 'buf') + local(f, C_SRAM_ADDR, 'buf') + SRAM['taa'] + \
                f['xcvr'] + onto_bus + cpu_rx
    r['beat1_fpga'] = T - g['t27'] - beat_fpga
    r['beat2_fpga'] = 2 * T - g['t27'] - beat_fpga

    # ---- WAIT*: driven by the selected card in answer to SEL*; sampled at R(N-2) (DSACK) or F(N-2) (STERM)
    wait_pin = sel_max + CPLD['tpd'] + f['ten'] + onto_bus + LVC541 + WIRE
    r['wait_at_fpga'] = wait_pin - R1
    r['wait_async'] = next(N for N in range(3, 12) if wait_pin <= R(N - 2, T, d) + umin + fp['in_req'])
    r['wait_sync'] = next(N for N in range(3, 12) if wait_pin <= F(N - 2, T, d) + umin + fp['in_req'])
    # WAIT* release: driven high vs a pull-up
    r['wait_rel_driven'] = f['buf'] + ln['ctot'] * VIH / f['isrc'] + ln['flight']
    r['wait_rel_1k'] = 1.0 * ln['ctot'] * math.log(5.0 / 3.0)
    r['wait_rel_330'] = 0.33 * ln['ctot'] * math.log(5.0 / 3.0)

    # ---- ACK* window: (a) ACK* with the data, combinational; (b) ACK* clocked by the card at its next R
    ack_a = sel_max + CPLD['tpd'] + SRAM['tace'] + f['buf'] + onto_bus + LVC541 + WIRE
    r['ack_comb'] = next(k for k in range(1, 12) if ack_a <= R(k, T, d) + umin + fp['in_req']) + 2
    ready = sel_max + CPLD['tpd'] + SRAM['tace']
    e = math.ceil((ready + CPLD['tsu'] + SKEW) / T) * T
    ack_b = e + SKEW + CPLD['tco'] + f['buf'] + onto_bus + LVC541 + WIRE
    r['ack_clocked'] = next(k for k in range(1, 12) if ack_b <= R(k, T, d) + umin + fp['in_req']) + 2

    # ---- bus turnaround: a card stops driving after a 3-clock read; the CPU card drives the next write
    off_max = F(2, T, d) + g['t12'] + LVC541 + WIRE + PIN2PIN + f['buf'] + RAD_FLIGHT + CPLD['tpd'] + f['tdis']
    on_min = R(4, T, d) + umin + fp['omin'] + BUF_MIN
    r['turnaround'] = on_min - off_max
    return r

# ---------------------------------------------------------------- the DRAM card, both corners at once
def dram_joint(case, f, ln, s, drv, e_reg, dma=None):
    T, g = case['T'], GRADE[case['grade']]
    b = basics(case, f, ln, dma)
    ds = corners(T)
    back = f['xcvr'] + b['onto_bus'] + g['t27'] + b['cpu_rx']   # SIMM DQ settled -> must lead the latching F by this

    def latch(dq):
        m = 1
        while not all(F(m, T, d) >= dq[d] + back for d in ds):
            m += 1
        return m

    def margin(dq, m):
        return min(F(m, T, d) - dq[d] - back for d in ds)

    def access(ras_max, e_from):
        """Column switch once tRAH is met, CAS once the column has settled (tASC 0)."""
        e_c = first_joint(T, e_from, lambda t, d: omin(t) >= ras_max[d] + s['trah'])
        col = {d: omax(te(e_c, T, d), drv['col']) for d in ds}
        e_k = first_joint(T, e_c + 1, lambda t, d: omin(t) >= col[d])
        cas_max = {d: omax(te(e_k, T, d), drv['cas']) for d in ds}
        cas_min = {d: omin(te(e_k, T, d)) for d in ds}
        dq = {d: max(ras_max[d] + s['trac'], cas_max[d] + s['tcac'], col[d] + s['taa']) for d in ds}
        return dict(e_c=e_c, e_k=e_k, cas_max=cas_max, cas_min=cas_min, dq=dq, m=latch(dq))

    out = {}
    row_max = b['addr_max'] + drv['rx'] + drv['row']
    wdq = b['R1'] + g['t23'] + bus(f, ln) + local(f, C_DQ)
    we_max = b['sel_max'] + CPLD['tpd'] + drv['we']
    for style in ('comb', 'safe'):
        if style == 'comb':     # RAS straight from SEL* through the CPLD
            e_ras = None
            ras_max = {d: b['sel_max'] + CPLD['tpd'] + drv['ras'] for d in ds}
            ras_min = {d: b['sel_min'] + CPLD['tpd_min'] + BUF_MIN for d in ds}
        else:                   # RAS registered at the first edge with SEL* set up and the row settled
            e_ras = first_joint(T, e_reg, lambda t, d: omin(t) >= row_max)
            ras_max = {d: omax(te(e_ras, T, d), drv['ras']) for d in ds}
            ras_min = {d: omin(te(e_ras, T, d)) for d in ds}
        tasr = min(ras_min[d] - row_max for d in ds)
        a = access(ras_max, 2)
        N = a['m'] + 1

        # early write: WE from SEL* and R/W, data on the DQs before CAS falls; CAS and WE held low until
        # SEL* negates after the 68030 negates AS at F(N-1) (+ #12, min 0)
        def wr_ok(Nw):
            v = []
            for d in ds:
                hold_end = F(Nw - 1, T, d) + g['t25'] + BUF_MIN + RAD_FLIGHT_MIN + BUF_MIN
                rel_min = F(Nw - 1, T, d) + SEL_NEG_MIN
                v += [hold_end - (a['cas_max'][d] + s['tdh']), rel_min - a['cas_max'][d] - s['tcas'],
                      rel_min - a['cas_max'][d] - s['twch']]
            return min(v)
        Nw = next(n for n in range(3, 16) if wr_ok(n) >= 0)

        # RAS rises at the first card edge after CAS falls that meets tRAS and tRSH (the output stays on
        # while CAS is low); CAS and WE rise when SEL* negates. tRP before a back-to-back access to this
        # card (the same cycle N clocks later); a shortfall costs that access WAIT* clocks.
        e_up = first_joint(T, a['e_k'] + 1, lambda t, d: omin(t) - ras_max[d] >= s['tras'] and
                           omin(t) - a['cas_max'][d] >= s['trsh'])
        trp = min(ras_min[d] + n * T - omax(te(e_up, T, d), drv['ras']) for d in ds for n in (N, Nw)) - s['trp']
        out[style] = dict(N=N, margin=margin(a['dq'], N - 1), tasr=tasr, ras=en(e_ras) if e_ras else 'SEL*',
                          col=en(a['e_c']), cas=en(a['e_k']), up=en(e_up), e_k=a['e_k'], trp=trp,
                          b2b=0 if trp >= 0 else math.ceil(-trp / T), write=Nw,
                          tds=min(a['cas_min'][d] - wdq for d in ds),
                          twcs=min(a['cas_min'][d] - we_max for d in ds),
                          dq=a['dq'], cas_max=a['cas_max'], cas_min=a['cas_min'], e_up=e_up,
                          ras_max=ras_max, ras_min=ras_min)

    # ---- open page: a hit is CAS alone (the mux already at the column); a miss precharges first
    e_h = first_joint(T, e_reg, lambda t, d: omin(t) >= row_max)              # tASC on the new column
    dq_h = {d: max(omax(te(e_h, T, d), drv['cas']) + s['tcac'], row_max + s['taa']) for d in ds}
    m_h = latch(dq_h)
    cmp = min(te(e_reg, T, d) - SKEW for d in ds) - (b['addr_max'] + drv['rx'] + CPLD['tpd'] + CPLD['tsu'])
    ras_up = {d: omax(te(e_reg, T, d), drv['ras']) for d in ds}
    row_back = {d: max(row_max, omax(te(e_reg, T, d), drv['col'])) for d in ds}
    e_r2 = first_joint(T, e_reg + 1, lambda t, d: omin(t) >= ras_up[d] + s['trp'] and omin(t) >= row_back[d])
    a2 = access({d: omax(te(e_r2, T, d), drv['ras']) for d in ds}, e_r2 + 1)
    out['page'] = dict(hit=m_h + 1, hit_margin=margin(dq_h, m_h), cas=en(e_h), miss=a2['m'] + 1,
                       miss_margin=margin(a2['dq'], a2['m']), cmp=cmp)

    # ---- EDO bursts. The previous beat was latched at F(k) (edge index L0) and its CAS fell at edge
    #      'prev' (None: the steady state, where it fell at X - 2P). CAS rises at Y, the column LSBs step
    #      at Z (after CAS is up: EDO holds its output while CAS is high, not while it is low), CAS falls
    #      at X; the next beat is latched at F(k+P). Search every (X, Y, Z); smallest P wins.
    def beats(L0, prev):
        for P in (1, 2, 3, 4, 5):
            L1 = L0 + 2 * P
            best = None
            for X in range(L0 - 1, L1):
                lo = X - 2 * P + 1 if prev is None else prev + 1
                for Y in range(lo, X - 1):
                    for Z in range(Y + 1, X):
                        parts = {}
                        for d in ds:
                            rise = omax(te(Y, T, d), drv['cas'])
                            lsb = omax(te(Z, T, d), drv['lsb'])
                            fmin, fmax = omin(te(X, T, d)), omax(te(X, T, d), drv['cas'])
                            dq = max(fmax + s['tcac'], lsb + s['taa'], rise + s['tcpa'])
                            if prev is None:   # CAS low from X to the next rise, Y + 2P
                                low = omin(te(Y + 2 * P, T, d)) - fmax
                            else:              # the previous CAS, low from prev to Y
                                low = omin(te(Y, T, d)) - omax(te(prev, T, d), drv['cas'])
                            c = dict(setup=te(L1, T, d) - dq - back,
                                     hold=fmin + s['tdoh'] + BUF_MIN + RAD_FLIGHT_MIN + b['cpu_rx_min']
                                          - te(L0, T, d) - g['t30'],
                                     cah=omin(te(Z, T, d)) - rise,
                                     asc=fmin - lsb,
                                     cp=fmin - rise - s['tcp'],
                                     cas=low - s['tcas'])
                            for k, v in c.items():
                                parts[k] = min(parts.get(k, 1e9), v)
                        mm = min(parts.values())
                        if best is None or mm > best[0]:
                            best = (mm, X, Y, Z, parts)
            if best is not None and best[0] >= 0:    # (P = 1 has no room for rise, step and fall)
                _, X, Y, Z, parts = best
                return dict(P=P, fall=rel(X, L0), rise=rel(Y, L0), lsb=rel(Z, L0), **parts)
        return None

    out['beat'] = None
    if s['edo'] and dma is None:
        out['beat'] = beats(5, None)
        for st in ('comb', 'safe'):     # the first transition: from the single access's CAS and latch
            out[st]['beat1'] = beats(2 * (out[st]['N'] - 1) + 1, out[st]['e_k'])
    return out

# ---------------------------------------------------------------- both corners
def combine(case, fam, ln):
    T = case['T']
    f = FAM[fam]
    e_reg = reg_edge(case, f, ln)
    a = corner(case, f, ln, -0.05 * T, e_reg)
    b = corner(case, f, ln, +0.05 * T, e_reg)
    g = GRADE[case['grade']]
    w = {}
    for k in ('sel_max', 'sel_reg', 'addr_max', 'cpu_rx', 'bus', 'wait_at_fpga', 'sram_rd_at_cpu', 'wr_spread',
              'beat_hold_min'):
        w[k] = max(a[k], b[k])
    w['sel_min'] = min(a['sel_min'], b['sel_min'])
    for k in ('dsack', 'sterm', 'turnaround', 'beat1_card', 'beat2_card', 'beat1_fpga', 'beat2_fpga', 'sel_reg_m',
              'as_r1', 'as_f1'):
        w[k] = min(a[k], b[k])
    for k in ('wait_rel_driven', 'wait_rel_1k', 'wait_rel_330'):
        w[k] = a[k]
    for k in ('wait_async', 'wait_sync', 'ack_comb', 'ack_clocked'):
        w[k] = max(a[k], b[k])
    w['budget'] = {n: min(a['budget'][n], b['budget'][n]) for n in a['budget']}
    w['e_reg'] = en(e_reg)
    # SRAM read: N and margin over both corners
    def rdN(x, d):
        return first_F(x['sram_rd'] + g['t27'] + x['cpu_rx'], T, d, 1) + 1
    w['sram_rd_N'] = max(rdN(a, -0.05 * T), rdN(b, +0.05 * T))
    w['sram_rd_margin'] = {n: min(F(n - 1, T, -0.05 * T) - g['t27'] - a['cpu_rx'] - a['sram_rd'],
                                  F(n - 1, T, +0.05 * T) - g['t27'] - b['cpu_rx'] - b['sram_rd']) for n in (2, 3, 4)}
    # SRAM write
    for Nw in range(3, 9):
        ra, rb = a['sram_wr'](Nw), b['sram_wr'](Nw)
        m = {k: min(ra[k], rb[k]) for k in ra}
        if min(m.values()) >= 0:
            w['sram_wr'] = dict(N=Nw, **m)
            break
    w['beat_hold'] = w['beat_hold_min'] - g['t30']
    w['beat_hold33'] = w['beat_hold_min'] - T30_33
    w['dram'] = {(sname, drv['name']): dram_joint(case, f, ln, s, drv, e_reg)
                 for sname, s in SIMM.items() for drv in DRV}
    return w

def first_F(t_needed, T, d, kmin=1):
    k = kmin
    while F(k, T, d) < t_needed - 1e-9:
        k += 1
    return k

def fmt(x): return '%+.1f' % x

def report(slots=(8, 4), fams=('LVT', 'LVC')):
    p = print
    p('=== The backplane line (Z0 50 ohm, 7.0 ps/mm unloaded, 0.8" pitch) ===')
    for n in (4, 8):
        for cs in (12.0, 15.0):
            ln = line(n, cs)
            p('%d slots, %.0f pF/slot: %.0f mm, loaded Z %.1f ohm, %.1f ps/mm, flight %.2f ns, total %.0f pF' %
              (n, cs, ln['L'], ln['zl'], ln['tpdl'], ln['flight'], ln['ctot']))
    p('\n=== One crossing: driver input to the far slot settled (ns) ===')
    for n in (4, 8):
        ln = line(n)
        p('%d slots: LVT %.1f (edge %.1f), LVC %.1f (edge %.1f), AHCT estimate %.1f' %
          (n, bus(FAM['LVT'], ln), edge(FAM['LVT'], ln['ctot']), bus(FAM['LVC'], ln), edge(FAM['LVC'], ln['ctot']),
           9.5 + 0.057 * (ln['ctot'] - 50) + ln['flight']))
    for fam in ('LVT', 'LVC'):
        p('%s into the CPU card bus (70 pF): %.1f ns' % (fam, local(FAM[fam], C_CPUBUS)))
    for drv in DRV:
        p('DRAM drive "%s": RAS %.1f, CAS %.1f, row %.1f (+rx %.1f), col %.1f, WE %.1f, LSBs %.1f' %
          (drv['name'], drv['ras'], drv['cas'], drv['row'], drv['rx'], drv['col'], drv['we'], drv['lsb']))
    for n in slots:
        ln = line(n)
        for fam in fams:
            p('\n################ %d slots, %s ################' % (n, fam))
            for case in CASES:
                w = combine(case, fam, ln)
                p('\n--- %s (grade %s, MMCM %s, FPGA clock %s after the CPU\'s) ---' %
                  (case['name'], case['grade'], case['mmcm'], case['uclk']))
                p('SEL* at card R1+%.1f (registered alone R1+%.1f; min R1+%.1f); AS* into R1 regs %s, into F1 regs %s; '
                  'address at card %.1f; slot 0 -> CPU %.1f; bus %.1f' %
                  (w['sel_max'], w['sel_reg'], w['sel_min'], fmt(w['as_r1']), fmt(w['as_f1']), w['addr_max'],
                   w['cpu_rx'], w['bus']))
                p('Budget SEL* -> data at slot 0: ' + ', '.join('%d clk %s' % (N, fmt(v)) for N, v in sorted(w['budget'].items())))
                p('CPU card: DSACK %s, STERM %s; card registers SEL* at %s (%s)' %
                  (fmt(w['dsack']), fmt(w['sterm']), w['e_reg'], fmt(w['sel_reg_m'])))
                p('SRAM read: %d clocks; margins 2/3/4 clk: %s; data at CPU R1+%.1f' %
                  (w['sram_rd_N'], ' / '.join(fmt(w['sram_rd_margin'][n]) for n in (2, 3, 4)), w['sram_rd_at_cpu']))
                s = w['sram_wr']
                p('SRAM write: %d clocks (hold %s, tDW %s, tWP %s); WR* spread %.1f' %
                  (s['N'], fmt(s['hold']), fmt(s['dw']), fmt(s['wp']), w['wr_spread']))
                p('SRAM beats: card 1-clk %s, 2-clk %s; hold min %.1f (vs #30: %s; 33 MHz grade %s); FPGA 1-clk %s, 2-clk %s' %
                  (fmt(w['beat1_card']), fmt(w['beat2_card']), w['beat_hold_min'], fmt(w['beat_hold']), fmt(w['beat_hold33']),
                   fmt(w['beat1_fpga']), fmt(w['beat2_fpga'])))
                p('WAIT* at FPGA R1+%.1f: from %d clocks (DSACK), %d (STERM); release: driven %.1f, 1K %.1f, 330R %.1f' %
                  (w['wait_at_fpga'], w['wait_async'], w['wait_sync'], w['wait_rel_driven'], w['wait_rel_1k'], w['wait_rel_330']))
                p('ACK*: %d clocks (with the data), %d (clocked); turnaround %s' % (w['ack_comb'], w['ack_clocked'], fmt(w['turnaround'])))
                for (sname, dname), z in w['dram'].items():
                    for st in ('comb', 'safe'):
                        c = z[st]
                        p('DRAM %s | %s | %s: read %d (%s; RAS %s, col %s, CAS %s, RAS up %s; tASR %s, tRP %s, '
                          'back-to-back +%d), write %d (tDS %s, tWCS %s)' %
                          (sname, dname, st, c['N'], fmt(c['margin']), c['ras'], c['col'], c['cas'], c['up'],
                           fmt(c['tasr']), fmt(c['trp']), c['b2b'], c['write'], fmt(c['tds']), fmt(c['twcs'])))
                    pg, bt = z['page'], z['beat']
                    p('     open page: hit %d (%s, CAS %s), miss %d (%s), compare %s%s' %
                      (pg['hit'], fmt(pg['hit_margin']), pg['cas'], pg['miss'], fmt(pg['miss_margin']), fmt(pg['cmp']),
                       ('; beats %d clk (rise %s, LSBs %s, fall %s; setup %s, hold %s, tCAH* %s, tASC %s, tCP %s, tCAS %s); '
                        'bursts comb %d-%d-%d-%d, safe %d-%d-%d-%d' %
                        (bt['P'], bt['rise'], bt['lsb'], bt['fall'], fmt(bt['setup']), fmt(bt['hold']), fmt(bt['cah']),
                         fmt(bt['asc']), fmt(bt['cp']), fmt(bt['cas']),
                         z['comb']['N'], z['comb']['beat1']['P'], bt['P'], bt['P'],
                         z['safe']['N'], z['safe']['beat1']['P'], bt['P'], bt['P'])) if bt else ''))

def summary():
    """The doc's tables: 8 and 4 slots, LVT."""
    for n in (8, 4):
        ln = line(n)
        print('\n==== SUMMARY, %d slots, LVT ====' % n)
        for case in CASES:
            w = combine(case, 'LVT', ln)
            T = case['T']
            b1 = 1 if w['beat1_card'] >= 0 else 2
            print('%s: SEL* at card R1+%.1f (registered alone R1+%.1f), AS* into R1 %s / F1 %s; budget 3/2 clk %s / %s' %
                  (case['name'], w['sel_max'], w['sel_reg'], fmt(w['as_r1']), fmt(w['as_f1']),
                   fmt(w['budget'][3]), fmt(w['budget'][2])))
            print('   SRAM rd %d (%s; 3 clk %s) wr %d (hold %s, tWP %s) burst %d-%d-%d-%d (1-clk setup %s, hold %s / 33MHz %s) | '
                  'ACK* %d/%d | WAIT* at R1+%.1f, from %d/%d | SEL* reg %s | WR* spread %.1f | turnaround %s' %
                  (w['sram_rd_N'], fmt(w['sram_rd_margin'][w['sram_rd_N']]), fmt(w['sram_rd_margin'][3]),
                   w['sram_wr']['N'], fmt(w['sram_wr']['hold']), fmt(w['sram_wr']['wp']), w['sram_rd_N'], b1, b1, b1,
                   fmt(w['beat1_card']), fmt(w['beat_hold']), fmt(w['beat_hold33']),
                   w['ack_comb'], w['ack_clocked'], w['wait_at_fpga'], w['wait_async'], w['wait_sync'], w['e_reg'],
                   w['wr_spread'], fmt(w['turnaround'])))
            for dname in ('V4 drivers', 'LVT, muxes on bus', 'LVT split, muxes on bus'):
                z = w['dram'][('-6 EDO (KM44C16104B)', dname)]
                c = z['comb'] if z['comb']['tasr'] >= 0 else z['safe']
                st = 'comb' if c is z['comb'] else 'safe'
                bt, fb = z['beat'], c['beat1']
                ln_clk = c['N'] + fb['P'] + 2 * bt['P']
                print('   DRAM -6 EDO, %s: %s rd %d (%s, tASR %s, tRP %s, b2b +%d) wr %d | comb tASR %s | page hit %d miss %d | '
                      'burst %d-%d-%d-%d (rise %s, LSBs %s, fall %s; setup %s, hold %s) -> line %d clk = %.0f ns' %
                      (dname, st, c['N'], fmt(c['margin']), fmt(c['tasr']), fmt(c['trp']), c['b2b'], c['write'],
                       fmt(z['comb']['tasr']), z['page']['hit'], z['page']['miss'], c['N'], fb['P'], bt['P'], bt['P'],
                       bt['rise'], bt['lsb'], bt['fall'], fmt(bt['setup']), fmt(bt['hold']), ln_clk, ln_clk * T))
            z = w['dram'][('-70 FPM (TMS417400A)', 'LVT, muxes on bus')]
            c = z['comb'] if z['comb']['tasr'] >= 0 else z['safe']
            print('   DRAM -70 FPM, LVT, muxes on bus: %s rd %d (%s, tRP %s, b2b +%d) wr %d | page hit %d miss %d' %
                  ('comb' if c is z['comb'] else 'safe', c['N'], fmt(c['margin']), fmt(c['trp']), c['b2b'], c['write'],
                   z['page']['hit'], z['page']['miss']))
            print('   ns: SRAM read %.1f, SRAM line %.1f' % (w['sram_rd_N'] * T, (w['sram_rd_N'] + 3 * b1) * T))

# ---------------------------------------------------------------- DMA (Backplane.md 6; CPUCard.md 2.7)
# A DMA card is built like the memory cards: a -10 CPLD clocked by BCLK, LVT drivers and transceivers, and it
# uses only BCLK's rising edges. It drives A31-A0, BE0*-BE3*, R/W and AS* onto the bus; the CPU card's U_BADR1/2
# and U_BCTL (74LVTH16245, 74LVTH245) put them on the 68030's idle local bus, and U_IN1-5 read them into the
# FPGA, as they read the 68030's own. The FPGA takes AS* into one flop, the start flop: the edge where that flop
# first shows AS* low is E. The FPGA registers the decode at E and drives the target's SEL* and RD* or WR* from
# there, as from R1 in a 68030 cycle, so the target sees an ordinary cycle with E as its R1. DTACK* (U_BRSV, a
# 74LVTH244) goes low a clock before the rising edge S where the card samples it and takes any read data, and
# the FPGA negates SEL*, RD* and WR* at S. Times below are in the target's frame: R1 = E.
C_DMA_RX = 30.0       # the DMA card's own data load behind its transceivers, as the SRAM card's
AHCT541 = 9.5         # U_MEM2, a 74AHCT541 at 50 pF: BGACK* to the 68030
R_INT, C_INT = 1.0, 35.0   # kohm, pF: an INTB* line's 1K pull-up (BackplanePinout.md 7) and its radial load (estimate)
TURN = 64             # transfers in a turn (Backplane.md 6: to be settled)

def dma_in(f, ln):
    """A DMA card's output (address, AS*) at the FPGA's pin, after the card's BCLK edge: (min, max)."""
    mx = SKEW + CPLD['tco'] + bus(f, ln, 'buf') + local(f, C_CPUBUS) + WIRE + LVC541 + WIRE
    mn = -SKEW + CPLD['tco_min'] + BUF_MIN + WIRE_MIN + BUF_MIN + WIRE_MIN + BUF_MIN + WIRE_MIN
    return mn, mx

def dma_start(case, f, ln, a_rule=1):
    """The card drives the address at its edge 0 and AS* a clocks later (a = 0: together). The start flop may
    first take AS* at any edge from 'early' to 'late' (clocks after the address), so the decode needs the
    address settled by 'early'. The protocol fixes a = a_rule (1: AS* a clock after the address, at every speed);
    a_rule=None takes the smallest a that works. 'clear': the first edge after the card negates AS* at which
    the start flop surely shows it high; the FPGA ignores the flop until then. 'stream': the edge, after S, at
    which a next address driven at S (AS* kept low) has surely settled for the decode."""
    T, fp = case['T'], FPGA[case['mmcm']]
    umin, umax = case['uclk']
    mn, mx = dma_in(f, ln)
    def may(t, k): return t < k * T + umax + fp['in_hold']      # the start flop at edge k might take a change at t
    def sure(t, k): return t <= k * T + umin + fp['in_req']     # ... surely takes it
    clear = next(k for k in range(1, 9) if sure(mx, k))
    stream = next(k for k in range(clear, 9) if mx <= k * T + umin + fp['dec_req'])
    stream_addr = stream * T + umin + fp['dec_req'] - mx        # a streamed address at the decode, at S + stream
    tried = {}
    for a in (0, 1, 2):
        early = next(k for k in range(0, 9) if may(a * T + mn, k))
        late = next(k for k in range(0, 9) if sure(a * T + mx, k))
        addr = early * T + umin + fp['dec_req'] - mx
        tried[a] = dict(early=early, late=late, addr=addr,
                        hold=a * T + mn - (early * T + umax + fp['in_hold']),       # < 0: AS* may reach 'early'
                        setup=early * T + umin + fp['in_req'] - (a * T + mx))       # < 0: ... but needn't
    a = a_rule if a_rule is not None else next((a for a in (0, 1, 2) if tried[a]['addr'] >= 0), None)
    if a is None or tried[a]['addr'] < 0:
        raise RuntimeError('no start')
    x = tried[a]
    return dict(a=a, early=x['early'], late=x['late'], addr=x['addr'], clear=clear, stream=stream,
                stream_addr=stream_addr, mn=mn, mx=mx,
                as_setup=x['late'] * T + umin + fp['in_req'] - (a * T + mx), tried=tried,
                a_min=next(a for a in (0, 1, 2) if tried[a]['addr'] >= 0))

def first_R(t_needed, T, kmin=2):
    k = kmin
    while R(k, T, 0) < t_needed - 1e-9:
        k += 1
    return k

def dma(case, fam, ln, w=None):
    """One speed: when the FPGA starts a transfer, each target's transfer, DTACK*, and a turn's overhead."""
    T, g, fp = case['T'], GRADE[case['grade']], FPGA[case['mmcm']]
    umin, umax = case['uclk']
    f = FAM[fam]
    ds = corners(T)
    w = w or combine(case, fam, ln)
    st = dma_start(case, f, ln)
    R1 = T
    # read -> write: the target's drivers are off (SEL* negated at S, its CPLD, its transceiver's disable) before
    # the card's write data can come on, from on_k clocks after S
    off = umax + fp['reg'] + f['buf'] + RAD_FLIGHT + CPLD['tpd'] + f['tdis']
    on_k = next(k for k in range(0, 4) if k * T - SKEW + CPLD['tco_min'] + BUF_MIN >= off)
    # The targets see the card's address and write data straight off the bus. The address leads E by 'early'
    # to 'late' clocks in a plain transfer, and by exactly 'stream' in a streamed one (AS* kept low), so the
    # targets are checked at the fewest. A write's data goes out with its address, or on_k clocks after S when
    # a read came before, so it can lead E by on_k clocks less.
    lead = min(st['early'], st['stream'])
    d0 = R1 - lead * T                           # the address went out this many clocks before E, at the fewest
    dd = d0 + on_k * T                           # ... and a write's data
    bx = dict(addr_max=d0 + SKEW + CPLD['tco'] + bus(f, ln, 'buf'))
    b = basics(case, f, ln, bx)
    lat = local(f, C_DMA_RX) + WIRE + CPLD['tsu'] + SKEW     # the card's transceiver, its CPLD's setup, skew
    r = dict(start=st, lat=lat, sel=b['sel_max'] - R1, addr=bx['addr_max'] - R1, lead=lead, dlead=lead - on_k)

    # DTACK*: the FPGA's I/O-block flop at S - T, U_BRSV, the bussed line, the card's CPLD at S
    r['dtack'] = T - (umax + fp['iob'] + bus(f, ln, 'buf') + CPLD['tsu'] + SKEW)
    r['dtack_hold'] = umin + fp['omin'] + BUF_MIN + WIRE_MIN - SKEW
    # read data hold at S: SEL* negated by the FPGA at S, through the target's CPLD and transceiver, to the card
    r['rd_hold'] = umin + fp['omin'] + BUF_MIN + RAD_FLIGHT_MIN + CPLD['tpd_min'] + BUF_MIN + WIRE_MIN + BUF_MIN - SKEW
    # ... and if the card drives its next address at S: through the SRAM card's address buffer and tOH
    r['rd_hold_addr'] = -SKEW + CPLD['tco_min'] + BUF_MIN + WIRE_MIN + BUF_MIN + SRAM['toh'] + BUF_MIN + WIRE_MIN + \
        BUF_MIN - SKEW
    r['rd_wr'] = dict(k=on_k, margin=on_k * T - SKEW + CPLD['tco_min'] + BUF_MIN - off)
    # Streaming brings the next E closest to S: S + 'stream' (a plain transfer's comes no sooner). Read after
    # read, to another target: the first target's drivers are off before the next one's come on (its SEL* from
    # the next E, its CPLD and its transceiver, at their minimums).
    r['rd_rd'] = st['stream'] * T + (b['sel_min'] - R1) + CPLD['tpd_min'] + BUF_MIN - off
    # ... and the target sees SEL* high at the edges S + T ... S + stream*T, as between the 68030's own
    # back-to-back cycles: the negation at S sets up for S + T, and the next assertion holds past S + stream*T.
    r['sel_high'] = dict(edges=st['stream'], setup=T - (b['sel_max'] - R1) - CPLD['tsu'] - SKEW,
                         hold=(b['sel_min'] - R1) - SKEW)
    # the grant: DGNT* (I/O-block flop, U_BRSV, the bus) and SEL* (registered) set up at the card a clock later
    r['grant'] = T - max(umax + fp['iob'] + bus(f, ln, 'buf'), b['sel_max'] - R1) - CPLD['tsu'] - SKEW

    # ---- SRAM card
    on_bus = sram_on_bus(f, b)
    k = first_R(on_bus + lat, T)
    r['sram_rd'] = dict(n=k - 1, margin=k * T - on_bus - lat)
    Nw = w['sram_wr']['N']                       # the card's write window: WE rises at F(Nw-1) by its own count
    wd = dd + SKEW + CPLD['tco'] + bus(f, ln) + local(f, 30.0)     # write data at the SRAM, at its latest
    def sram_wr_hold(k):
        return min((k * T - SKEW + CPLD['tco_min'] + BUF_MIN + WIRE_MIN + BUF_MIN) - SRAM['tdh'] -
                   (F(Nw - 1, T, d) + SKEW + CPLD['tco']) for d in ds)
    k = next(k for k in range(2, 12) if sram_wr_hold(k) >= 0)
    r['sram_wr'] = dict(n=k - 1, hold=sram_wr_hold(k),
                        dw=min(F(Nw - 1, T, d) - SKEW + CPLD['tco_min'] for d in ds) - (wd + SRAM['tdw']))

    # ---- DRAM card: -6 EDO, the recommended split drive, the same RAS style as the 68030's cycles use
    drv = DRV[3]
    s = SIMM['-6 EDO (KM44C16104B)']
    zc = w['dram'][('-6 EDO (KM44C16104B)', drv['name'])]
    style = 'comb' if zc['comb']['tasr'] >= 0 else 'safe'
    z = dram_joint(case, f, ln, s, drv, reg_edge(case, f, ln, bx), bx)[style]
    back = f['xcvr'] + b['onto_bus'] + lat
    k = first_R(max(z['dq'][d] + back for d in ds), T)
    r['dram_rd'] = dict(n=k - 1, margin=min(k * T - z['dq'][d] - back for d in ds), style=style, tasr=z['tasr'])
    # early write: the card's data held to S; CAS and WE released when SEL* negates at S
    wdq = dd + SKEW + CPLD['tco'] + bus(f, ln) + local(f, C_DQ)
    def dram_wr(k):
        v = []
        for d in ds:
            hold_end = k * T - SKEW + CPLD['tco_min'] + BUF_MIN + WIRE_MIN + BUF_MIN
            rel_min = k * T + umin + fp['omin'] + BUF_MIN + RAD_FLIGHT_MIN + CPLD['tpd_min'] + BUF_MIN
            v += [hold_end - (z['cas_max'][d] + s['tdh']), rel_min - z['cas_max'][d] - s['tcas'],
                  rel_min - z['cas_max'][d] - s['twch']]
        return min(v)
    k = next(k for k in range(2, 16) if dram_wr(k) >= 0)
    r['dram_wr'] = dict(n=k - 1, margin=dram_wr(k), tds=min(z['cas_min'][d] for d in ds) - wdq)

    # ---- clocks per transfer, address to next address. Baseline: the card negates AS* at S, and drives its
    #      next address at S (a = 1) or a clock later with AS* (a = 0). Streaming: it keeps AS* low and drives
    #      the next address at S, and the FPGA starts the next transfer 'stream' clocks after S.
    gap = max(0, 1 - st['a'], st['clear'] - st['early'])
    # WAIT*: the target drives it from SEL*, as in a 68030 cycle; the FPGA takes it into DTACK*'s flop at S - T
    wait_pin = b['sel_max'] + CPLD['tpd'] + f['ten'] + b['onto_bus'] + LVC541 + WIRE
    r['wait_at_fpga'] = wait_pin - R1
    for key in ('sram_rd', 'sram_wr', 'dram_rd', 'dram_wr'):
        n = r[key]['n']
        r[key]['base'] = st['late'] + n + gap
        r[key]['stream'] = n + st['stream']
        r[key]['wait'] = R1 + (n - 1) * T + umin + fp['in_req'] - wait_pin
    r['gap'] = gap
    # tRP between two transfers to the DRAM card: RAS rises at the card's e_up after one E and falls again after
    # the next E. The closest two E's: streaming (S + 'stream') or the baseline at its earliest (S + gap + early).
    near = min(min(r[k]['n'] + st['stream'], r[k]['n'] + gap + st['early']) for k in ('dram_rd', 'dram_wr'))
    r['dram_trp'] = dict(n=near, margin=min(z['ras_min'][d] + near * T - omax(te(z['e_up'], T, d), drv['ras'])
                                            for d in ds) - s['trp'])

    # ---- a turn, on an idle bus. INTB* falls at the card's edge 0 (CPLD, radial line, U_IN7) into a 2-flop
    #      synchronizer; the arbiter registers BGACK* a clock after the second flop. BGACK* goes through U_MEM2;
    #      the 68030 takes it at the first falling edge it surely sets up for (#47A), and the FPGA must then see
    #      AS* high at two consecutive rising edges (MC68030UM Figure 7-62). It raises BUS_DIR and grants (DGNT*
    #      and SEL*) at the second; the card samples the grant a clock later and drives its first address at
    #      the edge after that.
    req = SKEW + CPLD['tco'] + RAD_FLIGHT + LVC541 + WIRE
    k1 = next(k for k in range(0, 9) if req <= k * T + umin + fp['in_req'])
    bg = k1 + 2
    bg_pin = bg * T + umax + fp['reg'] + AHCT541 + WIRE
    kf = next(k for k in range(bg, bg + 9) if all(bg_pin <= F(k, T, d) - g['t47a'] for d in ds))
    grant = kf + 2
    first = grant + 2
    # The end: the card turns its drivers off at the last S and releases INTB* a clock later; the 1K pull-up
    # takes it past 2.0 V; U_IN7; the synchronizer; the FPGA lowers BUS_DIR and releases BGACK* a clock after
    # the second flop; the 68030 takes BGACK* high at a falling edge and drives its bus a clock later (#58).
    rise = T + SKEW + CPLD['tco'] + R_INT * C_INT * math.log(5.0 / 3.0) + LVC541 + WIRE
    k2 = next(k for k in range(0, 9) if rise <= k * T + umin + fp['in_req'])
    rel_k = k2 + 2
    rel_pin = rel_k * T + umax + fp['reg'] + AHCT541 + WIRE
    kf2 = next(k for k in range(rel_k, rel_k + 9) if all(rel_pin <= F(k, T, d) - g['t47a'] for d in ds))
    back_k = kf2 + 2                             # the 68030's next S0, at the latest (after #58's clock)
    r['turn'] = dict(bgack=bg, grant=grant, first=first, end=back_k, off_bus=(bg, back_k))
    # bandwidth: TURN transfers, back to back, in one turn (baseline and streaming), against one idle bus
    for key in ('sram_rd', 'sram_wr', 'dram_rd', 'dram_wr'):
        x = r[key]
        for mode in ('base', 'stream'):
            clk = first + (TURN - 1) * x[mode] + st['late'] + x['n'] + back_k
            x[mode + '_turn'] = clk
            x[mode + '_mbs'] = TURN * 4 / (clk * T) * 1000.0
    return r

def dma_report():
    for n in (8, 4):
        ln = line(n)
        print('\n==== DMA, %d slots, LVT ====' % n)
        for case in CASES:
            T = case['T']
            w = combine(case, 'LVT', ln)
            r = dma(case, 'LVT', ln, w)
            st = r['start']
            t0 = st['tried'][0]
            print('%s: card -> FPGA pin %.1f-%.1f ns; AS* %d clk after the address (the least that works: %d); start '
                  'flop takes AS* %d-%d clk after the address (address setup %s, AS* setup %s; with AS* together: '
                  'early %d, hold %s, setup %s, address %s); ignore %d clk after S; streaming: next start S+%d '
                  '(address %s)' %
                  (case['name'], st['mn'], st['mx'], st['a'], st['a_min'], st['early'], st['late'], fmt(st['addr']),
                   fmt(st['as_setup']), t0['early'], fmt(t0['hold']), fmt(t0['setup']), fmt(t0['addr']),
                   st['clear'], st['stream'], fmt(st['stream_addr'])))
            print('   targets checked with the address out at E-%d clk and write data at E-%d clk (plain or streaming, '
                  'at the fewest); streaming: read after read %s; SEL* high at the target for %d edge(s) (setup %s, '
                  'hold %s)' % (r['lead'], r['dlead'], fmt(r['rd_rd']), r['sel_high']['edges'],
                                fmt(r['sel_high']['setup']), fmt(r['sel_high']['hold'])))
            print('   SEL* at card E+%.1f; address at target E%+.1f; DTACK* %s (hold %s); read hold %s (next address %s); '
                  'read->write data from S+%d clk (%s); grant %s; gap %d; WAIT* at FPGA E+%.1f, into DTACK* at S-1 clk: '
                  'SRAM %s, DRAM rd %s wr %s' %
                  (r['sel'], r['addr'], fmt(r['dtack']), fmt(r['dtack_hold']), fmt(r['rd_hold']),
                   fmt(r['rd_hold_addr']), r['rd_wr']['k'], fmt(r['rd_wr']['margin']), fmt(r['grant']), r['gap'],
                   r['wait_at_fpga'], fmt(r['sram_rd']['wait']), fmt(r['dram_rd']['wait']), fmt(r['dram_wr']['wait'])))
            x = r['sram_rd']
            print('   SRAM read: S = E+%d (%s); per transfer %d (streaming %d), 68030 %d; turn of %d: %d clk %.2f MB/s '
                  '(streaming %d clk %.2f MB/s)' %
                  (x['n'], fmt(x['margin']), x['base'], x['stream'], w['sram_rd_N'], TURN, x['base_turn'],
                   x['base_mbs'], x['stream_turn'], x['stream_mbs']))
            x = r['sram_wr']
            print('   SRAM write: S = E+%d (hold %s, tDW %s); per transfer %d (streaming %d), 68030 %d; turn: %d clk '
                  '%.2f MB/s (streaming %d clk %.2f MB/s)' %
                  (x['n'], fmt(x['hold']), fmt(x['dw']), x['base'], x['stream'], w['sram_wr']['N'], x['base_turn'],
                   x['base_mbs'], x['stream_turn'], x['stream_mbs']))
            zc = w['dram'][('-6 EDO (KM44C16104B)', 'LVT split, muxes on bus')]
            c = zc['comb'] if zc['comb']['tasr'] >= 0 else zc['safe']
            x = r['dram_rd']
            print('   DRAM read (%s, tASR %s): S = E+%d (%s); per transfer %d (streaming %d), 68030 %d; turn: %d clk %.2f MB/s '
                  '(streaming %d clk %.2f MB/s)' %
                  (x['style'], fmt(x['tasr']), x['n'], fmt(x['margin']), x['base'], x['stream'], c['N'],
                   x['base_turn'], x['base_mbs'], x['stream_turn'], x['stream_mbs']))
            x = r['dram_wr']
            print('   DRAM write: S = E+%d (%s, tDS %s); per transfer %d (streaming %d), 68030 %d; turn: %d clk %.2f MB/s '
                  '(streaming %d clk %.2f MB/s); tRP at the closest starts, %d clk apart: %s (68030: %s)' %
                  (x['n'], fmt(x['margin']), fmt(x['tds']), x['base'], x['stream'], c['write'], x['base_turn'],
                   x['base_mbs'], x['stream_turn'], x['stream_mbs'], r['dram_trp']['n'],
                   fmt(r['dram_trp']['margin']), fmt(c['trp'])))
            t = r['turn']
            print('   turn: BGACK* at %d, grant at %d, first address at %d clk after INTB*; 68030 back %d clk after the '
                  'last S; 68030 at its own SRAM: %.2f MB/s single, %.2f with 2-clock-beat bursts' %
                  (t['bgack'], t['grant'], t['first'], t['end'], 4 / (w['sram_rd_N'] * T) * 1000.0,
                   16 / ((w['sram_rd_N'] + 3 * 2) * T) * 1000.0))

if __name__ == '__main__':
    import sys
    if len(sys.argv) > 1 and sys.argv[1] == 'summary':
        summary()
    elif len(sys.argv) > 1 and sys.argv[1] == 'dma':
        dma_report()
    else:
        report()
        dma_report()
