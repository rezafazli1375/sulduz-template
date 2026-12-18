#!/usr/bin/env python3
"""The dashboard must keep talking to the panel it was installed against.

A host can run more than one 3X-UI installation: upstream ships
x-ui.service with /etc/x-ui/x-ui.db, and the Sulduz XUI fork ships
sulduz_xui.service with /etc/sulduz_xui/sulduz_xui.db.  Every entry point
resolves the panel database through its own copy of load_panel_environment, so
this test runs that function in isolation and checks which database comes out.

It deliberately covers the SQLite branch only: the PostgreSQL branch requires
psql/pg_dump on PATH, which makes the assertion depend on the runner.
"""

from pathlib import Path
import os
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ("install.sh", "src/bin/theme", "src/bin/same-origin")


def extract(name, source):
    """Return the load_panel_environment definition plus its closing brace."""
    start = source.index("load_panel_environment() {")
    end = source.index("\n}\n", start) + len("\n}\n")
    return f"# extracted from {name}\n{source[start:end]}"


def resolve(script, env=(), history_env=None):
    """Run the extracted resolver and return (source_db, db_type)."""
    source = (ROOT / script).read_text(encoding="utf-8")
    directory = write_history_env(history_env) if history_env is not None else None
    # bash is given the POSIX spelling so the same file path resolves under Git
    # Bash on Windows and under GNU/Linux.
    config = "/tmp/theme-config-absent" if directory is None else directory.as_posix()
    try:
        program = "".join(
            (
                "set -euo pipefail\n",
                f"CONFIG_DIR={shell_quote(config)}\n",
                "die() { printf 'resolver refused: %s\\n' \"$1\" >&2; exit 1; }\n",
                extract(script, source),
                "load_panel_environment\n",
                'printf \'%s\\n%s\\n\' "${XUI_SOURCE_DB:-}" "${XUI_DB_TYPE:-}"\n',
            )
        )
        environment = {
            key: value
            for key, value in os.environ.items()
            if key not in {"XUI_SOURCE_DB", "XUI_SOURCE_DB_TYPE", "XUI_DB_TYPE", "XUI_DB_DSN", "XUI_DB_FOLDER", "PGDATABASE"}
        }
        environment.update(dict(entry.split("=", 1) for entry in env))
        result = subprocess.run(
            ["bash", "-c", program],
            check=True,
            capture_output=True,
            text=True,
            env=environment,
        )
    finally:
        if directory is not None:
            shutil.rmtree(directory, ignore_errors=True)
    source_db, db_type = result.stdout.strip().splitlines()
    return source_db, db_type


def shell_quote(value):
    return "'" + value.replace("'", "'\\''") + "'"


def write_history_env(values):
    """Write a dashboard config directory and return its path."""
    import tempfile

    directory = Path(tempfile.mkdtemp(prefix="theme-panel-selection-"))
    body = "".join(f"{key}={shell_quote(value)}\n" for key, value in values.items())
    (directory / "history.env").write_text(body, encoding="utf-8")
    return directory


def main():
    if shutil.which("bash") is None:
        print("bash is unavailable; skipped panel selection tests")
        return 0
    for script in SCRIPTS:
        # Nothing recorded: the upstream default, unchanged from before.
        source_db, db_type = resolve(script)
        assert (source_db, db_type) == ("/etc/x-ui/x-ui.db", "sqlite"), (script, source_db)

        # A caller that names the database outright wins: this is how the Sulduz
        # XUI installer attaches the dashboard to its own panel.
        wanted = "/etc/sulduz_xui/sulduz_xui.db"
        source_db, _ = resolve(script, env=[f"XUI_SOURCE_DB={wanted}"])
        assert source_db == wanted, (script, source_db)

        # Once installed, the recorded database wins on every later run, so an
        # upgrade cannot drift onto the other panel.
        source_db, _ = resolve(script, history_env={"XUI_SOURCE_DB": wanted, "XUI_SOURCE_DB_TYPE": "sqlite"})
        assert source_db == wanted, (script, source_db)

        # The caller still outranks the record.
        source_db, _ = resolve(
            script,
            env=["XUI_SOURCE_DB=/srv/other.db"],
            history_env={"XUI_SOURCE_DB": wanted, "XUI_SOURCE_DB_TYPE": "sqlite"},
        )
        assert source_db == "/srv/other.db", (script, source_db)
    print("all panel selection tests passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
