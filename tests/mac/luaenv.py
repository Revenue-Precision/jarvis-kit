"""Shared by lua_check.py and render_hud.py: load an installed ~/.hammerspoon/jarvis under plain Lua 5.4 with the mock
`hs` (mock_hs.lua). Needs the lupa Python package.

  env = boot(home)        →  env.lua, env.J (the loaded jarvis module, or None), env.MOCK, env.error
  env.to_lua(x) / env.from_lua(t)   Python ⇄ Lua values
"""
import base64, json, os, subprocess

try:
    import lupa.lua54 as lupa
except ImportError:   # an older lupa has one bundled Lua
    import lupa

HERE = os.path.dirname(os.path.abspath(__file__))


class Env:
    pass


def boot(home, load=True):
    home = os.path.abspath(home)
    os.environ["HOME"] = home
    os.environ["JARVIS_OS_OVERRIDE"] = "Darwin"
    env = Env()
    env.lupa = lupa
    env.home = home
    lua = env.lua = lupa.LuaRuntime(unpack_returned_tuples=True)
    G = lua.globals()

    def to_lua(v):
        if isinstance(v, dict):
            t = lua.table()
            for k, x in v.items():
                t[k] = to_lua(x)
            return t
        if isinstance(v, list):
            t = lua.table()
            for i, x in enumerate(v):
                t[i + 1] = to_lua(x)
            return t
        return v

    def from_lua(v):
        if lupa.lua_type(v) == "table":
            marked = "__array" in v
            keys = [k for k in v.keys() if k != "__array"]
            if marked and not keys:
                return []
            if keys and all(isinstance(k, int) for k in keys):
                return [from_lua(v[i]) for i in range(1, len(keys) + 1)]
            return {str(k): from_lua(v[k]) for k in keys if k != "__array"}
        return v

    def py_run(path, args):
        argv = [path] + [str(args[i]) for i in range(1, len(args) + 1)]
        try:
            r = subprocess.run(argv, capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL)
            return r.returncode, r.stdout, r.stderr
        except Exception as e:   # noqa: BLE001
            return 127, "", str(e)

    env.to_lua, env.from_lua = to_lua, from_lua
    G.PY_RUN = py_run
    def json_decode(s):   # like hs.json.decode: nil for bad JSON (the real one also logs an error), never an exception
        try:
            return to_lua(json.loads(s))
        except (ValueError, TypeError):
            env.bad_json = getattr(env, "bad_json", 0) + 1
            return None

    G.PY_JSON_DECODE = json_decode
    G.PY_JSON_ENCODE = lambda t: json.dumps(from_lua(t))
    G.PY_MTIME = lambda p: int(os.path.getmtime(p)) if os.path.exists(p) else None
    G.PY_B64 = lambda s: base64.b64decode(s).decode()
    lua.execute(f'package.path = "{home}/.hammerspoon/?.lua;{home}/.hammerspoon/?/init.lua;{HERE}/?.lua;" .. package.path')
    lua.execute('os.getenv_real = os.getenv; os.getenv = function(k) if k == "HOME" then return "%s" end; return os.getenv_real(k) end' % home)
    env.MOCK = lua.eval('(require("mock_hs"))')
    env.J, env.error = None, ""
    if load:
        try:
            env.J = lua.eval('(require("jarvis"))')
        except Exception as e:   # noqa: BLE001
            env.error = str(e)
    return env
