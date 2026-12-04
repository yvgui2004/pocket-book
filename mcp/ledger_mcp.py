#!/usr/bin/env python3
"""Pocket Book 账本 MCP 服务（stdio，只用标准库）。

读取 App 导出的 SQLite 快照，把「汇总 / 明细 / 排行 / 额度 / 任意区间」
暴露成 MCP 工具，桌面端的 Claude 等 agent 可以直接查账。

    python mcp/ledger_mcp.py --db C:\\path\\pocket_book_20261204.db

每次调用都重新读文件，重新导出后不用重启服务。
"""

from __future__ import annotations

import argparse
import calendar
import json
import math
import sqlite3
import sys
from datetime import date, timedelta
from pathlib import Path

VERSION = "1.0.0"
SUPPORTED_PROTOCOLS = ("2024-11-05", "2025-03-26", "2025-06-18")

RANGES = ("today", "this_week", "this_month", "last_month", "last_7_days")
RANGE_DESC = (
    "today=今天；this_week=本周（每月 1/8/15/22/29 日起的 7 天段）；"
    "this_month=本月；last_month=上个月；last_7_days=最近 7 天（含今天）"
)


class ToolError(Exception):
    """工具参数或数据有问题，作为 isError 结果交还给 agent。"""


def money(value: float) -> float:
    """和 App 一致：四舍五入到分（正数）。"""
    return math.floor(value * 100 + 0.5) / 100


class Ledger:
    def __init__(self, db_path: str, today: date | None = None):
        self.db_path = db_path
        self.today = today or date.today()
        self.entries = self._load_entries()
        self.budget = self._load_budget()

    # ---------- 读库 ----------

    def _connect(self) -> sqlite3.Connection:
        try:
            uri = Path(self.db_path).expanduser().resolve().as_uri() + "?mode=ro"
            return sqlite3.connect(uri, uri=True, timeout=5)
        except (sqlite3.Error, ValueError) as exc:
            raise ToolError(f"打不开账本数据库：{exc}") from exc

    def _load_entries(self):
        try:
            db = self._connect()
            try:
                rows = db.execute(
                    "SELECT id, name, amount, date FROM entries "
                    "ORDER BY date ASC, id ASC"
                ).fetchall()
            finally:
                db.close()
        except sqlite3.Error as exc:
            raise ToolError(
                f"读不了账本（{exc}）。请先在 App 设置里「导出账本」。"
            ) from exc
        entries = []
        for row in rows:
            try:
                day = date.fromisoformat(str(row[3])[:10])
            except ValueError:
                continue
            entries.append(
                {
                    "id": int(row[0]),
                    "name": str(row[1]),
                    "amount": float(row[2]),
                    "date": day,
                }
            )
        return entries

    def _load_budget(self) -> float:
        try:
            db = self._connect()
            try:
                row = db.execute(
                    "SELECT value FROM settings WHERE key = 'budget'"
                ).fetchone()
            finally:
                db.close()
        except sqlite3.Error:
            return 1200.0
        if not row:
            return 1200.0
        try:
            return float(row[0])
        except (TypeError, ValueError):
            return 1200.0

    # ---------- 日期/统计规则（与 App 一致） ----------

    @property
    def days_in_month(self) -> int:
        return calendar.monthrange(self.today.year, self.today.month)[1]

    @property
    def week_start(self) -> int:
        return ((self.today.day - 1) // 7) * 7 + 1

    @property
    def week_end(self) -> int:
        return min(self.week_start + 6, self.days_in_month)

    def resolve_range(self, raw) -> tuple[date, date]:
        t = self.today
        if raw == "today":
            return t, t
        if raw == "this_week":
            return date(t.year, t.month, self.week_start), t
        if raw == "this_month":
            return date(t.year, t.month, 1), t
        if raw == "last_month":
            last = date(t.year, t.month, 1) - timedelta(days=1)
            return date(last.year, last.month, 1), last
        if raw == "last_7_days":
            return t - timedelta(days=6), t
        raise ToolError("range 只能是 " + " / ".join(RANGES))

    def in_range(self, start: date, end: date):
        return [e for e in self.entries if start <= e["date"] <= end]

    def month_total_before(self, day: int) -> float:
        return sum(
            e["amount"]
            for e in self.entries
            if e["date"].year == self.today.year
            and e["date"].month == self.today.month
            and e["date"].day < day
        )

    @property
    def month_entries(self):
        return [
            e
            for e in self.entries
            if e["date"].year == self.today.year
            and e["date"].month == self.today.month
        ]

    @property
    def month_total(self) -> float:
        return sum(e["amount"] for e in self.month_entries)

    @property
    def days_left(self) -> int:
        return self.days_in_month - self.today.day + 1

    @property
    def daily(self) -> float:
        return (self.budget - self.month_total) / self.days_left

    def daily_at(self, day: int) -> float:
        left = self.days_in_month - day + 1
        if left <= 0:
            return 0.0
        return (self.budget - self.month_total_before(day)) / left

    @property
    def week_days_count(self) -> int:
        return self.week_end - self.week_start + 1

    @property
    def week_days_left(self) -> int:
        return self.week_end - self.today.day + 1

    @property
    def week_total(self) -> float:
        return sum(
            e["amount"]
            for e in self.month_entries
            if self.week_start <= e["date"].day <= self.week_end
        )

    @property
    def week_base(self) -> float:
        return self.daily_at(self.week_start) * self.week_days_count

    @property
    def week_remain(self) -> float:
        return self.week_base - self.week_total

    @property
    def week_daily(self) -> float:
        if self.week_days_left <= 0:
            return self.week_remain
        return self.week_remain / self.week_days_left

    # ---------- 工具 ----------

    def summary(self, args):
        start, end = self.resolve_range(args.get("range"))
        rows = self.in_range(start, end)
        total = sum(e["amount"] for e in rows)
        days = (end - start).days + 1
        return {
            "from": start.isoformat(),
            "to": end.isoformat(),
            "total": money(total),
            "count": len(rows),
            "days": days,
            "avg_per_day": money(total / days),
        }

    def search(self, args):
        start, end = self.resolve_range(args.get("range"))
        keyword = args.get("keyword")
        keyword = keyword.strip() if isinstance(keyword, str) else ""
        limit = clamp_limit(args.get("limit"), 20, 20)
        matched = [
            e
            for e in self.in_range(start, end)
            if not keyword or keyword.lower() in e["name"].lower()
        ]
        matched.sort(key=lambda e: (e["date"], e["id"]), reverse=True)
        shown = matched[:limit]
        return {
            "from": start.isoformat(),
            "to": end.isoformat(),
            "keyword": keyword,
            "count": len(matched),
            "total": money(sum(e["amount"] for e in matched)),
            "truncated": len(matched) > len(shown),
            "entries": [
                {
                    "name": e["name"],
                    "amount": money(e["amount"]),
                    "date": e["date"].isoformat(),
                }
                for e in shown
            ],
        }

    def top_names(self, args):
        start, end = self.resolve_range(args.get("range"))
        limit = clamp_limit(args.get("limit"), 5, 10)
        sums = {}
        for e in self.in_range(start, end):
            key = e["name"].strip()
            total, count = sums.get(key, (0.0, 0))
            sums[key] = (total + e["amount"], count + 1)
        ordered = sorted(sums.items(), key=lambda kv: kv[1][0], reverse=True)
        return {
            "from": start.isoformat(),
            "to": end.isoformat(),
            "names": [
                {"name": name, "total": money(total), "count": count}
                for name, (total, count) in ordered[:limit]
            ],
        }

    def budget_status(self, _args):
        t = self.today
        return {
            "budget": money(self.budget),
            "month_total": money(self.month_total),
            "month_remain": money(self.budget - self.month_total),
            "days_left": self.days_left,
            "daily": money(self.daily),
            "week_from": date(t.year, t.month, self.week_start).isoformat(),
            "week_to": date(t.year, t.month, self.week_end).isoformat(),
            "week_total": money(self.week_total),
            "week_base": money(self.week_base),
            "week_remain": money(self.week_remain),
            "week_daily": money(self.week_daily),
            "week_days_left": self.week_days_left,
        }

    def entries_between(self, args):
        start = parse_iso_date(args.get("start"), "start")
        end = parse_iso_date(args.get("end"), "end")
        if end < start:
            raise ToolError("end 不能早于 start")
        limit = clamp_limit(args.get("limit"), 50, 200)
        matched = self.in_range(start, end)
        matched.sort(key=lambda e: (e["date"], e["id"]), reverse=True)
        shown = matched[:limit]
        return {
            "from": start.isoformat(),
            "to": end.isoformat(),
            "count": len(matched),
            "total": money(sum(e["amount"] for e in matched)),
            "truncated": len(matched) > len(shown),
            "entries": [
                {
                    "name": e["name"],
                    "amount": money(e["amount"]),
                    "date": e["date"].isoformat(),
                }
                for e in shown
            ],
        }


def clamp_limit(raw, fallback: int, maximum: int) -> int:
    try:
        n = int(raw)
    except (TypeError, ValueError):
        return fallback
    return max(1, min(n, maximum))


def parse_iso_date(raw, field: str) -> date:
    if not isinstance(raw, str) or not raw.strip():
        raise ToolError(f"缺少 {field}（yyyy-MM-dd）")
    try:
        return date.fromisoformat(raw.strip())
    except ValueError as exc:
        raise ToolError(f"{field} 需要 yyyy-MM-dd") from exc


def build_tools():
    range_prop = {
        "type": "string",
        "enum": list(RANGES),
        "description": RANGE_DESC,
    }
    return [
        {
            "name": "ledger_summary",
            "description": "统计一个时间范围的支出总额、笔数、天数和日均。",
            "inputSchema": {
                "type": "object",
                "properties": {"range": range_prop},
                "required": ["range"],
            },
        },
        {
            "name": "ledger_search",
            "description": "按名称关键词查明细，返回总金额和最多 20 条记录。",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "range": range_prop,
                    "keyword": {
                        "type": "string",
                        "description": "名称关键词；留空返回该范围全部明细。",
                    },
                    "limit": {
                        "type": "integer",
                        "description": "返回条数，默认 20，最大 20。",
                    },
                },
                "required": ["range"],
            },
        },
        {
            "name": "ledger_top_names",
            "description": "按名称汇总，返回花得最多的几项。",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "range": range_prop,
                    "limit": {
                        "type": "integer",
                        "description": "返回项数，默认 5，最大 10。",
                    },
                },
                "required": ["range"],
            },
        },
        {
            "name": "ledger_budget_status",
            "description": "读取本月预算、剩余、每日可用，以及本周额度和每日可用。",
            "inputSchema": {"type": "object", "properties": {}},
        },
        {
            "name": "ledger_entries",
            "description": "按任意起止日期列明细，适合跨月或自定义区间。",
            "inputSchema": {
                "type": "object",
                "properties": {
                    "start": {"type": "string", "description": "开始日期 yyyy-MM-dd"},
                    "end": {"type": "string", "description": "结束日期 yyyy-MM-dd"},
                    "limit": {
                        "type": "integer",
                        "description": "返回条数，默认 50，最大 200。",
                    },
                },
                "required": ["start", "end"],
            },
        },
    ]


TOOL_NAMES = {t["name"] for t in build_tools()}


def run_tool(db_path: str, name: str, args: dict, today: date | None = None):
    """给测试和 tools/call 共用：返回可 JSON 序列化的结果。"""
    ledger = Ledger(db_path, today=today)
    handlers = {
        "ledger_summary": ledger.summary,
        "ledger_search": ledger.search,
        "ledger_top_names": ledger.top_names,
        "ledger_budget_status": ledger.budget_status,
        "ledger_entries": ledger.entries_between,
    }
    handler = handlers.get(name)
    if handler is None:
        raise ToolError(f"没有这个工具：{name}")
    return handler(args or {})


# ---------- MCP（stdio JSON-RPC） ----------


def log(message: str) -> None:
    print(f"[pocket-book-mcp] {message}", file=sys.stderr, flush=True)


def send(payload: dict) -> None:
    sys.stdout.write(json.dumps(payload, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def respond(request_id, result) -> None:
    send({"jsonrpc": "2.0", "id": request_id, "result": result})


def respond_error(request_id, code: int, message: str) -> None:
    send(
        {
            "jsonrpc": "2.0",
            "id": request_id,
            "error": {"code": code, "message": message},
        }
    )


def tool_result(payload, is_error: bool = False) -> dict:
    return {
        "content": [
            {
                "type": "text",
                "text": json.dumps(payload, ensure_ascii=False, indent=2),
            }
        ],
        "isError": is_error,
    }


def handle(db_path: str, today: date | None, message: dict) -> None:
    request_id = message.get("id")
    method = message.get("method")
    params = message.get("params") or {}

    if method == "initialize":
        requested = params.get("protocolVersion")
        version = (
            requested if requested in SUPPORTED_PROTOCOLS else SUPPORTED_PROTOCOLS[0]
        )
        respond(
            request_id,
            {
                "protocolVersion": version,
                "capabilities": {"tools": {"listChanged": False}},
                "serverInfo": {"name": "pocket-book-ledger", "version": VERSION},
                "instructions": (
                    "这是 Pocket Book 记账 App 导出的个人账本，只读。"
                    "先用 ledger_summary / ledger_top_names 了解花销，"
                    "需要具体记录时再用 ledger_search / ledger_entries。"
                ),
            },
        )
        return

    if method == "tools/list":
        respond(request_id, {"tools": build_tools()})
        return

    if method == "tools/call":
        name = params.get("name")
        args = params.get("arguments") or {}
        if not isinstance(name, str) or name not in TOOL_NAMES:
            respond_error(request_id, -32602, f"未知工具：{name}")
            return
        try:
            result = run_tool(db_path, name, args, today=today)
            respond(request_id, tool_result(result))
        except ToolError as exc:
            respond(request_id, tool_result({"error": str(exc)}, is_error=True))
        except Exception as exc:  # 不让单个坏请求把服务打挂
            log(f"工具执行失败：{exc!r}")
            respond(
                request_id,
                tool_result({"error": f"工具执行失败：{exc}"}, is_error=True),
            )
        return

    if method == "ping":
        respond(request_id, {})
        return

    if method and method.startswith("notifications/"):
        return

    if request_id is not None:
        respond_error(request_id, -32601, f"不支持的方法：{method}")


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Pocket Book 账本 MCP 服务")
    parser.add_argument("--db", required=True, help="App 导出的 pocket_book_*.db")
    parser.add_argument(
        "--today",
        help="覆盖“今天”（yyyy-MM-dd），便于复现；默认取系统日期",
    )
    args = parser.parse_args(argv)

    today = None
    if args.today:
        try:
            today = date.fromisoformat(args.today)
        except ValueError:
            log("--today 需要 yyyy-MM-dd")
            return 2

    try:
        sys.stdin.reconfigure(encoding="utf-8")  # type: ignore[attr-defined]
        sys.stdout.reconfigure(encoding="utf-8", newline="\n")  # type: ignore[attr-defined]
        sys.stderr.reconfigure(encoding="utf-8")  # type: ignore[attr-defined]
    except AttributeError:
        pass

    log(f"账本：{args.db}；今天：{today or date.today()}")

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            message = json.loads(line)
        except json.JSONDecodeError:
            respond_error(None, -32700, "JSON 解析失败")
            continue
        if not isinstance(message, dict):
            respond_error(None, -32600, "需要 JSON-RPC 对象")
            continue
        try:
            handle(args.db, today, message)
        except Exception as exc:  # 兜底
            log(f"处理请求失败：{exc!r}")
            if message.get("id") is not None:
                respond_error(message.get("id"), -32603, "内部错误")
    return 0


if __name__ == "__main__":
    sys.exit(main())
