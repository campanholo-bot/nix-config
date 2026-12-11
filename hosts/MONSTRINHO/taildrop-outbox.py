# Sends each file in an outbox folder to the tailnet device the folder is named
# after, then removes it. Usage: taildrop-outbox.py OUTBOX UID
#
# Root sends only regular files owned by UID, so an agent cannot send a file
# only root can read: a symlink is refused at open, a hardlink to another
# user's file by its owner. Each file is checked and sent through the same open
# file, so swapping the path between the two changes nothing. A file replaced or
# changed during its send stays, and a later pass sends it again.
import fcntl
import json
import os
import signal
import stat
import subprocess
import sys
import time

outbox, uid = sys.argv[1], int(sys.argv[2])
refused = set()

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


# A read lease is refused while anyone has the file open for writing.
def lease(fd):
    try:
        fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_RDLCK)
        return True
    except BlockingIOError:
        return False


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
        # A file still being written waits for a later pass. The lease is let
        # go for the send: held, it would stall a writer until the kernel
        # breaks it anyway, after fs.lease-break-time.
        if not lease(fd):
            return
        ctime = os.fstat(fd).st_ctime_ns
        fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_UNLCK)
        sent = subprocess.run(
            ["tailscale", "file", "cp", "--name", name, "-", f"{target}:"],
            stdin=fd,
        )
        if sent.returncode != 0:
            return
        print(f"sent {path!r}")
        # The name is removed only while it holds the file just sent, with no
        # writer, unchanged since before the send. Any write moves the ctime,
        # even within a clock tick of the stat (the kernel's multigrain
        # timestamps), and the open fd keeps the inode number from reuse. The
        # lease, taken again, holds off a new writer until the removal.
        try:
            if (
                lease(fd)
                and os.fstat(fd).st_ctime_ns == ctime
                and os.path.samestat(os.lstat(path), st)
            ):
                os.unlink(path)
                return
        except OSError:
            return
        print(f"kept {path!r}: changed, replaced or opened for writing during its send")
    finally:
        os.close(fd)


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
