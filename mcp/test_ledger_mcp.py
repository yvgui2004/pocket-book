#!/usr/bin/env python3
"""账本 MCP 服务的单元测试 + stdio 集成测试。

    python mcp/test_ledger_mcp.py
"""

import json
import os
import sqlite3
import subprocess
import sys
import tempfile
import unittest
from datetime import date

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import ledger_mcp  # noqa: E402

TODAY = date(2026, 12, 4)

ENTRIES = [
    ("食堂", 300, "2026-12-01"),
    ("奶茶", 20, "2026-12-03"),
    ("火锅", 258, "2026-12-04"),
    ("超市", 100, "2026-11-20"),
    ("打车", 50, "2026-11-30"),
]


def make_db(path):
    db = sqlite3.connect(path)
    db.executescript(
        """
        CREATE TABLE entries (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          amount REAL NOT NULL,
          date TEXT NOT NULL,
          source TEXT NOT NULL DEFAULT 'manual'
        );
        CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
        """
    )
    db.executemany(
        "INSERT INTO entries (name, amount, date, source) VALUES (?, ?, ?, 'manual')",
        ENTRIES,
    )
    db.execute("INSERT INTO settings (key, value) VALUES ('budget', '1200')")
    db.commit()
    db.close()


class LedgerMcpTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.db = os.path.join(cls.tmp.name, "pocket_book-test.db")
        make_db(cls.db)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def run_tool(self, name, args=None):
        return ledger_mcp.run_tool(self.db, name, args or {}, today=TODAY)

    def test_tools_defined(self):
        names = [t["name"] for t in ledger_mcp.build_tools()]
        self.assertEqual(
            names,
            [
                "ledger_summary",
                "ledger_search",
                "ledger_top_names",
                "ledger_budget_status",
                "ledger_entries",
            ],
        )

    def test_summary_this_month(self):
        r = self.run_tool("ledger_summary", {"range": "this_month"})
        self.assertEqual(r["from"], "2026-12-01")
        self.assertEqual(r["to"], "2026-12-04")
        self.assertEqual(r["total"], 578)
        self.assertEqual(r["count"], 3)
        self.assertEqual(r["days"], 4)
        self.assertEqual(r["avg_per_day"], 144.5)

    def test_summary_today_and_week(self):
        self.assertEqual(self.run_tool("ledger_summary", {"range": "today"})["total"], 258)
        week = self.run_tool("ledger_summary", {"range": "this_week"})
        self.assertEqual(week["from"], "2026-12-01")
        self.assertEqual(week["total"], 578)

    def test_summary_last_month(self):
        r = self.run_tool("ledger_summary", {"range": "last_month"})
        self.assertEqual(r["from"], "2026-11-01")
        self.assertEqual(r["to"], "2026-11-30")
        self.assertEqual(r["total"], 150)
        self.assertEqual(r["days"], 30)

    def test_summary_last_7_days(self):
        r = self.run_tool("ledger_summary", {"range": "last_7_days"})
        self.assertEqual(r["from"], "2026-11-28")
        self.assertEqual(r["total"], 628)
        self.assertEqual(r["days"], 7)

    def test_search_keyword(self):
        r = self.run_tool("ledger_search", {"range": "this_month", "keyword": "奶茶"})
        self.assertEqual(r["count"], 1)
        self.assertEqual(r["total"], 20)
        self.assertEqual(r["entries"][0]["date"], "2026-12-03")

    def test_search_limit_and_order(self):
        r = self.run_tool("ledger_search", {"range": "this_month", "limit": 2})
        self.assertEqual(r["count"], 3)
        self.assertTrue(r["truncated"])
        self.assertEqual([e["name"] for e in r["entries"]], ["火锅", "奶茶"])
        self.assertEqual(
            [e["name"] for e in self.run_tool(
                "ledger_search", {"range": "this_month", "limit": 0}
            )["entries"]],
            ["火锅"],
        )

    def test_top_names(self):
        r = self.run_tool("ledger_top_names", {"range": "this_month", "limit": 2})
        self.assertEqual([n["name"] for n in r["names"]], ["食堂", "火锅"])
        self.assertEqual(r["names"][0]["total"], 300)
        last = self.run_tool("ledger_top_names", {"range": "last_month"})
        self.assertEqual([n["name"] for n in last["names"]], ["超市", "打车"])

    def test_budget_status(self):
        r = self.run_tool("ledger_budget_status")
        self.assertEqual(r["budget"], 1200)
        self.assertEqual(r["month_total"], 578)
        self.assertEqual(r["month_remain"], 622)
        self.assertEqual(r["days_left"], 28)
        self.assertEqual(r["daily"], 22.21)
        self.assertEqual(r["week_from"], "2026-12-01")
        self.assertEqual(r["week_to"], "2026-12-07")
        self.assertEqual(r["week_total"], 578)
        self.assertEqual(r["week_base"], 270.97)
        self.assertEqual(r["week_remain"], -307.03)
        self.assertEqual(r["week_daily"], -76.76)
        self.assertEqual(r["week_days_left"], 4)

    def test_entries_range(self):
        r = self.run_tool(
            "ledger_entries", {"start": "2026-11-01", "end": "2026-11-30"}
        )
        self.assertEqual(r["count"], 2)
        self.assertEqual(r["total"], 150)
        self.assertEqual([e["name"] for e in r["entries"]], ["打车", "超市"])

    def test_bad_input(self):
        with self.assertRaises(ledger_mcp.ToolError):
            self.run_tool("ledger_summary", {"range": "this_year"})
        with self.assertRaises(ledger_mcp.ToolError):
            self.run_tool("ledger_entries", {"start": "2026-12-31", "end": "2026-12-01"})
        with self.assertRaises(ledger_mcp.ToolError):
            self.run_tool("ledger_entries", {"start": "12/01", "end": "12/04"})
        with self.assertRaises(ledger_mcp.ToolError):
            self.run_tool("drop_table")


class StdioTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.db = os.path.join(cls.tmp.name, "pocket_book-stdio.db")
        make_db(cls.db)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_initialize_list_and_call(self):
        server = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ledger_mcp.py")
        proc = subprocess.Popen(
            [
                sys.executable,
                "-u",
                server,
                "--db",
                self.db,
                "--today",
                "2026-12-04",
            ],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
        )
        try:
            requests = [
                {
                    "jsonrpc": "2.0",
                    "id": 1,
                    "method": "initialize",
                    "params": {
                        "protocolVersion": "2024-11-05",
                        "capabilities": {},
                        "clientInfo": {"name": "test", "version": "0"},
                    },
                },
                {"jsonrpc": "2.0", "method": "notifications/initialized"},
                {"jsonrpc": "2.0", "id": 2, "method": "tools/list"},
                {
                    "jsonrpc": "2.0",
                    "id": 3,
                    "method": "tools/call",
                    "params": {
                        "name": "ledger_summary",
                        "arguments": {"range": "this_month"},
                    },
                },
            ]
            for item in requests:
                proc.stdin.write(json.dumps(item) + "\n")
            proc.stdin.flush()

            init = json.loads(proc.stdout.readline())
            self.assertEqual(init["id"], 1)
            self.assertEqual(init["result"]["serverInfo"]["name"], "pocket-book-ledger")
            self.assertEqual(init["result"]["protocolVersion"], "2024-11-05")

            listed = json.loads(proc.stdout.readline())
            self.assertEqual(len(listed["result"]["tools"]), 5)

            called = json.loads(proc.stdout.readline())
            self.assertFalse(called["result"]["isError"])
            payload = json.loads(called["result"]["content"][0]["text"])
            self.assertEqual(payload["total"], 578)
            self.assertEqual(payload["count"], 3)
        finally:
            proc.stdin.close()
            proc.wait(timeout=5)
            proc.stdout.close()
            proc.stderr.close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
