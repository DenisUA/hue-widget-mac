"""Loopback-only HTTPS fixture with a fresh, untrusted certificate per run."""
import base64
import hashlib
import http.server
import os
import ssl
import subprocess
import tempfile
import threading


class Bridge(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        stream = self.path == "/eventstream/clip/v2"
        body = b": hi\n\ndata: []\n\n" if stream else b'{"data":[],"errors":[]}'
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream" if stream else "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


with tempfile.TemporaryDirectory() as directory:
    subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes",
                    "-subj", "/CN=test-bridge", "-days", "1", "-sha256",
                    "-keyout", "key.pem", "-out", "cert.pem"],
                   cwd=directory, check=True, stderr=subprocess.DEVNULL)
    cert = os.path.join(directory, "cert.pem")
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(cert, os.path.join(directory, "key.pem"))
    with open(cert, encoding="ascii") as file:
        pin = hashlib.sha256(ssl.PEM_cert_to_DER_cert(file.read())).digest()

with http.server.ThreadingHTTPServer(("127.0.0.1", 0), Bridge) as server:
    server.socket = context.wrap_socket(server.socket, server_side=True)
    timer = threading.Timer(45, server.shutdown)
    timer.daemon = True
    timer.start()
    print(server.server_port, base64.b64encode(pin).decode(), flush=True)
    server.serve_forever()
