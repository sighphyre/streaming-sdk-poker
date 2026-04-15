from time import time
import json
import hashlib
from pathlib import Path

## We'll write to two directories for our results
## 1) Latest - where we write out the latest version of each data source
## 2) Diffs - where we write out raw data and a small file describing what changed. Each is time stamped and we keep a history of all changes, if we need to write here,
##              then we also include a snapshot of the previous versions of the file from Latest

LATEST_DIR = Path("out/latest")
DIFFS_DIR = Path("out/diffs")

LATEST_DIR.mkdir(parents=True, exist_ok=True)
DIFFS_DIR.mkdir(parents=True, exist_ok=True)


def canonical_json(obj) -> str:
    return json.dumps(obj, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def json_hash(obj) -> str:
    canonical = canonical_json(obj)
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def normalize_features_response(client_api_response):
    features = client_api_response["features"]
    segments = client_api_response["segments"]

    mapped_segments = set()
    for feature in features:
        for strategy in feature.get("strategies", []):
            for segment_ids in strategy.get("segments", []):
                mapped_segments.add(segment_ids)

    only_mapped_segments = [s for s in segments if s["id"] in mapped_segments]

    return {
        "features": sorted(features, key=lambda f: f["name"]),
        "segments": sorted(only_mapped_segments, key=lambda s: s["id"]),
    }


## We take in 4 json objects, representing the .NET SDK backup state, the Java SDK
## backup state, a query on poll and a query on streaming hydration.
## We expect all 4 to be identical, and if not we print out the differences.
def check_for_sanity(
    dotnet_backup, java_backup, poll_response, streaming_response, origin_trigger
):

    normalized_dotnet_backup = normalize_features_response(dotnet_backup)
    normalized_java_backup = normalize_features_response(java_backup)
    normalized_poll = normalize_features_response(poll_response)
    normalized_streaming = normalize_features_response(streaming_response)

    dotnet_hash = json_hash(normalized_dotnet_backup)
    java_hash = json_hash(normalized_java_backup)
    poll_hash = json_hash(normalized_poll)
    streaming_hash = json_hash(normalized_streaming)

    if dotnet_hash == java_hash == poll_hash == streaming_hash:
        print("All data sources match! Sanity check passed.")
        (LATEST_DIR / "dotnet_backup.json").write_text(
            canonical_json(normalized_dotnet_backup), encoding="utf-8"
        )
        (LATEST_DIR / "java_backup.json").write_text(
            canonical_json(normalized_java_backup), encoding="utf-8"
        )
        (LATEST_DIR / "poll.json").write_text(
            canonical_json(normalized_poll), encoding="utf-8"
        )
        (LATEST_DIR / "streaming.json").write_text(
            canonical_json(normalized_streaming), encoding="utf-8"
        )
    else:
        time_stamp = int(time())

        print("Data sources differ! Sanity check failed.")

        ## Write all four raw states to diffs
        (DIFFS_DIR / f"{time_stamp}_dotnet_backup.json").write_text(
            canonical_json(normalized_dotnet_backup), encoding="utf-8"
        )
        (DIFFS_DIR / f"{time_stamp}_java_backup.json").write_text(
            canonical_json(normalized_java_backup), encoding="utf-8"
        )
        (DIFFS_DIR / f"{time_stamp}_poll.json").write_text(
            canonical_json(normalized_poll), encoding="utf-8"
        )
        (DIFFS_DIR / f"{time_stamp}_streaming.json").write_text(
            canonical_json(normalized_streaming), encoding="utf-8"
        )

        ## Also copy the previous versions from latest to diffs and tack on the time stamp
        ## We don't actually want to read the file, just a file copy + rename
        for file_name in [
            "dotnet_backup.json",
            "java_backup.json",
            "poll.json",
            "streaming.json",
        ]:
            src = LATEST_DIR / file_name
            dst = DIFFS_DIR / f"{time_stamp}_prev_{file_name}"
            if src.exists():
                dst.write_text(src.read_text(encoding="utf-8"), encoding="utf-8")

        with open(DIFFS_DIR / f"{time_stamp}_reason.txt", "w", encoding="utf-8") as f:
            f.write(f"Sanity check failed on trigger: {origin_trigger}\n")
            if dotnet_hash != java_hash:
                f.write(
                    f"Dotnet backup and Java backup differ: {dotnet_hash} != {java_hash}.\n"
                )
            if dotnet_hash != poll_hash:
                f.write(
                    f"Dotnet backup and poll response differ: {dotnet_hash} != {poll_hash}.\n"
                )
            if dotnet_hash != streaming_hash:
                f.write(
                    f"Dotnet backup and streaming response differ: {dotnet_hash} != {streaming_hash}.\n"
                )
            if java_hash != poll_hash:
                f.write(
                    f"Java backup and poll response differ: {java_hash} != {poll_hash}.\n"
                )
            if java_hash != streaming_hash:
                f.write(
                    f"Java backup and streaming response differ: {java_hash} != {streaming_hash}.\n"
                )
            if poll_hash != streaming_hash:
                f.write(
                    f"Poll response and streaming response differ: {poll_hash} != {streaming_hash}.\n"
                )
