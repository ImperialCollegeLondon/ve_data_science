"""
---
title: Globus terminal sync wrapper.

description: |
  Compare the repository data directory with its remote Globus collection and
  run one-way transfers through the Globus CLI.

virtual_ecosystem_module:
  - None

author: []

status: final

input_files: []

output_files: []

imported_files: []

package_dependencies:
  - argparse
  - dataclasses
  - datetime
  - json
  - os
  - pathlib
  - re
  - subprocess
  - sys
  - uuid

usage_notes: |
  Set GLOBUS_REMOTE_ENDPOINT to the remote collection UUID and log in with the
  Globus CLI. The local endpoint is read from `globus endpoint local-id`.
  GLOBUS_LOCAL_PATH and GLOBUS_REMOTE_PATH can override the default paths.
---
"""  # noqa: D212, D205

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path, PurePosixPath
from uuid import UUID

PROJECT_ROOT = Path(__file__).resolve().parents[4]
REMOTE_PATH_DEFAULT = "ve_data_science/data"
DEFAULT_LIST_DEPTH = 64


@dataclass(frozen=True)
class SyncConfig:
    """Globus endpoints and their corresponding data paths."""

    local_endpoint: str
    remote_endpoint: str
    local_path: str
    remote_path: str


def run_globus(arguments: list[str]) -> str:
    """Run a Globus CLI command and return standard output.

    Args:
        arguments: Arguments passed to the ``globus`` executable.

    Returns:
        The command's standard output.

    Raises:
        RuntimeError: If Globus CLI returns a non-zero exit status.

    """

    try:
        result = subprocess.run(
            ["globus", *arguments],
            capture_output=True,
            check=False,
            text=True,
        )
    except FileNotFoundError as excep:
        message = "Globus CLI not found; install it and add `globus` to PATH"
        raise RuntimeError(message) from excep

    if result.returncode:
        detail = result.stderr.strip() or result.stdout.strip()
        raise RuntimeError(detail or f"Globus CLI failed: {' '.join(arguments)}")

    if result.stderr:
        print(result.stderr, end="", file=sys.stderr)

    return result.stdout.strip()


def _validate_endpoint(endpoint: str, label: str) -> str:
    """Validate a Globus endpoint UUID."""

    try:
        return str(UUID(endpoint))
    except ValueError as excep:
        message = f"{label} must be a Globus endpoint UUID: {endpoint}"
        raise ValueError(message) from excep


def get_local_endpoint() -> str:
    """Get the default Globus endpoint ID from the CLI."""

    output = run_globus(["endpoint", "local-id"])
    match = re.search(
        r"[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}",
        output,
    )
    if match is None:
        raise RuntimeError(
            "Could not read a local endpoint UUID from `globus endpoint local-id`"
        )
    return str(UUID(match.group()))


def load_config(
    local_endpoint: str | None = None,
    remote_endpoint: str | None = None,
    local_path: str | None = None,
    remote_path: str | None = None,
) -> SyncConfig:
    """Load endpoint IDs and paths from arguments or environment.

    Args:
        local_endpoint: Optional local endpoint UUID.
        remote_endpoint: Optional remote endpoint UUID.
        local_path: Optional local endpoint path.
        remote_path: Optional remote endpoint path.

    Returns:
        A validated configuration.

    Raises:
        ValueError: If the required remote endpoint is not configured.

    """

    selected_remote_endpoint = remote_endpoint or os.environ.get(
        "GLOBUS_REMOTE_ENDPOINT"
    )
    if not selected_remote_endpoint:
        raise ValueError(
            "Set GLOBUS_REMOTE_ENDPOINT or pass --remote-endpoint with its UUID"
        )

    selected_local_endpoint = (
        local_endpoint
        or os.environ.get("GLOBUS_LOCAL_ENDPOINT")
        or get_local_endpoint()
    )

    selected_local_path = local_path or os.environ.get("GLOBUS_LOCAL_PATH")
    if selected_local_path is None:
        selected_local_path = str(PROJECT_ROOT / "data")

    return SyncConfig(
        local_endpoint=_validate_endpoint(selected_local_endpoint, "Local endpoint"),
        remote_endpoint=_validate_endpoint(selected_remote_endpoint, "Remote endpoint"),
        local_path=selected_local_path,
        remote_path=remote_path
        or os.environ.get("GLOBUS_REMOTE_PATH", REMOTE_PATH_DEFAULT),
    )


def _parse_modified(value: str) -> datetime:
    """Parse a Globus modification timestamp as an aware datetime."""

    modified = datetime.fromisoformat(value.replace("Z", "+00:00"))
    if modified.tzinfo is None:
        return modified.replace(tzinfo=UTC)
    return modified


def parse_listing(output: str) -> dict[str, datetime]:
    """Parse recursive Globus ``ls`` JSON output into relative file timestamps.

    Args:
        output: JSON output from ``globus ls``.

    Returns:
        A mapping from relative file path to its modification time.

    Raises:
        ValueError: If the listing is invalid or a file lacks a modification time.

    """

    try:
        payload = json.loads(output)
    except json.JSONDecodeError as excep:
        raise ValueError("Globus ls did not return valid JSON") from excep

    entries = payload.get("DATA") if isinstance(payload, dict) else payload
    if not isinstance(entries, list):
        raise ValueError("Globus ls JSON must contain a DATA list")

    files: dict[str, datetime] = {}
    for entry in entries:
        if not isinstance(entry, dict) or entry.get("type") != "file":
            continue

        raw_name = entry.get("name")
        if not isinstance(raw_name, str) or not raw_name:
            raise ValueError("File entry in Globus listing lacks a name")
        name = PurePosixPath(raw_name)
        if name.is_absolute() or ".." in name.parts:
            raise ValueError(f"Unexpected path in Globus listing: {name}")
        if name.name == "MANIFEST.yaml" or any(
            part.startswith(".") for part in name.parts
        ):
            continue
        last_modified = entry.get("last_modified")
        if not isinstance(last_modified, str):
            raise ValueError(
                f"File entry in Globus listing lacks last_modified: {name}"
            )
        files[name.as_posix()] = _parse_modified(last_modified)

    return files


def compare_listings(
    local: dict[str, datetime], remote: dict[str, datetime]
) -> dict[str, list[str]]:
    """Classify files by presence and modification time.

    Args:
        local: Local file timestamps keyed by relative path.
        remote: Remote file timestamps keyed by relative path.

    Returns:
        Sorted path lists for each status category.

    """

    local_only = local.keys() - remote.keys()
    remote_only = remote.keys() - local.keys()
    shared = local.keys() & remote.keys()

    return {
        "local_only": sorted(local_only),
        "remote_only": sorted(remote_only),
        "local_newer": sorted(path for path in shared if local[path] > remote[path]),
        "remote_newer": sorted(path for path in shared if remote[path] > local[path]),
        "same_mtime": sorted(path for path in shared if local[path] == remote[path]),
    }


def _listing_command(endpoint: str, path: str, depth: int) -> list[str]:
    """Build a recursive Globus listing command."""

    return [
        "ls",
        f"{endpoint}:{path}",
        "--recursive",
        "--recursive-depth-limit",
        str(depth),
        "--format",
        "JSON",
    ]


def get_listing(endpoint: str, path: str, depth: int) -> dict[str, datetime]:
    """List a Globus path recursively."""

    return parse_listing(run_globus(_listing_command(endpoint, path, depth)))


def transfer_command(config: SyncConfig, direction: str) -> list[str]:
    """Build a one-way mtime sync transfer command.

    Args:
        config: Endpoint and path configuration.
        direction: Either ``push`` (local to remote) or ``pull`` (remote to local).

    Returns:
        Globus CLI arguments for submitting and waiting on the transfer.

    Raises:
        ValueError: If direction is not ``push`` or ``pull``.

    """

    if direction == "push":
        source = f"{config.local_endpoint}:{config.local_path}"
        destination = f"{config.remote_endpoint}:{config.remote_path}"
    elif direction == "pull":
        source = f"{config.remote_endpoint}:{config.remote_path}"
        destination = f"{config.local_endpoint}:{config.local_path}"
    else:
        raise ValueError(f"Unknown transfer direction: {direction}")

    return [
        "transfer",
        source,
        destination,
        "--recursive",
        "--sync-level",
        "mtime",
        "--preserve-timestamp",
        "--exclude",
        ".*",
        "--exclude",
        "MANIFEST.yaml",
        "--jmespath",
        "task_id",
        "--format",
        "UNIX",
    ]


def show_status(config: SyncConfig, depth: int) -> None:
    """Print the local-versus-remote file status."""

    local = get_listing(config.local_endpoint, config.local_path, depth)
    remote = get_listing(config.remote_endpoint, config.remote_path, depth)
    status = compare_listings(local, remote)

    for label, key in (
        ("Local only", "local_only"),
        ("Remote only", "remote_only"),
        ("Local newer", "local_newer"),
        ("Remote newer", "remote_newer"),
        ("Same modification time (content not checked)", "same_mtime"),
    ):
        print(f"{label}:")
        paths = status[key]
        if paths:
            for path in paths:
                print(f"  {path}")
        else:
            print("  (none)")


def sync(config: SyncConfig, direction: str) -> None:
    """Submit a one-way transfer and wait for it to finish."""

    task_id = run_globus(transfer_command(config, direction))
    if not task_id:
        raise RuntimeError("Globus transfer did not return a task ID")
    print(f"Waiting for Globus task {task_id}", file=sys.stderr)
    run_globus(["task", "wait", "--heartbeat", task_id])


def parse_args(arguments: list[str] | None = None) -> argparse.Namespace:
    """Parse command-line arguments."""

    parser = argparse.ArgumentParser(
        description="Compare and transfer the repository data directory with Globus."
    )
    parser.add_argument("command", choices=("status", "push", "pull"))
    parser.add_argument("--local-endpoint", help="Local Globus endpoint UUID")
    parser.add_argument("--remote-endpoint", help="Remote Globus endpoint UUID")
    parser.add_argument("--local-path", help="Path on the local Globus endpoint")
    parser.add_argument("--remote-path", help="Path on the remote Globus endpoint")
    parser.add_argument(
        "--depth",
        type=int,
        default=DEFAULT_LIST_DEPTH,
        help=f"Maximum recursive listing depth (default: {DEFAULT_LIST_DEPTH})",
    )
    args = parser.parse_args(arguments)
    if args.depth < 0:
        parser.error("--depth must be zero or greater")
    return args


def main(arguments: list[str] | None = None) -> int:
    """Run the requested Globus operation."""

    args = parse_args(arguments)
    try:
        config = load_config(
            local_endpoint=args.local_endpoint,
            remote_endpoint=args.remote_endpoint,
            local_path=args.local_path,
            remote_path=args.remote_path,
        )
        if args.command == "status":
            show_status(config, args.depth)
        else:
            sync(config, args.command)
    except (RuntimeError, ValueError) as excep:
        print(f"error: {excep}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
