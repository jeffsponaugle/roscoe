# skew_sens.py - how the backplane timing model's results move with the slot clock skew and the
# assumed CPLD minimum delays (8 slots, LVT bus, the recommended DRAM drive). BackplaneTiming.md
# Section 9 tables the skew runs. Run: python skew_sens.py (it imports bp_timing.py from its own folder).
import sys
sys.dont_write_bytecode = True    # importing bp_timing would otherwise leave a __pycache__ folder here
import bp_timing as m

def show(tag):
    ln = m.line(8)
    for case in m.CASES:
        w = m.combine(case, 'LVT', ln)
        z = w['dram'][('-6 EDO (KM44C16104B)', 'LVT split, muxes on bus')]
        c = z['comb'] if z['comb']['tasr'] >= 0 else z['safe']
        bt = z['beat']
        sw = w.get('sram_wr', dict(N=0, hold=-99.0, wp=-99.0))   # N 0: no window length works
        print('%-22s %s: SRAM rd %d (%+.1f) wr %d (hold %+.1f, tWP %+.1f) 1-clk beat %+.1f hold %+.1f | '
              'DRAM %s rd %d (%+.1f, tASR %+.1f) wr %d beat %d (setup %+.1f, hold %+.1f)' %
              (tag, case['name'], w['sram_rd_N'], w['sram_rd_margin'][w['sram_rd_N']], sw['N'],
               sw['hold'], sw['wp'], w['beat1_card'], w['beat_hold'],
               'comb' if c is z['comb'] else 'safe', c['N'], c['margin'], c['tasr'], c['write'], bt['P'],
               bt['setup'], bt['hold']))

for sk in (0.5, 1.0, 1.5, 2.0, 2.5):
    m.SKEW = sk
    show('skew +-%.1f' % sk)
m.SKEW = 0.5
for mn in (1.0, 0.0):
    m.CPLD['tco_min'] = m.CPLD['tpd_min'] = mn
    m.SEL_NEG_MIN = m.BUF_MIN + m.WIRE_MIN + m.PIN2PIN_MIN + m.BUF_MIN + m.RAD_FLIGHT_MIN + m.CPLD['tpd_min'] + m.BUF_MIN
    show('CPLD min %.1f' % mn)
