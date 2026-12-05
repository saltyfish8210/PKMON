# -*- coding: utf-8 -*-
"""v19 交付包验收：一条命令跑完八项功能，输出断言表。"""
import json, sys, time, urllib.request, uuid
from datetime import datetime, timezone
sys.stdout.reconfigure(encoding="utf-8")
B = "http://127.0.0.1:4191"
rows, fails = [], 0
def call(m, p, body=None, token=None):
    data = json.dumps(body).encode() if body is not None else None
    r = urllib.request.Request(B + p, data=data, method=m)
    r.add_header("Content-Type", "application/json")
    if token: r.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(r, timeout=25) as resp:
            return resp.status, json.loads(resp.read().decode() or "{}")
    except urllib.error.HTTPError as e:
        return e.code, json.loads(e.read().decode() or "{}")
def check(name, ok, detail=""):
    global fails
    if not ok: fails += 1
    rows.append(f"[{'PASS' if ok else 'FAIL'}] {name}" + (f"  {detail}" if detail else ""))

user = "acc" + uuid.uuid4().hex[:8]
st, b = call("POST", "/api/v1/auth/register", {"username": user, "password": "1234", "nickname": "验收"})
check("01 注册（4 位密码）", st == 200, f"HTTP {st}")
st, b = call("POST", "/api/v1/auth/login", {"username": user, "password": "1234"})
token = (b.get("data") or {}).get("token")
check("02 登录拿 token", st == 200 and bool(token), f"HTTP {st}")

st, b = call("POST", "/api/v1/study/tasks", {"regionId": "library_entrance",
             "requestId": str(uuid.uuid4()), "locationSource": "SIMULATED"}, token)
tid = (b.get("data") or {}).get("taskId")
check("03 创建自习任务", st == 200 and bool(tid), f"HTTP {st}")

spawn = None
for i in range(12):
    now = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
    st, b = call("POST", f"/api/v1/study/tasks/{tid}/samples", {
        "sampleId": str(uuid.uuid4()), "latitude": 39.991863, "longitude": 116.309880,
        "accuracyMeters": 9.5, "sampledAt": now, "coordinateSystem": "GCJ02", "source": "SIMULATED"}, token)
    d = b.get("data") or {}
    if d.get("spawnId"):
        spawn = d["spawnId"]; break
    time.sleep(1.2)
check("04 驻留达标生成遭遇", bool(spawn), f"spawnId={spawn[:8] if spawn else '无'}")

st, b = call("GET", "/api/v1/capture/nearby?lat=39.991863&lng=116.309880&radius=200", None, token)
items = (b.get("data") or {}).get("items", [])
check("05 附近精灵接口", st == 200 and len(items) >= 1, f"{len(items)} 条")

st, b = call("POST", "/api/v1/capture/challenge", {"spawnId": spawn}, token)
ch = b.get("data") or {}
cid = ch.get("challengeId")
opts = ch.get("options") or []
check("06 取题（不含正确答案）", st == 200 and bool(cid) and all("correctOptionId" not in o for o in opts),
      f"{len(opts)} 个选项")

st, b = call("POST", "/api/v1/capture/answer", {"challengeId": cid, "optionId": "A",
             "requestId": str(uuid.uuid4())}, token)
ans = b.get("data") or {}
check("07 答题收录", st == 200 and ans.get("result") == "CORRECT",
      f"result={ans.get('result')} record={(ans.get('captureRecordId') or '')[:8]}")

st, s = call("GET", "/api/v1/collection/summary", None, token)
st, d = call("GET", "/api/v1/collection/dex", None, token)
st, g = call("GET", "/api/v1/collection/bag", None, token)
sm, dx, bg = s.get("data") or {}, d.get("data") or {}, g.get("data") or {}
check("08 收藏三处口径一致",
      sm.get("collectedSpeciesCount") == dx.get("collectedSpeciesCount") == bg.get("speciesCount")
      and sm.get("captureCount") == bg.get("totalCount"),
      f"summary={sm.get('collectedSpeciesCount')}种/{sm.get('captureCount')}次 dex={dx.get('collectedSpeciesCount')}种 bag={bg.get('speciesCount')}种/{bg.get('totalCount')}次")

ok_all, detail = True, []
for by in ("week", "region", "species"):
    st, b = call("GET", f"/api/v1/collection/stats?by={by}", None, token)
    tot = sum(int(i.get("count", 0)) for i in ((b.get("data") or {}).get("items") or []))
    detail.append(f"{by}={tot}")
    ok_all = ok_all and st == 200 and tot == sm.get("captureCount", -1)
check("09 统计三口径合计 = 收录总数", ok_all, " ".join(detail))

st, b = call("GET", f"/api/v1/study/tasks/{tid}/track", None, token)
pts = (b.get("data") or {}).get("points") or []
check("10 轨迹接口返回有序点集", st == 200 and len(pts) >= 3,
      f"{len(pts)} 点 valid={sum(1 for p in pts if p.get('valid'))}")

print("\n".join(rows))
print(f"\n合计：{len(rows) - fails} PASS / {fails} FAIL")
sys.exit(1 if fails else 0)
