import http.client
import json
from pathlib import Path
import socket
import sys
import time
from urllib.parse import urlencode


operation, unit, failed = sys.argv[1:]
try:
    token, user = Path("/etc/secrets/pushover").read_bytes().splitlines()
except (OSError, ValueError):
    sys.exit("Cannot read token and user key from /etc/secrets/pushover")

body = urlencode({
    "token": token,
    "user": user,
    "priority": 0,
    "title": f"{socket.gethostname()}: failed to {operation.replace('-', ' ')}",
    "message": f"{failed}\njournalctl -u {unit}",
})

while True:
    connection = http.client.HTTPSConnection("api.pushover.net", timeout=30)
    try:
        connection.request(
            "POST", "/1/messages.json", body,
            {"Content-Type": "application/x-www-form-urlencoded"},
        )
        response = connection.getresponse()
        if response.status == 200:
            if json.load(response).get("status") == 1:
                break
            sys.exit("Pushover rejected the alert")
        if response.status < 500:
            sys.exit(f"Pushover rejected the alert (HTTP {response.status})")
    except (OSError, http.client.HTTPException, ValueError):
        pass
    finally:
        connection.close()
    print("Pushover unavailable, retrying in five minutes", flush=True)
    time.sleep(300)
