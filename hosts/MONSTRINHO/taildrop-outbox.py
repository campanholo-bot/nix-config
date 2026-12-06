# Sends each file in an outbox folder to the tailnet device the folder is named
# after, then removes it. Usage: taildrop-outbox.py OUTBOX UID
#
# Root sends only regular files owned by UID, so an agent cannot send a file
# only root can read: a symlink is refused at open, a hardlink to another
# user's file by its owner. Each file is checked and sent through the same open
# file, so swapping the path between the two changes nothing.
import fcntl
import json
import os
import signal
import stat
import subprocess
import sys
import time

outbox, uid = sys.argv[1], int(sys.argv[2])

# A writer opening a file while its lease is held would otherwise kill this
# process.
signal.signal(signal.SIGIO, signal.SIG_IGN)


def online_peers():
    status = subprocess.run(
        ["tailscale", "status", "--json"], capture_output=True, text=True
    )
    if status.returncode != 0:
        return set()
    peers = (json.loads(status.stdout).get("Peer") or {}).values()
    return {p["DNSName"].split(".")[0] for p in peers if p["Online"]}


def refuse(path, reason):
    # Said once per path: a refused entry stays where it is and is tried again each pass.
    if path not in refused:
        refused.add(path)
        print(f"refused {path!r}: {reason}")


def send(target, name):
    path = os.path.join(outbox, target, name)
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except OSError as e:
        refuse(path, e.strerror)
        return
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != uid:
            refuse(path, f"not a regular file owned by uid {uid}")
            return
        # A read lease is refused while anyone has the file open for writing,
        # so a file still being written waits for a later pass.
        try:
            fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_RDLCK)
        except BlockingIOError:
            return
        fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_UNLCK)
        sent = subprocess.run(
            ["tailscale", "file", "cp", "--name", name, "-", f"{target}:"],
            stdin=fd,
        )
        if sent.returncode == 0:
            print(f"sent {path!r}")
            try:
                os.unlink(path)
            except OSError:
                pass
    finally:
        os.close(fd)


refused = set()
while True:
    waiting = {t: os.listdir(os.path.join(outbox, t)) for t in os.listdir(outbox)}
    if any(waiting.values()):
        online = online_peers()
        for target, names in waiting.items():
            # A file for an offline device waits for a later pass.
            if target in online:
                for name in sorted(names):
                    send(target, name)
    time.sleep(10)
