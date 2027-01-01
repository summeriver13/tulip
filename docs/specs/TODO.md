# TODO

1. 口径侦察（第一轮 2027-01-01 已做，见 architecture.md「数据源」）：
   - 待补：K 线是平台合成指数还是成交加权价；`maxTime` 单次回看窗；`type=1` 时 k 分辨率；
     `price/single` 各平台 updateTime 滞后；`price/batch`、`/v1/base`、磨损/检视接口未探（base 每日仅 1 次，省着用）。
2. 数据接入 SOP：先写口径、再小样本（5~10 只全历史）、再全量；落库后跑验收闸 + manifest。
3. 引擎第一版：读取自持面板 + 手续费/提现费模型 + 容量约束（盘口深度 sellCount/biddingCount 近似）。
4. 私有仓 `tulip-alpha` 落地第一条预注册策略并记入试验台账。
