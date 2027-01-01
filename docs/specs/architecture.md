# tulip 架构（定位、输入数据、产物、命令）

一句话：CS2 皮肤市场量化研究仓。数据自持在本仓 `data/`（不入域级数据湖，湖只覆盖沪深两市
A 股行情）；引擎在本仓，专有策略在私有仓 `tulip-alpha`。

## 定位

- 研究标的是 Steam 社区市场的 CS2 饰品（武器皮肤、刀、手套、印花、箱子等）。
- 与 A 股研究的关系：零。标的口径、交易日历、磨损/复权契约、手续费模型全不同源。
- 与 `tulip-alpha` 的分工：本仓放引擎、数据层、通用口径模块；策略与私有台账在 `tulip-alpha`
  （引擎以本地可编辑路径依赖本仓）。

## 契约（待补，先占位）

1. **永久实体 ID 才是主键**：饰品以 `market_hash_name` + 磨损/阶段等区分属性组成稳定 ID，
   改名不新建实体；只以显示名作键的表算缺陷。
2. **价格是分部观测，不是单一成交价**：Steam 市场只有买卖挂单与成交，需明确记录
   「最高收价 / 最低售价 / 成交量 / 采集时间」四个字段与采集口径。
3. **手续费与提现成本进净值**：Steam 卖出方 15% 手续费与提现费是双边真实成本，不得省略。
4. **流动性上限**：单一饰品的买卖盘深度远小于持仓规模，回测必须带容量约束。

## 输入数据

### 数据源：SteamDT 开放平台

- 文档：https://doc.steamdt.com/450452402e0 ；基址 `https://open.steamdt.com`。
- 鉴权：`Authorization: Bearer <API_KEY>`（2027-01-01 实测；错误码 4001=apiKey错误，4002=apiKey不能为空，
  4005=当前接口请求已达到上限）。key 存本仓 `.env` 的 `STEAMDT_API_KEY`（已在 .gitignore），不入库、不进对话。
- 限流（接口权限列表页 /6369437m0）：item kline 120/分、price/single 60/分、price/batch 1/分、
  饰品基础信息 `/open/cs2/v1/base` 每日 1 次、检视图 100/日、磨损 36000/时；
  broad kline / broad index / price/avg 未列次数，实测一分钟内连打约 15 次后返回 4005，等 65 秒恢复
  → 限流按分钟窗，具体上限未知，探针要限速、别并发。

| 接口 | 方法与参数 | 实测返回（2027-01-01） |
|---|---|---|
| `POST /open/cs2/broad/v1/kline` | body `{"type": 1\|2\|3, "maxTime": <unix 秒>}`；type 1=时k 2=日k 3=周k；`maxTime` 为向前查询截止点，**传 0 得空数组**，省略则默认当前时间 | `data` 为行数组 `[ts, open, close, high, low]`（文档：2=开盘指数 3=收盘指数 4=最高指数 5=最低指数）。日 k 的 ts 不是整日边界（如 1767369310），而是更新时刻；相邻行差 86400 秒 |
| `GET /open/cs2/broad/v1/index` | 无参 | `broadMarketIndex`（731.25）、`updateTime`（unix 秒）、`diffYesterday`、`diffYesterdayRatio`（百分数，-1.0567 即 −1.06%）、`historyMarketIndexList`（`[ts, index]`，小时级 3600 秒步长） |
| `POST /open/cs2/item/v1/kline` | body `{"marketHashName", "type": 1\|2\|3, "platform": "ALL\|BUFF\|YOUPIN\|C5\|STEAM\|HALOSKINS", "specialStyle"}`；platform 不传默认 ALL | 同 `[ts, open, close, high, low]`；日 k 的 ts 对齐北京 00:00（如 1767283200）；不含成交量 |
| `GET /open/cs2/v1/price/single` | query `marketHashName` | `data` 为各平台数组：`platform`、`platformItemId`、`sellPrice`、`sellCount`、`biddingPrice`、`biddingCount`、`updateTime`；实测含 C5/HALOSKINS/YOUPIN/WAXPEER/STEAM/BUFF 等 |
| `GET /open/cs2/v1/price/batch` | marketHashName 批量（1/分） | 未探 |
| `GET /open/cs2/v1/price/avg` | query `marketHashName` | `avgPrice` 与 `dataList`（各平台 `platform` + `avgPrice`）；AK-47 Redline FT 实测 avgPrice 177.27，STEAM 203.81 高于 BUFF 168.04 |
| `/open/cs2/v1/base` | 饰品基础信息（每日 1 次，别乱调） | 未探 |
| `/open/cs2/v1/wear`、`/v2/wear`、`/v1/inspect`、`/v2/inspect` | 磨损度 / 检视图（ASMD 参数或检视链接） | 未探 |

- 口径结论：`price/single` 的 `sellPrice` / `biddingPrice` 是挂单价（配 `sellCount` / `biddingCount` 档位深度），
  不是成交价；`price/avg` 是近 7 天均价（跨平台）。K 线无成交量 → 成交量需另找来源，
  回测容量约束暂只能用盘口深度 `sellCount`/`biddingCount` 近似。
- 仍未验证：K 线是平台合成指数还是成交加权价；`maxTime` 回看窗（已测：broad 可翻页到 2023-06-20，item 不支持该参数，见下「数据规模」）；`type=1` 时 k 的分辨率；各平台 `updateTime` 的滞后。

### 数据规模（2027-01-01 实测，缓存 outputs/cache/steamdt/）

- **标的池 46,210 条**（`/open/cs2/v1/base`，当日 1 次已用）：中文名 + `marketHashName` + `platformList`。
  其中 ★ 刀/手套 3,892、StatTrak 5,095、Souvenir 5,824。中文名前缀：印花 11,137、印花板（Sticker Slab）9,877、
  涂鸦 3,624（封装 1,812 + 已用 1,812）、挂件 1,009、武器箱 110、胶囊 157、音乐盒 220、布章 119、
  纪念包/收藏品 163、探员 11、钥匙 1、通行证 41、礼物 1，其余约 1.9 万是武器皮肤（AK-47 720、M4A4 584、AWP 565 等）。
- **平台覆盖**：`base` 目录只列 4 个平台（C5 46,196 / HALOSKINS 46,188 / BUFF 38,385 / YOUPIN 36,252，2 条无平台）；
  `price/single` 与 `price/batch` 实际返回 9 个平台（另加 WAXPEER / DMARKET / CSMONEY / SKINPORT / STEAM）。

| 序列 | 条数 | 起点 | 备注 |
|---|---|---|---|
| 饰品日 K（`item/v1/kline type=2`） | 365 | 2026-01-02 | **滚动最近一年**，抽样 7 只（印花/箱子/刀/涂鸦/探员/武器）都恰好 365；传 `maxTime` 无效，文档也没有该参数 |
| 饰品时 K（type=1） | 2,160 | 2026-10-03 | 90 天 |
| 饰品周 K（type=3） | 185 | 2022-07-03 | ≈3.5 年 |
| 大盘日 K（`broad/v1/kline`） | 每页 365，可 `maxTime` 翻页 | 地板 2023-06-20 | ≈2.5 年；翻 3 页到地板（page0 365、page1 366、page2 196、page3 空） |
| 大盘时 K（type=1） | 2,160 | 2026-10-03 | 90 天 |
| 大盘周 K（type=3） | 184 | 2023-07-02 | 比饰品周 K 晚一年 |
| 大盘最新指数（`broad/v1/index`） | 最新值 + 24 小时清单 25 点 | — | `historyMarketIndexList` 每小时一个点 |
| `price/single` / `price/avg` / `price/batch` | 实时快照（挂单价 + 档位深度 / 7 天均价） | — | 无历史查询接口 |

- **关键约束**：日 K 只有滚动 365 天，且 `item/v1/kline` 不接受 `maxTime` → 想要超过 1 年的
  日频面板只能自己前向采集存档（面板是从 2027-01-01 起攒，或先用周 K 看长期）。
- **抓取预算**（按权限表）：`item/v1/kline` 120/分 → 全池 46,210 只日 K 跑一遍 = 386 次调用 ≈ 6.4 小时；
  `price/batch` 1/分、**单次最多 100 个名字**（n=100 成功，n=150 / 200 报 `100002 参数错误`）→
  全池一次快照 463 次调用 ≈ 7.7 小时；`price/single` 60/分 → 全池 ≈ 12.8 小时。
  ⇒ 「全池每日快照」不可行，必须选子池（如前 100~300 只）或分批轮转。
- 大盘 `broad/v1/kline` 实测 4005 极密（连续调用常连续 2 次 4005，间隔 30~35 秒才恢复），
  有效节奏约 1 次/分钟；`broad/v1/index` 约一分钟内十几次后 4005。翻页要按分钟节奏排。
- 缓存：`outputs/cache/steamdt/base.json`（标的池，13 MB）、`scale/`（规模探针原始响应）。
  探针脚本在 `F:/tmp/probes/tulip/2027-01-01-steamdt-scale/`。

- **数据类=自持**：数据落本仓 `data/`，不入湖；`QDATA_ROOT`/`qdata` 不适用于本仓（ADR-0023）。
- 每个数据集带 manifest → `data/manifests/<数据集>.json`（覆盖区间、行数、来源、生成版本、
  sha256），与 `market-data` 的清单契约一致。
- 数据源为第三方（SteamDT 开放平台）：字段或限流变化会让采集失败，manifest 记录抓取时间。
- `data/` 进本仓 `.gitignore`，根容器 `.gitignore` 同时忽略 `tulip/`。

## 产物

- 运行产物进 `outputs/`（可重建、gitignore）；冻结件进 `outputs/release/<版本>/`。
- 试验台账写入域级 `docs/trials-ledger.csv`（唯一写入方是域级 `scripts/log_trial.py`），
  项目只读、不直写。

## 命令

    uv sync
    uv run pytest -q
    bash scripts/check_rules.sh



