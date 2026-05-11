import json
from time import sleep

import requests


REQUEST_TIMEOUT = 30
REQUEST_RETRIES = 5
REQUEST_RETRY_DELAY = 1


def request_with_retries(method, url, headers, **kwargs):
    last_error = None
    for attempt in range(1, REQUEST_RETRIES + 1):
        try:
            response = requests.request(method, url, headers=headers, **kwargs)
            response.raise_for_status()
            return response
        except requests.RequestException as exc:
            last_error = exc
            print(
                f"Attempt {attempt}/{REQUEST_RETRIES} failed for {url}: {exc}",
                flush=True,
            )
            if attempt < REQUEST_RETRIES:
                sleep(REQUEST_RETRY_DELAY)

    raise last_error


def fetch_features(base_url, api_key):
    headers = {
        "Authorization": api_key,
        "Unleash-Client-Spec": "6.1.0",
        "Cache-Control": "no-cache",
    }
    url = f"{base_url}/client/features"
    response = request_with_retries(
        "GET",
        url,
        headers=headers,
        timeout=REQUEST_TIMEOUT,
    )
    return response.json()


def fetch_hydration_event(base_url, api_key):
    raw_data = get_hydration_event(base_url, api_key)
    for event in raw_data["events"]:
        if event["type"] == "hydration":
            return event


def get_hydration_event(base_url: str, api_key: str) -> dict:
    headers = {
        "Authorization": api_key,
        "Unleash-Client-Spec": "6.1.0",
        "Accept": "text/event-stream",
        "Cache-Control": "no-cache",
    }

    url = f"{base_url}/client/streaming"

    with request_with_retries(
        "GET",
        url,
        headers=headers,
        stream=True,
        timeout=REQUEST_TIMEOUT,
    ) as response:
        event_type = None
        data_lines: list[str] = []

        for raw_line in response.iter_lines(decode_unicode=True):
            if raw_line is None:
                continue

            line = raw_line.rstrip("\r")

            # Blank line means one SSE event is complete
            if line == "":
                if data_lines:
                    payload_text = "\n".join(data_lines)

                    if event_type == "unleash-connected":
                        return json.loads(payload_text)

                event_type = None
                data_lines = []
                continue

            # Ignore SSE comments / heartbeats
            if line.startswith(":"):
                continue

            if line.startswith("event:"):
                event_type = line[len("event:") :].strip()
                continue

            if line.startswith("data:"):
                data_lines.append(line[len("data:") :].lstrip())
                continue

        raise RuntimeError("Stream ended before receiving a hydration event")
