# Runs the real Claude Code in a terminal of its own and acts as the person: session.py FIFO LOG FOLDER
# Lines of the FIFO: "type words", "key esc|return|1", "quit". What the terminal shows goes to LOG.
import os, pty, sys, select, fcntl, termios, struct, time
fifo, log, folder = sys.argv[1:4]
os.makedirs(folder, exist_ok=True)
pid, fd = pty.fork()
if pid == 0:
    os.chdir(folder); os.execvp("claude", ["claude"])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 110, 0, 0))
f = os.open(fifo, os.O_RDWR | os.O_NONBLOCK); out = open(log, "ab", 0); rest = b""
keys = {"esc": b"\x1b", "return": b"\r", "1": b"1", "2": b"2", "down": b"\x1b[B"}
while True:
    r, _, _ = select.select([fd, f], [], [], 1)
    if fd in r:
        try: d = os.read(fd, 65536)
        except OSError: break
        if not d: break
        out.write(d)
    if f in r:
        rest += os.read(f, 4096)
        while b"\n" in rest:
            line, rest = rest.split(b"\n", 1); w = line.decode().split(" ", 1)
            if w[0] == "type": os.write(fd, w[1].encode()); time.sleep(0.5); os.write(fd, b"\r")
            elif w[0] == "key": os.write(fd, keys[w[1]])
            elif w[0] == "quit": os.write(fd, b"/exit"); time.sleep(0.8); os.write(fd, b"\r")
