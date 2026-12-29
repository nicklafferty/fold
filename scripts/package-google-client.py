"""Package only the dedicated, public Google Desktop app configuration."""
import json
import os
from pathlib import Path
import sys

target = Path(sys.argv[1]) / "FoldGoogle.json"
target.unlink(missing_ok=True)
override = os.environ.get("FOLD_GOOGLE_CLIENT_JSON")
source = Path(override) if override else Path.home() / "Library/Application Support/Fold/Google/desktop.json"
if not override and not source.exists():
    if os.environ.get("SIGN_IDENTITY", "-") != "-":
        sys.exit("Missing Fold Desktop OAuth client. See RELEASING.md.")
    print("Local build without bundled Google login.")
    sys.exit(0)
try:
    document = json.loads(source.read_bytes())
    client = document["installed"]
    identifier = client["client_id"]
    secret = client["client_secret"]
    if (set(document) != {"installed"} or client["project_id"] != "fold-519221"
            or not isinstance(identifier, str) or not identifier.endswith(".apps.googleusercontent.com")
            or not isinstance(secret, str) or not secret.strip()):
        raise ValueError()
except (OSError, ValueError, KeyError, TypeError):
    sys.exit("Expected the dedicated Fold Google Desktop client. See RELEASING.md.")
target.write_text(json.dumps({"installed": {"client_id": identifier, "client_secret": secret}}))
