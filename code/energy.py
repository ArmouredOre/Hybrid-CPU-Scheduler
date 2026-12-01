#!/usr/bin/env python3
# Measure average power and energy of a command from the battery (run UNPLUGGED).
# usage: python3 energy.py <command> [args...]     e.g. python3 energy.py sleep 60
import glob, subprocess, sys, time

bat = next(d for d in glob.glob('/sys/class/power_supply/*') if open(d + '/type').read().strip() == 'Battery')
rd = lambda f: int(open(f'{bat}/{f}').read())
watts = lambda: abs(rd('voltage_now') * rd('current_now')) / 1e12  # uV * uA -> W

if open(f'{bat}/status').read().strip() != 'Discharging':
    sys.exit('Unplug the charger first: battery is not discharging.')

p = subprocess.Popen(sys.argv[1:])
t0, samples = time.time(), []
while p.poll() is None:
    samples.append(watts())
    time.sleep(0.5)  # ponytail: fixed 0.5 s sampling; match it to the driver's real update rate
dt = time.time() - t0
avg = sum(samples or [watts()]) / len(samples or [1])
print(f'time {dt:.1f} s | avg power {avg:.2f} W | energy {avg * dt:.1f} J | samples {len(samples)}')
