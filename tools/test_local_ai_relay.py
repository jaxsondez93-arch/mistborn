import io
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from urllib.error import HTTPError, URLError

import local_ai_relay as relay


class FakeOpener:
    def __init__(self, replies):
        self.replies = iter(replies)
        self.calls = []

    def open(self, req, timeout):
        self.calls.append(req)
        value = next(self.replies)
        if isinstance(value, Exception):
            raise value
        return io.BytesIO(json.dumps(value).encode())


def local_reply(message='ok', next_actor='stop'):
    return {'message': {'content': json.dumps({'message': message, 'next': next_actor})}}


class RelayProviderTests(unittest.TestCase):
    def test_local_timeout_falls_through_without_changing_persona(self):
        opener = FakeOpener([TimeoutError(), local_reply()])
        result = relay.chat(opener, 'planner', 'private input', [], 0, False, {})
        self.assertEqual((result['actor'], result['model'], result['provider']),
                         ('planner', relay.MODELS['critic'], 'ollama'))
        self.assertEqual(len(opener.calls), 2)
        self.assertTrue(all(req.full_url.startswith(relay.OLLAMA) for req in opener.calls))

    def test_private_and_missing_key_do_not_send_hosted_requests(self):
        cases = [(False, {'GROQ_API_KEY': 'fake', 'OPENROUTER_API_KEY': 'fake', 'MISTBORN_GROQ_FREE_CONFIRMED': '1'}),
                 (True, {'MISTBORN_GROQ_FREE_CONFIRMED': '1'}),
                 (True, {'GROQ_API_KEY': 'fake'})]
        for public, env in cases:
            with self.subTest(public=public, key_present='GROQ_API_KEY' in env), patch.dict(os.environ, env, clear=True):
                opener = FakeOpener([URLError('offline')] * len(relay.MODELS))
                with self.assertRaisesRegex(ValueError, 'No eligible route'):
                    relay.chat(opener, 'planner', 'input', [], 0, public, {})
                self.assertTrue(all(req.full_url.startswith(relay.OLLAMA) for req in opener.calls))

    def test_public_free_opt_in_and_retry_hold(self):
        offline = URLError('offline')
        error = HTTPError(relay.GROQ_URL, 429, 'rate', {'Retry-After': '120'}, io.BytesIO())
        with patch.dict(os.environ, {'GROQ_API_KEY': 'fake', 'MISTBORN_GROQ_FREE_CONFIRMED': '1'}, clear=True), \
                patch.object(relay.time, 'time', return_value=1000):
            opener = FakeOpener([offline] * len(relay.MODELS) + [error])
            holds = {}
            with self.assertRaises(ValueError):
                relay.chat(opener, 'planner', 'public', [], 0, True, holds)
            request = opener.calls[-1]
            self.assertEqual(request.full_url, relay.GROQ_URL)
            self.assertEqual(json.loads(request.data)['model'], relay.GROQ_MODEL)
            self.assertEqual(holds['groq'], 1120)
            with tempfile.TemporaryDirectory() as temp:
                path = Path(temp) / 'holds.json'
                relay.save_holds(path, holds)
                restored = relay.read_holds(path)
            blocked = FakeOpener([])
            with self.assertRaisesRegex(ValueError, 'retry_hold'):
                relay.chat(blocked, 'planner', 'public', [], 0, True, restored)
            self.assertEqual(blocked.calls, [])

    def test_groq_quota_falls_through_to_zero_price_openrouter(self):
        model_count = len(relay.MODELS)
        exhausted = HTTPError(relay.GROQ_URL, 429, 'rate', {'Retry-After': '60'}, io.BytesIO())
        response = {'choices': [{'message': {'content': '{"message":"ok","next":"stop"}'}}]}
        opener = FakeOpener([URLError('offline')] * model_count + [exhausted, response])
        with patch.dict(os.environ, {'GROQ_API_KEY': 'fake', 'OPENROUTER_API_KEY': 'fake',
                                     'MISTBORN_GROQ_FREE_CONFIRMED': '1'}, clear=True):
            result = relay.chat(opener, 'planner', 'public', [], 0, True, {})
        self.assertEqual(result['provider'], 'openrouter')
        request = opener.calls[-1]
        self.assertEqual(request.full_url, relay.OPENROUTER_URL)
        body = json.loads(request.data)
        self.assertTrue(body['model'].endswith(':free'))
        self.assertEqual(body['provider']['max_price'], {'prompt': 0, 'completion': 0, 'request': 0})
        self.assertFalse(body['provider']['allow_fallbacks'])

    def test_retry_http_date(self):
        self.assertEqual(relay.retry_time({'Retry-After': 'Thu, 01 Jan 1970 00:02:00 GMT'}, 503, 100), 120)


if __name__ == '__main__':
    unittest.main()
