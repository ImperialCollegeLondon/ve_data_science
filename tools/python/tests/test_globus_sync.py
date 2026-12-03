"""Tests for the Globus terminal sync wrapper."""

from __future__ import annotations

import io
import subprocess
from datetime import UTC, datetime
from pathlib import Path

import pytest
from globus_cli.services.transfer.data import add_batch_to_transfer_data
from globus_sdk import MISSING, TransferData
from ve_data_tools import globus_sync


@pytest.fixture
def repository(tmp_path: Path, monkeypatch) -> Path:
    """Create a repository with ignored, excepted, and force-tracked paths."""
    subprocess.run(["git", "init", "--quiet", str(tmp_path)], check=True)
    (tmp_path / ".gitignore").write_text(
        "*.csv\n!keep.csv\ndata/*.nc\n", encoding="utf-8"
    )
    (tmp_path / "tracked.csv").write_text("tracked", encoding="utf-8")
    subprocess.run(["git", "-C", str(tmp_path), "add", "-f", "tracked.csv"], check=True)
    monkeypatch.setattr(globus_sync, "PROJECT_ROOT", tmp_path)
    return tmp_path


def test_parse_listing_returns_relative_file_timestamps():
    """Parse files and omit manifests, hidden paths, and directories."""
    listing = """
    {
      "DATA": [
        {
          "name": "primary/input.csv",
          "type": "file",
          "last_modified": "2025-01-01T00:00:00Z"
        },
        {
          "name": "primary/MANIFEST.yaml",
          "type": "file",
          "last_modified": "2025-01-01T00:00:00Z"
        },
        {
          "name": ".cache/file",
          "type": "file",
          "last_modified": "2025-01-01T00:00:00Z"
        },
        {"name": "primary", "type": "dir"}
      ]
    }
    """

    assert globus_sync.parse_listing(listing) == {
        "primary/input.csv": datetime(2025, 1, 1, tzinfo=UTC)
    }


def test_parse_listing_rejects_paths_outside_collection():
    """Reject paths that could escape the listed collection."""
    listing = """
    {"DATA": [{"name": "../outside.csv", "type": "file",
    "last_modified": "2025-01-01T00:00:00Z"}]}
    """

    with pytest.raises(ValueError, match="Unexpected path"):
        globus_sync.parse_listing(listing)


def test_parse_listing_rejects_file_without_timestamp():
    """Reject file entries that cannot be compared by modification time."""
    with pytest.raises(ValueError, match="lacks last_modified"):
        globus_sync.parse_listing('{"DATA": [{"name": "file.csv", "type": "file"}]}')


def test_compare_listings_classifies_each_difference():
    """Classify missing files and files with different modification times."""
    old = datetime(2025, 1, 1, tzinfo=UTC)
    new = datetime(2025, 1, 2, tzinfo=UTC)

    assert globus_sync.compare_listings(
        {
            "local-only": old,
            "local-newer": new,
            "remote-newer": old,
            "same": old,
        },
        {
            "remote-only": old,
            "local-newer": old,
            "remote-newer": new,
            "same": old,
        },
    ) == {
        "local_only": ["local-only"],
        "remote_only": ["remote-only"],
        "local_newer": ["local-newer"],
        "remote_newer": ["remote-newer"],
        "same_mtime": ["same"],
    }


def test_load_config_defaults_to_project_root(monkeypatch):
    """Use the repository root on both endpoints unless paths are overridden."""
    monkeypatch.delenv("GLOBUS_LOCAL_PATH", raising=False)
    monkeypatch.delenv("GLOBUS_REMOTE_PATH", raising=False)

    config = globus_sync.load_config(
        local_endpoint="00000000-0000-0000-0000-000000000001",
        remote_endpoint="00000000-0000-0000-0000-000000000002",
    )

    assert config.local_path == str(globus_sync.PROJECT_ROOT)
    assert config.remote_path == "ve_data_science"


def test_build_batch_input_quotes_file_names():
    """Quote file paths so spaces survive Globus batch parsing."""
    assert (
        globus_sync.build_batch_input(
            {"file name.csv": datetime(2025, 1, 1, tzinfo=UTC)}
        )
        == "--no-recursive -- 'file name.csv' 'file name.csv'"
    )


def test_batch_parses_leading_dash_and_quoted_names():
    """Pass unusual names through the installed Globus CLI batch parser."""
    names = ["-draft.csv", "file name.csv", "quote's.csv", "hash#file.csv"]
    batch = io.StringIO(
        globus_sync.build_batch_input(
            dict.fromkeys(names, datetime(2025, 1, 1, tzinfo=UTC))
        )
    )
    data = TransferData(
        source_endpoint="00000000-0000-0000-0000-000000000001",
        destination_endpoint="00000000-0000-0000-0000-000000000002",
    )
    add_batch_to_transfer_data("/source", "/destination", MISSING, data, batch)

    assert [item["source_path"] for item in data["DATA"]] == [
        f"/source/{name}" for name in sorted(names)
    ]
    assert all(item["recursive"] is False for item in data["DATA"])


@pytest.mark.parametrize("name", ["file\nname.csv", "file.csv\n", "file.csv\r"])
def test_batch_rejects_line_breaks(name):
    """Reject names the line-based Globus batch parser cannot represent."""
    with pytest.raises(ValueError, match="line breaks"):
        globus_sync.build_batch_input({name: datetime.now(UTC)})


def test_ignored_files_excludes_tracked_exceptions_and_nonignored(repository):
    """Check remote-only paths using real Git rules without allowing tracked files."""
    files = dict.fromkeys(
        ["missing.csv", "tracked.csv", "keep.csv", "README.md", "data/missing.nc"],
        datetime(2025, 1, 1, tzinfo=UTC),
    )
    assert set(globus_sync.ignored_files(files, str(repository))) == {
        "missing.csv",
        "data/missing.nc",
    }


def test_ignored_files_maps_local_subdirectory(repository):
    """Evaluate listing paths relative to an overridden local directory."""
    files = {"missing.nc": datetime(2025, 1, 1, tzinfo=UTC)}
    assert globus_sync.ignored_files(files, str(repository / "data")) == files


def test_ignored_files_rejects_outside_repository(repository):
    """Fail closed when local paths cannot be mapped to repository ignore rules."""
    with pytest.raises(ValueError):
        globus_sync.ignored_files(
            {"file.csv": datetime(2025, 1, 1, tzinfo=UTC)}, str(repository.parent)
        )


def test_sync_does_not_submit_when_git_fails(repository, monkeypatch):
    """Abort before Globus submission if Git cannot enforce the allowlist."""
    monkeypatch.setattr(
        globus_sync,
        "get_listing",
        lambda *_: {"file.csv": datetime(2025, 1, 1, tzinfo=UTC)},
    )
    monkeypatch.setattr(
        subprocess,
        "run",
        lambda arguments, **kwargs: subprocess.CompletedProcess(arguments, 128, ""),
    )
    calls = []
    monkeypatch.setattr(globus_sync, "run_globus", lambda *a, **k: calls.append(a))
    config = globus_sync.SyncConfig("local", "remote", str(repository), "remote/repo")

    with pytest.raises(RuntimeError, match="Git could not check"):
        globus_sync.sync(config, "push")
    assert calls == []


def test_status_uses_same_git_filter(repository, monkeypatch, capsys):
    """Do not show tracked or unignored files as Globus sync candidates."""
    monkeypatch.setattr(
        globus_sync,
        "get_listing",
        lambda *_: dict.fromkeys(
            ["missing.csv", "tracked.csv", "keep.csv", "README.md"],
            datetime(2025, 1, 1, tzinfo=UTC),
        ),
    )
    config = globus_sync.SyncConfig("local", "remote", str(repository), "remote/repo")
    globus_sync.show_status(config, 0)
    output = capsys.readouterr().out
    assert "missing.csv" in output
    assert all(path not in output for path in ["tracked.csv", "keep.csv", "README.md"])


def test_main_passes_selected_depth_to_sync(monkeypatch):
    """Forward CLI depth to transfers rather than using the default."""
    config = globus_sync.SyncConfig("local", "remote", "/local", "remote/repo")
    monkeypatch.setattr(globus_sync, "load_config", lambda **kwargs: config)
    calls = []
    monkeypatch.setattr(globus_sync, "sync", lambda *args: calls.append(args))
    assert globus_sync.main(["push", "--depth", "0"]) == 0
    assert calls == [(config, "push", 0)]


@pytest.mark.parametrize(
    ("direction", "expected_source", "expected_destination"),
    [
        (
            "push",
            "local-id:/local/repo",
            "remote-id:ve_data_science",
        ),
        (
            "pull",
            "remote-id:ve_data_science",
            "local-id:/local/repo",
        ),
    ],
)
def test_transfer_command_is_one_way_without_deletion(
    direction: str, expected_source: str, expected_destination: str
):
    """Build explicit one-way mtime transfers that preserve timestamps."""
    config = globus_sync.SyncConfig(
        local_endpoint="local-id",
        remote_endpoint="remote-id",
        local_path="/local/repo",
        remote_path="ve_data_science",
    )

    command = globus_sync.transfer_command(config, direction)

    assert command[:3] == ["transfer", expected_source, expected_destination]
    assert command[command.index("--batch") + 1] == "-"
    assert "--recursive" not in command
    assert command[command.index("--sync-level") + 1] == "mtime"
    assert "--preserve-timestamp" in command
    assert "--delete-destination-extra" not in command


@pytest.mark.parametrize("direction", ["push", "pull"])
def test_sync_waits_for_submitted_task(repository, monkeypatch, capsys, direction):
    """Transfer only ignored files at the requested depth, then stream the wait."""
    config = globus_sync.SyncConfig(
        local_endpoint="local-id",
        remote_endpoint="remote-id",
        local_path=str(repository),
        remote_path="ve_data_science",
    )
    commands = []

    def fake_run_globus(
        arguments: list[str],
        input_text: str | None = None,
        *,
        capture_output: bool = True,
    ) -> str:
        commands.append((arguments, input_text, capture_output))
        return "task-id" if arguments[0] == "transfer" else ""

    monkeypatch.setattr(globus_sync, "run_globus", fake_run_globus)

    def fake_listing(endpoint, path, depth):
        assert depth == 0
        assert endpoint == ("local-id" if direction == "push" else "remote-id")
        return dict.fromkeys(
            ["file.csv", "tracked.csv", "keep.csv", "README.md"],
            datetime(2025, 1, 1, tzinfo=UTC),
        )

    monkeypatch.setattr(globus_sync, "get_listing", fake_listing)
    globus_sync.sync(config, direction, 0)
    assert commands == [
        (
            globus_sync.transfer_command(config, direction),
            "--no-recursive -- file.csv file.csv",
            True,
        ),
        (["task", "wait", "--heartbeat", "task-id"], None, False),
    ]
    assert "Waiting for Globus task task-id" in capsys.readouterr().err


def test_run_globus_streams_wait_output(monkeypatch):
    """Leave child output attached to the terminal when capture is disabled."""

    def fake_run(arguments, **kwargs):
        assert kwargs["stdout"] is None
        assert "stderr" not in kwargs
        return subprocess.CompletedProcess(arguments, 0)

    monkeypatch.setattr(subprocess, "run", fake_run)
    assert (
        globus_sync.run_globus(["task", "wait", "task-id"], capture_output=False) == ""
    )


def test_run_globus_surfaces_wait_failure(monkeypatch):
    """Do not report a failed streamed task as a successful transfer."""
    monkeypatch.setattr(
        subprocess,
        "run",
        lambda arguments, **kwargs: subprocess.CompletedProcess(arguments, 1),
    )
    with pytest.raises(RuntimeError, match="Globus CLI failed"):
        globus_sync.run_globus(["task", "wait", "task-id"], capture_output=False)
