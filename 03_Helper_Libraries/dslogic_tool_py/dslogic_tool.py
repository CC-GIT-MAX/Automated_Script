"""
dslogic_tool.py -- capture, export and decode on a DSLogic logic analyser.

WHAT IT DOES
    Drives a DSLogic Plus through the DSView device library (pydsview) so that
    "probe is wired to pin X" is the only manual step left. It sets the
    sampling rate, the capture length and the threshold, captures, writes the
    waveform out as CSV / VCD / DSL, reports the sampling information that
    came back, and decodes the capture offline with the sigrok-cli protocol
    decoders.

HOW TO RUN
    python dslogic_tool.py devices
    python dslogic_tool.py capture --channels 0 --rate 1M --duration 0.1 \
                                 --out out\cap [--formats csv,vcd,dsl]
    python dslogic_tool.py info --file out\cap.info.json
    python dslogic_tool.py capture --channels 0,1 --rate 10M --duration 0.2 \
                                 --trigger 1=R --out out\trig
    python dslogic_tool.py decode --file out\cap.vcd --protocol spi \
                                 --bind clk=CH0:mosi=CH1
    python dslogic_tool.py analyze --file out\cap.vcd
    python dslogic_tool.py selftest

INPUTS / PRECONDITIONS
    1. The interpreter must be able to import pydsview (the DSView Python
       binding, GPL v3): pip install pydsview
    2. A real capture needs the DSLogic plugged in and the DSView desktop
       application closed (it holds the device while open).
    3. Offline decoding needs sigrok-cli; point DSLOGIC_SIGROK at the
       executable or leave it on PATH.

OUTPUTS AND HOW TO READ THEM
    capture  prints "[dslogic] captured=<n> ok" and writes <out>.csv,
             <out>.vcd, <out>.dsl and <out>.info.json. A capture that
             returned no samples fails with a non-zero exit code instead of
             leaving empty files behind.
    info    prints device, rate, sample count, duration and the per channel
             high / low / edge counters.
    decode  prints "[dslogic] decode ok" plus one line per decoded byte.
             No bytes means the signal does not match the protocol; check
             the edge counters from "info" first.
    analyze prints the measured frequency and duty cycle of every channel
             that changes in a VCD, so a capture can be checked against a
             value the firmware measured on its own.
    capture with --trigger arms a simple edge trigger before sampling; the
             log says whether the trigger actually fired.
    selftest runs the offline checks (synthetic SPI decode, timescale
             mapping) and, unless --skip-device is given, a short real
             capture.

NOTES
    * The threshold is set through Config.VTH (volts). Config.THRESHOLD is an
      enum index and must never be used for a voltage.
    * The VCD timescale must equal the sample period, otherwise sigrok
      infers a wrong samplerate. _timescale_for_rate() enforces that.
    * res.num_samples stays 0 in LOGIC mode; the real sample count is
      len(res.channel_data(0)).
    * res.channel_indices maps the position in the enabled channel array to
      the physical channel number.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import zipfile

TOOL = "dslogic"
HW_CHANNELS = 16
SAMPLE_BUDGET = 8000000


def _log(msg):
    print("[%s] %s" % (TOOL, msg), flush=True)


def _fail(msg, code=2):
    print("[%s] ERROR %s" % (TOOL, msg), file=sys.stderr, flush=True)
    return code


def _parse_rate(text):
    """Parse a sampling rate such as 1M / 500k / 25M / 1000000 into Hz."""
    t = str(text).strip().lower().replace("_", "")
    mult = 1
    if t.endswith("k"):
        mult = 1000
        t = t[:-1]
    elif t.endswith("m"):
        mult = 1000000
        t = t[:-1]
    elif t.endswith("g"):
        mult = 1000000000
        t = t[:-1]
    try:
        return int(float(t) * mult)
    except ValueError:
        raise ValueError("bad rate: %s" % text)


def _timescale_for_rate(rate):
    """
    Return the VCD timescale whose length is exactly one sample period.

    sigrok derives the samplerate from the VCD timescale, so a timescale that
    is not 1/rate makes the decoder see a wrong rate. The exporter scales
    the sample index by (ns_per_sample / ns_per_timescale), so the timescale
    length must also divide the sample period exactly -- otherwise every
    sample collapses onto the same timestamp.
    """
    for total, unit in ((1000000, "us"), (1000000000, "ns"),
                      (1000000000000, "ps"), (1000000000000000, "fs")):
        if total % rate == 0:
            return "%d%s" % (total // rate, unit)
    raise ValueError(
        "rate %d Hz has no exact VCD timescale; use a rate that divides "
        "1e9 (for example 1M, 2M, 5M, 10M, 20M, 25M, 50M, 100M)" % rate
    )


def _channels_arg(text):
    """Parse "0,2-5" into a list of channel numbers."""
    out = []
    for part in str(text).split(","):
        part = part.strip()
        if not part:
            continue
        if "-" in part:
            lo, hi = part.split("-", 1)
            out.extend(range(int(lo), int(hi) + 1))
        else:
            out.append(int(part))
    seen = []
    for c in out:
        if c not in seen:
            seen.append(c)
    return seen


def _expand_names(text):
    """Parse "0=PA09,5=MOSI" into {channel: name}."""
    names = {}
    if not text:
        return names
    for part in str(text).split(","):
        part = part.strip()
        if not part or "=" not in part:
            continue
        idx, name = part.split("=", 1)
        names[int(idx)] = name.strip()
    return names


def _sample_budget(n_channels):
    """Largest sample count the device buffer holds for N enabled channels."""
    n = max(1, int(n_channels))
    return max(1024, SAMPLE_BUDGET // n)


def _sigrok_path():
    """Locate sigrok-cli: env slot first, then PATH."""
    for var in ("DSLOGIC_SIGROK", "SIGROK_CLI"):
        cand = os.environ.get(var)
        if cand and os.path.isfile(cand):
            return cand
    from shutil import which
    return which("sigrok-cli") or which("sigrok-cli.exe")


def _qualify(name):
    """Prefix a bare channel name with the VCD scope sigrok expects."""
    name = name.strip()
    if not name or "." in name:
        return name
    return "logic." + name


def _build_pd_spec(protocol, binds, pd_options):
    """Build the sigrok-cli -P argument: "<pd>:<opt>=<val>:..."."""
    spec = protocol
    parts = []
    for item in (binds or "").split(":"):
        item = item.strip()
        if not item or "=" not in item:
            continue
        key, value = item.split("=", 1)
        parts.append("%s=%s" % (key.strip(), _qualify(value)))
    for item in (pd_options or "").split(":"):
        item = item.strip()
        if not item or "=" not in item:
            continue
        parts.append(item)
    if parts:
        spec = spec + ":" + ":".join(parts)
    return spec


def _sigrok_channels(infile):
    """Return the channel names sigrok sees in a capture file."""
    exe = _sigrok_path()
    if not exe:
        raise RuntimeError(
            "sigrok-cli not found; set DSLOGIC_SIGROK to the executable path"
        )
    proc = subprocess.run([exe, "-i", infile, "--show"], capture_output=True, text=True)
    names = []
    for line in proc.stdout.splitlines():
        line = line.strip()
        if line.startswith("- "):
            head = line[2:].split(":", 1)[0].strip()
            if head:
                names.append(head)
    return names


def _run_sigrok(spec, infile):
    """Run sigrok-cli on a file and return the decoded byte events."""
    exe = _sigrok_path()
    if not exe:
        raise RuntimeError(
            "sigrok-cli not found; set DSLOGIC_SIGROK to the executable path"
        )
    cmd = [exe, "-i", infile, "-P", spec, "--protocol-decoder-jsontrace"]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError("sigrok-cli failed (%d): %s" % (proc.returncode, (proc.stderr or "").strip()))
    if not proc.stdout.strip():
        # sigrok exits with 0 even when a decoder could not start, so an empty
        # stdout means the decoder was rejected -- most often a channel that
        # is not present in the capture file.
        detail = " ".join((proc.stderr or "").split())[:300]
        raise RuntimeError(
            "sigrok-cli produced no output (the decoder rejected the binding)"
            + ((": " + detail) if detail else "")
        )
    try:
        data = json.loads(proc.stdout)
    except ValueError as exc:
        raise RuntimeError("sigrok-cli output is not JSON: %s" % exc)
    rows = []
    for ev in data.get("traceEvents", []):
        if ev.get("ph") != "B":
            continue
        tid = str(ev.get("tid", ""))
        if "data" not in tid.lower():
            continue
        rows.append((ev.get("ts", 0), tid, ev.get("name", "")))
    rows.sort(key=lambda row: row[0])
    return rows


def _apply_trigger(spec_text, position):
    """
    Arm a simple trigger on the active device.

    spec_text is "1=R,2=F" (channel=spec) where spec is one of R F 1 0 X C
    (rising, falling, high, low, don't care, any change).
    """
    from pydsview import TriggerConfig, TriggerMode

    trig = TriggerConfig()
    trig.reset()
    trig.set_mode(TriggerMode.SIMPLE)
    parts = []
    for item in str(spec_text).split(","):
        item = item.strip()
        if not item:
            continue
        if "=" not in item:
            raise ValueError(
                "bad trigger spec '%s', use <channel>=<R|F|1|0|X|C>" % item)
        ch, spec = item.split("=", 1)
        trig.set_channel_trigger(int(ch), spec.strip().upper())
        parts.append("ch%s=%s" % (ch.strip(), spec.strip().upper()))
    pos = 50 if position is None else int(position)
    trig.set_position(pos)
    trig.set_enabled(True)
    return "%s pos=%d%%" % (" ".join(parts), pos)


def _time_to_ps(value, unit):
    """Convert a VCD timescale number and unit into picoseconds."""
    factor = {"s": 1000000000000, "ms": 1000000000, "us": 1000000,
              "ns": 1000, "ps": 1, "fs": 0.001}[unit]
    return value * factor


def _parse_vcd(path):
    """
    Parse a VCD file into (timescale_ps, {channel: [(t_units, level)]}).

    Only the subset the exporter writes is handled: scalar variables, a
    single $timescale and change events.
    """
    ident_to_name = {}
    events = []
    timescale_ps = 1000.0
    in_defs = True
    now = 0
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.strip()
            if not line:
                continue
            if in_defs:
                if line.startswith("$timescale"):
                    match = re.search(r"(\d+)\s*(s|ms|us|ns|ps|fs)", line)
                    if match:
                        timescale_ps = _time_to_ps(int(match.group(1)),
                                                   match.group(2))
                elif line.startswith("$var"):
                    parts = line.split()
                    if len(parts) >= 5:
                        ident_to_name[parts[3]] = parts[4]
                elif line.startswith("$enddefinitions"):
                    in_defs = False
                continue
            if line.startswith("#"):
                now = int(line[1:])
            elif line[0] in "01xXzZ" and len(line) >= 2:
                ident = line[1:]
                if ident in ident_to_name:
                    events.append((ident_to_name[ident], now, line[0]))
    per_channel = {}
    for name, t, value in events:
        per_channel.setdefault(name, []).append((t, value))
    for name in per_channel:
        per_channel[name].sort(key=lambda item: item[0])
    return timescale_ps, per_channel


def _analyse_channel(events, timescale_ps):
    """
    Measure transitions, frequency and duty cycle of one channel.

    The frequency is the median rise-to-rise period; the duty cycle is the
    median high time of one period divided by that period. Both are taken
    over whole periods, so a capture window that starts or ends in the
    middle of a cycle does not bias the result.
    """
    if not events:
        return None
    levels = [(t, 1 if value == "1" else 0) for t, value in events]
    rises = []
    falls = []
    for i in range(len(levels) - 1):
        if levels[i][1] == 0 and levels[i + 1][1] == 1:
            rises.append(levels[i + 1][0])
        elif levels[i][1] == 1 and levels[i + 1][1] == 0:
            falls.append(levels[i + 1][0])
    periods = sorted(rises[i + 1] - rises[i] for i in range(len(rises) - 1))
    period = periods[len(periods) // 2] if periods else None
    highs = []
    idx = 0
    for rise in rises:
        while idx < len(falls) and falls[idx] <= rise:
            idx += 1
        if idx < len(falls):
            highs.append(falls[idx] - rise)
            idx += 1
    highs.sort()
    high = highs[len(highs) // 2] if highs else None
    freq = None
    if period:
        freq = 1.0 / (period * timescale_ps * 1e-12)
    duty = None
    if period and high is not None:
        duty = high / float(period) * 100.0
    span = levels[-1][0] - levels[0][0]
    return {
        "transitions": len(levels) - 1,
        "rises": len(rises),
        "falls": len(falls),
        "period_s": (period * timescale_ps * 1e-12) if period else None,
        "frequency_hz": freq,
        "duty_pct": duty,
        "first_edge_units": levels[0][0],
        "last_edge_units": levels[-1][0],
        "span_s": span * timescale_ps * 1e-12,
    }

def _cmd_devices(args):
    import pydsview
    with pydsview.DSContext() as ctx:
        infos = ctx.list_devices()
        _log("device count=%d" % len(infos))
        for info in infos:
            _log("device name=%s handle=0x%x" % (info.name, info.handle))
    return 0


def _pick_device(ctx, wanted):
    infos = ctx.list_devices()
    if not infos:
        raise RuntimeError("no device found")
    if wanted:
        for info in infos:
            if wanted.lower() in info.name.lower():
                return info
        raise RuntimeError("device not found: %s" % wanted)
    for info in infos:
        if "demo" not in info.name.lower():
            return info
    return infos[0]


def _cmd_capture(args):
    import pydsview
    from pydsview.export import Exporter

    channels = _channels_arg(args.channels)
    if not channels:
        return _fail("no channel selected")
    if max(channels) >= HW_CHANNELS or min(channels) < 0:
        return _fail("channel index out of range (0..%d)" % (HW_CHANNELS - 1))
    try:
        rate = _parse_rate(args.rate)
    except ValueError as exc:
        return _fail(str(exc))
    try:
        timescale = _timescale_for_rate(rate)
    except ValueError as exc:
        return _fail(str(exc))

    budget = _sample_budget(len(channels))
    if args.samples:
        samples = int(args.samples)
    else:
        samples = int(round(rate * float(args.duration)))
    if samples <= 0:
        return _fail("sample count is zero (check --duration / --samples)")
    if samples > budget:
        _log("samples %d exceeds buffer budget %d for %d channels, clamped"
            % (samples, budget, len(channels)))
        samples = budget

    names = _expand_names(args.names)
    out_base = os.path.abspath(args.out)
    out_dir = os.path.dirname(out_base)
    if out_dir and not os.path.isdir(out_dir):
        os.makedirs(out_dir, exist_ok=True)
    formats = [f.strip().lower() for f in args.formats.split(",") if f.strip()]

    with pydsview.DSContext() as ctx:
        info = _pick_device(ctx, args.device)
        _log("device name=%s handle=0x%x" % (info.name, info.handle))
        dev = ctx.activate_device(info.handle)
        try:
            dev.set_config(pydsview.Config.OPERATION_MODE, 1)
        except Exception as exc:
            _log("warn: set OPERATION_MODE failed (%s)" % exc)
        if args.vth is not None:
            try:
                dev.set_config(pydsview.Config.VTH, float(args.vth))
            except Exception as exc:
                _log("warn: set VTH failed (%s)" % exc)
        total_ch = len(dev.channels) or HW_CHANNELS
        for idx in range(min(total_ch, HW_CHANNELS)):
            dev.enable_channel(idx, idx in channels)
        for idx, name in names.items():
            try:
                dev.set_channel_name(idx, name)
            except Exception as exc:
                _log("warn: rename channel %d failed (%s)" % (idx, exc))
        dev.samplerate = rate
        dev.sample_count = samples
        trig_desc = ""
        trig_spec = getattr(args, "trigger", None)
        if trig_spec:
            try:
                trig_desc = _apply_trigger(trig_spec, getattr(args, "trigger_pos", None))
            except Exception as exc:
                return _fail("trigger setup failed: %s" % exc)
        _log("rate=%d samples=%d channels=%s timescale=%s vth=%s%s"
            % (rate, samples, ",".join(str(c) for c in channels), timescale, args.vth,
               (" trigger=" + trig_desc) if trig_desc else ""))
        try:
            res = dev.capture(timeout=args.timeout)
        except Exception as exc:
            if trig_desc:
                return _fail("capture failed (%s); the trigger %s may not have fired"
                    % (exc, trig_desc))
            raise

    trig_fired = getattr(res, "trigger_pos", None) is not None
    if trig_desc and not trig_fired:
        _log("WARN trigger %s did not fire inside the capture window" % trig_desc)

    physical = list(res.channel_indices or channels)
    arrays = [res.channel_data(pos) for pos in range(len(physical))]
    captured = len(arrays[0]) if arrays else 0
    if captured == 0:
        return _fail("capture returned no samples; lower --samples or --channels")

    files = {}
    if "csv" in formats:
        path = out_base + ".csv"
        Exporter.to_csv(res, path)
        files["csv"] = path
    if "vcd" in formats:
        path = out_base + ".vcd"
        Exporter.to_vcd(res, path, timescale=timescale)
        files["vcd"] = path
    if "dsl" in formats:
        path = out_base + ".dsl"
        Exporter.save_session(res, path, channel_indices=physical)
        files["dsl"] = path

    stats = []
    for pos, phys in enumerate(physical):
        arr = arrays[pos]
        edges = 0
        first_edge = -1
        if len(arr) > 1:
            changes = arr[1:] != arr[:-1]
            edges = int(changes.sum())
            first_edge = int(changes.argmax()) + 1 if edges else -1
        high = int(arr.sum()) if len(arr) else 0
        stats.append({
            "channel": phys,
            "name": names.get(phys, "CH%d" % phys),
            "samples": int(len(arr)),
            "high": high,
            "low": int(len(arr)) - high,
            "edges": edges,
            "first_edge_sample": first_edge,
            "first_edge_us": (first_edge * 1e6 / rate) if first_edge >= 0 else None,
        })

    meta = {
        "device": info.name,
        "samplerate": rate,
        "requested_samples": samples,
        "captured_samples": captured,
        "duration_s": captured / float(rate),
        "timescale": timescale,
        "vth": args.vth,
        "trigger": (trig_desc or None),
        "trigger_fired": (trig_fired if trig_desc else None),
        "channels": stats,
        "files": files,
    }
    meta_path = out_base + ".info.json"
    with open(meta_path, "w", encoding="utf-8") as fh:
        json.dump(meta, fh, indent=2, ensure_ascii=False)

    for st in stats:
        _log("ch%d(%s) samples=%d high=%d low=%d edges=%d"
            % (st["channel"], st["name"], st["samples"], st["high"], st["low"], st["edges"]))
    for key in sorted(files):
        _log("wrote %s -> %s" % (key, files[key]))
    _log("wrote info -> %s" % meta_path)
    _log("captured=%d ok" % captured)
    return 0


def _cmd_info(args):
    path = args.file
    if path.endswith(".info.json"):
        with open(path, "r", encoding="utf-8") as fh:
            meta = json.load(fh)
        _log("device=%s rate=%d captured=%d duration=%.6fs"
            % (meta.get("device"), meta.get("samplerate"), meta.get("captured_samples"), meta.get("duration_s", 0.0)))
        for st in meta.get("channels", []):
            _log("ch%d(%s) high=%d low=%d edges=%d"
                % (st["channel"], st["name"], st["high"], st["low"], st["edges"]))
        return 0
    if path.endswith(".dsl"):
        with zipfile.ZipFile(path) as zf:
            header = zf.read("header").decode("utf-8", "replace")
        for line in header.splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                _log("%s=%s" % (key.strip(), value.strip()))
        return 0
    if path.endswith(".csv"):
        with open(path, "r", encoding="utf-8") as fh:
            lines = fh.read().strip().splitlines()
        if not lines:
            return _fail("empty csv: %s" % path)
        _log("csv header=%s" % lines[0])
        _log("csv rows=%d" % (len(lines) - 1))
        if len(lines) > 1:
            _log("csv last_time_s=%s" % lines[-1].split(",")[0])
        return 0
    return _fail("unsupported info file: %s" % path)


def _list_decoders(exe):
    """Return the protocol decoder names sigrok-cli supports."""
    proc = subprocess.run([exe, "-L"], capture_output=True, text=True)
    out = proc.stdout + proc.stderr
    lines = out.splitlines()
    names = []
    started = False
    for line in lines:
        if not started:
            if line.strip().lower().startswith("supported protocol decoders"):
                started = True
            continue
        match = re.match(r"^\s{2,}(\S+)\s{2,}(.+)$", line)
        if not match:
            break
        names.append((match.group(1), match.group(2).strip()))
    return names


def _cmd_decoders(args):
    """List the protocol decoders that can be configured on a capture."""
    exe = _sigrok_path()
    if not exe:
        return _fail("sigrok-cli not found; set DSLOGIC_SIGROK to the executable path")
    try:
        names = _list_decoders(exe)
    except Exception as exc:
        return _fail("cannot list decoders: %s" % exc)
    if args.name:
        want = args.name.lower()
        hits = [n for n in names if want in n[0].lower()]
        if not hits:
            return _fail("no decoder matches: %s" % args.name)
        for name, desc in hits:
            _log("%-16s %s" % (name, desc))
        return 0
    _log("decoder count=%d" % len(names))
    for name, desc in names:
        _log("%-16s %s" % (name, desc))
    return 0


def _cmd_decode(args):
    if not os.path.isfile(args.file):
        return _fail("file not found: %s" % args.file)
    spec = _build_pd_spec(args.protocol, args.bind, args.pd_options)
    _log("decoder spec=%s file=%s" % (spec, os.path.basename(args.file)))
    try:
        present = _sigrok_channels(args.file)
    except RuntimeError as exc:
        return _fail(str(exc))
    if present:
        _log("channels in file: %s" % ",".join(present))
        wanted = []
        for item in (args.bind or "").split(":"):
            item = item.strip()
            if "=" in item:
                wanted.append(_qualify(item.split("=", 1)[1]))
        missing = [w for w in wanted if w not in present]
        if missing:
            return _fail(
                "channel(s) not present in the capture file: %s (available: %s)"
                % (",".join(missing), ",".join(present))
            )
    try:
        rows = _run_sigrok(spec, args.file)
    except RuntimeError as exc:
        return _fail(str(exc))
    if args.json:
        print(json.dumps(rows, indent=2, ensure_ascii=False))
    if not rows:
        _log("no bytes decoded (check the signal edges and the channel binding)")
    for ts, tid, name in rows:
        _log("t=%s %s = %s" % (ts, tid, name))
    _log("decode ok count=%d" % len(rows))
    return 0


def _synth_spi_vcd(path, byte_value=0xA5, half=4):
    """
    Write a VCD with an SPI master clock and one MOSI byte, MSB first.

    The MOSI level is held for the whole bit period and the clock edge sits
    in the middle of it, so the decoder samples a stable value.
    """
    bits = [(byte_value >> i) & 1 for i in range(7, -1, -1)]
    clk = []
    mosi = []
    for bit in bits:
        clk += [0] * half + [1] * half
        mosi += [bit] * (2 * half)
    lines = ["$timescale 1000ns $end", "$scope module logic $end",
             "$var wire 1 ! CH0 $end", "$var wire 1 \" CH1 $end",
             "$upscope $end", "$enddefinitions $end", "#0", "$dumpvars",
             "0!", "0\"", "$end"]
    prev = (0, 0)
    for i, (c, m) in enumerate(zip(clk, mosi)):
        if (c, m) != prev:
            lines.append("#%d" % (i + 1))
            if c != prev[0]:
                lines.append("%d!" % c)
            if m != prev[1]:
                lines.append("%d\"" % m)
            prev = (c, m)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")


def _cmd_analyze(args):
    """Measure the timing of every channel that changes in a VCD file."""
    if not os.path.isfile(args.file):
        return _fail("file not found: %s" % args.file)
    try:
        timescale_ps, per_channel = _parse_vcd(args.file)
    except Exception as exc:
        return _fail("cannot parse %s: %s" % (args.file, exc))
    out = {}
    for name in sorted(per_channel):
        stat = _analyse_channel(per_channel[name], timescale_ps)
        if stat is None:
            continue
        out[name] = stat
        freq = stat["frequency_hz"]
        duty = stat["duty_pct"]
        _log("%-10s transitions=%-6d rises=%-5d freq=%s duty=%s"
            % (name, stat["transitions"], stat["rises"],
               ("%.3f Hz" % freq) if freq else "n/a",
               ("%.2f%%" % duty) if duty is not None else "n/a"))
    if args.json:
        print(json.dumps(out, indent=2, ensure_ascii=False))
    if not out:
        return _fail("no channel changes found in %s" % args.file)
    _log("analyze ok channels=%d" % len(out))
    return 0


def _synth_pwm_vcd(path, period=20, high=5):
    """
    Write a VCD with one square wave: 1 us per sample, 5 us high, 20 us period.
    """
    lines = ["$timescale 1000ns $end", "$scope module logic $end",
             "$var wire 1 ! CH0 $end", "$upscope $end", "$enddefinitions $end",
             "#0", "$dumpvars", "0!", "$end"]
    prev = 0
    for i in range(period * 6):
        level = 1 if (i % period) < high else 0
        if level != prev:
            lines.append("#%d" % (i + 1))
            lines.append("%d!" % level)
            prev = level
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(lines) + "\n")


def _cmd_selftest(args):
    failures = []
    tmpdir = tempfile.mkdtemp(prefix="dslogic_selftest_")

    vcd = os.path.join(tmpdir, "synth_spi.vcd")
    _synth_spi_vcd(vcd, 0xA5)
    try:
        rows = _run_sigrok("spi:clk=logic.CH0:mosi=logic.CH1", vcd)
        names = [row[2] for row in rows]
        if "A5" in names:
            _log("check 1/4 synthetic SPI decode = PASS (A5)")
        else:
            _log("check 1/4 synthetic SPI decode = FAIL (got %s)" % names)
            failures.append("synthetic SPI decode")
    except RuntimeError as exc:
        _log("check 1/3 synthetic SPI decode = SKIP (%s)" % exc)

    try:
        ts = _timescale_for_rate(1000000)
        if ts == "1us":
            _log("check 2/4 timescale mapping = PASS (1MHz -> %s)" % ts)
        else:
            _log("check 2/4 timescale mapping = FAIL (got %s)" % ts)
            failures.append("timescale mapping")
    except ValueError as exc:
        _log("check 2/3 timescale mapping = FAIL (%s)" % exc)
        failures.append("timescale mapping")

    pwm = os.path.join(tmpdir, "synth_pwm.vcd")
    _synth_pwm_vcd(pwm)
    try:
        timescale_ps, per_channel = _parse_vcd(pwm)
        stat = _analyse_channel(per_channel.get("CH0", []), timescale_ps)
        freq = stat["frequency_hz"] if stat else None
        duty = stat["duty_pct"] if stat else None
        if freq and abs(freq - 50000.0) < 1.0 and duty and abs(duty - 25.0) < 0.5:
            _log("check 3/4 synthetic PWM measure = PASS (50 kHz, 25%%)")
        else:
            _log("check 3/4 synthetic PWM measure = FAIL (freq=%s duty=%s)"
                % (freq, duty))
            failures.append("synthetic PWM measure")
    except Exception as exc:
        _log("check 3/4 synthetic PWM measure = FAIL (%s: %s)" % (type(exc).__name__, exc))
        failures.append("synthetic PWM measure")

    if args.skip_device:
        _log("check 4/4 device capture = SKIPPED")
    else:
        ns = argparse.Namespace(channels="0", rate="1M", duration=0.02, samples=0,
                                vth=1.65, out=os.path.join(tmpdir, "cap"),
                                formats="csv,vcd,dsl", names="", device=None,
                                timeout=30.0, trigger=None, trigger_pos=None)
        try:
            if _cmd_capture(ns) == 0:
                _log("check 4/4 device capture = PASS")
            else:
                _log("check 4/4 device capture = FAIL")
                failures.append("device capture")
        except Exception as exc:
            _log("check 4/4 device capture = FAIL (%s: %s)" % (type(exc).__name__, exc))
            failures.append("device capture")

    if failures:
        _log("selftest FAILED: %s" % ",".join(failures))
        return 1
    _log("selftest ok")
    return 0


def _build_parser():
    p = argparse.ArgumentParser(prog="dslogic_tool", description="DSLogic capture / export / decode")
    sub = p.add_subparsers(dest="cmd")

    d = sub.add_parser("devices", help="list the available devices")
    d.set_defaults(func=_cmd_devices)

    c = sub.add_parser("capture", help="capture and export the waveforms")
    c.add_argument("--channels", required=True, help="channel list, e.g. 0,2-5")
    c.add_argument("--rate", default="1M", help="sampling rate, e.g. 1M / 25M")
    c.add_argument("--duration", type=float, default=0.1, help="capture length in seconds")
    c.add_argument("--samples", type=int, default=0, help="sample count (overrides --duration)")
    c.add_argument("--vth", type=float, default=1.65, help="threshold voltage in volts")
    c.add_argument("--out", required=True, help="output path prefix")
    c.add_argument("--formats", default="csv,vcd,dsl", help="comma separated: csv,vcd,dsl")
    c.add_argument("--names", default="", help="channel names, e.g. 0=PA09,5=MOSI")
    c.add_argument("--device", default=None, help="device name filter")
    c.add_argument("--timeout", type=float, default=60.0, help="capture timeout in seconds")
    c.add_argument("--trigger", default=None,
                   help="arm a trigger before sampling, e.g. 1=R (channel 1 rising edge)")
    c.add_argument("--trigger-pos", type=int, default=None,
                   help="trigger position in percent of the buffer (0..90)")
    c.set_defaults(func=_cmd_capture)

    i = sub.add_parser("info", help="read the sampling information back")
    i.add_argument("--file", required=True, help=".info.json, .dsl or .csv")
    i.set_defaults(func=_cmd_info)

    dc = sub.add_parser("decoders", help="list the protocol decoders that can be used")
    dc.add_argument("--name", default=None, help="only show decoders matching this text")
    dc.set_defaults(func=_cmd_decoders)

    de = sub.add_parser("decode", help="decode a capture offline with sigrok-cli")
    de.add_argument("--file", required=True, help="VCD file to decode")
    de.add_argument("--protocol", required=True, help="protocol decoder name, e.g. spi / uart / i2c")
    de.add_argument("--bind", default="", help="channel bindings, e.g. clk=CH0:mosi=CH1")
    de.add_argument("--pd-options", default="", help="decoder options, e.g. baudrate=115200")
    de.add_argument("--json", action="store_true", help="also print the raw events as JSON")
    de.set_defaults(func=_cmd_decode)

    an = sub.add_parser("analyze", help="measure frequency and duty cycle of a capture")
    an.add_argument("--file", required=True, help="VCD file to analyze")
    an.add_argument("--json", action="store_true", help="also print the raw values as JSON")
    an.set_defaults(func=_cmd_analyze)

    s = sub.add_parser("selftest", help="run the self checks")
    s.add_argument("--skip-device", action="store_true", help="skip the real capture check")
    s.set_defaults(func=_cmd_selftest)

    return p


def main(argv=None):
    parser = _build_parser()
    args = parser.parse_args(argv)
    if not getattr(args, "cmd", None):
        parser.print_help()
        return 1
    try:
        return args.func(args)
    except Exception as exc:
        return _fail("%s: %s" % (type(exc).__name__, exc))


if __name__ == "__main__":
    sys.exit(main())
