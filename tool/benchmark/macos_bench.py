#!/usr/bin/env python3
"""Repeatable macOS benchmark runner for Piko release bundles and process trees.

Zero external dependencies: uses Darwin proc_pid_rusage (compiled once to a temp
helper via clang), ps, vmmap -summary, ioreg (IOAccelerator GPU stats), and
osascript (System Events window manipulation).
"""

import argparse
import os
import re
import statistics
import subprocess
import sys
import tempfile
import time

RUSAGE_C = r"""
#include <libproc.h>
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
  for (int i = 1; i < argc; i++) {
    int pid = atoi(argv[i]);
    struct rusage_info_v2 info;
    if (proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)&info) == 0) {
      printf("%d %.2f %.2f\n", pid,
             (double)info.ri_phys_footprint / 1048576.0,
             (double)info.ri_resident_size / 1048576.0);
    } else {
      printf("%d -1 -1\n", pid);
    }
  }
  return 0;
}
"""


class RusageHelper:
  def __init__(self):
    self._tmpdir = None
    self.binary = "/tmp/piko-rusage"
    if not (os.path.exists(self.binary) and os.access(self.binary, os.X_OK)):
      self._tmpdir = tempfile.TemporaryDirectory(prefix="piko_rusage_")
      c_path = os.path.join(self._tmpdir.name, "rusage.c")
      self.binary = os.path.join(self._tmpdir.name, "rusage")
      with open(c_path, "w", encoding="utf-8") as fh:
        fh.write(RUSAGE_C)
      subprocess.run(["clang", "-O2", c_path, "-o", self.binary], check=True)

  def read(self, pids):
    if not pids:
      return {}
    out = subprocess.check_output(
        [self.binary, *[str(p) for p in pids]], text=True
    )
    res = {}
    for line in out.splitlines():
      parts = line.split()
      if len(parts) == 3:
        pid = int(parts[0])
        fp, rss = float(parts[1]), float(parts[2])
        if fp >= 0:
          res[pid] = (fp, rss)
    return res

  def close(self):
    if self._tmpdir is not None:
      self._tmpdir.cleanup()


def binary_in_app(app_path):
  exe = os.path.join(app_path, "Contents", "MacOS", "Piko")
  if os.path.exists(exe):
    return exe
  macos_dir = os.path.join(app_path, "Contents", "MacOS")
  entries = sorted(os.listdir(macos_dir))
  if not entries:
    raise FileNotFoundError(f"No executable in {macos_dir}")
  return os.path.join(macos_dir, entries[0])


def parse_ps_seconds(raw):
  raw = raw.strip()
  days = 0
  if "-" in raw:
    d, raw = raw.split("-", 1)
    days = int(d)
  parts = raw.split(":")
  if len(parts) == 3:
    return days * 86400 + int(parts[0]) * 3600 + int(parts[1]) * 60 + float(parts[2])
  if len(parts) == 2:
    return days * 86400 + int(parts[0]) * 60 + float(parts[1])
  return float(raw)


def read_ps(pids):
  if not pids:
    return {}
  out = subprocess.check_output(
      ["ps", "-p", ",".join(map(str, pids)), "-o", "pid=,time=,rss="],
      text=True,
      stderr=subprocess.DEVNULL,
  )
  res = {}
  for line in out.splitlines():
    parts = line.split()
    if len(parts) == 3:
      res[int(parts[0])] = (parse_ps_seconds(parts[1]), float(parts[2]) / 1024.0)
  return res


def gpu_stats():
  try:
    out = subprocess.check_output(
        ["ioreg", "-r", "-d", "1", "-w", "0", "-c", "IOAccelerator"],
        text=True,
        stderr=subprocess.DEVNULL,
    )
  except (subprocess.SubprocessError, FileNotFoundError):
    return {}
  stats = {}
  for key in (
      "Device Utilization %",
      "Renderer Utilization %",
      "Tiler Utilization %",
      "In use system memory",
  ):
    m = re.search(rf'"{re.escape(key)}"=(\d+)', out)
    if m:
      stats[key] = int(m.group(1))
  return stats


def vmmap_highlights(pid):
  try:
    out = subprocess.check_output(
        ["vmmap", "-summary", str(pid)],
        text=True,
        stderr=subprocess.DEVNULL,
    )
  except (subprocess.SubprocessError, FileNotFoundError):
    return []
  interesting = (
      "Physical footprint",
      "Malloc Large (empty)",
      "Malloc Small ",
      "IOAccelerator (graphics)",
      "IOSurface ",
      "owned unmapped (graphics)",
      "Untagged ",
  )
  return [line for line in out.splitlines() if any(k in line for k in interesting)]


def terminate_proc(proc):
  if proc.poll() is not None:
    return
  proc.terminate()
  try:
    proc.wait(timeout=5)
  except subprocess.TimeoutExpired:
    proc.kill()
    proc.wait(timeout=5)


def osascript(script):
  return subprocess.run(
      ["osascript", "-e", script],
      text=True,
      capture_output=True,
      check=False,
  )


def run_standard(args, helper):
  exe = binary_in_app(args.app)
  for run_idx in range(1, args.runs + 1):
    print(f"\n=== standard run {run_idx}/{args.runs}: {args.app} ===")
    stdout_lines = []
    stderr_lines = []
    with tempfile.TemporaryFile("w+") as out_f, tempfile.TemporaryFile("w+") as err_f:
      proc = subprocess.Popen([exe], stdout=out_f, stderr=err_f, text=True)
      pid = proc.pid
      fp_samples = []
      rss_samples = []
      gpu_samples = []
      vm_idle = []
      vm_post = []
      start = time.monotonic()
      try:
        while proc.poll() is None:
          elapsed = time.monotonic() - start
          r = helper.read([pid]).get(pid)
          if r:
            fp_samples.append((elapsed, r[0]))
            rss_samples.append((elapsed, r[1]))
          g = gpu_stats()
          if "Device Utilization %" in g:
            gpu_samples.append(g["Device Utilization %"])
          if not vm_idle and elapsed >= 12.0:
            vm_idle = vmmap_highlights(pid)
          if not vm_post and elapsed >= 38.0:
            vm_post = vmmap_highlights(pid)
          time.sleep(1.0)
      finally:
        terminate_proc(proc)
      out_f.seek(0)
      err_f.seek(0)
      stdout_lines = out_f.read().splitlines()
      stderr_lines = err_f.read().splitlines()

    for line in stdout_lines:
      print("  app:", line)
    if stderr_lines:
      print(f"  stderr ({len(stderr_lines)} lines):")
      for line in stderr_lines[:15]:
        print("   !", line)
    idle_fp = [fp for t, fp in fp_samples if 8 <= t <= 19]
    post_fp = [fp for t, fp in fp_samples if t >= 34]
    if idle_fp:
      print(f"  idle footprint median: {statistics.median(idle_fp):.2f} MiB (range {min(idle_fp):.2f}-{max(idle_fp):.2f})")
    if post_fp:
      print(f"  post-switch footprint median: {statistics.median(post_fp):.2f} MiB (range {min(post_fp):.2f}-{max(post_fp):.2f})")
    if gpu_samples:
      print(f"  system GPU device util %: median {statistics.median(gpu_samples):.1f}%, range {min(gpu_samples)}-{max(gpu_samples)}%")
    if vm_idle:
      print("  vmmap @ ~12s idle:")
      for line in vm_idle:
        print("   ", line)
    if vm_post:
      print("  vmmap @ ~38s post-switch:")
      for line in vm_post:
        print("   ", line)


def run_resize(args, helper):
  exe = binary_in_app(args.app)
  print(f"\n=== resize storm: {args.app} ===")
  with tempfile.TemporaryFile("w+") as out_f, tempfile.TemporaryFile("w+") as err_f:
    proc = subprocess.Popen([exe], stdout=out_f, stderr=err_f, text=True)
    pid = proc.pid
    try:
      time.sleep(8.0)
      before = helper.read([pid]).get(pid)
      print(f"  before resize: fp={before[0]:.2f} MiB, rss={before[1]:.2f} MiB" if before else "  before resize: n/a")
      peak_fp = 0.0
      peak_rss = 0.0
      script = f'''
      tell application "System Events"
        set p to first process whose unix id is {pid}
        tell window 1 of p
          set position to {{0, 25}}
          set size to {{1000, 700}}
        end tell
      end tell
      '''
      probe = osascript(script)
      if probe.returncode != 0:
        print(f"  osascript resize unavailable: {probe.stderr.strip()}")
        return
      for i in range(args.cycles):
        w, h = (1920, 1050) if i % 2 == 0 else (1000, 700)
        osascript(
            f'tell application "System Events" to tell window 1 of (first process whose unix id is {pid}) to set size to {{{w}, {h}}}'
        )
        time.sleep(0.25)
        cur = helper.read([pid]).get(pid)
        if cur:
          peak_fp = max(peak_fp, cur[0])
          peak_rss = max(peak_rss, cur[1])
      osascript(
          f'tell application "System Events" to tell window 1 of (first process whose unix id is {pid}) to set size to {{1280, 800}}'
      )
      during = helper.read([pid]).get(pid)
      print(f"  during/peak resize: peak_fp={peak_fp:.2f} MiB, peak_rss={peak_rss:.2f} MiB, immediate_fp={during[0]:.2f} MiB" if during else "  during: n/a")
      time.sleep(15.0)
      settled = helper.read([pid]).get(pid)
      print(f"  settled +15s: fp={settled[0]:.2f} MiB, rss={settled[1]:.2f} MiB" if settled else "  settled: n/a")
      for line in vmmap_highlights(pid):
        print("   ", line)
    finally:
      terminate_proc(proc)


def run_visibility(args, helper):
  exe = binary_in_app(args.app)
  print(f"\n=== visibility hide/restore: {args.app} ===")
  with tempfile.TemporaryFile("w+") as out_f, tempfile.TemporaryFile("w+") as err_f:
    proc = subprocess.Popen([exe], stdout=out_f, stderr=err_f, text=True)
    pid = proc.pid
    try:
      time.sleep(8.0)
      before = helper.read([pid]).get(pid)
      print(f"  visible baseline: fp={before[0]:.2f} MiB, rss={before[1]:.2f} MiB" if before else "  visible baseline: n/a")
      hide_res = osascript(
          f'tell application "System Events" to set visible of (first process whose unix id is {pid}) to false'
      )
      if hide_res.returncode != 0:
        print(f"  osascript hide unavailable: {hide_res.stderr.strip()}")
        return
      time.sleep(5.0)
      ps0 = read_ps([pid]).get(pid)
      time.sleep(5.0)
      ps1 = read_ps([pid]).get(pid)
      hidden = helper.read([pid]).get(pid)
      cpu = ((ps1[0] - ps0[0]) * 100.0 / 5.0) if (ps0 and ps1) else None
      print(
          f"  hidden: fp={hidden[0]:.2f} MiB, rss={hidden[1]:.2f} MiB, cpu={cpu:.2f}%"
          if (hidden and cpu is not None)
          else f"  hidden: {hidden}"
      )
      osascript(
          f'tell application "System Events" to set visible of (first process whose unix id is {pid}) to true'
      )
      time.sleep(5.0)
      restored = helper.read([pid]).get(pid)
      print(f"  restored +5s: fp={restored[0]:.2f} MiB, rss={restored[1]:.2f} MiB" if restored else "  restored: n/a")
    finally:
      terminate_proc(proc)


def run_passthrough(label, args, helper):
  exe = binary_in_app(args.app)
  print(f"\n=== {label}: {args.app} ===")
  with tempfile.TemporaryFile("w+") as out_f, tempfile.TemporaryFile("w+") as err_f:
    proc = subprocess.Popen([exe], stdout=out_f, stderr=err_f, text=True)
    pid = proc.pid
    fp_series = []
    start = time.monotonic()
    try:
      while proc.poll() is None:
        r = helper.read([pid]).get(pid)
        if r:
          fp_series.append((time.monotonic() - start, r[0], r[1]))
        time.sleep(2.0)
    finally:
      terminate_proc(proc)
    out_f.seek(0)
    err_f.seek(0)
    for line in out_f.read().splitlines():
      print("  app:", line)
    errs = err_f.read().splitlines()
    if errs:
      print(f"  stderr ({len(errs)} lines):")
      for line in errs[:10]:
        print("   !", line)
    if len(fp_series) >= 4:
      fps = [x[1] for x in fp_series]
      print(f"  footprint min/median/max: {min(fps):.2f} / {statistics.median(fps):.2f} / {max(fps):.2f} MiB")
      # Simple slope over second half in MiB/min
      mid = len(fp_series) // 2
      t0, fp0, _ = fp_series[mid]
      t1, fp1, _ = fp_series[-1]
      if t1 > t0:
        print(f"  second-half footprint slope: {(fp1 - fp0) * 60.0 / (t1 - t0):+.2f} MiB/min")


def run_sample(args, helper):
  pids = list(args.pid)
  print(f"Sampling PIDs {pids} for {args.seconds}s...")
  fp_by_pid = {p: [] for p in pids}
  rss_by_pid = {p: [] for p in pids}
  cpu_t0 = read_ps(pids)
  gpu_series = []
  t0 = time.monotonic()
  for i in range(args.seconds + 1):
    time.sleep(max(0.0, t0 + i - time.monotonic()))
    ru = helper.read(pids)
    for p in pids:
      if p in ru:
        fp_by_pid[p].append(ru[p][0])
        rss_by_pid[p].append(ru[p][1])
    g = gpu_stats()
    if "Device Utilization %" in g:
      gpu_series.append(g["Device Utilization %"])
  dur = time.monotonic() - t0
  cpu_t1 = read_ps(pids)
  total_fp = 0.0
  total_rss = 0.0
  total_cpu = 0.0
  for p in pids:
    fp_med = statistics.median(fp_by_pid[p]) if fp_by_pid[p] else 0.0
    rss_med = statistics.median(rss_by_pid[p]) if rss_by_pid[p] else 0.0
    cpu = (
        ((cpu_t1[p][0] - cpu_t0[p][0]) * 100.0 / dur)
        if (p in cpu_t0 and p in cpu_t1 and dur > 0)
        else 0.0
    )
    total_fp += fp_med
    total_rss += rss_med
    total_cpu += cpu
    print(f"  pid {p}: cpu={cpu:.2f}%, median_rss={rss_med:.2f} MiB, median_fp={fp_med:.2f} MiB")
  print(f"  TOTAL ({len(pids)} pids): cpu={total_cpu:.2f}%, rss={total_rss:.2f} MiB, fp={total_fp:.2f} MiB")
  if gpu_series:
    print(f"  system GPU device util %: median {statistics.median(gpu_series):.1f}%, range {min(gpu_series)}-{max(gpu_series)}%")


def main():
  parser = argparse.ArgumentParser(description="Piko macOS benchmark runner")
  sub = parser.add_subparsers(dest="cmd", required=True)

  p_std = sub.add_parser("standard")
  p_std.add_argument("--app", required=True)
  p_std.add_argument("--runs", type=int, default=3)

  p_res = sub.add_parser("resize")
  p_res.add_argument("--app", required=True)
  p_res.add_argument("--cycles", type=int, default=10)

  p_vis = sub.add_parser("visibility")
  p_vis.add_argument("--app", required=True)

  p_str = sub.add_parser("stress")
  p_str.add_argument("--app", required=True)

  p_soak = sub.add_parser("soak")
  p_soak.add_argument("--app", required=True)

  p_smp = sub.add_parser("sample")
  p_smp.add_argument("--pid", type=int, action="append", required=True)
  p_smp.add_argument("--seconds", type=int, default=30)

  args = parser.parse_args()
  helper = RusageHelper()
  try:
    if args.cmd == "standard":
      run_standard(args, helper)
    elif args.cmd == "resize":
      run_resize(args, helper)
    elif args.cmd == "visibility":
      run_visibility(args, helper)
    elif args.cmd == "stress":
      run_passthrough("stress", args, helper)
    elif args.cmd == "soak":
      run_passthrough("soak", args, helper)
    elif args.cmd == "sample":
      run_sample(args, helper)
  finally:
    helper.close()


if __name__ == "__main__":
  sys.exit(main())
