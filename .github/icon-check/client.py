"""An MCP client of a few lines: asks Perch's server over standard input and output."""
import base64, json, subprocess, sys, os

binary, mode, out = sys.argv[1:4]
server = subprocess.Popen([binary, "--mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
count = 0
bad = 0


def ask(method, params=None):
    global count
    count += 1
    server.stdin.write(json.dumps({"jsonrpc": "2.0", "id": count, "method": method, "params": params or {}}) + "\n")
    server.stdin.flush()
    reply = json.loads(server.stdout.readline())
    assert reply["id"] == count, reply
    return reply


def tool(name, picture=None, **arguments):
    result = ask("tools/call", {"name": name, "arguments": arguments})["result"]
    text = result["content"][0]["text"]
    for part in result["content"][1:]:
        if picture:
            open(os.path.join(out, picture), "wb").write(base64.b64decode(part["data"]))
    print("      " + name, arguments, "->", "ERROR" if result["isError"] else "", text[:700].replace("\n", "\n        "), "[+%d picture]" % (len(result["content"]) - 1))
    return result["isError"], text, len(result["content"]) - 1


def check(ok, what):
    global bad
    print(("PASS  " if ok else "FAIL  ") + what)
    bad += not ok


info = ask("initialize", {"protocolVersion": "2025-06-18", "capabilities": {}, "clientInfo": {"name": "test", "version": "1"}})["result"]
check(info["serverInfo"]["name"] == "perch", "initialize: " + json.dumps(info["serverInfo"]))
server.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
check(len(ask("tools/list")["result"]["tools"]) == 4, "four tools")
sources = os.path.join(out, "check", "sources")

if mode == "shut":
    failed, text, _ = tool("list_apps")
    check(failed and "Let assistants change icons" in text, "says how to let it in")
    failed, text, _ = tool("set_app_icon", app="Finder", file=sources + "/disc.gif")
    check(failed, "changes nothing")
else:
    failed, text, _ = tool("list_apps")
    check(not failed and "Finder (icon: its own)" in text and "Safari" in text, "lists the apps")
    failed, text, pictures = tool("get_app_icon", "finder-before.png", app="finder")
    check(not failed and pictures == 1, "shows an icon")
    failed, text, pictures = tool("set_app_icon", "finder-after.png", app="Finder", file=sources + "/disc.gif")
    check(not failed and pictures == 1 and "30 frames in 3.0 seconds" in text, "sets an animated icon")
    failed, text, pictures = tool("get_app_icon", "finder-now.png", app="Finder")
    check(not failed and "animated" in text, "sees it")
    failed, text, _ = tool("set_app_icon", "calendar.png", app="Calendar", file=sources + "/frames", fps=15)
    check(not failed and "30 frames in 2.0 seconds" in text, "takes a folder of pictures with fps")
    failed, text, _ = tool("set_app_icon", "music.png", app="music", file=sources + "/still.png", remove_background=True)
    print("      (background: %s)" % text)
    failed, text, _ = tool("set_app_icon", app="Notes", file=sources + "/disc.gif", remove_background=True)
    check(failed and "transparent" in text, "no cutting out of a film")
    failed, text, _ = tool("set_app_icon", app="Notes", file=sources + "/none.png")
    check(failed and "no file" in text, "a missing file")
    failed, text, _ = tool("set_app_icon", app="Notes", file="disc.gif")
    check(failed and "full path" in text, "a relative path")
    failed, text, _ = tool("set_app_icon", app="Notes")
    check(failed, "no file at all")
    failed, text, _ = tool("set_app_icon", app="Zebra Quux", file=sources + "/disc.gif")
    check(failed and "no app called" in text, "an unknown app")
    failed, text, _ = tool("set_app_icon", app="Arc", file=sources + "/disc.gif")
    check(failed and "Archive Utility" in text, "Arc is not Archive Utility")
    failed, text, _ = tool("set_app_icon", app="Downloads", file=sources + "/still.png")
    check(not failed, "a folder")
    failed, text, _ = tool("reset_app_icon", app="Downloads")
    check(not failed and "back" in text, "and back")
    failed, text, _ = tool("list_apps")
    check("Finder (icon: new, animated)" in text and "Calendar (icon: new, animated)" in text, "the list knows")
    for app in ("Calendar", "Music"):
        tool("reset_app_icon", app=app)
    failed, text, _ = tool("reset_app_icon", app="Notes")
    check(not failed and "already" in text, "nothing to put back")

server.stdin.close()
check(server.wait(10) == 0 and server.stdout.read() == "", "it ends when the client hangs up")
sys.exit(1 if bad else 0)
