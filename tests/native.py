#!/usr/bin/env python3
"""Exercise the launcher with a recording Podman fixture and check tunnel framing."""
from pathlib import Path
import os
import re
import runpy
import subprocess
import tempfile
import threading
from unittest.mock import patch

repo = Path(__file__).resolve().parents[1]
recipe = (repo / "native/Containerfile").read_text()
# Omarchy 4.6.1 uses socat to contact its shell and ships its own XKB option.
assert "socat" in recipe.split("FROM base AS builder")[0].split()
assert "COPY --from=builder /src/omarchy/etc/xkb/ /etc/xkb/" in recipe
session = (repo / "native/session.sh").read_text()
server = session.split("\nhypr-rdp ", 1)[1].split("\nrdp_pid=", 1)[0]
assert "--resolution" not in server and "--output" not in server
assert "--egfx-codec avc420" in server and "--h264-backend software" in server

# Simulate a busy compositor. It receives each change once, but the first
# monitor query after the change returns an IPC diagnostic instead of JSON.
with tempfile.TemporaryDirectory() as tmp:
    script = session[session.index("wait_for_output()"):session.index('touch "$XDG_RUNTIME_DIR/hypr/')]
    fixture = r'''set -euo pipefail
compositor=$$
hyprctl() {
    if [[ $1 == output ]]; then
        echo "$*" >> changes
        touch busy
        return 1
    fi
    if [[ -e busy ]]; then
        mv busy seen
        echo 'Still changing the display'
    elif [[ $(wc -l < changes) == 1 ]]; then
        echo '[{"name":"DESKTOP"},{"name":"hypr-rdp-1"}]'
    else
        echo '[{"name":"hypr-rdp-1"}]'
    fi
}
'''
    subprocess.run(["bash", "-c", fixture + script], cwd=tmp, check=True, timeout=5,
                   stderr=subprocess.PIPE)
    assert (Path(tmp) / "changes").read_text().splitlines() == [
        "output create headless hypr-rdp-1", "output remove DESKTOP"]
    assert not (Path(tmp) / "busy").exists()
print("PASS late compositor replies without duplicate display changes")

client = runpy.run_path(repo / "native/trial.py")
message, parse = client["message"], client["parse"]
payload = message("name", "a,;b 🐧") + message("sync", 42) + b"0.;"
for n in range(1, len(payload)):
    assert list(parse([payload[:n], payload[n:]])) == [["name", "a,;b 🐧"], ["sync", "42"]]
for bad in (b"3.foo", b"0.x", b"9000000.a", b"4.name,2.a;"):
    try:
        list(parse([bad]))
    except ValueError:
        continue
    raise AssertionError(bad)
print("PASS split HTTP frames, Unicode, invalid lengths and truncation")

stop = threading.Event()
sent = []


def keepalive(data):
    sent.append(data)
    stop.set()


client["heartbeat"](stop, keepalive, interval=.001)
assert sent == [b"3.nop;"]
with patch.object(subprocess, "check_output", side_effect=[
        b"Couldn't connect to compositor", b'[{"width":1300,"height":880}]',
        b'[{"class":"foot","pid":42}]']):
    assert client["inspect"]("test") == (1300, 880, {42})
with patch.object(subprocess, "check_output", return_value=b"unavailable") as ipc:
    try:
        client["inspect"]("test")
    except ValueError:
        assert ipc.call_count == 3
    else:
        raise AssertionError("Missing compositor accepted")
print("PASS tunnel keepalive, transient display change and bounded IPC retries")

with tempfile.TemporaryDirectory() as temporary:
    base = Path(temporary)
    log = base / "log"
    script = base / "podman"
    script.write_text("""#!/usr/bin/env bash
set -eu
echo "$*" >> "$HOME/log"
case "$1 $2" in
  'unshare awk') exec awk "$3" "$HOME/uid_map" "$HOME/gid_map" ;;
  'pod exists') [[ $3 == omarchy-native ]] ;;
  'container exists') exit 1 ;;
  'image inspect')
    if [[ "$4" == *Labels* ]]; then cat "$HOME/recipe"; else echo "image-id"; fi ;;
  'image exists') exit 0 ;;
  'build --force-rm') echo "${4#*=}" > "$HOME/recipe" ;;
  'secret exists') [[ $3 == omarchy-resize-* ]] ;;
  'secret create')
    if [[ $3 == *-password ]]; then
        cat > "$HOME/password"
    else
        cat > "$HOME/xml"
        if [[ $FAIL == secret ]]; then exit 44; fi
    fi ;;
  'pod create') echo created-id ;;
  'create --pod')
    if [[ $FAIL == create && "$*" == *-guacd* ]]; then exit 42; fi ;;
  'pod start'|'pod rm'|'secret rm'|'exec '*|'container inspect') exit 0 ;;
  'pod inspect')
    if [[ $4 == *InfraContainerID* ]]; then echo infra-id; else cat "$HOME/recipe"; fi ;;
  'port infra-id') echo "127.0.0.1:12345" ;;
  *) echo "Unexpected podman $*" >&2; exit 8 ;;
esac
""")
    (base / "curl").write_text('#!/bin/sh\necho "Guacamole.Client = new Proxy(Guacamole.Client"\n')
    (base / "timeout").write_text("""#!/bin/bash
set -eu
[[ $1 == --kill-after=5s && $2 == 180s && $3 == python3 ]]
shift 2
exec /usr/bin/timeout --kill-after=1s 1s "$@"
""")
    (base / "python3").write_text("""#!/bin/bash
set -eu
test "$1" = trial.py
test "$2" = 12345
test "$3" != fedora-desktop
read -r password
test -n "$password"
grep -Fq "$password" "$HOME/xml"
if [[ $FAIL == probe ]]; then exit 39; fi
if [[ $FAIL == hang ]]; then exec tail -f /dev/null; fi
""")
    for file in base.iterdir():
        file.chmod(0o700)

    def launch(*args, fail="", status=0):
        log.write_text("")
        result = subprocess.run([repo / "run.sh", *args], text=True, capture_output=True, cwd=base,
                                env=dict(os.environ, HOME=temporary, FAIL=fail,
                                         PATH=temporary + ":" + os.environ["PATH"]), timeout=10)
        assert result.returncode == status, (result.stderr, log.read_text())
        return result.stdout, log.read_text()

    assert "full address:s:private.example:3389" in launch("profile", "private.example")[0]
    launch("profile", "bad/host", status=2)
    # The rootless Podman image maps 979 and 1000 in different extents.
    whole = "0 1000 1\n1 100000 65536\n"
    split = "0 1000 1\n1 1 999\n1000 1001 64535\n"
    uid, gid = base / "uid_map", base / "gid_map"
    for left, right in [(split, "0 1000 1\n1 1 999\n1001 1002 64534\n"),
                        ("0 1000 1\n1 100000 1000\n", whole)]:
        uid.write_text(left)
        gid.write_text(right)
        _, calls = launch("trial", status=1)
        assert "pod create" not in calls and "secret create" not in calls
    uid.write_text(split)
    gid.write_text(split)
    out, calls = launch("trial")
    uid.write_text(whole)
    gid.write_text(whole)
    print("PASS split and contiguous ID maps, rejected missing UID and GID")
    assert "127.0.0.1::3389" in calls and "127.0.0.1::8080" in calls
    assert "omarchy-native-home" not in calls and "/home/desktop:rw," in calls
    assert calls.count("create --pod created-id") == 3
    assert "-desktop --init " in calls
    assert calls.count("/usr/local/bin/desktop-check") == 1
    assert calls.count("secret rm omarchy-test-") == 2 and calls.count("pod rm -f created-id") == 1
    assert "pod rm -f omarchy-native" not in calls
    assert calls.count("build --force-rm") == 2
    passwords = re.findall('password="([0-9a-f]{40})"', (base / "xml").read_text())
    passwords.append((base / "password").read_text().strip())
    assert len(set(passwords)) == 2 and all(len(key) == 40 and key not in calls + out for key in passwords)
    assert all(key in (base / "xml").read_text() for key in passwords)
    assert "pod start omarchy-native" in launch("start")[1]
    assert "build --force-rm" not in launch("trial")[1]
    _, calls = launch("trial", fail="secret", status=44)
    assert calls.count("secret rm ") == 1 and "pod rm" not in calls
    for mode, code in [("create", 42), ("probe", 39), ("hang", 124)]:
        _, calls = launch("trial", fail=mode, status=code)
        assert calls.count("secret rm ") == 2 and "pod rm -f created-id" in calls
    print("PASS private profile, trial, image reuse, secrets, partial startup and stalled tunnel cleanup")
