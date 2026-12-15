# Sends each file in a declared folder to the tailnet device the folder is named
# after, then removes it. Usage: taildrop-outbox.py OUTBOX UID TARGET...
#
# Root sends only regular files owned by UID, so an agent cannot send a file
# only root can read: a symlink is refused at open, a hardlink to another
# user's file by its owner. Each file is checked and sent through the same open
# file, so swapping the path between the two changes nothing. A file replaced or
# changed during its send stays, and a later pass sends it again.
import asyncio
import fcntl
import json
import os
import signal
import stat
import sys

outbox, uid = sys.argv[1], int(sys.argv[2])
targets = sys.argv[3:]

# A writer opening a file while its lease is held would otherwise kill this
# process.
signal.signal(signal.SIGIO, signal.SIG_IGN)


async def online_peers():
    status = await asyncio.create_subprocess_exec(
        "tailscale", "status", "--json",
        stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.DEVNULL,
    )
    output, _ = await status.communicate()
    if status.returncode != 0:
        return set()
    peers = (json.loads(output).get("Peer") or {}).values()
    return {p["DNSName"].split(".")[0] for p in peers if p["Online"]}


# A read lease is refused while anyone has the file open for writing.
def lease(fd):
    try:
        fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_RDLCK)
        return True
    except BlockingIOError:
        return False


async def send(target, name, refused):
    path = os.path.join(outbox, target, name)

    def refuse(reason):
        if name not in refused:
            refused.add(name)
            print(f"refused {path!r}: {reason}")

    try:
        fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    except FileNotFoundError:
        refused.discard(name)
        return
    except OSError as e:
        refuse(e.strerror)
        return
    try:
        st = os.fstat(fd)
        if not stat.S_ISREG(st.st_mode) or st.st_uid != uid:
            refuse(f"not a regular file owned by uid {uid}")
            return
        refused.discard(name)
        # A file still being written waits for a later pass. The lease is let
        # go for the send: held, it would stall a writer until the kernel
        # breaks it anyway, after fs.lease-break-time.
        if not lease(fd):
            return
        ctime = os.fstat(fd).st_ctime_ns
        fcntl.fcntl(fd, fcntl.F_SETLEASE, fcntl.F_UNLCK)
        sent = await asyncio.create_subprocess_exec(
            "tailscale", "file", "cp", "--name", name, "-", f"{target}:", stdin=fd
        )
        if await sent.wait() != 0:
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


async def watch(target):
    refused = set()
    while True:
        names = os.listdir(os.path.join(outbox, target))
        refused.intersection_update(names)
        if names and target in await online_peers():
            for name in sorted(names):
                await send(target, name, refused)
        await asyncio.sleep(10)


async def main():
    # A stalled send must not hold up any other device.
    await asyncio.gather(*(watch(target) for target in targets))


asyncio.run(main())
