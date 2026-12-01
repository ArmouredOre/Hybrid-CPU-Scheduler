#!/usr/bin/env python3
# usage (unplugged): python3 energy.py <command> [args...]
import glob, subprocess, sys, time
bat = next(d for d in glob.glob('/sys/class/power_supply/*') if open(d + '/type').read().strip() == 'Battery')
rd = lambda f: int(open(f'{bat}/{f}').read())
watts = lambda: abs(rd('voltage_now') * rd('current_now')) / 1e12
if open(f'{bat}/status').read().strip() != 'Discharging':
    sys.exit('Unplug the charger first: battery is not discharging.')
p = subprocess.Popen(sys.argv[1:], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
t0, s = time.time(), []
while p.poll() is None:
    s.append(watts()); time.sleep(0.5)
dt = time.time() - t0
avg = sum(s or [watts()]) / len(s or [1])
print(f'time {dt:.1f} s | avg power {avg:.2f} W | energy {avg * dt:.1f} J | samples {len(s)}')
