#!/usr/bin/env python3
"""Exercise Apache's real HTTP tunnel, input and resize in a disposable pod."""
import codecs
import contextlib
import http.client
import json
import re
import secrets
import subprocess
import sys
import threading
import time
import urllib.parse


def message(*fields):
    return (",".join(f"{len(str(v))}.{v}" for v in fields) + ";").encode()


def parse(chunks):
    """Read across HTTP chunks. Lengths count code points, including in split UTF-8."""
    decoder = codecs.getincrementaldecoder("utf-8")()
    data = ""
    row = []
    for chunk in chunks:
        data += decoder.decode(chunk)
        while data:
            end = data.find(".", 0, 10)
            if end < 0:
                if len(data) >= 10:
                    raise ValueError("Invalid Guacamole field length")
                break
            if not data[:end].isascii() or not data[:end].isdecimal():
                raise ValueError("Invalid Guacamole field length")
            size = int(data[:end])
            if size > 8_388_608 or len(row) >= 1024:
                raise ValueError("Oversized Guacamole instruction")
            stop = end + 1 + size
            if stop >= len(data):
                break
            row.append(data[end + 1:stop])
            if data[stop] == ";":
                if row != [""]:
                    yield row
                row = []
            elif data[stop] != ",":
                raise ValueError("Invalid instruction separator")
            data = data[stop + 1:]
    if data or row or decoder.decode(b"", final=True):
        raise ValueError("Truncated Guacamole instruction")


def stream(port, tunnel, session):
    # The servlet can keep a read open until another reader queues. Consume
    # each flushed frame and acknowledge it without waiting for HTTP EOF.
    sequence = 0
    while True:
        with contextlib.closing(http.client.HTTPConnection("127.0.0.1", port, timeout=12)) as conn:
            conn.request("GET", f"/guacamole/tunnel?read:{tunnel}:{sequence}", headers=session)
            sequence += 1
            response = conn.getresponse()
            if response.status != 200:
                raise ValueError(f"Tunnel read returned HTTP {response.status}")
            yield from parse(iter(lambda: response.read1(65536), b""))


def heartbeat(stop, send, interval=5):
    # Match Guacamole.Client's keep-alive while a slow decoder or a host
    # inspection leaves the main reader waiting for the next frame.
    while not stop.wait(interval):
        try:
            send(message("nop"))
        except (OSError, ValueError, http.client.HTTPException):
            # The main reader also detects tunnel closure and reports it.
            return


def capture(container, width, height):
    # Only the disposable trial may capture pixels. Check grim's Wayland
    # path in memory and discard the frame without saving or printing it.
    data = subprocess.check_output([
        "podman", "exec", container, "bash", "-ec", """
        ulimit -c 0
        WAYLAND_DISPLAY=$(hyprctl -j instances | jq -er '.[0].wl_socket')
        export WAYLAND_DISPLAY
        exec timeout 10 grim -o hypr-rdp-1 -t ppm -
        """], timeout=15)
    magic, size, depth, pixels = data.split(b"\n", 3)
    if (magic != b"P6" or size != f"{width} {height}".encode() or depth != b"255"
            or len(pixels) != width * height * 3 or pixels == pixels[:3] * (width * height)):
        raise ValueError("Expected a complete, non-blank screenshot after resizing")
    print(f"PASS grim {width}x{height} RGB capture", flush=True)


def probe(port, password, observe, has_marker, check_capture):
    def exchange(path, body=None, headers=None):
        with contextlib.closing(http.client.HTTPConnection("127.0.0.1", port, timeout=10)) as conn:
            headers = dict(headers or {})
            if isinstance(body, dict):
                headers["Content-Type"] = "application/x-www-form-urlencoded"
                body = urllib.parse.urlencode(body, doseq=True)
            conn.request("GET" if body is None else "POST", "/guacamole/" + path, body, headers)
            response = conn.getresponse()
            if response.status != 200:
                raise ValueError(f"Guacamole returned HTTP {response.status}")
            raw = response.read(8_388_609)
            if len(raw) > 8_388_608:
                raise ValueError("Oversized tunnel response")
            return raw.decode(), response.headers

    auth = json.loads(exchange("api/tokens", dict(username="omarchy", password=password))[0])
    connection = dict(token=auth["authToken"], GUAC_DATA_SOURCE=auth["dataSource"],
                      GUAC_ID="Omarchy", GUAC_TYPE="c", GUAC_WIDTH=1024, GUAC_HEIGHT=724,
                      GUAC_DPI=96, GUAC_TIMEZONE="UTC", GUAC_IMAGE=["image/png", "image/jpeg"])
    tunnel, headers = exchange("tunnel?connect", connection)
    if not re.fullmatch(r"[0-9a-f-]{36}", tunnel) or not headers.get("Guacamole-Tunnel-Token"):
        raise ValueError("No authenticated Guacamole tunnel")
    session = {"Guacamole-Tunnel-Token": headers["Guacamole-Tunnel-Token"]}

    writer = threading.Lock()

    def send(data):
        with writer:
            exchange("tunnel?write:" + tunnel, data, session)

    instructions = stream(port, tunnel, session)

    def read():
        pixels = False
        deadline = time.monotonic() + 12
        for opcode, *args in instructions:
            if time.monotonic() > deadline:
                raise ValueError("Timed out waiting for a desktop frame")
            if opcode in ("error", "disconnect"):
                raise ValueError("RDP connection closed during the trial")
            if opcode == "sync":
                send(message("sync", *args))
                return pixels
            if opcode in ("blob", "png", "jpeg") and args and len(args[-1]) > 256:
                pixels = True
        raise ValueError("Guacamole stream closed")

    stop = threading.Event()
    pulse = threading.Thread(target=heartbeat, args=(stop, send), daemon=True)
    pulse.start()
    try:
        deadline = time.monotonic() + 30
        while not read():
            if time.monotonic() >= deadline:
                raise ValueError("No desktop frame received")
        print("PASS Guacamole authentication and graphics stream", flush=True)
        previous = observe()[2]
        send(b"".join(message("key", key, down) for key, down in (
            (65513, 1), (65293, 1), (65293, 0), (65513, 0))))
        pid = None
        for target in ((1300, 880), (1032, 1376), (1024, 724)):
            deadline = time.monotonic() + 25
            next_resize = 0
            frames = False
            while time.monotonic() < deadline:
                if time.monotonic() >= next_resize:
                    send(message("size", *target))
                    next_resize = time.monotonic() + 1
                frames |= read()
                width, height, terminals = observe()
                fresh = terminals - previous
                if frames and (width, height) == target and fresh:
                    if pid is None:
                        pid = min(fresh)
                    if pid not in fresh:
                        raise ValueError("Terminal did not survive resize")
                    print(f"PASS Alt+Enter, Foot PID {pid}, {width}x{height}", flush=True)
                    break
                time.sleep(.1)
            else:
                raise ValueError(f"Missing frame, terminal or resize at {target}")
        # A terminal error window can still have a PID. Prove that the
        # shell receives real keyboard input after the final resize.
        marker = "/run/desktop/input" + secrets.token_hex(6)
        keys = [ord(c) for c in "touch " + marker] + [65293]
        send(b"".join(message("key", k, down) for k in keys for down in (1, 0)))
        deadline = time.monotonic() + 15
        while not has_marker(marker):
            if time.monotonic() >= deadline:
                raise ValueError("The shell did not receive the typed command")
            time.sleep(.25)
        print("PASS shell received the command after resizing", flush=True)
        check_capture(*target)
    finally:
        stop.set()
        pulse.join()
        with contextlib.suppress(OSError, ValueError, http.client.HTTPException):
            send(message("disconnect"))
        instructions.close()


def inspect(container):
    def query(name):
        return json.loads(subprocess.check_output(
            ["podman", "exec", container, "hyprctl", "-i", "0", "-j", name], timeout=10))

    # During a mode switch the compositor may report no monitor or a short
    # IPC error. Retry both observations together so the sizes stay current.
    for attempt in range(3):
        try:
            monitor, = query("monitors")
            width, height = monitor["width"], monitor["height"]
            if width <= 0 or height <= 0:
                raise ValueError("Inactive desktop display")
            terminals = {c["pid"] for c in query("clients") if c["class"].lower() == "foot"}
            return width, height, terminals
        except (subprocess.CalledProcessError, ValueError, KeyError):
            if attempt == 2:
                raise
            time.sleep(.2)


if __name__ == "__main__":
    try:
        name = sys.argv[2]
        probe(int(sys.argv[1]), sys.stdin.readline().strip(), lambda: inspect(name),
              lambda path: subprocess.run(["podman", "exec", name, "test", "-f", path],
                                          timeout=10).returncode == 0,
              lambda width, height: capture(name, width, height))
    except (KeyError, ValueError, OSError, http.client.HTTPException, subprocess.SubprocessError) as error:
        sys.exit(f"Desktop trial failed: {error}")
