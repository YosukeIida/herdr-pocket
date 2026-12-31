import os
from pathlib import Path
import pwd
import re
import stat
import sys

account = pwd.getpwuid(os.getuid()).pw_name
terms = [str(Path.home()), "/Users/", "/home/", account]
needles = [re.escape(term.encode(encoding))
           for term in terms for encoding in ("utf-8", "utf-16le", "utf-16be")]
pattern = re.compile(b"|".join(needles), re.IGNORECASE)


def check(path):
    redacted, count = pattern.subn(b"[redacted]", os.fsencode(path.name))
    name = os.fsdecode(redacted)
    children = 0
    try:
        mode = path.lstat().st_mode
        if stat.S_ISDIR(mode):
            children = sum(check(child) for child in path.iterdir())
        elif stat.S_ISREG(mode):
            count += sum(1 for _ in pattern.finditer(path.read_bytes()))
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
