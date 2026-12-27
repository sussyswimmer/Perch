# Temporary: a mail server on this Mac for the test, with four letters in it. IMAP on 143 and 993, SMTP on 25, 465 and 587; any password is right.
import asyncio, ssl, sys
from aiosmtpd.controller import Controller
from aiosmtpd.smtp import AuthResult
cert, key = sys.argv[1:3]; base = int(sys.argv[3]) if len(sys.argv) > 3 else 0
tls = ssl.create_default_context(ssl.Purpose.CLIENT_AUTH); tls.load_cert_chain(cert, key)
class Letters:
    async def handle_DATA(self, server, session, envelope): print("a letter came", envelope.rcpt_tos, flush=True); return "250 OK"
def yes(server, session, envelope, mechanism, data): print("smtp", mechanism, flush=True); return AuthResult(success=True)
kept = []
for port, how in ((25, {"tls_context": tls}), (587, {"tls_context": tls}), (465, {"ssl_context": tls})):
    c = Controller(Letters(), hostname="0.0.0.0", port=port + base, authenticator=yes, auth_require_tls=False, ready_timeout=8, **how)
    try: c.start(); kept.append(c)
    except Exception as e: print("smtp", port, e, flush=True)
async def pipe(a, b):
    try:
        while d := await a.read(65536): b.write(d); await b.drain()
    except Exception: pass
    finally: b.close()
async def main():
    async def handle(r, w):
        print("imap over tls", flush=True); a, b = await asyncio.open_connection("127.0.0.1", 143 + base)
        await asyncio.gather(pipe(r, b), pipe(a, w))
    s = await asyncio.start_server(handle, "0.0.0.0", 993 + base, ssl=tls); print("ready", flush=True)
    async with s: await s.serve_forever()
asyncio.run(main())
