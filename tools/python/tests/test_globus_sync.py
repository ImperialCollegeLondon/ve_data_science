"""Tests for the Globus terminal sync wrapper."""

from __future__ import annotations

from datetime import UTC, datetime

import pytest
from ve_data_tools import globus_sync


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


@pytest.mark.parametrize(
    ("direction", "expected_source", "expected_destination"),
    [
        (
            "push",
            "local-id:/local/data",
            "remote-id:ve_data_science/data",
        ),
        (
            "pull",
            "remote-id:ve_data_science/data",
            "local-id:/local/data",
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
        local_path="/local/data",
        remote_path="ve_data_science/data",
    )

    command = globus_sync.transfer_command(config, direction)

    assert command[:3] == ["transfer", expected_source, expected_destination]
    assert "--recursive" in command
    assert command[command.index("--sync-level") + 1] == "mtime"
    assert "--preserve-timestamp" in command
    assert "--delete-destination-extra" not in command


def test_sync_waits_for_submitted_task(monkeypatch, capsys):
    """Wait for each submitted transfer task."""
    config = globus_sync.SyncConfig(
        local_endpoint="local-id",
        remote_endpoint="remote-id",
        local_path="/local/data",
        remote_path="ve_data_science/data",
    )
    commands = []

    def fake_run_globus(arguments: list[str]) -> str:
        commands.append(arguments)
        return "task-id" if arguments[0] == "transfer" else ""

    monkeypatch.setattr(globus_sync, "run_globus", fake_run_globus)

    globus_sync.sync(config, "pull")

    assert commands == [
        globus_sync.transfer_command(config, "pull"),
        ["task", "wait", "--heartbeat", "task-id"],
    ]
    assert "Waiting for Globus task task-id" in capsys.readouterr().err
