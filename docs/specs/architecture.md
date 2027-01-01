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
- 仍未验证：K 线是平台合成指数还是成交加权价；`maxTime` 单次能回看多长窗（首次日 k 返回从 2026-01-02 起，
  未见更早）；`type=1` 时 k 的分辨率；各平台 `updateTime` 的滞后。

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


