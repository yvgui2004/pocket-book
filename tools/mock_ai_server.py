"""本地 mock 的 OpenAI 兼容接口，只用于把 AI 解析链路跑通。

    python tools/mock_ai_server.py

然后在 App 设置里把接口地址填成 http://127.0.0.1:18080/v1（经 adb reverse），
Key 随便填。仅 debug 包允许明文 HTTP。
"""

import datetime
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 18080


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get("Content-Length", 0))
        try:
            body = json.loads(self.rfile.read(length) or b"{}")
        except json.JSONDecodeError:
            body = {}

        messages = body.get("messages") or []
        user = messages[-1].get("content", "") if messages else ""

        if user.strip().lower() == "ping":
            content = "ok"
        else:
            today = datetime.date.today()
            yesterday = today - datetime.timedelta(days=1)
            content = json.dumps(
                {
                    "items": [
                        {
                            "name": "火锅",
                            "amount": 258,
                            "date": yesterday.isoformat(),
                            "note": "昨天和同事吃",
                        }
                    ]
                },
                ensure_ascii=False,
            )

        payload = json.dumps(
            {"choices": [{"message": {"role": "assistant", "content": content}}]},
            ensure_ascii=False,
        ).encode("utf-8")

        self.send_response(200)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def log_message(self, format, *args):
        print(format % args, flush=True)


if __name__ == "__main__":
    print(f"mock AI listening on 0.0.0.0:{PORT}", flush=True)
    ThreadingHTTPServer(("0.0.0.0", PORT), Handler).serve_forever()
