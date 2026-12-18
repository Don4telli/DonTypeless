#!/usr/bin/env python3
"""Local sidecar server for DonTypeless: keeps a faster-whisper (CTranslate2)
model resident in memory and serves transcriptions over HTTP, so DonTypeless
gets warm-model, fast-decode behavior instead of respawning whisper.cpp from a cold process on every dictation.

Started/stopped by the Swift app as a child process. Listens on 127.0.0.1
only -- never exposed to the network. Speaks plain stdlib http.server so no
extra runtime dependency (Flask/FastAPI) is required beyond faster-whisper
itself.

Request:  POST /transcribe
  multipart/form-data fields:
    file      - the WAV audio (required)
    language  - ISO 639-1 code, or "auto" (default: auto)
    model     - one of tiny/base/small/medium/large-v3 (default: small)
    prompt    - optional dictionary/initial-prompt string
    vad       - "1" to enable Silero VAD filtering (default: 1)

Response: text/plain, the raw transcript. HTTP 400/500 with a short message
on failure so the Swift side can render a real error instead of "empty".
"""
import json
import os
import sys
import threading
import time
import traceback
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from email.message import Message
from email.parser import BytesParser
from email.policy import default as email_default

MODEL_CACHE = {}
MODEL_LOCK = threading.Lock()
IDLE_UNLOAD_SECONDS = 10 * 60
_last_used = time.time()


def log(msg):
    print(f"[dontypeless-whisper] {msg}", file=sys.stderr, flush=True)


def get_model(model_name: str):
    global _last_used
    _last_used = time.time()
    with MODEL_LOCK:
        model = MODEL_CACHE.get(model_name)
        if model is None:
            from faster_whisper import WhisperModel
            log(f"loading model={model_name} (first use, this is the only slow load)")
            t0 = time.time()
            model = WhisperModel(model_name, device="cpu", compute_type="int8", cpu_threads=8)
            log(f"model={model_name} loaded in {time.time() - t0:.2f}s")
            MODEL_CACHE[model_name] = model
        return model


def idle_unloader():
    """Frees RAM after a long idle period; next request just reloads."""
    while True:
        time.sleep(60)
        if time.time() - _last_used > IDLE_UNLOAD_SECONDS:
            with MODEL_LOCK:
                if MODEL_CACHE:
                    log("idle timeout: unloading cached model(s)")
                    MODEL_CACHE.clear()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        log(fmt % args)

    def _send(self, status: int, body: bytes, content_type: str = "text/plain; charset=utf-8"):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path == "/health":
            self._send(200, b"ok")
        else:
            self._send(404, b"not found")

    def do_POST(self):
        if self.path != "/transcribe":
            self._send(404, b"not found")
            return
        try:
            content_type = self.headers.get("Content-Type", "")
            # The stdlib cgi module is gone since Python 3.13.
            header = Message()
            header["Content-Type"] = content_type
            boundary = header.get_boundary()
            if not boundary:
                self._send(400, b"missing multipart boundary")
                return
            length = int(self.headers.get("Content-Length", 0))
            raw = self.rfile.read(length)

            header_bytes = (
                b"Content-Type: multipart/form-data; boundary=" + boundary.encode() + b"\r\n\r\n"
            )
            message = BytesParser(policy=email_default).parsebytes(header_bytes + raw)

            fields = {}
            audio_bytes = None
            for part in message.iter_parts():
                name_header = part.get_param("name", header="Content-Disposition")
                if name_header == "file":
                    audio_bytes = part.get_payload(decode=True)
                elif name_header:
                    fields[name_header] = part.get_payload(decode=True).decode("utf-8", "ignore").strip()

            if not audio_bytes:
                self._send(400, b"no audio file provided")
                return

            language = fields.get("language", "auto") or "auto"
            model_name = fields.get("model", "small") or "small"
            prompt = fields.get("prompt") or None
            vad = fields.get("vad", "1") != "0"

            tmp_path = f"/tmp/dontypeless-sidecar-{os.getpid()}-{time.time_ns()}.wav"
            with open(tmp_path, "wb") as fh:
                fh.write(audio_bytes)

            try:
                model = get_model(model_name)
                segments, _info = model.transcribe(
                    tmp_path,
                    language=None if language == "auto" else language,
                    vad_filter=vad,
                    initial_prompt=prompt,
                    beam_size=1,
                )
                text = "".join(segment.text for segment in segments).strip()
            finally:
                try:
                    os.remove(tmp_path)
                except OSError:
                    pass

            if not text:
                self._send(422, b"empty transcript")
                return
            self._send(200, text.encode("utf-8"))
        except Exception as exc:  # noqa: BLE001 - always report to the caller
            log("error: " + traceback.format_exc())
            self._send(500, f"transcription failed: {exc}".encode("utf-8"))


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8756
    threading.Thread(target=idle_unloader, daemon=True).start()
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    log(f"listening on 127.0.0.1:{port}")
    server.serve_forever()


if __name__ == "__main__":
    main()
