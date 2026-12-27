# Temporary: a slow way to Carrier, as wifi is: slow.py PORT BYTES-A-SECOND
import asyncio, sys
port, rate = int(sys.argv[1]), int(sys.argv[2])
async def pipe(r, w, slow):
    try:
        while d := await r.read(rate // 10 if slow else 65536):
            w.write(d); await w.drain()
            if slow and len(d) > 2000: await asyncio.sleep(len(d) / rate)
    except Exception: pass
    try: w.write_eof()
    except Exception: pass
async def handle(r, w):
    try: a, b = await asyncio.open_connection("127.0.0.1", 47626)
    except Exception: w.close(); return
    up = asyncio.create_task(pipe(r, b, True)); await pipe(a, w, False); await asyncio.sleep(0.5); up.cancel(); b.close(); w.close()
async def main():
    s = await asyncio.start_server(handle, "127.0.0.1", port, limit=rate)
    async with s: await s.serve_forever()
asyncio.run(main())
