#!/usr/bin/env python3
"""Telemetry runner for matched real-account Piko vs yapin.gg tours on macOS.

Reuses proc_pid_rusage, ps, vmmap -summary, and IOAccelerator GPU helpers from
macos_bench.py without importing private account data into output logs.
"""

import argparse
import json
import os
import re
import statistics
import subprocess
import sys
import tempfile
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from macos_bench import (
    RusageHelper,
    binary_in_app,
    gpu_stats,
    osascript,
    read_ps,
    terminate_proc,
    vmmap_highlights,
)


def parse_vmmap_surface(pid):
  try:
    out = subprocess.check_output(
        ["vmmap", str(pid)], text=True, stderr=subprocess.DEVNULL
    )
  except (subprocess.SubprocessError, FileNotFoundError):
    return []
  return [
      line.strip()
      for line in out.splitlines()
      if "SurfaceID:" in line and "FlutterMacOS" in line
  ][:4]


def heap_summary(pid, max_lines=40):
  try:
    out = subprocess.check_output(
        ["heap", "-s", str(pid)], text=True, stderr=subprocess.DEVNULL
    )
  except (subprocess.SubprocessError, FileNotFoundError):
    return []
  lines = out.splitlines()
  return lines[:max_lines]


def vmmap_malloc_zones(pid):
  try:
    out = subprocess.check_output(
        ["vmmap", "-summary", str(pid)], text=True, stderr=subprocess.DEVNULL
    )
  except (subprocess.SubprocessError, FileNotFoundError):
    return []
  lines = out.splitlines()
  for idx, line in enumerate(lines):
    if "MALLOC ZONE" in line or line.strip().startswith("ZONE NAME"):
      return lines[idx:idx + 30]
  return []


def malloc_history_top(pid, max_lines=140):
  try:
    res = subprocess.run(
        ["malloc_history", str(pid), "-allBySize"],
        text=True,
        capture_output=True,
        timeout=45,
        check=False,
    )
  except (subprocess.SubprocessError, FileNotFoundError):
    return {"lines": [], "stderr": "unavailable"}
  return {
      "returncode": res.returncode,
      "lines": res.stdout.splitlines()[:max_lines],
      "stderr": res.stderr.strip()[:400],
  }


def footprint_summary(pid, max_lines=50):
  try:
    res = subprocess.run(
        ["footprint", str(pid)],
        text=True,
        capture_output=True,
        timeout=20,
        check=False,
    )
  except (subprocess.SubprocessError, FileNotFoundError):
    return []
  if res.returncode != 0:
    return []
  return res.stdout.splitlines()[:max_lines]


def parse_vmmap_metrics(lines):
  parsed = {}
  for line in lines:
    m = re.match(r"Physical footprint:\s+([\d.]+)([KMGT]?)", line)
    if m:
      parsed["physical_footprint_mib"] = _unit_to_mib(m.group(1), m.group(2))
    m = re.match(r"Physical footprint \(peak\):\s+([\d.]+)([KMGT]?)", line)
    if m:
      parsed["physical_footprint_peak_mib"] = _unit_to_mib(m.group(1), m.group(2))
    for key in (
        "Malloc Large (empty)",
        "Malloc Small ",
        "IOAccelerator (graphics)",
        "IOSurface ",
        "owned unmapped (graphics)",
        "Untagged ",
    ):
      if line.startswith(key):
        nums = re.findall(r"([\d.]+)([KMGT]?)", line[len(key):])
        if len(nums) >= 3:
          parsed[key.strip()] = {
              "virtual_mib": _unit_to_mib(*nums[0]),
              "resident_mib": _unit_to_mib(*nums[1]),
              "dirty_mib": _unit_to_mib(*nums[2]),
          }
  return parsed


def _unit_to_mib(val, unit):
  v = float(val)
  if unit == "K":
    return round(v / 1024.0, 2)
  if unit == "G":
    return round(v * 1024.0, 2)
  if unit == "T":
    return round(v * 1048576.0, 2)
  if unit == "":
    return round(v / 1048576.0, 2)
  return round(v, 2)


def summarize_phase(samples, key_phase):
  rows = [r for r in samples if r["phase"] == key_phase]
  if not rows:
    return None
  fps = [r["fp_mib"] for r in rows if r.get("fp_mib") is not None]
  rss = [r["rss_mib"] for r in rows if r.get("rss_mib") is not None]
  gpus = [r["gpu_device_pct"] for r in rows if r.get("gpu_device_pct") is not None]
  cpu = None
  if len(rows) >= 2 and rows[0].get("cpu_s") is not None and rows[-1].get("cpu_s") is not None:
    dt = rows[-1]["elapsed_s"] - rows[0]["elapsed_s"]
    if dt > 0:
      cpu = round((rows[-1]["cpu_s"] - rows[0]["cpu_s"]) * 100.0 / dt, 2)
  return {
      "samples": len(rows),
      "duration_s": round(rows[-1]["elapsed_s"] - rows[0]["elapsed_s"], 2) if len(rows) >= 2 else 0.0,
      "cpu_1core_pct": cpu,
      "fp_median_mib": round(statistics.median(fps), 2) if fps else None,
      "fp_min_mib": round(min(fps), 2) if fps else None,
      "fp_max_mib": round(max(fps), 2) if fps else None,
      "rss_median_mib": round(statistics.median(rss), 2) if rss else None,
      "rss_max_mib": round(max(rss), 2) if rss else None,
      "gpu_median_pct": round(statistics.median(gpus), 1) if gpus else None,
      "gpu_max_pct": max(gpus) if gpus else None,
  }


def run_piko(args, helper):
  exe = binary_in_app(args.app)
  phase_lock = threading.Lock()
  current_phase = ["boot"]
  current_loop = [None]
  app_events = []
  dart_telemetry = []
  error_lines = []

  env = dict(os.environ)
  if args.profile_malloc:
    env["MallocStackLogging"] = "lite"

  with tempfile.TemporaryFile("w+") as err_f:
    proc = subprocess.Popen(
        [exe],
        stdout=subprocess.PIPE,
        stderr=err_f,
        text=True,
        bufsize=1,
        env=env,
    )
    pid = proc.pid

    checkpoint_vmmaps = {}

    def reader():
      for raw in proc.stdout:
        line = raw.strip()
        if not line:
          continue
        if line.startswith("[PHASE] "):
          name = line[len("[PHASE] "):]
          app_events.append((time.monotonic(), name))
          with phase_lock:
            if name == "initial_idle_start":
              current_phase[0] = "initial_idle"
            elif name == "tour_start":
              current_phase[0] = "tour_active"
            elif name.startswith("tour_loop_"):
              current_phase[0] = "tour_active"
              current_loop[0] = name
            elif name == "tour_peak":
              current_phase[0] = "tour_peak"
              current_loop[0] = None
            elif name == "recovery_idle_start":
              current_phase[0] = "recovery_idle"
              current_loop[0] = None
            elif name.startswith("recovery_checkpoint_"):
              checkpoint_vmmaps[name] = vmmap_highlights(pid)
            elif name == "recovery_idle_end":
              current_phase[0] = "done"
          print(f"  phase -> {name}", flush=True)
        elif line.startswith("[TELEMETRY] "):
          payload = json.loads(line[len("[TELEMETRY] "):])
          dart_telemetry.append(payload)
          print(f"  dart {payload['phase']}: {json.dumps(payload)}", flush=True)
        elif line.startswith("[SUMMARY] ") or line.startswith("[TOUR] "):
          print(f"  [{time.monotonic() - start:6.1f}s] {line}", flush=True)

    t = threading.Thread(target=reader, daemon=True)
    t.start()

    resized = False
    window_info = None
    surfaces = []
    vm_idle = []
    vm_peak = []
    vm_recovery = []
    heap_idle = []
    heap_recovery = []
    zones_idle = []
    zones_recovery = []
    fp_idle = []
    fp_recovery = []
    malloc_idle = None
    malloc_recovery = None
    samples = []
    start = time.monotonic()

    try:
      while proc.poll() is None:
        now = time.monotonic()
        elapsed = now - start

        if not resized and elapsed >= 1.5 and args.width and args.height:
          res = osascript(
              f'tell application "System Events" to set frontmost of (first process whose unix id is {pid}) to true\n'
              f'tell application "System Events" to tell window 1 of '
              f'(first process whose unix id is {pid}) to set {{position, size}} '
              f'to {{{{40, 40}}, {{{args.width}, {args.height}}}}}'
          )
          if res.returncode == 0:
            resized = True
            check = osascript(
                f'tell application "System Events" to tell window 1 of '
                f'(first process whose unix id is {pid}) to get size'
            )
            window_info = check.stdout.strip()
            time.sleep(0.4)
            surfaces = parse_vmmap_surface(pid)
            print(f"  window resized -> {window_info} surfaces={len(surfaces)}", flush=True)

        with phase_lock:
          phase = current_phase[0]
          loop_name = current_loop[0]

        ru = helper.read([pid]).get(pid)
        ps = read_ps([pid]).get(pid)
        gs = gpu_stats()
        if ru:
          row = {
              "elapsed_s": round(elapsed, 2),
              "phase": phase,
              "fp_mib": ru[0],
              "rss_mib": ru[1],
              "cpu_s": ps[0] if ps else None,
              "gpu_device_pct": gs.get("Device Utilization %"),
              "gpu_renderer_pct": gs.get("Renderer Utilization %"),
              "gpu_tiler_pct": gs.get("Tiler Utilization %"),
          }
          if loop_name:
            row["loop"] = loop_name
          samples.append(row)

        if phase == "initial_idle" and not vm_idle:
          # Wait briefly into initial_idle.
          if sum(1 for s in samples if s["phase"] == "initial_idle") >= 4:
            vm_idle = vmmap_highlights(pid)
            if args.capture_heap or args.profile_malloc:
              heap_idle = heap_summary(pid, max_lines=45)
            if args.profile_malloc:
              zones_idle = vmmap_malloc_zones(pid)
              fp_idle = footprint_summary(pid)
              malloc_idle = malloc_history_top(pid, max_lines=140)
        elif phase == "tour_peak" and not vm_peak:
          vm_peak = vmmap_highlights(pid)
        elif phase == "recovery_idle" and not vm_recovery:
          if sum(1 for s in samples if s["phase"] == "recovery_idle") >= 16:
            vm_recovery = vmmap_highlights(pid)
            if args.capture_heap or args.profile_malloc:
              heap_recovery = heap_summary(pid, max_lines=45)
            if args.profile_malloc:
              zones_recovery = vmmap_malloc_zones(pid)
              fp_recovery = footprint_summary(pid)
              malloc_recovery = malloc_history_top(pid, max_lines=140)

        if elapsed > args.timeout:
          print(f"  timeout ({args.timeout}s) reached, terminating.", flush=True)
          break
        time.sleep(1.0)
    finally:
      terminate_proc(proc)
      t.join(timeout=3.0)
      err_f.seek(0)
      error_lines = err_f.read().splitlines()

  peak_fp = max((s["fp_mib"] for s in samples), default=None)
  peak_rss = max((s["rss_mib"] for s in samples), default=None)
  loop_names = []
  for s in samples:
    ln = s.get("loop")
    if ln and ln not in loop_names:
      loop_names.append(ln)
  loop_summaries = {}
  for ln in loop_names:
    rows = [s for s in samples if s.get("loop") == ln]
    fps = [r["fp_mib"] for r in rows if r.get("fp_mib") is not None]
    rss = [r["rss_mib"] for r in rows if r.get("rss_mib") is not None]
    cpu = None
    if len(rows) >= 2 and rows[0].get("cpu_s") is not None and rows[-1].get("cpu_s") is not None:
      dt = rows[-1]["elapsed_s"] - rows[0]["elapsed_s"]
      if dt > 0:
        cpu = round((rows[-1]["cpu_s"] - rows[0]["cpu_s"]) * 100.0 / dt, 2)
    loop_summaries[ln] = {
        "samples": len(rows),
        "duration_s": round(rows[-1]["elapsed_s"] - rows[0]["elapsed_s"], 2) if len(rows) >= 2 else 0.0,
        "cpu_1core_pct": cpu,
        "fp_median_mib": round(statistics.median(fps), 2) if fps else None,
        "fp_max_mib": round(max(fps), 2) if fps else None,
        "fp_end_mib": fps[-1] if fps else None,
        "rss_median_mib": round(statistics.median(rss), 2) if rss else None,
        "rss_max_mib": round(max(rss), 2) if rss else None,
        "rss_end_mib": rss[-1] if rss else None,
    }
  checkpoint_summaries = {}
  for ts, name in app_events:
    if not name.startswith("recovery_checkpoint_"):
      continue
    ev_elapsed = round(ts - start, 2)
    near = [s for s in samples if s["phase"] == "recovery_idle" and s["elapsed_s"] <= ev_elapsed + 0.5]
    recent = [s for s in near if s["elapsed_s"] >= ev_elapsed - 10.5]
    recent_cpu = None
    if len(recent) >= 2 and recent[0].get("cpu_s") is not None and recent[-1].get("cpu_s") is not None:
      dt = recent[-1]["elapsed_s"] - recent[0]["elapsed_s"]
      if dt > 0:
        recent_cpu = round((recent[-1]["cpu_s"] - recent[0]["cpu_s"]) * 100.0 / dt, 2)
    checkpoint_summaries[name] = {
        "elapsed_s": ev_elapsed,
        "fp_mib": near[-1]["fp_mib"] if near else None,
        "rss_mib": near[-1]["rss_mib"] if near else None,
        "recent_10s_cpu_pct": recent_cpu,
        "vmmap": parse_vmmap_metrics(checkpoint_vmmaps.get(name, [])),
    }
  out_data = {
      "kind": "piko",
      "app": args.app,
      "requested_size": [args.width, args.height],
      "actual_window_size": window_info,
      "surfaces": surfaces,
      "exit_code": proc.returncode,
      "stderr_tail": error_lines[-10:],
      "dart_telemetry": dart_telemetry,
      "phase_summaries": {
          p: summarize_phase(samples, p)
          for p in ("initial_idle", "tour_active", "recovery_idle")
      },
      "loop_summaries": loop_summaries,
      "checkpoint_summaries": checkpoint_summaries,
      "overall_peak_fp_mib": peak_fp,
      "overall_peak_rss_mib": peak_rss,
      "vmmap_idle": parse_vmmap_metrics(vm_idle),
      "vmmap_peak": parse_vmmap_metrics(vm_peak),
      "vmmap_recovery": parse_vmmap_metrics(vm_recovery),
      "vmmap_idle_raw": vm_idle,
      "vmmap_peak_raw": vm_peak,
      "vmmap_recovery_raw": vm_recovery,
      "heap_idle_raw": heap_idle,
      "heap_recovery_raw": heap_recovery,
      "malloc_zones_idle": zones_idle,
      "malloc_zones_recovery": zones_recovery,
      "footprint_idle": fp_idle,
      "footprint_recovery": fp_recovery,
      "malloc_history_idle": malloc_idle,
      "malloc_history_recovery": malloc_recovery,
      "checkpoint_vmmaps": checkpoint_vmmaps,
      "timeseries": samples,
  }
  with open(args.out, "w", encoding="utf-8") as fh:
    json.dump(out_data, fh, indent=2)
  print(f"Saved Piko tour report -> {args.out}")
  if (args.capture_heap or args.profile_malloc) and heap_recovery:
    print("=== heap -s (recovery_idle, top 30) ===")
    for line in heap_recovery[:30]:
      print(" ", line)
  if args.profile_malloc and zones_recovery:
    print("=== MALLOC ZONE (recovery_idle, top 15) ===")
    for line in zones_recovery[:15]:
      print(" ", line)
  if args.profile_malloc and fp_recovery:
    print("=== footprint (recovery_idle) ===")
    for line in fp_recovery[:30]:
      print(" ", line)
  if args.profile_malloc and malloc_recovery:
    print(f"=== malloc_history -allBySize (recovery_idle, rc={malloc_recovery.get('returncode')}, top 80) ===")
    if malloc_recovery.get("stderr"):
      print("  stderr:", malloc_recovery["stderr"])
    for line in malloc_recovery.get("lines", [])[:80]:
      print(" ", line)
  print(json.dumps({
      "overall_peak_fp_mib": peak_fp,
      "overall_peak_rss_mib": peak_rss,
      "phases": out_data["phase_summaries"],
      "loop_summaries": loop_summaries,
      "checkpoint_summaries": checkpoint_summaries,
  }, indent=2))


def run_sample_process(args, helper):
  primary_pid = args.pid
  shared_pids = list(args.shared_pid or [])
  all_pids = [primary_pid, *shared_pids]
  ctrl = args.control_file
  samples = []
  shared_samples = []
  vm_idle = []
  vm_peak = []
  vm_recovery = []
  start = time.monotonic()

  print(f"Sampling primary={primary_pid} shared={shared_pids} control={ctrl}", flush=True)
  while True:
    phase = "initial_idle"
    if os.path.exists(ctrl):
      try:
        with open(ctrl, "r", encoding="utf-8") as fh:
          txt = fh.read().strip()
          if txt:
            phase = txt
      except OSError:
        pass
    if phase == "stop":
      break

    elapsed = time.monotonic() - start
    ru = helper.read(all_pids)
    ps = read_ps(all_pids)
    gs = gpu_stats()

    if primary_pid in ru:
      samples.append({
          "elapsed_s": round(elapsed, 2),
          "phase": phase,
          "fp_mib": ru[primary_pid][0],
          "rss_mib": ru[primary_pid][1],
          "cpu_s": ps[primary_pid][0] if primary_pid in ps else None,
          "gpu_device_pct": gs.get("Device Utilization %"),
          "gpu_renderer_pct": gs.get("Renderer Utilization %"),
          "gpu_tiler_pct": gs.get("Tiler Utilization %"),
      })

    if shared_pids:
      row = {"elapsed_s": round(elapsed, 2), "phase": phase, "pids": {}}
      for sp in shared_pids:
        if sp in ru:
          row["pids"][str(sp)] = {
              "fp_mib": ru[sp][0],
              "rss_mib": ru[sp][1],
              "cpu_s": ps[sp][0] if sp in ps else None,
          }
      shared_samples.append(row)

    if phase == "initial_idle" and not vm_idle:
      if sum(1 for s in samples if s["phase"] == "initial_idle") >= 4:
        vm_idle = vmmap_highlights(primary_pid)
    elif phase == "tour_peak" and not vm_peak:
      vm_peak = vmmap_highlights(primary_pid)
    elif phase == "recovery_idle" and not vm_recovery:
      if sum(1 for s in samples if s["phase"] == "recovery_idle") >= 16:
        vm_recovery = vmmap_highlights(primary_pid)

    if elapsed > args.timeout:
      print("Timeout reached, stopping sampler.", flush=True)
      break
    time.sleep(1.0)

  shared_summary = {}
  for sp in shared_pids:
    key = str(sp)
    sp_rows = [r["pids"][key] for r in shared_samples if key in r["pids"]]
    if sp_rows:
      fps = [r["fp_mib"] for r in sp_rows]
      rss = [r["rss_mib"] for r in sp_rows]
      cpu = None
      if len(sp_rows) >= 2 and sp_rows[0]["cpu_s"] is not None and sp_rows[-1]["cpu_s"] is not None:
        dt = shared_samples[-1]["elapsed_s"] - shared_samples[0]["elapsed_s"]
        if dt > 0:
          cpu = round((sp_rows[-1]["cpu_s"] - sp_rows[0]["cpu_s"]) * 100.0 / dt, 2)
      shared_summary[key] = {
          "fp_median_mib": round(statistics.median(fps), 2),
          "fp_max_mib": round(max(fps), 2),
          "rss_median_mib": round(statistics.median(rss), 2),
          "rss_max_mib": round(max(rss), 2),
          "cpu_1core_pct": cpu,
      }

  out_data = {
      "kind": "browser_renderer",
      "primary_pid": primary_pid,
      "shared_pids": shared_pids,
      "phase_summaries": {
          p: summarize_phase(samples, p)
          for p in ("initial_idle", "tour_active", "recovery_idle")
      },
      "overall_peak_fp_mib": max((s["fp_mib"] for s in samples), default=None),
      "overall_peak_rss_mib": max((s["rss_mib"] for s in samples), default=None),
      "shared_helpers_summary": shared_summary,
      "vmmap_idle": parse_vmmap_metrics(vm_idle),
      "vmmap_peak": parse_vmmap_metrics(vm_peak),
      "vmmap_recovery": parse_vmmap_metrics(vm_recovery),
      "vmmap_idle_raw": vm_idle,
      "vmmap_peak_raw": vm_peak,
      "vmmap_recovery_raw": vm_recovery,
      "timeseries": samples,
  }
  with open(args.out, "w", encoding="utf-8") as fh:
    json.dump(out_data, fh, indent=2)
  print(f"Saved process tour report -> {args.out}")
  print(json.dumps({
      "overall_peak_fp_mib": out_data["overall_peak_fp_mib"],
      "overall_peak_rss_mib": out_data["overall_peak_rss_mib"],
      "phases": out_data["phase_summaries"],
      "shared_helpers_summary": shared_summary,
  }, indent=2))


def main():
  parser = argparse.ArgumentParser(description="Real-account tour benchmark runner")
  sub = parser.add_subparsers(dest="cmd", required=True)

  p_piko = sub.add_parser("piko")
  p_piko.add_argument("--app", required=True)
  p_piko.add_argument("--width", type=int, default=1280)
  p_piko.add_argument("--height", type=int, default=800)
  p_piko.add_argument("--timeout", type=int, default=240)
  p_piko.add_argument("--capture-heap", action="store_true")
  p_piko.add_argument("--profile-malloc", action="store_true")
  p_piko.add_argument("--out", required=True)

  p_proc = sub.add_parser("sample-process")
  p_proc.add_argument("--pid", type=int, required=True)
  p_proc.add_argument("--shared-pid", type=int, action="append", default=[])
  p_proc.add_argument("--control-file", required=True)
  p_proc.add_argument("--timeout", type=int, default=420)
  p_proc.add_argument("--out", required=True)

  args = parser.parse_args()
  helper = RusageHelper()
  try:
    if args.cmd == "piko":
      run_piko(args, helper)
    else:
      run_sample_process(args, helper)
  finally:
    helper.close()


if __name__ == "__main__":
  sys.exit(main())
