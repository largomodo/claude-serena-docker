#!/usr/bin/env python3
"""Stub model gateway for tests/cell-request-shape.sh.

Records, per request, the method, the path without query and the names of the
authentication headers present: never a header value or a body. Answers 401
with a fixed JSON body so the harness under test does not retry.
"""
import argparse
import json
from http.server import BaseHTTPRequestHandler, HTTPServer

AUTH_HEADERS = ("authorization", "x-api-key", "api-key", "anthropic-api-key")
BODY = b'{"error": {"type": "authentication_error", "message": "stub gateway"}}'


def make_handler(record_path):
    class Handler(BaseHTTPRequestHandler):
        def handle_any(self):
            length = int(self.headers.get("Content-Length") or 0)
            if length:
                self.rfile.read(length)
            present = sorted(h for h in AUTH_HEADERS if self.headers.get(h) is not None)
            entry = {
                "method": self.command,
                "path": self.path.split("?", 1)[0],
                "auth_headers": present,
            }
            with open(record_path, "a", encoding="utf-8") as record:
                record.write(json.dumps(entry) + "\n")
            self.send_response(401)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(BODY)))
            self.end_headers()
            self.wfile.write(BODY)

        do_GET = do_POST = do_PUT = do_DELETE = do_PATCH = do_HEAD = do_OPTIONS = handle_any

        def log_message(self, fmt, *args):
            pass

    return Handler


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, required=True)
    parser.add_argument("--record", required=True)
    args = parser.parse_args()
    HTTPServer(("127.0.0.1", args.port), make_handler(args.record)).serve_forever()


if __name__ == "__main__":
    main()
