"""Exercise packaging with synthetic public desktop configuration only."""
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory

with TemporaryDirectory() as folder:
    path = Path(folder)
    source = path / "input.json"
    output = path / "FoldGoogle.json"
    command = [sys.executable, "scripts/package-google-client.py", folder]
    env = dict(os.environ, FOLD_GOOGLE_CLIENT_JSON=str(source))
    expected = dict(client_id="test.apps.googleusercontent.com", client_secret="example")
    client = dict(expected, project_id="fold-519221", refresh_token="must-never-ship")
    source.write_text(json.dumps({"installed": client}))
    subprocess.run(command, env=env, check=True)
    assert json.loads(output.read_text()) == {"installed": expected}
    for bad in [{"web": client}, {"installed": dict(client, project_id="other")},
                {"installed": dict(client, client_secret="")}]:
        source.write_text(json.dumps(bad))
        result = subprocess.run(command, env=env, capture_output=True)
        assert result.returncode and not output.exists()
        assert b"must-never-ship" not in result.stderr
