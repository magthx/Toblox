"""Installs the Toblox audit into the open Roblox Studio place, straight from disk.

Usage: python studio.py [studio_id]
Talks to Studio's built-in MCP server, so an agent never has to send the script itself.
"""
import json, os, subprocess, sys

# ponytail: Windows only; add the macOS launcher when someone needs it.
SERVER = ["cmd.exe", "/c", os.path.expandvars(r"%LOCALAPPDATA%\Roblox\mcp.bat")]


class Studio:
    def __init__(self, studio_id=None):
        self.p = subprocess.Popen(SERVER, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  stderr=subprocess.DEVNULL, encoding="utf-8",
                                  cwd=os.path.dirname(SERVER[2]))
        self.n = 0
        self._rpc("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                 "clientInfo": {"name": "toblox", "version": "0.3"}})
        self._send({"jsonrpc": "2.0", "method": "notifications/initialized"})
        studios = json.loads(self.call("list_roblox_studios"))["studios"]
        if studio_id is None:
            if len(studios) != 1:
                raise SystemExit("Pass a studio_id. Open: " + json.dumps([(s["id"], s["name"]) for s in studios]))
            studio_id = studios[0]["id"]
        self.id = studio_id

    def _send(self, msg):
        self.p.stdin.write(json.dumps(msg) + "\n")
        self.p.stdin.flush()

    def _rpc(self, method, params):
        self.n += 1
        self._send({"jsonrpc": "2.0", "id": self.n, "method": method, "params": params})
        for line in self.p.stdout:
            try:
                msg = json.loads(line)
            except ValueError:
                continue
            if msg.get("id") == self.n and "method" not in msg:
                if "error" in msg:
                    raise RuntimeError(msg["error"])
                return msg["result"]
        raise RuntimeError("Studio's MCP server closed the connection")

    def call(self, tool, **args):
        result = self._rpc("tools/call", {"name": tool, "arguments": args})
        text = "\n".join(c.get("text", "") for c in result["content"])
        if result.get("isError"):
            raise RuntimeError(text)
        return text

    def luau(self, code):
        return self.call("execute_luau", studio_id=self.id, datamodel_type="Edit", code=code)

    def install(self):
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ui-audit.luau")
        with open(path, encoding="utf-8") as f:
            source = f.read()
        assert "]==]" not in source
        return self.luau(f"""local S = game:GetService("ServerStorage")
local old = S:FindFirstChild("TobloxAudit")
if old then old:Destroy() end
local m = Instance.new("ModuleScript")
m.Name = "TobloxAudit"
m.Source = [==[
{source}]==]
m.Parent = S
return "installed " .. string.match(m.Source, "v[%d.]+")""")

    def close(self):
        self.p.stdin.close()
        self.p.terminate()


if __name__ == "__main__":
    studio = Studio(sys.argv[1] if len(sys.argv) > 1 else None)
    try:
        print(studio.install())
    finally:
        studio.close()
