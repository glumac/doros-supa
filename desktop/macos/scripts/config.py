"""Write just the web client's public Supabase settings into the signed bundle."""
import base64
import json
import os
from pathlib import Path
import plistlib
import sys
from urllib.parse import urlsplit


def allowed(key):
    if key.startswith("sb_publishable_"):
        return True
    try:
        _, payload, _ = key.split(".")
        claims = json.loads(base64.urlsafe_b64decode(payload + "==="))
        return isinstance(claims, dict) and claims.get("role") == "anon"
    except (ValueError, UnicodeError):
        return False


if __name__ == "__main__":
    values = {}
    for filename in (".env", ".env.local", ".env.production", ".env.production.local"):
        path = Path(filename)
        if path.is_file():
            for line in path.read_text().splitlines():
                name, _, value = line.partition("=")
                if name.strip() in ("VITE_SUPABASE_URL", "VITE_SUPABASE_ANON_KEY"):
                    values[name.strip()] = value.strip().strip("\"'")
    values.update(os.environ)
    url = values.get("VITE_SUPABASE_URL", "")
    key = values.get("VITE_SUPABASE_ANON_KEY", "")
    parts = urlsplit(url)
    if (parts.scheme != "https" or not parts.hostname or parts.username or parts.password
            or parts.query or parts.fragment or not allowed(key)):
        sys.exit("Set VITE_SUPABASE_URL and a public VITE_SUPABASE_ANON_KEY in .env.local")
    Path(sys.argv[1]).write_bytes(plistlib.dumps({"url": url, "key": key}))
