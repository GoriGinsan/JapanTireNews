from __future__ import annotations

import os
import sys
from typing import TextIO


def _reconfigure_stream(name: str, stream: TextIO | None) -> None:
    if stream is None:
        return

    if hasattr(stream, "reconfigure"):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace", write_through=True)
            return
        except (OSError, TypeError, ValueError):
            pass

    buffer = getattr(stream, "buffer", None)
    if buffer is None:
        return

    try:
        wrapped = open(buffer.fileno(), mode="w", encoding="utf-8", errors="replace", buffering=1, closefd=False)
    except (AttributeError, OSError, ValueError):
        return

    setattr(sys, name, wrapped)


def configure_utf8_stdio() -> None:
    os.environ.setdefault("PYTHONIOENCODING", "utf-8:replace")
    os.environ.setdefault("PYTHONUTF8", "1")

    _reconfigure_stream("stdout", sys.stdout)
    _reconfigure_stream("stderr", sys.stderr)
