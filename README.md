# BF1-Field-Lab · 《战地 1》离线前线游乐场 & 退出保护工具箱

面向 **《战地 1》（Battlefield 1，Frosty 1.0.6.3 / 游戏数据版本 `head 1386013`）离线人机对战** 的原创模组实验集、交互式网页工具与退出保护程序。所有内容均为**纯本地离线**使用，请勿用于官方线上多人服务器。

> English overview: Original offline Battlefield 1 mod packs (Volume 1 & Volume 2 Sinai shrink-zone Battle Royale), editable Frosty `.fbproject` sources, reproducible headless Frosty 1.0.6.3 build scripts, an offline EBX graph verifier (`Test-Rules.py`), interactive HTML companions, and `ExitGuard` — a zero-dependency C# crash/freeze exit protection helper with 5 automated test suites. **Offline only.**

---

## 下载（Releases）

前往本仓库 [Releases (`v1.0.0`)](https://github.com/balacccpbule-ux/BF1-Field-Lab/releases/tag/v1.0.0) 直接下载打包好的 `.fbmod` 整合压缩包：
- `BF1-Field-Lab-Volume1-8pack.zip`（Volume 1：前线游乐场 01–08）
- `BF1-Field-Lab-Volume2-Sinai-8pack.zip`（Volume 2：西奈沙漠 · 最后防线与第二批 09–16）

---

## 目录内容

### 1. [`Volume1/`](Volume1/README.md) — 前线游乐场 8 件套（Field Lab 01–08）
包含 8 个独立 `.fbmod`、8 个可编辑 `.fbproject`、Frosty 无头构建脚本以及抽签挑战网页 [`前线游乐场.html`](Volume1/前线游乐场.html)：

| 编号 | 名称 | 对应原装备 | 主要玩法改动 |
| --- | --- | --- | --- |
| 01 | 蜂鸟风暴 | Kolibri 蜂鸟 | 48 发、720 RPM 全自动、每发 5 弹丸、1.45s 换弹 |
| 02 | 四响礼炮 | Model 1900 | 8 发、可切四连发（一次消耗 4 发），普通版 18 弹丸 / 独头版 2 枚 |
| 03 | 三连弩 | 十字弩（破片/高爆） | 6 发、默认三连发，1.8s 换弹，8s 自动补充延迟 |
| 04 | 三角星图 | 信号枪（索敌） | 55m 范围 / 38s 持续，3 发一仓，最多保留 3 枚 |
| 05 | 急救帐篷 | 医疗箱 | 3s 内扩至 20m 治疗，8m 内兼顾补弹，无限容量 |
| 06 | 弹药温泉 | 弹药箱 | 24m 快速补弹，9m 内兼顾回血，无限容量 |
| 07 | 闪电急救 | 医疗针筒 | 冷却 0.25s，自动补充延迟 0.65s，复活初始血量 100% |
| 08 | 本垒打 | 工兵铲 | 基础伤害 155，提高命中与击杀冲量 |

### 2. [`Volume2/`](Volume2/README.md) — 西奈沙漠 · 最后防线与第二批 8 件套（Field Lab 09–16）
包含 8 个独立 `.fbmod`、8 个可编辑 `.fbproject`、构建脚本、离线 EBX 逻辑图回放校验 [`Test-Rules.py`](Volume2/scripts/Test-Rules.py) 以及交互式预演网页 [`西奈沙漠.html`](Volume2/西奈沙漠.html)：

| 编号 | 名称 | 对应原装备/模式 | 主要玩法改动 |
| --- | --- | --- | --- |
| 09 | 西奈沙漠-最后防线 | 西奈沙漠 + 团队死斗 | 缩圈信号火（5 阶段至 20m 决赛圈）+ 128 个分散开局候选点 + 96 处定点主武器拾取（8 种各 12 处）+ 玩家阵亡判负 |
| 10 | 沙暴发条 | Automatico M1918 | 50 发弹鼓、1080 RPM、5s 延迟自动补充备弹 |
| 11 | 双子星 | RSC 1917 | 12 发、默认二连发（可切半自动），1.65s 换弹 |
| 12 | 日蚀双弹仓 | Burton LMR | 64 发、主供弹 1000 RPM / 副供弹 500 RPM 双弹头 |
| 13 | 火星快拔 | Mars Automatic | 15 发、半自动 / 五连发（780 RPM），1.25s 快换弹 |
| 14 | 绿洲快递 | 医疗绷带包 | 40m 辅助远投、更大治疗范围与更快治疗速度（含自身） |
| 15 | 弹珠台 | 迷你手雷 | 高弹跳系数（0.77）、3 发备弹、8s 补充延迟 |
| 16 | 海市蜃楼 | 烟雾弹 | 3 发备弹、14m 反点亮半径，保留原烟雾视觉与时长 |

**离线逻辑图回放验证（无需启动游戏）：**
```bash
python Volume2/scripts/Test-Rules.py
```

### 3. [`ExitGuard/`](ExitGuard/README.md) — 战地 1 离线版防卡死 / 退出保护
纯 C#（.NET Framework 4.x `csc.exe`，零外部依赖）编写的离线启动与退出保护工具：
- **`Ctrl + Shift + F11`** 请求正常关闭；6 秒内再按一次确认强制收尾。
- 严格校验进程句柄、路径、PID、创建时间与 Windows 会话，绝不误杀其他进程。
- **存档写入防损保护**：监测 `bf1stats.bin` 与 `meta.xml` 写入状态，写入期间拒绝强退。
- **父子进程交接**：启动器退出时自动接续跟踪同路径游戏子进程。
- 附带 **5 套自动化测试**（`Cases`、`Lifecycle`、`LogCheck`、`WatchLoop`、`Handoff`），编译与测试：
  ```powershell
  powershell -NoProfile -ExecutionPolicy Bypass -File ExitGuard\Build-Test.ps1
  ```

---

## 环境要求与使用说明
- **Frosty Mod Manager**：`1.0.6.3`
- **游戏数据版本**：`head 1386013`（Steam 正版最新离线补丁基准）
- 仅在纯离线人机环境（如 BF1BOT MSK / Offline）中使用，切勿带着任何模组连接 EA 官方线上服务器。
- 本仓库不包含任何游戏本体文件、启动器、EA 凭据或个人存档。

---

## 相关仓库
- [BF1-Emperor-Edition](https://github.com/balacccpbule-ux/BF1-Emperor-Edition) — 《战地™1 (帝皇版)》一键整合包与启动器
- [BF1-Emperor-AI](https://github.com/balacccpbule-ux/BF1-Emperor-AI) — 原生 x64 战术 AI 增强与倒地救援状态机
- [BF1-Emperor-Arsenal-Lab](https://github.com/balacccpbule-ux/BF1-Emperor-Arsenal-Lab) — 自制超标包（蜂鸟 305mm、250KG 枪榴弹、无限防空手雷、超级精英武器、征服召唤巨兽）与无头构建/合并脚本
- [BF1-True-Hand-Cannon](https://github.com/balacccpbule-ux/BF1-True-Hand-Cannon) — 真·手炮（Obrez 圣沙蒙 75mm 主炮版）
- [BF1-Repeating-Martini](https://github.com/balacccpbule-ux/BF1-Repeating-Martini) — 连发爆炸马提尼（25 发 / 1.85s 丝滑换弹）

## License
MIT License — see [LICENSE](LICENSE).
