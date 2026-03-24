import os
import json

from pathlib import Path
from time import sleep
from fetch_features import fetch_features, fetch_hydration_event
from file_watch import BackupFileWatcher, Debouncer
from sanity_check import check_for_sanity


DEBOUNCE_TIME = 0.5
FORCED_CHECK_INTERVAL = 2

UNLEASH_API_KEY = os.getenv("UNLEASH_API_KEY")
UNLEASH_URL = os.getenv("UNLEASH_URL")
TARGET_BACKUP_FILE = os.getenv("TARGET_BACKUP_FILE")

if not UNLEASH_API_KEY or not UNLEASH_URL or not TARGET_BACKUP_FILE:
    raise ValueError(
        "UNLEASH_API_KEY, UNLEASH_URL, and TARGET_BACKUP_FILE must be set in environment variables"
    )


def load_backup_with_retries(retries=3, delay=0.1):
    for attempt in range(retries):
        try:
            return load_backup()
        except Exception as e:
            print(f"Attempt {attempt + 1} failed: {e}")
            if attempt < retries - 1:
                sleep(delay)
    raise Exception("Failed to load backup after multiple attempts")


def load_backup():
    with open(TARGET_BACKUP_FILE, "r", encoding="utf-8-sig") as f:
        data = f.read()
        return json.loads(data)


def sanity_check_current_state(origin_trigger):
    file_backup_data = load_backup_with_retries()
    poll_response = fetch_features(UNLEASH_URL, UNLEASH_API_KEY)
    streaming_response = fetch_hydration_event(UNLEASH_URL, UNLEASH_API_KEY)
    check_for_sanity(
        file_backup_data,
        poll_response,
        streaming_response,
        origin_trigger=origin_trigger,
    )


if __name__ == "__main__":
    target = Path(TARGET_BACKUP_FILE)

    debouncer = Debouncer(DEBOUNCE_TIME, lambda: sanity_check_current_state("file_change"))
    backup_watcher = BackupFileWatcher(target, debouncer.notify)

    backup_watcher.start()

    ## Now loop forever, on each loop we'll run the sanity check
    ## This should help catch cases where a change should have occurred but the SDK missed it
    ## But... uh... I'm super lazy and this also keeps the program alive
    ## since everything else is a background thread

    try:
        while True:
            sleep(FORCED_CHECK_INTERVAL)
            sanity_check_current_state("forced_check")
    finally:
        backup_watcher.stop()
