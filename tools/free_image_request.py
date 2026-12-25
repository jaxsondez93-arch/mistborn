#!/usr/bin/env python3
"""Explicitly public image requests to Pollinations Classic (no key or paid fallback)."""

import argparse
import fcntl
from pathlib import Path
import sys
import time
from urllib import error, parse, request

from local_ai_relay import NoRedirect, retry_time


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('prompt')
    parser.add_argument('--public', action='store_true', required=True)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    if not 1 <= len(args.prompt.strip()) <= 500:
        parser.error('prompt must contain 1–500 characters')
    if args.output.exists():
        parser.error('output already exists')
    state = Path.home() / '.local' / 'state' / 'mistborn-ai'
    opener = request.build_opener(request.ProxyHandler({}), NoRedirect())
    try:
        state.mkdir(mode=0o700, parents=True, exist_ok=True)
        with (state / 'pollinations-classic.hold').open('a+', encoding='utf-8') as hold:
            fcntl.flock(hold, fcntl.LOCK_EX)
            hold.seek(0)
            now = time.time()
            until = float(hold.read().strip() or 0)
            if until > now:
                raise ValueError(f'Image route rate hold: wait {int(until - now) + 1}s')
            # Reserve the conservative local slot even if the network attempt times out.
            hold.seek(0)
            hold.truncate()
            hold.write(str(now + 45))
            hold.flush()
            url = 'https://image.pollinations.ai/prompt/' + parse.quote(args.prompt, safe='') + '?width=256&height=256'
            try:
                with opener.open(url, timeout=45) as response:
                    image = response.read(5 * 1024 * 1024 + 1)
            except error.HTTPError as exc:
                if exc.code == 429:
                    hold.seek(0)
                    hold.truncate()
                    hold.write(str(max(now + 45, retry_time(exc.headers, 429, time.time()))))
                raise
        if len(image) > 5 * 1024 * 1024 or not image.startswith((b'\x89PNG\r\n\x1a\n', b'\xff\xd8\xff')):
            raise ValueError('Did not receive a bounded PNG or JPEG response')
        with args.output.open('xb') as stream:
            stream.write(image)
        print(args.output)
    except (error.URLError, OSError, ValueError) as exc:
        print(f'Image request stopped: {exc}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
