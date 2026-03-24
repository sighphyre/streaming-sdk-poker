import os
from pathlib import Path
import threading
from watchdog.observers import Observer
from watchdog.events import FileSystemEventHandler
from pathlib import Path


DEBOUNCE_TIME = 0.5

UNLEASH_API_KEY = os.getenv("UNLEASH_API_KEY")
UNLEASH_URL = os.getenv("UNLEASH_URL")
TARGET_BACKUP_FILE = os.getenv("TARGET_BACKUP_FILE")

if not UNLEASH_API_KEY or not UNLEASH_URL or not TARGET_BACKUP_FILE:
    raise ValueError(
        "UNLEASH_API_KEY, UNLEASH_URL, and TARGET_BACKUP_FILE must be set in environment variables"
    )


class BackupFileEventHandler(FileSystemEventHandler):
    def __init__(self, target_path: Path, on_change):
        super().__init__()
        self._target_path = target_path.resolve()
        self._on_change = on_change

    def on_modified(self, event):
        if (
            not event.is_directory
            and Path(event.src_path).resolve() == self._target_path
        ):
            self._on_change()

    def on_created(self, event):
        if (
            not event.is_directory
            and Path(event.src_path).resolve() == self._target_path
        ):
            self._on_change()

    def on_moved(self, event):
        if (
            not event.is_directory
            and Path(event.dest_path).resolve() == self._target_path
        ):
            self._on_change()


class BackupFileWatcher:
    def __init__(self, path, on_change):
        self._path = path.resolve()
        self._on_change = on_change
        self._observer = Observer()
        self._handler = BackupFileEventHandler(self._path, self._on_change)

    def start(self) -> None:
        self._observer.schedule(
            self._handler,
            str(self._path.parent),
            recursive=False,
        )
        self._observer.start()

    def stop(self) -> None:
        self._observer.stop()
        self._observer.join(timeout=2)


class Debouncer:
    def __init__(self, wait_time, callback):
        self.wait_time = wait_time
        self._lock = threading.Lock()
        self._timer = None
        self.callback = callback

    def notify(self):
        with self._lock:
            if self._timer:
                self._timer.cancel()
            self._timer = threading.Timer(self.wait_time, self.fire)
            self._timer.daemon = True
            self._timer.start()

    def fire(self):
        with self._lock:
            self._timer = None
        self.callback()
