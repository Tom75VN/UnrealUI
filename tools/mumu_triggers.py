"""Makes the controller triggers work in the client under MuMu.

  python -B tools/mumu_triggers.py [--adb PATH] [--serial HOST:PORT]
  python -B tools/mumu_triggers.py --watch       keep it running (no console)
  python -B tools/mumu_triggers.py --install     watch from every Windows logon
  python -B tools/mumu_triggers.py --uninstall   undo --install

MuMu's virtual pad sends LT / RT only as the analog axes ABS_BRAKE / ABS_GAS,
which the Android client ignores; it does read them as the buttons BTN_TL2 /
BTN_TR2 (emulator 2026-12-05, .claude/reference/gamepad.md section 9). While
this runs, a script inside the emulator presses the button whenever the axis
moves. It needs adb root, installs nothing in the emulator and stops with
Ctrl+C.

--watch starts the bridge again whenever it stops (emulator restarted, adb
dropped, no controller yet). One watcher at a time; it logs state changes to
%LOCALAPPDATA%\\uui_mumu_triggers.log. --install puts a shortcut that runs
pythonw with --watch in the user's Startup folder and starts the watcher now.
"""
import argparse
import os
import socket
import subprocess
import sys
import tempfile
import time

ADB = r"C:\Program Files\Netease\MuMuPlayer\nx_main\adb.exe"
SERIAL = "127.0.0.1:16384"
REMOTE = "/data/local/tmp/uui_triggers.sh"
LOCK_PORT = 47612            # one watcher: it holds this localhost port
POLL_RUNNING = 5             # seconds between checks while the emulator is up
POLL_ABSENT = 15             # seconds between checks while it is not
SHORTCUT = "UnrealUI MuMu triggers.lnk"
NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)

# Key codes: BTN_TL2 312, BTN_TR2 313. Only a change is sent.
SCRIPT = """
for e in /dev/input/event*; do
  if getevent -pl $e 2>/dev/null | grep -q ABS_GAS; then D=$e; fi
done
if [ -z "$D" ]; then echo "No controller found: connect it, then run again."; exit 1; fi
pkill getevent
echo "Triggers bridged ($D). Leave this running; Ctrl+C stops."
lt=0
rt=0
getevent -l $D | while read type code value rest; do
  case "$code" in ABS_BRAKE|ABS_GAS) ;; *) continue ;; esac
  case "$value" in *[1-9a-f]*) down=1 ;; *) down=0 ;; esac
  if [ $code = ABS_BRAKE ]; then
    [ $down = $lt ] && continue
    lt=$down
    key=312
  else
    [ $down = $rt ] && continue
    rt=$down
    key=313
  fi
  sendevent $D 1 $key $down
  sendevent $D 0 0 0
done
"""


class Adb:
    def __init__(self, path, serial):
        self.path, self.serial = path, serial
        self.env = dict(os.environ, MSYS_NO_PATHCONV="1")

    def run(self, *command, **options):
        options.setdefault("creationflags", NO_WINDOW)
        return subprocess.run([self.path, "-s", self.serial] + list(command),
                              env=self.env, **options)

    def quiet(self, *command, timeout=None):
        try:
            return self.run(*command, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL, timeout=timeout).returncode
        except subprocess.TimeoutExpired:
            return -1

    def connect(self):
        subprocess.run([self.path, "connect", self.serial], env=self.env,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                       creationflags=NO_WINDOW, timeout=20)

    def online(self):
        try:
            self.connect()
            state = self.run("get-state", capture_output=True, text=True,
                             timeout=10).stdout.strip()
        except subprocess.TimeoutExpired:
            return False
        return state == "device"

    def prepare(self):
        """adb root and the script pushed; False if the emulator is not reachable."""
        self.connect()
        self.quiet("root", timeout=20)
        self.connect()
        if self.quiet("wait-for-device", timeout=30) != 0:
            return False
        handle, local = tempfile.mkstemp(suffix=".sh")
        try:
            with os.fdopen(handle, "wb") as out:
                out.write(SCRIPT.encode("ascii"))
            return self.quiet("push", local, REMOTE, timeout=20) == 0
        finally:
            os.remove(local)

    def cleanup(self):
        self.quiet("shell", "pkill getevent; rm -f " + REMOTE, timeout=10)
        self.quiet("unroot", timeout=10)


def once(adb):
    if not adb.prepare():
        sys.exit("Cannot reach the emulator at " + adb.serial)
    try:
        adb.run("shell", "sh " + REMOTE)
    except KeyboardInterrupt:
        pass
    finally:
        adb.cleanup()
        print("Trigger bridge stopped.")


def log_path():
    base = os.environ.get("LOCALAPPDATA") or tempfile.gettempdir()
    return os.path.join(base, "uui_mumu_triggers.log")


def watch(adb):
    lock = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        lock.bind(("127.0.0.1", LOCK_PORT))
    except OSError:
        return      # another watcher holds the port
    log = open(log_path(), "w", encoding="utf-8", buffering=1)
    last = [None]

    def note(text):
        if text != last[0]:
            last[0] = text
            log.write(time.strftime("%Y-%m-%d %H:%M:%S ") + text + "\n")

    note("Watcher started (pid %d)." % os.getpid())
    bridge = None
    while True:
        if bridge is not None and bridge.poll() is None:
            time.sleep(POLL_RUNNING)
            continue
        if bridge is not None:
            output = (bridge.communicate()[0] or "").strip().splitlines()
            note("Bridge stopped" + (": " + output[-1] if output else "."))
            bridge = None
        if not adb.online():
            note("Waiting for the emulator at %s." % adb.serial)
            time.sleep(POLL_ABSENT)
            continue
        if not adb.prepare():
            note("Emulator not ready.")
            time.sleep(POLL_RUNNING)
            continue
        bridge = subprocess.Popen(
            [adb.path, "-s", adb.serial, "shell", "sh " + REMOTE], env=adb.env,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
            creationflags=NO_WINDOW)
        time.sleep(2)
        if bridge.poll() is None:
            note("Triggers bridged.")


def startup_shortcut():
    folder = os.path.join(os.environ["APPDATA"], "Microsoft", "Windows",
                          "Start Menu", "Programs", "Startup")
    return os.path.join(folder, SHORTCUT)


def pythonw():
    exe = os.path.join(os.path.dirname(sys.executable), "pythonw.exe")
    return exe if os.path.isfile(exe) else sys.executable


def watch_arguments(args):
    script = os.path.abspath(__file__)
    return '-B "%s" --watch --adb "%s" --serial %s' % (script, args.adb, args.serial)


def install(args):
    link = startup_shortcut()
    ps = (
        "$s = (New-Object -ComObject WScript.Shell).CreateShortcut($env:UUI_LINK);"
        "$s.TargetPath = $env:UUI_TARGET; $s.Arguments = $env:UUI_ARGS;"
        "$s.WorkingDirectory = $env:UUI_DIR; $s.Save()")
    env = dict(os.environ, UUI_LINK=link, UUI_TARGET=pythonw(),
               UUI_ARGS=watch_arguments(args),
               UUI_DIR=os.path.dirname(os.path.abspath(__file__)))
    subprocess.run(["powershell", "-NoProfile", "-Command", ps], env=env,
                   check=True)
    print("Startup shortcut: " + link)
    subprocess.Popen('"%s" %s' % (pythonw(), watch_arguments(args)),
                     creationflags=NO_WINDOW | getattr(subprocess, "DETACHED_PROCESS", 0),
                     close_fds=True)
    print("Watcher started; log: " + log_path())


def uninstall():
    link = startup_shortcut()
    if os.path.exists(link):
        os.remove(link)
        print("Removed " + link)
    print("A running watcher keeps going until logoff (end pythonw.exe to stop it).")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--adb", default=ADB)
    parser.add_argument("--serial", default=SERIAL)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--watch", action="store_true")
    mode.add_argument("--install", action="store_true")
    mode.add_argument("--uninstall", action="store_true")
    args = parser.parse_args()
    if args.uninstall:
        return uninstall()
    if not os.path.isfile(args.adb):
        sys.exit("adb not found: " + args.adb)
    if args.install:
        return install(args)
    adb = Adb(args.adb, args.serial)
    if args.watch:
        return watch(adb)
    once(adb)


if __name__ == "__main__":
    main()
