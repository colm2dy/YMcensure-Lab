#!/usr/bin/env python3
"""Bounded transport/handshake for the synthetic same-window backdrop fixture."""
import argparse
import json
import os
from pathlib import Path
import signal
import subprocess
import tempfile
import time
import uuid

STAGES = ("off-before", "on", "off-after")
PNG = b"\x89PNG\r\n\x1a\n"


class Failure(Exception):
    def __init__(self, reason, detail):
        super().__init__(detail)
        self.reason = reason


class Deadline:
    def __init__(self, end):
        self.end = end

    @classmethod
    def after(cls, seconds):
        return cls(time.monotonic() + seconds)

    def capped(self, seconds):
        return Deadline(min(self.end, time.monotonic() + seconds))

    def remaining(self, operation, reason="HOST_DEADLINE"):
        left = self.end - time.monotonic()
        if left <= 0:
            raise Failure(reason, f"{operation}: deadline exceeded")
        return left

    def sleep(self, seconds, operation, reason="HOST_DEADLINE"):
        if self.remaining(operation, reason) <= seconds:
            raise Failure(reason, f"{operation}: insufficient time before deadline")
        time.sleep(seconds)
        self.remaining(operation, reason)


def bounded_command(argv, deadline, operation, timeout_reason, stdout=None):
    """One absolute monotonic deadline including launch/wait and completion."""
    deadline.remaining(operation, timeout_reason)
    try:
        proc = subprocess.Popen(argv, stdout=stdout, start_new_session=True)
    except OSError as exc:
        raise Failure("COMMAND_ERROR", f"{operation}: {exc}") from exc
    try:
        result = proc.wait(timeout=deadline.remaining(operation, timeout_reason))
    except (subprocess.TimeoutExpired, Failure) as exc:
        # No pipes: a child cannot keep a communicate()/pipe drain alive.
        # Never continue to a subsequent capture after an overrun.
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        try:
            proc.wait(timeout=1)
        except subprocess.TimeoutExpired as unreaped:
            raise Failure(timeout_reason, f"{operation}: timed out; killed group could not be reaped") from unreaped
        raise Failure(timeout_reason, f"{operation}: timed out; killed and reaped") from exc
    deadline.remaining(operation, timeout_reason)
    return result


def remove(path):
    path.unlink(missing_ok=True)


def publish(path, value, deadline, reason):
    """Publish exactly one complete request/ack; never replace an old marker."""
    temp = None
    try:
        deadline.remaining(f"publish {path.name}", reason)
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                         prefix=".backdrop-request-", delete=False) as handle:
            temp = Path(handle.name)
            handle.write(value)
        deadline.remaining(f"publish {path.name}", reason)
        os.link(temp, path)
        deadline.remaining(f"publish {path.name}", reason)
    finally:
        if temp is not None:
            remove(temp)


def write_failure(path, stage, exc):
    reason = exc.reason if isinstance(exc, Failure) else "HARNESS_ERROR"
    report = {"result": "FAIL", "stage": stage, "reason": reason, "detail": str(exc)}
    path.write_text(json.dumps(report) + "\n", encoding="utf-8")
    print(f"Backdrop {stage}: {reason}: {exc}", flush=True)


class Capture:
    def __init__(self, simctl, udid, bundle, documents, screens, analyzer, runner=bounded_command, token=None):
        self.simctl = simctl
        self.udid = udid
        self.bundle = bundle
        self.documents = Path(documents)
        self.screens = Path(screens)
        self.analyzer = str(analyzer)
        self.runner = runner
        self.token = token or uuid.uuid4().hex

    def marker(self, suffix):
        return self.documents / ("backdrop-" + suffix)

    def clear_handshake(self):
        for suffix in ("preflight.ready", "start.request", "complete"):
            remove(self.marker(suffix))
        for stage in STAGES:
            remove(self.marker(stage + ".ready.json"))
            remove(self.marker(stage + ".ack"))

    def sim(self, *args):
        return [self.simctl, *args]

    def wait_marker(self, path, deadline, reason):
        while True:
            deadline.remaining(f"wait for {path.name}", reason)
            if path.is_file() and path.stat().st_size:
                return
            deadline.sleep(.1, f"wait for {path.name}", reason)

    def stop(self):
        # Missing/terminated process is fine, but transport must not hang.
        self.runner(self.sim("terminate", self.udid, self.bundle), Deadline.after(5),
                    "terminate fixture", "TRANSPORT_TIMEOUT")

    def launch(self, deadline):
        status = self.runner(self.sim("launch", self.udid, self.bundle, "--backdrop-capture",
                                      "--backdrop-run-token", self.token),
                             deadline.capped(15), "launch fixture", "PREFLIGHT_TIMEOUT")
        if status:
            raise Failure("PREFLIGHT_ERROR", f"fixture launch exited {status}")

    def shot(self, path, deadline, timeout_reason):
        status = self.runner(self.sim("io", self.udid, "screenshot", str(path)),
                             deadline, f"capture {path.name}", timeout_reason)
        deadline.remaining(f"capture {path.name}", timeout_reason)
        if status:
            raise Failure("TRANSPORT_ERROR", f"capture {path.name} exited {status}")
        if not path.is_file():
            raise Failure("TRANSPORT_ERROR", f"capture {path.name} did not produce a file")
        with path.open("rb") as handle:
            if handle.read(len(PNG)) != PNG or not handle.read(1):
                raise Failure("TRANSPORT_ERROR", f"capture {path.name} missing PNG payload")
        deadline.remaining(f"validate {path.name}", timeout_reason)

    def preflight(self, idle):
        # Warm the exact synthetic process/root once. The disposable frame
        # never becomes evidence. Measure transport on the *new*, canonical
        # off-before pair instead of capturing a redundant idle pair.
        request = self.marker("start.request")
        try:
            ready = self.marker("preflight.ready")
            self.wait_marker(ready, idle.capped(10), "PREFLIGHT_TIMEOUT")
            if ready.read_text(encoding="utf-8") != self.token:
                raise Failure("STALE_MARKER", "preflight ready token mismatch")
            with tempfile.TemporaryDirectory(dir=self.screens.parent, prefix="backdrop-preflight-") as folder:
                temp = Path(folder)
                warmup = time.monotonic()
                self.shot(temp / "warmup.png", idle.capped(45), "PREFLIGHT_TIMEOUT")
                print(f"Backdrop idle warm-up: {time.monotonic()-warmup:.2f}s (not evidence)", flush=True)
            # A fresh request, never an acknowledgment for a timed stage.
            publish(request, self.token, idle, "PREFLIGHT_TIMEOUT")
            idle.remaining("after publishing start request", "PREFLIGHT_TIMEOUT")
        except (Failure, OSError, ValueError) as exc:
            remove(request)
            write_failure(self.screens / "backdrop-preflight-failure.json", "preflight", exc)
            raise

    def stage(self, stage):
        marker = self.marker(stage + ".ready.json")
        ack = self.marker(stage + ".ack")
        accepted = self.screens / f"backdrop-{stage}.png"
        budget = 20 if stage == "off-before" else 10
        try:
            self.wait_marker(marker, Deadline.after(10), "STAGE_READY_TIMEOUT")
            # Anchor to observed marker age so host scheduling delay cannot
            # extend the actual stage. Use monotonic time after that snapshot.
            observed = time.monotonic()
            age = time.time() - marker.stat().st_mtime
            if age < -1 or age >= budget:
                raise Failure("STALE_MARKER" if age < -1 else "HOST_DEADLINE",
                              f"stage marker age {age:.3f}s outside host budget {budget}s")
            deadline = Deadline(observed + budget - max(0, age))
            started = deadline.end - budget
            deadline.remaining("before reading stage marker")
            metadata = marker.read_bytes()
            data = json.loads(metadata)
            if data.get("stage") != stage or data.get("runToken") != self.token:
                raise Failure("STALE_MARKER", f"{stage} marker token/stage mismatch")
            if ack.exists() or accepted.exists():
                raise Failure("STALE_MARKER", f"{stage} acknowledgment or accepted PNG already exists")
            (self.screens / f"backdrop-{stage}.json").write_bytes(metadata)
            deadline.remaining("stage marker retained")
            for attempt in range(1, 4):
                deadline.sleep(2 if attempt == 1 else .4, "stage compositor settle")
                prefix = f"backdrop-{stage}-attempt-{attempt}"
                prior = self.screens / (prefix + "-prior.png")
                current = self.screens / (prefix + "-current.png")
                evidence = self.screens / (prefix + "-samples.json")
                # On timeout keep any attempt PNG (never the accepted name),
                # but do not capture/parse a later or incomplete stage frame.
                # The baseline pair is both the measured transport check and
                # actual evidence. Both frames are newly captured after the
                # canonical token-bound ready marker. A single 5s pair budget
                # (including the gap) is strictly inside the unchanged host
                # stage budget. No on-stage probe admission until baseline ACK.
                pair_started = time.monotonic()
                pair_deadline = deadline.capped(5) if stage == "off-before" else deadline
                self.shot(prior, pair_deadline, "TRANSPORT_TIMEOUT")
                pair_deadline.sleep(.35, "stage pair gap",
                                    "TRANSPORT_TIMEOUT" if stage == "off-before" else "HOST_DEADLINE")
                self.shot(current, pair_deadline, "TRANSPORT_TIMEOUT")
                pair_deadline.remaining("complete measured stage pair", "TRANSPORT_TIMEOUT")
                if stage == "off-before":
                    elapsed = time.monotonic() - pair_started
                    if elapsed >= 5:
                        raise Failure("TRANSPORT_TIMEOUT", "baseline transport pair exceeded 5s")
                    print(f"Backdrop actual off-before pair: {elapsed:.2f}s (pending analyzer)", flush=True)
                deadline.remaining("before stage analysis")
                with evidence.open("wb") as out:
                    status = self.runner([self.analyzer, "--stage-check", str(self.screens), stage,
                                          prior.name, current.name],
                                         deadline, "stage analysis", "ANALYZER_TIMEOUT", stdout=out)
                deadline.remaining("after stage analysis", "ANALYZER_TIMEOUT")
                print(f"Backdrop stage {stage} attempt {attempt}: analyzer status={status}, "
                      f"host elapsed={time.monotonic()-started:.2f}s / {budget}s", flush=True)
                if status == 0:
                    deadline.remaining("before retaining accepted stage")
                    os.link(current, accepted)
                    deadline.remaining("after retaining accepted stage")
                    publish(ack, self.token, deadline, "ACK_TIMEOUT")
                    deadline.remaining("after publishing stage acknowledgment", "ACK_TIMEOUT")
                    return
                if status != 75:
                    raise Failure("STAGE_INVALID_EVIDENCE",
                                  f"{stage} analyzer status {status}; stable incorrect/invalid evidence, not retrying")
                print(f"Backdrop stage {stage} attempt {attempt} still unsettled", flush=True)
            raise Failure("STAGE_UNSETTLED", f"{stage}: exhausted 3 distinct unsettled capture pairs")
        except (Failure, OSError, ValueError, AttributeError) as exc:
            # Preserve attempts/report; retract final link/ack on every failure.
            remove(accepted)
            remove(ack)
            write_failure(self.screens / f"backdrop-{stage}-not-settled.json", stage, exc)
            raise

    def run(self):
        self.stop()
        self.clear_handshake()
        idle = Deadline.after(75)
        self.launch(idle)
        self.preflight(idle)
        for stage in STAGES:
            self.stage(stage)
        marker = self.marker("complete")
        self.wait_marker(marker, Deadline.after(10), "COMPLETION_TIMEOUT")
        expected = "PASS same-window backdrop off/on/off with original native fixture controls\n" + self.token
        if marker.read_text(encoding="utf-8") != expected:
            raise Failure("STALE_MARKER", "backdrop completion token/result mismatch")
        print(expected.splitlines()[0], flush=True)
        report = self.screens / "backdrop-pixel-report.json"
        final_deadline = Deadline.after(30)
        try:
            with report.open("wb") as out:
                status = self.runner([self.analyzer, str(self.screens)], final_deadline,
                                     "final backdrop analysis", "ANALYZER_TIMEOUT", stdout=out)
            final_deadline.remaining("after final backdrop analysis", "ANALYZER_TIMEOUT")
        except (Failure, OSError):
            if report.exists():
                report.replace(self.screens / "backdrop-pixel-report-rejected.json")
            raise
        print(report.read_text(encoding="utf-8"), flush=True)
        if status:
            raise Failure("FINAL_INVALID_EVIDENCE", f"final backdrop analyzer exited {status}")


def main():
    parser = argparse.ArgumentParser()
    for arg in ("simctl", "udid", "bundle", "documents", "screens", "analyzer"):
        parser.add_argument(arg)
    capture = Capture(**vars(parser.parse_args()))
    result = 0
    try:
        capture.run()
    except (Failure, OSError, ValueError, AttributeError) as exc:
        result = 1
        write_failure(capture.screens / "backdrop-capture-failure.json", "capture", exc)
        try:
            capture.stop()
        except (Failure, OSError) as stop_error:
            print(f"Backdrop cleanup: {stop_error}", flush=True)
    # Retain and print all analyzer reports, but not inside stage deadlines.
    for stage in STAGES:
        for attempt in range(1, 4):
            path = capture.screens / f"backdrop-{stage}-attempt-{attempt}-samples.json"
            if path.exists():
                try:
                    print(path.read_text(encoding="utf-8", errors="replace"), flush=True)
                except OSError as exc:
                    print(f"Could not print {path.name}: {exc}", flush=True)
                    result = 1
    return result


if __name__ == "__main__":
    raise SystemExit(main())
