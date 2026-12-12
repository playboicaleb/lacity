"""python -m unittest discover tools/eyes. Sin conexión ni credenciales."""
import base64
import json
import unittest
from unittest.mock import patch

import zstandard

import capture


class CaptureTest(unittest.TestCase):
    @patch("capture.time.sleep")
    @patch("capture.call")
    def test_pages(self, call, _sleep):
        scene = {"parts": [["Road", "Part"]]}
        packed = zstandard.ZstdCompressor().compress(json.dumps(scene).encode())
        data = base64.b64encode(packed).decode()
        call.side_effect = [
            {"path": "task"},
            {"state": "COMPLETE"},
            {"luauExecutionSessionTaskLogs": [{"messages": [
                "BUILD 9s", "EYE:parts:1:2:" + data[12:], "EYE:0:0:2:lost"
            ]}], "nextPageToken": "a/b"},
            {"luauExecutionSessionTaskLogs": [{"messages": ["EYE:parts:0:2:" + data[:12]]}]},
        ]
        self.assertEqual(capture.export(1, {}), {"parts": scene})
        self.assertIn("pageToken=a%2Fb", call.call_args.args[1])

    @patch("capture.time.sleep")
    @patch("capture.call")
    def test_failure(self, call, _sleep):
        call.side_effect = [{"path": "task"}, {"state": "FAILED"}]
        with self.assertRaises(RuntimeError):
            capture.export(1, {})


if __name__ == "__main__":
    unittest.main()
