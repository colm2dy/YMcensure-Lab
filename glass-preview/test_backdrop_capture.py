"""Portable fake transport/clock tests; no simulator, app, real content or network."""
import contextlib
import io
import json
import os
from pathlib import Path
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

import backdrop_capture as b


class Clock:
    def __init__(self):
        self.now = 1000.0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


class FakeTransport:
    def __init__(self, clock, captures=(), results=()):
        self.clock = clock
        self.captures = iter(captures)
        self.results = iter(results)
        self.calls = []

    def __call__(self, argv, deadline, operation, timeout_reason, stdout=None):
        if argv[0] == "simctl" and argv[1] == "io":
            path = Path(argv[-1])
            self.calls.append(("shot", path.name))
            # Leave an inert partial payload even for timeout cases.
            path.write_bytes(b.PNG + b"synthetic")
            self.clock.sleep(next(self.captures, .2))
            deadline.remaining(operation, timeout_reason)
            return 0
        if argv[0] == "analyzer":
            self.calls.append(("analyze", argv[-1]))
            self.clock.sleep(.1)
            result = next(self.results, 0)
            stdout.write(json.dumps({"synthetic": result}).encode())
            deadline.remaining(operation, timeout_reason)
            return result
        self.calls.append((argv[1], argv[-1]))
        deadline.remaining(operation, timeout_reason)
        return 0


class HarnessTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        root = Path(self.directory.name)
        self.docs = root / "documents"
        self.screens = root / "screens"
        self.docs.mkdir()
        self.screens.mkdir()
        self.clock = Clock()
        p1 = patch.object(b.time, "monotonic", self.clock.monotonic)
        p2 = patch.object(b.time, "sleep", self.clock.sleep)
        p1.start()
        p2.start()
        self.addCleanup(p2.stop)
        self.addCleanup(p1.stop)
        silence = contextlib.redirect_stdout(io.StringIO())
        silence.__enter__()
        self.addCleanup(silence.__exit__, None, None, None)
        self.transport = None
        self.h = None

    def fixture(self, captures=(), results=()):
        self.transport = FakeTransport(self.clock, captures, results)
        self.h = b.Capture("simctl", "DEMO", "fixture", self.docs,
                           self.screens, "analyzer", self.transport, token="a"*32)

    def idle_ready(self, token=None):
        self.h.marker("preflight.ready").write_text(token or self.h.token)

    def stage_ready(self, stage="on", token=None):
        self.h.marker(stage + ".ready.json").write_text(
            json.dumps({"stage": stage, "runToken": token or self.h.token}))

    def why(self, fn, reason):
        with self.assertRaises(b.Failure) as ctx:
            fn()
        self.assertEqual(ctx.exception.reason, reason)

    def assert_not_accepted(self, stage="on"):
        self.assertFalse(self.h.marker(stage + ".ack").exists())
        self.assertFalse((self.screens / f"backdrop-{stage}.png").exists())

    def test_complete_same_token_fake_handshake_and_final_analysis(self):
        self.fixture(captures=[37, 1, 1])
        original = b.publish
        def fixture_publish(path, value, deadline, reason):
            original(path, value, deadline, reason)
            self.assertEqual(value, self.h.token)
            if path.name == "backdrop-start.request":
                self.stage_ready("off-before")
            elif path.name == "backdrop-off-before.ack":
                self.stage_ready("on")
            elif path.name == "backdrop-on.ack":
                self.stage_ready("off-after")
            elif path.name == "backdrop-off-after.ack":
                self.h.marker("complete").write_text(
                    "PASS same-window backdrop off/on/off with original native fixture controls\n" + self.h.token)
        def runner(argv, deadline, operation, reason, stdout=None):
            result = self.transport(argv, deadline, operation, reason, stdout=stdout)
            if argv[0] == "simctl" and argv[1] == "launch":
                self.assertEqual(argv[-1], self.h.token)
                self.idle_ready()
            return result
        self.h.runner = runner
        with patch.object(b, "publish", fixture_publish):
            self.h.run()
        self.assertTrue((self.screens / "backdrop-pixel-report.json").is_file())
        for stage in b.STAGES:
            self.assertEqual(self.h.marker(stage + ".ack").read_text(), self.h.token)
            self.assertTrue((self.screens / f"backdrop-{stage}.png").is_file())
        self.assertEqual([c[1] for c in self.transport.calls if c[0] == "shot"], [
            "warmup.png",
            "backdrop-off-before-attempt-1-prior.png", "backdrop-off-before-attempt-1-current.png",
            "backdrop-on-attempt-1-prior.png", "backdrop-on-attempt-1-current.png",
            "backdrop-off-after-attempt-1-prior.png", "backdrop-off-after-attempt-1-current.png",
        ])
        self.assertEqual(len([c for c in self.transport.calls if c[0] == "analyze"]), 4)
        self.assertFalse(any(p.name in {"warmup.png", "prior.png", "current.png"} for p in self.screens.iterdir()))

    def test_preflight_cold_warmup_only_stays_disposable(self):
        self.fixture(captures=[37, 1, 1])
        self.idle_ready()
        self.h.preflight(b.Deadline.after(75))
        self.assertEqual(self.h.marker("start.request").read_text(), self.h.token)
        self.assertEqual([n for _, n in self.transport.calls], ["warmup.png"])
        self.assertEqual(list(self.screens.iterdir()), [], "preflight must not become evidence")
        self.assertEqual(list(self.screens.parent.glob("backdrop-preflight-*")), [])

    def test_warmup_timeout_has_no_start_or_second_capture(self):
        self.fixture(captures=[46])
        self.idle_ready()
        self.why(lambda: self.h.preflight(b.Deadline.after(75)), "PREFLIGHT_TIMEOUT")
        self.assertFalse(self.h.marker("start.request").exists())
        self.assertEqual(len(self.transport.calls), 1)

    def test_actual_baseline_first_capture_timeout_never_acks(self):
        self.fixture(captures=[1, 6])
        self.idle_ready()
        self.h.preflight(b.Deadline.after(75))
        self.stage_ready("off-before")
        self.why(lambda: self.h.stage("off-before"), "TRANSPORT_TIMEOUT")
        self.assertTrue(self.h.marker("start.request").exists())
        self.assert_not_accepted("off-before")
        self.assertEqual([n for _, n in self.transport.calls],
                         ["warmup.png", "backdrop-off-before-attempt-1-prior.png"])

    def test_actual_baseline_pair_includes_gap_and_stops_before_analyzer(self):
        self.fixture(captures=[2.4, 2.4])
        self.stage_ready("off-before")
        self.why(lambda: self.h.stage("off-before"), "TRANSPORT_TIMEOUT")
        self.assert_not_accepted("off-before")
        self.assertEqual([c[0] for c in self.transport.calls], ["shot", "shot"])

    def test_actual_baseline_pair_under_five_seconds_analyzes_and_acks(self):
        self.fixture(captures=[2.2, 2.2])
        self.stage_ready("off-before")
        self.h.stage("off-before")
        self.assertEqual([c[0] for c in self.transport.calls], ["shot", "shot", "analyze"])
        self.assertEqual(self.h.marker("off-before.ack").read_text(), self.h.token)

    def test_baseline_timeout_aborts_all_later_stages(self):
        self.fixture(captures=[1, 2.4, 2.4])
        original = b.publish
        def fixture_publish(path, value, deadline, reason):
            original(path, value, deadline, reason)
            if path.name == "backdrop-start.request":
                self.stage_ready("off-before")
            elif path.name == "backdrop-off-before.ack":
                self.fail("failed baseline must not arm next stage")
        def runner(argv, deadline, operation, reason, stdout=None):
            result = self.transport(argv, deadline, operation, reason, stdout=stdout)
            if argv[0] == "simctl" and argv[1] == "launch":
                self.idle_ready()
            return result
        self.h.runner = runner
        with patch.object(b, "publish", fixture_publish):
            self.why(self.h.run, "TRANSPORT_TIMEOUT")
        self.assert_not_accepted("off-before")
        self.assertFalse(self.h.marker("on.ready.json").exists())
        self.assertEqual([n for op, n in self.transport.calls if op == "shot"],
                         ["warmup.png", "backdrop-off-before-attempt-1-prior.png",
                          "backdrop-off-before-attempt-1-current.png"])

    def test_missing_baseline_ready_never_captures(self):
        self.fixture()
        self.why(lambda: self.h.stage("off-before"), "STAGE_READY_TIMEOUT")
        self.assertEqual(self.transport.calls, [])
        self.assert_not_accepted("off-before")

    def test_stale_baseline_token_never_captures(self):
        self.fixture()
        self.stage_ready("off-before", token="b"*32)
        self.why(lambda: self.h.stage("off-before"), "STALE_MARKER")
        self.assertEqual(self.transport.calls, [])
        self.assert_not_accepted("off-before")

    def test_baseline_late_analyzer_does_not_arm_probe(self):
        self.fixture(captures=[1, 1])
        self.stage_ready("off-before")
        def late(argv, deadline, operation, reason, stdout=None):
            if argv[0] == "analyzer":
                stdout.write(b'{"synthetic":0}')
                self.clock.sleep(20)
                return 0
            return self.transport(argv, deadline, operation, reason, stdout=stdout)
        self.h.runner = late
        self.why(lambda: self.h.stage("off-before"), "ANALYZER_TIMEOUT")
        self.assert_not_accepted("off-before")

    def test_entire_idle_deadline_and_missing_marker(self):
        self.fixture()
        self.why(lambda: self.h.preflight(b.Deadline.after(.25)), "PREFLIGHT_TIMEOUT")
        self.assertEqual(self.transport.calls, [])
        self.assertFalse(self.h.marker("start.request").exists())
        self.fixture(captures=[2.1])
        self.idle_ready()
        self.why(lambda: self.h.preflight(b.Deadline.after(2)), "PREFLIGHT_TIMEOUT")
        self.assertEqual(len(self.transport.calls), 1)
        self.assertFalse(self.h.marker("start.request").exists())

    def test_run_terminates_then_clears_stale_handshake_before_launch(self):
        self.fixture()
        self.idle_ready("b"*32)
        self.h.marker("start.request").write_text("old")
        self.h.marker("on.ack").write_text("old")
        def launch(deadline):
            self.assertEqual(self.transport.calls[0][0], "terminate")
            self.assertEqual(list(self.docs.iterdir()), [])
            raise b.Failure("PREFLIGHT_ERROR", "inert launch refusal")
        with patch.object(self.h, "launch", launch):
            self.why(self.h.run, "PREFLIGHT_ERROR")
        self.assertEqual(len(self.transport.calls), 1)

    def test_stale_markers_fail_or_are_removed_before_new_launch(self):
        self.fixture()
        self.idle_ready("b"*32)
        self.why(lambda: self.h.preflight(b.Deadline.after(75)), "STALE_MARKER")
        self.stage_ready(token="b"*32)
        self.why(lambda: self.h.stage("on"), "STALE_MARKER")
        self.assertEqual(self.transport.calls, [])
        self.assert_not_accepted()
        for name in ("start.request", "complete", "on.ack", "off-before.ack", "off-after.ready.json"):
            self.h.marker(name).write_text("old")
        self.h.clear_handshake()
        self.assertEqual(list(self.docs.iterdir()), [])

    def test_expired_ready_marker_never_captures(self):
        self.fixture()
        self.stage_ready()
        os.utime(self.h.marker("on.ready.json"), (time.time()-11, time.time()-11))
        self.why(lambda: self.h.stage("on"), "HOST_DEADLINE")
        self.assertEqual(self.transport.calls, [])
        self.assert_not_accepted()

    def test_first_overrun_prevents_second_capture_analyzer_and_ack(self):
        self.fixture(captures=[9])
        self.stage_ready()
        self.why(lambda: self.h.stage("on"), "TRANSPORT_TIMEOUT")
        self.assertEqual(self.transport.calls, [("shot", "backdrop-on-attempt-1-prior.png")])
        self.assert_not_accepted()
        self.assertTrue((self.screens / "backdrop-on-attempt-1-prior.png").exists())

    def test_second_overrun_prevents_analyzer_and_ack(self):
        self.fixture(captures=[1, 8])
        self.stage_ready()
        self.why(lambda: self.h.stage("on"), "TRANSPORT_TIMEOUT")
        self.assertEqual([c[0] for c in self.transport.calls], ["shot", "shot"])
        self.assert_not_accepted()

    def test_late_return_of_success_is_still_timeout(self):
        self.fixture()
        self.stage_ready()
        def late(argv, deadline, operation, reason, stdout=None):
            if argv[0] == "simctl" and argv[1] == "io":
                self.transport.calls.append(("shot", Path(argv[-1]).name))
                Path(argv[-1]).write_bytes(b.PNG + b"late")
                self.clock.sleep(9)
                return 0  # deliberately misbehaving fake transport
            return self.transport(argv, deadline, operation, reason, stdout=stdout)
        self.h.runner = late
        self.why(lambda: self.h.stage("on"), "TRANSPORT_TIMEOUT")
        self.assertEqual(len(self.transport.calls), 1)
        self.assert_not_accepted()

    def test_stable_wrong_is_not_a_retry(self):
        self.fixture(results=[1, 0])
        self.stage_ready()
        self.why(lambda: self.h.stage("on"), "STAGE_INVALID_EVIDENCE")
        self.assertEqual([c[0] for c in self.transport.calls], ["shot", "shot", "analyze"])
        self.assert_not_accepted()

    def test_only_unsettled_75_can_retry_then_ack_valid_pair(self):
        self.fixture(results=[75, 0])
        self.stage_ready()
        self.h.stage("on")
        self.assertEqual([c[0] for c in self.transport.calls],
                         ["shot", "shot", "analyze", "shot", "shot", "analyze"])
        self.assertEqual(self.h.marker("on.ack").read_text(), self.h.token)
        current = self.screens / "backdrop-on-attempt-2-current.png"
        self.assertTrue(os.path.samefile(current, self.screens / "backdrop-on.png"))

    def test_75_cannot_retry_beyond_three_or_deadline(self):
        self.fixture(results=[75, 75, 75, 0])
        self.stage_ready()
        self.why(lambda: self.h.stage("on"), "STAGE_UNSETTLED")
        self.assertEqual(len(self.transport.calls), 9)
        self.assert_not_accepted()

        self.h.clear_handshake()
        self.fixture(captures=[4.1, 3.1], results=[75, 0])
        self.stage_ready("off-after")
        self.why(lambda: self.h.stage("off-after"), "HOST_DEADLINE")
        # First in-budget 75 may try again; remaining deadline won't fit the
        # next settle/capture pair. No accepted screenshot or ack.
        self.assert_not_accepted("off-after")

    def test_late_analyzer_success_never_acknowledged(self):
        self.fixture()
        self.stage_ready()
        def late(argv, deadline, operation, reason, stdout=None):
            if argv[0] == "analyzer":
                stdout.write(b'{"synthetic":0}')
                self.clock.sleep(9)
                return 0
            return self.transport(argv, deadline, operation, reason, stdout=stdout)
        self.h.runner = late
        self.why(lambda: self.h.stage("on"), "ANALYZER_TIMEOUT")
        self.assert_not_accepted()

    def test_ack_publishing_monotonic_guard_retracts_link_and_ack(self):
        self.fixture()
        self.stage_ready()
        original = b.publish
        def late(path, value, deadline, reason):
            original(path, value, deadline, reason)
            self.clock.sleep(10)
        with patch.object(b, "publish", late):
            self.why(lambda: self.h.stage("on"), "ACK_TIMEOUT")
        self.assert_not_accepted()
        self.assertTrue((self.screens / "backdrop-on-attempt-1-current.png").exists())

    def test_deadline_before_ack_retracts_link(self):
        self.fixture()
        self.stage_ready()
        original = os.link
        def late(src, dst):
            original(src, dst)
            if Path(dst).name == "backdrop-on.png":
                self.clock.sleep(10)
        with patch.object(b.os, "link", late):
            self.why(lambda: self.h.stage("on"), "HOST_DEADLINE")
        self.assert_not_accepted()


class CommandTests(unittest.TestCase):
    def test_real_timed_out_process_is_killed_and_reaped(self):
        with tempfile.TemporaryDirectory() as folder:
            sentinel = Path(folder) / "should-not-exist"
            pidfile = Path(folder) / "child.pid"
            start = time.monotonic()
            with self.assertRaises(b.Failure) as ctx:
                b.bounded_command([sys.executable, "-c",
                                   "import pathlib,time,sys,os; pathlib.Path(sys.argv[2]).write_text(str(os.getpid())); time.sleep(5); pathlib.Path(sys.argv[1]).touch()",
                                   str(sentinel), str(pidfile)], b.Deadline.after(.4), "fake child", "TRANSPORT_TIMEOUT")
            self.assertEqual(ctx.exception.reason, "TRANSPORT_TIMEOUT")
            self.assertIn("killed and reaped", str(ctx.exception))
            self.assertLess(time.monotonic()-start, 2)
            self.assertFalse(sentinel.exists())
            with self.assertRaises(ProcessLookupError):
                os.kill(int(pidfile.read_text()), 0)


if __name__ == "__main__":
    unittest.main()
