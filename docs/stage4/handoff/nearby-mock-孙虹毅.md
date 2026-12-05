# 附近精灵：离线标记与真实接口

**给谁：** 余星晨；闫昕可用于地图联调。**补交日期：** 2026-12-05（原定 11-28）。

1. 离线读 [mocks/nearby.json](mocks/nearby.json)，将完整 JSON 字符串传给客户端 `parseNearbySpirits`。mock 的 spawnId 只用于绘图，不可发起真实挑战。
2. 使用返回的 latitude / longitude 定位，渲染 name、regionName、distanceMeters；立绘路径为 `assets/sprites/<iconKey>.png`。正常空态是 `data.items=[]`。
3. 登录并驻留生成遭遇后，执行：

```sh
curl -sS "$BASE/capture/nearby?lat=39.992213&lng=116.309880&radius=200" -H "Authorization: Bearer $TOKEN"
```

BASE 含 /api/v1。[12-05 实测响应](examples/capture-nearby.json)：查询点在 V8 图书馆中心以北约 39 米，200 米内显示一只自习精灵。验收：坐标与图标可用；越界、其他用户、已收录的遭遇不返回。仅验证模拟定位，不代表真机定位验收。
