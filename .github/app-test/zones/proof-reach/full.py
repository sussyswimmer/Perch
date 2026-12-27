# Temporary: takes the free space of the disk down to about 700 MB until it is stopped. Nothing stays behind.
import fcntl, os, struct, sys, time
held, n = [], 0
def free(): s = os.statvfs(sys.argv[1]); return s.f_bavail * s.f_frsize
while free() > 1_100_000_000 and n < 400:
    want = min(4_000_000_000, free() - 700_000_000); p = os.path.join(sys.argv[1], "fill-%d" % n); n += 1
    fd = os.open(p, os.O_CREAT | os.O_RDWR); os.unlink(p); held.append(fd)
    try: fcntl.fcntl(fd, 42, struct.pack("Iiqqq", 4, 3, 0, want, 0))
    except OSError as e: print("no room taken:", e, want, flush=True); break
print("free now: %d MB, %d pieces" % (free() // 1000000, n), flush=True)
time.sleep(600)
