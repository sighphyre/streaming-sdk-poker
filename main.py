import os
import json

from datetime import datetime, timezone
from pathlib import Path
from time import sleep
from fetch_features import fetch_features, fetch_hydration_event
from file_watch import BackupFileWatcher, Debouncer
from sanity_check import check_for_sanity


DEBOUNCE_TIME = 0.5
FORCED_CHECK_INTERVAL = 2
BACKUP_LOAD_RETRIES = 60
BACKUP_LOAD_RETRY_DELAY = 1

UNLEASH_API_KEY = os.getenv("UNLEASH_API_KEY")
UNLEASH_URL = os.getenv("UNLEASH_URL")
DOTNET_TARGET_BACKUP_FILE = os.getenv("DOTNET_TARGET_BACKUP_FILE")
JAVA_TARGET_BACKUP_FILE = os.getenv("JAVA_TARGET_BACKUP_FILE")
NODE_TARGET_BACKUP_FILE = os.getenv("NODE_TARGET_BACKUP_FILE")

if (
    not UNLEASH_API_KEY
    or not UNLEASH_URL
    or not DOTNET_TARGET_BACKUP_FILE
    or not JAVA_TARGET_BACKUP_FILE
    or not NODE_TARGET_BACKUP_FILE
):
    raise ValueError(
        "UNLEASH_API_KEY, UNLEASH_URL, DOTNET_TARGET_BACKUP_FILE, JAVA_TARGET_BACKUP_FILE, and NODE_TARGET_BACKUP_FILE must be set in environment variables"
    )


def load_backup_with_retries(
    path, retries=BACKUP_LOAD_RETRIES, delay=BACKUP_LOAD_RETRY_DELAY
):
    for attempt in range(retries):
        try:
            return load_backup(path)
        except Exception as e:
            print(f"Attempt {attempt + 1} failed: {e}")
            if attempt < retries - 1:
                sleep(delay)
    raise Exception("Failed to load backup after multiple attempts")


def extract_feature_data(backup_data):
    """
    Extract feature data from backup, handling both Java-wrapped and .NET formats.
    Java format: {"status_code":"Ok","value":{"version":2,"features":[...],"segments":[...]}}
    .NET format: {"version":2,"features":[...],"segments":[...]}
    """
    if isinstance(backup_data, dict) and "value" in backup_data and "status_code" in backup_data:
        # Java-wrapped format, extract the value
        return backup_data["value"]
    else:
        # Already in the right format (e.g., .NET)
        return backup_data


def load_backup(path):
    with open(path, "r", encoding="utf-8-sig") as f:
        data = f.read()
        raw_data = json.loads(data)
        return extract_feature_data(raw_data)


def sanity_check_current_state(origin_trigger):
    dotnet_backup_data = load_backup_with_retries(DOTNET_TARGET_BACKUP_FILE)
    java_backup_data = load_backup_with_retries(JAVA_TARGET_BACKUP_FILE)
    node_backup_data = load_backup_with_retries(NODE_TARGET_BACKUP_FILE)
    poll_response = fetch_features(UNLEASH_URL, UNLEASH_API_KEY)
    streaming_response = fetch_hydration_event(UNLEASH_URL, UNLEASH_API_KEY)
    check_for_sanity(
        dotnet_backup_data,
        java_backup_data,
        node_backup_data,
        poll_response,
        streaming_response,
        origin_trigger=origin_trigger,
    )


def run_sanity_check(origin_trigger):
    try:
        sanity_check_current_state(origin_trigger)
    except Exception as exc:
        checked_at = datetime.now(timezone.utc).isoformat()
        print(
            f'{checked_at} sanity_check trigger={origin_trigger} result=skip message="Could not complete current sanity check." error="{type(exc).__name__}: {exc}"',
            flush=True,
        )


if __name__ == "__main__":
    dotnet_target = Path(DOTNET_TARGET_BACKUP_FILE)
    java_target = Path(JAVA_TARGET_BACKUP_FILE)
    node_target = Path(NODE_TARGET_BACKUP_FILE)

    dotnet_debouncer = Debouncer(
        DEBOUNCE_TIME, lambda: run_sanity_check("dotnet_file_change")
    )
    java_debouncer = Debouncer(
        DEBOUNCE_TIME, lambda: run_sanity_check("java_file_change")
    )
    node_debouncer = Debouncer(
        DEBOUNCE_TIME, lambda: run_sanity_check("node_file_change")
    )
    backup_watchers = [
        BackupFileWatcher(dotnet_target, dotnet_debouncer.notify),
        BackupFileWatcher(java_target, java_debouncer.notify),
        BackupFileWatcher(node_target, node_debouncer.notify),
    ]

    for backup_watcher in backup_watchers:
        backup_watcher.start()

    ## Now loop forever, on each loop we'll run the sanity check
    ## This should help catch cases where a change should have occurred but the SDK missed it
    ## But... uh... I'm super lazy and this also keeps the program alive
    ## since everything else is a background thread

    try:
        while True:
            sleep(FORCED_CHECK_INTERVAL)
            run_sanity_check("forced_check")
    finally:
        for backup_watcher in backup_watchers:
            backup_watcher.stop()
