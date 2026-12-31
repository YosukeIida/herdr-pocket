import os
from pathlib import Path
import pwd
import re
import stat
import sys


def compile_pattern(terms):
    needles = [re.escape(term.encode(encoding))
               for term in terms for encoding in ("utf-8", "utf-16le", "utf-16be")]
    return re.compile(b"|".join(needles), re.IGNORECASE)


paths = [str(Path.home()), "/Users/", "/home/"]
paths_only = compile_pattern(paths)
pattern = compile_pattern(paths + [pwd.getpwuid(os.getuid()).pw_name])


def check(path):
    redacted, count = pattern.subn(b"[redacted]", os.fsencode(path.name))
    name = os.fsdecode(redacted)
    children = 0
    try:
        mode = path.lstat().st_mode
        if stat.S_ISDIR(mode):
            children = sum(check(child) for child in path.iterdir())
        elif stat.S_ISREG(mode):
            signed = path in (app / "embedded.mobileprovision", app / app.stem)
            contents = paths_only if signed else pattern
            count += sum(1 for _ in contents.finditer(path.read_bytes()))
        else:
            sys.exit(f"Cannot inspect {name!r}")
    except OSError:
        sys.exit(f"Cannot read {name!r}")
    if count:
        print(f"{name!r}: {count} matches", file=sys.stderr)
    return children + count


app = Path(sys.argv[1])
if not app.is_dir():
    sys.exit("Missing app directory")
matches = check(app)
print(f"Build path or account matches: {matches}")
sys.exit(matches != 0)
