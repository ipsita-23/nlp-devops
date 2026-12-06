#!/usr/bin/env python3
"""Check NL2SQL health and surface rule-based fallback to Nagios."""

import argparse
from http.client import HTTPException
import json
from urllib.request import urlopen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    args = parser.parse_args()

    try:
        with urlopen(args.url, timeout=5) as response:
            if response.status != 200:
                print(f"CRITICAL - HTTP {response.status}")
                return 2
            payload = json.load(response)
    except (OSError, HTTPException, ValueError) as error:
        print(f"CRITICAL - health request failed: {error}")
        return 2

    if not isinstance(payload, dict) or payload.get("status") != "ok":
        print("CRITICAL - status is missing or unhealthy")
        return 2
    if payload.get("neural_ready") is False:
        print("WARNING - rule-based intent fallback is active")
        return 1
    if payload.get("neural_ready") is not True:
        print("CRITICAL - neural_ready must be true or false")
        return 2
    print("OK - NL2SQL and the neural intent classifier are ready")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
