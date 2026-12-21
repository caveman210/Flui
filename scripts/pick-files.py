#!/usr/bin/env python3
"""Open the native XDG Desktop Portal FileChooser (multi-select) and print
selected local file paths as a JSON array to stdout (or [] if cancelled)."""

import json
import os
import re
import subprocess
import sys
import time
import urllib.parse


def main():
    token = f"flui_{os.getpid()}_{int(time.time() * 1000) % 1000000}"

    # Start monitoring before invoking OpenFile so we never miss a fast Response.
    mon = subprocess.Popen(
        [
            "dbus-monitor",
            "--session",
            "type='signal',interface='org.freedesktop.portal.Request',member='Response'",
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )

    try:
        # Give dbus-monitor a moment to attach its match rule.
        time.sleep(0.1)

        call = subprocess.run(
            [
                "busctl",
                "--user",
                "call",
                "org.freedesktop.portal.Desktop",
                "/org/freedesktop/portal/desktop",
                "org.freedesktop.portal.FileChooser",
                "OpenFile",
                "ssa{sv}",
                "",
                "Select files to send",
                "2",
                "handle_token",
                "s",
                token,
                "multiple",
                "b",
                "true",
            ],
            capture_output=True,
            text=True,
        )

        if call.returncode != 0:
            print("[]")
            return

        m = re.search(r'^o "([^"]+)"', call.stdout.strip())
        handle = m.group(1) if m else ""
        if not handle:
            print("[]")
            return

        # Read signal lines for our specific request handle.
        in_our_signal = False
        buf = []
        assert mon.stdout is not None
        for line in mon.stdout:
            if line.startswith("signal "):
                if in_our_signal:
                    break
                if f"path={handle};" in line and "member=Response" in line:
                    in_our_signal = True
                    buf = [line]
            elif in_our_signal:
                buf.append(line)
                if line.strip() == "]" and any("uris" in b for b in buf):
                    break

        payload = "".join(buf)
        # Response code 0 = success, 1 = cancelled, 2 = error
        code_m = re.search(r"\buint32\s+(\d+)", payload)
        if not code_m or int(code_m.group(1)) != 0:
            print("[]")
            return

        uris = re.findall(r'string "(file://[^"]+)"', payload)
        paths = []
        for u in uris:
            parsed = urllib.parse.urlparse(u)
            if parsed.scheme == "file":
                paths.append(urllib.parse.unquote(parsed.path))

        print(json.dumps(paths))
    finally:
        mon.terminate()
        try:
            mon.wait(timeout=1)
        except subprocess.TimeoutExpired:
            mon.kill()


if __name__ == "__main__":
    main()
