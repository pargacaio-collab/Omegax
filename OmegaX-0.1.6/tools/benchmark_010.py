"""Sequential real-scene OpenGL measurements; not an Android FPS prediction."""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("projects", nargs="+", type=Path)
    parser.add_argument("--profiles", default="balanced,ultra")
    parser.add_argument("--frames", type=int, default=90)
    parser.add_argument("--warmup", type=int, default=45)
    parser.add_argument("--display", default=os.environ.get("DISPLAY", ":96"))
    parser.add_argument("--output", type=Path)
    parser.add_argument("--timeout", type=int, default=180)
    parser.add_argument("--cases", default="idle,travel,vfx")
    parser.add_argument("--via-lobby", action="store_true", help="Enter through the actual menu/loading transition and check viewport disposal.")
    args = parser.parse_args()
    output = args.output or Path(tempfile.mkdtemp(prefix="omega-x-benchmark-010-"))
    output.mkdir(parents=True, exist_ok=True)
    script = Path(__file__).with_name("profile_runtime_010.gd").resolve()
    results = []
    for project in args.projects:
        for profile in args.profiles.split(","):
            key = f"{project.name}-{profile}"
            result_path = output / f"{key}.json"
            env = os.environ.copy()
            env.update(DISPLAY=args.display, LIBGL_ALWAYS_SOFTWARE="1")
            for variable, suffix in (("XDG_DATA_HOME", "data"), ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache")):
                env[variable] = str(output / key / suffix)
            command = ["godot", "--path", str(project.resolve()), "--rendering-method", "gl_compatibility",
                       "--rendering-driver", "opengl3", "--audio-driver", "Dummy", "--script", str(script), "--",
                       f"--profile={profile}", f"--frames={args.frames}", f"--warmup={args.warmup}",
                       f"--cases={args.cases}", f"--output={result_path}"]
            if args.via_lobby:
                command.append("--via-lobby")
            log = output / f"{key}.log"
            try:
                completed = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                           text=True, timeout=args.timeout)
            except subprocess.TimeoutExpired as error:
                captured = error.stdout or ""
                if isinstance(captured, bytes):
                    captured = captured.decode(errors="replace")
                log.write_text(captured + f"\nBENCHMARK TIMEOUT after {args.timeout} seconds\n")
                raise RuntimeError(f"{key}: timeout; reduce samples on a software renderer. See {log}") from error
            log.write_text(completed.stdout)
            errors = [line for line in completed.stdout.splitlines() if line.startswith(("ERROR:", "SCRIPT ERROR:"))]
            if completed.returncode or errors or not result_path.exists():
                raise RuntimeError(f"{key}: exit={completed.returncode}, errors={errors}; see {log}")
            data = json.loads(result_path.read_text())
            data["project"] = str(project.resolve())
            results.append(data)
            print(json.dumps({"version": data["version"], "profile": profile,
                              "cases": [{"case": item["case"], "frame_p50_ms": round(item["frame_ms"]["p50"], 3),
                                         "draw_calls_mean": round(item["draw_calls"]["mean"], 1)} for item in data["cases"]],
                              "subviewports": data["tree"]["subviewports"], "log": str(log)}), flush=True)
            (output / "results.json").write_text(json.dumps(results, indent=2))
    print(f"Recorded {len(results)} runs in {output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
