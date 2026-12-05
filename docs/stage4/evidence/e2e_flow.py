#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""PKMon M08 端到端冒烟脚本（docs/stage4/evidence/e2e_flow.py）。

一条命令跑完整链路：
  01 注册随机账号（密码 8 位、用户名带时间戳）
  02 登录拿 token
  03 建任务 + 连发定位样本（间隔 1.2 秒、最多 15 条）直到驻留达标出现 spawnId
  04 取题 + 提交正确答案（result=CORRECT）
  05 summary / dex / bag 三处收录数字互相对得上
  06 登出后再调需要登录的接口，期望 40101

仅使用 Python 3 标准库，别人不装依赖也能跑。
失败时退出码非 0，方便在 CI 或打包脚本里串起来。

用法：
    python3 docs/stage4/evidence/e2e_flow.py
    python3 docs/stage4/evidence/e2e_flow.py --base http://127.0.0.1:4191/api/v1
    python3 docs/stage4/evidence/e2e_flow.py --answers extra_answers.json

--answers 指向一个 JSON 文件：{"questionId": "optionId"}，用于扩展固定题答案。
也可用环境变量 E2E_BASE 覆盖服务地址。
请勿对正式库运行。
"""

import argparse
import datetime
import json
import os
from pathlib import Path
import sys
import time
import urllib.error
import urllib.request
import uuid

DEFAULT_BASE = "http://127.0.0.1:4191/api/v1"
REGION_ID = "library_entrance"  # api.md 示例区域
SAMPLE_LAT = 39.991863            # 区域坐标系 GCJ02
SAMPLE_LNG = 116.309880
SAMPLE_ACCURACY = 8
REQUIRED_RESULT = "CORRECT"     # api.md：data.result="CORRECT"

CATALOG = Path(__file__).resolve().parents[3] / "server/src/main/resources/catalog/stage4.json"


def short(value):
    """控制台输出只显示前 8 位，避免刷屏。"""
    return str(value)[:8] if value is not None else "None"


class ApiError(RuntimeError):
    """接口返回 code 非 0（含 HTTP 4xx/5xx 错误码）时抛出。"""

    def __init__(self, code, message, http_status=None):
        super().__init__(f"HTTP {http_status} code={code} {message}")
        self.code = code
        self.message = message
        self.http_status = http_status


def http_call(method, url, body=None, token=None, timeout=30):
    """发请求并解析 JSON，返回 (http_status, payload)。HTTP 错误也读出 body。"""
    data = None
    headers = {"Accept": "application/json"}
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            raw = resp.read()
            status = getattr(resp, "status", None) or resp.getcode()
    except urllib.error.HTTPError as e:
        raw = e.read()
        status = e.code
    if not raw:
        return status, {}
    try:
        return status, json.loads(raw.decode("utf-8"))
    except ValueError as e:
        raise ApiError(None, f"响应不是合法 JSON：{e}", status)


class E2E:
    def __init__(self, base, answers=None, interval=1.2, max_samples=15):
        self.base = base.rstrip("/")
        questions = json.loads(CATALOG.read_text(encoding="utf-8"))["questions"]
        self.answers = {question["questionId"]: question["correctOptionId"] for question in questions}
        if answers:
            self.answers.update(answers)
        self.interval = interval
        self.max_samples = max_samples
        self.username = None
        self.password = None
        self.user_id = None
        self.token = None
        self.task_id = None
        self.spawn_id = None

    def _call(self, method, path, body=None, token=None):
        status, payload = http_call(method, self.base + path, body=body, token=token)
        code = payload.get("code")
        if code != 0:
            raise ApiError(code, payload.get("message"), status)
        return payload.get("data") or {}

    # 01 注册
    def step_register(self):
        stamp = datetime.datetime.now().strftime("%y%m%d%H%M%S")
        self.username = "e2e_%s_%s" % (stamp, uuid.uuid4().hex[:6])
        self.password = uuid.uuid4().hex[:8]  # 8 位
        data = self._call("POST", "/auth/register", {
            "username": self.username,
            "password": self.password,
            "nickname": "E2E冒烟",
        })
        self.user_id = data.get("userId")
        if not self.user_id:
            raise AssertionError("返回里没有 userId")
        return True, "userId=%s" % short(self.user_id)

    # 02 登录
    def step_login(self):
        data = self._call("POST", "/auth/login", {
            "username": self.username,
            "password": self.password,
        })
        self.token = data.get("token")
        if not self.token:
            raise AssertionError("返回里没有 token")
        return True, "已取得会话"

    # 03 驻留达标
    def step_dwell(self):
        data = self._call("POST", "/study/tasks", {
            "regionId": REGION_ID,
            "requestId": "start-001",
            "locationSource": "SIMULATED",
        }, token=self.token)
        self.task_id = data.get("taskId")
        if not self.task_id:
            raise AssertionError("建任务返回里没有 taskId")
        rejection = None
        sent = 0
        for i in range(1, self.max_samples + 1):
            now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
            data = self._call("POST", "/study/tasks/%s/samples" % self.task_id, {
                "sampleId": "sample-%s" % uuid.uuid4().hex[:8],  # 每个新样本更换 sampleId
                "latitude": SAMPLE_LAT,
                "longitude": SAMPLE_LNG,
                "accuracyMeters": SAMPLE_ACCURACY,
                "sampledAt": now,
                "coordinateSystem": "GCJ02",
                "source": "SIMULATED",
            }, token=self.token)
            sent = i
            if data.get("sampleAccepted") is False:
                rejection = data.get("rejectionReason") or "未知拒绝原因"
            self.spawn_id = data.get("spawnId")
            if self.spawn_id:
                break
            if i < self.max_samples:
                time.sleep(self.interval)
        if not self.spawn_id:
            extra = "，最后拒绝原因：%s" % rejection if rejection else ""
            raise AssertionError("连发 %d 条样本仍未触发遭遇%s" % (sent, extra))
        return True, "spawnId=%s（第 %d 条样本触发）" % (short(self.spawn_id), sent)

    # 04 答题收录
    def step_answer(self):
        data = self._call("POST", "/capture/challenge", {"spawnId": self.spawn_id}, token=self.token)
        challenge_id = data.get("challengeId")
        question_id = data.get("questionId")
        if not challenge_id:
            raise AssertionError("取题返回里没有 challengeId")
        option_id = self.answers.get(question_id)
        if not option_id:
            raise AssertionError("固定答案表里没有 questionId=%s，请核对固定目录或 --answers" % question_id)
        data = self._call("POST", "/capture/answer", {
            "challengeId": challenge_id,
            "requestId": str(uuid.uuid4()),
            "optionId": option_id,
        }, token=self.token)
        if data.get("result") == REQUIRED_RESULT or data.get("status") == "CAPTURED":
            return True, "challengeId=%s result=%s" % (short(challenge_id), data.get("result"))
        raise AssertionError("期望 result=%s 或 status=CAPTURED，实际 result=%s" % (REQUIRED_RESULT, data.get("result")))

    # 05 三处收录数字一致性
    def step_consistency(self):
        s = self._call("GET", "/collection/summary", token=self.token)
        d = self._call("GET", "/collection/dex", token=self.token)
        b = self._call("GET", "/collection/bag", token=self.token)
        dex_entries = d.get("entries") or []
        dex_collected = sum(1 for e in dex_entries if (e.get("count") or 0) > 0)
        dex_total_count = sum(e.get("count") or 0 for e in dex_entries)
        bag_sum = sum(e.get("count") or 0 for e in (b.get("entries") or []))
        pairs = [
            ("summary 已收种类", s.get("collectedSpeciesCount"), dex_collected, "图鉴 count>0 条数"),
            ("summary 已收种类", s.get("collectedSpeciesCount"), b.get("speciesCount"), "背包 speciesCount"),
            ("summary 收录总只数", s.get("captureCount"), b.get("totalCount"), "背包 totalCount"),
            ("summary 收录总只数", s.get("captureCount"), bag_sum, "背包条目 count 之和"),
            ("summary 收录总只数", s.get("captureCount"), dex_total_count, "图鉴条目 count 之和"),
            ("summary 目录总数", s.get("totalSpeciesCount"), d.get("totalSpeciesCount"), "图鉴 totalSpeciesCount"),
        ]
        for name, left, right, ref in pairs:
            if left != right:
                raise AssertionError("%s=%s 与%s=%s 对不上" % (name, left, ref, right))
        return True, "已收种类=%s 收录总只数=%s（summary/dex/bag 三处一致）" % (
            s.get("collectedSpeciesCount"), s.get("captureCount"))

    # 06 登出后再调需要登录的接口
    def step_logout(self):
        self._call("POST", "/auth/logout", {}, token=self.token)
        try:
            self._call("GET", "/users/me", token=self.token)
        except ApiError as e:
            if e.code == 40101:
                return True, "登出后 GET /users/me 返回 40101"
            raise AssertionError("期望 40101，实际 code=%s %s" % (e.code, e.message))
        raise AssertionError("登出后 GET /users/me 仍返回 code=0")


STEPS = [
    (1, "注册", "step_register"),
    (2, "登录", "step_login"),
    (3, "驻留达标", "step_dwell"),
    (4, "答题", "step_answer"),
    (5, "收录核对", "step_consistency"),
    (6, "登出鉴权", "step_logout"),
]


def main():
    parser = argparse.ArgumentParser(description="PKMon M08 端到端冒烟脚本")
    parser.add_argument("--base", default=os.environ.get("E2E_BASE", DEFAULT_BASE),
                        help="API 基址，默认 %s（可用环境变量 E2E_BASE 覆盖）" % DEFAULT_BASE)
    parser.add_argument("--interval", type=float, default=1.2, help="采样间隔秒数，默认 1.2")
    parser.add_argument("--max-samples", type=int, default=15, help="最多采样条数，默认 15")
    parser.add_argument("--answers", default=None, help="额外固定答案 JSON 文件：{questionId: optionId}")
    args = parser.parse_args()

    answers = None
    if args.answers:
        with open(args.answers, "r", encoding="utf-8") as f:
            answers = json.load(f)

    e2e = E2E(args.base, answers=answers, interval=args.interval, max_samples=args.max_samples)

    passed = 0
    failed = 0
    for num, name, attr in STEPS:
        ok, detail = False, ""
        try:
            ok, detail = getattr(e2e, attr)()
        except ApiError as e:
            ok, detail = False, "接口错误 code=%s %s" % (e.code, e.message)
        except Exception as e:  # noqa: BLE001 - 冒烟脚本要把任何异常都落成一行 FAIL
            ok, detail = False, "%s" % e
        if ok:
            passed += 1
        else:
            failed += 1
        print("[%s] %02d %s  %s" % ("PASS" if ok else "FAIL", num, name, detail))
    print("合计：%d PASS / %d FAIL" % (passed, failed))
    sys.exit(0 if failed == 0 else 1)


if __name__ == "__main__":
    main()
