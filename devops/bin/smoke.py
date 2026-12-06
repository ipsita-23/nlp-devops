#!/usr/bin/env python3
"""Verify the frontend, schema, and query execution through Nginx."""

import argparse
from http.client import HTTPException
import json
from urllib.request import Request, urlopen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base_url", nargs="?", default="http://192.168.56.10")
    args = parser.parse_args()
    base = args.base_url.rstrip("/")

    with urlopen(base, timeout=5) as response:
        if b"<div id=" not in response.read():
            raise ValueError("Expected the compiled frontend")

    with urlopen(f"{base}/health", timeout=5) as response:
        if json.load(response).get("status") != "ok":
            raise ValueError("Application health is not OK")

    with urlopen(f"{base}/schema", timeout=5) as response:
        if {"students", "marks", "courses"} - json.load(response).keys():
            raise ValueError("Expected the students, marks and courses schema")

    query = Request(
        f"{base}/query",
        data=json.dumps({"query": "show top 5 students by cgpa"}).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urlopen(query, timeout=15) as response:
        execution = json.load(response)["execution"]
        if not execution["success"] or len(execution["rows"]) != 5:
            raise ValueError("Expected five student rows from /query")

    print("Frontend, health, schema and top-five student query passed")


if __name__ == "__main__":
    try:
        main()
    except (OSError, HTTPException, ValueError, KeyError) as error:
        print(f"CRITICAL - smoke check failed: {error}")
        raise SystemExit(2)
