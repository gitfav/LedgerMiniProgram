# 小账本（LedgerMiniProgram）

一款离线优先的个人记账 Android App：**Godot 4.8 + GDScript + SQLite（godot-sqlite GDExtension）**。界面用代码搭建，数据全部保存在本机 SQLite 中，不申请网络权限；支持 JSON 备份导出 / 导入。

- 仓库：<https://github.com/gitfav/LedgerMiniProgram>
- 当前版本：**v2.4.0（versionCode 9）**
- 支持平台：开发 / 桌面运行 **Windows x86_64**；导出目标 **Android 7.0+ / arm64-v8a**

![小账本图标](docs/icon.png)

---

## 功能速览

- **记账页四种类型**：支出、收入、还款 / 转账、垫付 / 借出
- **资产页**：资金账户（现金、微信零钱、支付宝余额、储蓄卡等）与信用账户（花呗、信用卡等），自动计算余额、欠款、可用额度、净资产；应收 / 应付往来管理，支持部分收款 / 部分还款、修改、删除
- **实际净资产 = 现有资金 + 应收 − 负债**
- **账单页**：个人收入 / 支出 + 应收垫付 / 借出混合流水，带 `垫付` / `借出` / `应收` 徽标；点击垫付直接打开编辑应收页面
- **统计页**：周 / 月 / 年统计，收支构成、排行、柱状图、资产快照、资金动态；**垫付 / 借出统计**（按用途分类、按对方）
- **分类管理**：大类 + 小类两级分类，垫付 / 借出复用支出分类
- **备份**：导出 / 导入带版本号的 JSON（当前 `format_version: 2`），导入前自动快照
- **触摸交互**：文本输入框和下拉框都要等手指**松手时仍在框内**才弹出键盘 / 展开（滑动页面不会误触）；输入时当前输入框会自动滚动 / 上移到键盘上方
- 浅色 / 深色 / 跟随系统主题；系统字体、思源黑体、思源宋体、霞鹜文楷四种字体

---

## 装配与运行（从源码）

### 1. 环境要求

| 用途 | 需要 |
|---|---|
| 运行 / 测试 | **Godot 4.8 stable**（x86_64 Windows 上验证；标准版或 .NET 版均可，项目只用 GDScript） |
| 数据库 | 仓库已带 **godot-sqlite v4.9**（GDExtension，已裁剪，见下文“依赖与平台”） |
| Android 导出 | Godot **4.8 导出模板**、**Android SDK**（platform android-36、build-tools 36.1.0 已验证）、**JDK 17** |
| 可选工具 | Python 不是运行 / 测试 / 导出所必需的；仅在需要自行处理图标素材等场景使用 |

Godot 4.8 下载：<https://godotengine.org/download>；godot-sqlite 上游：<https://github.com/2shady4u/godot-sqlite>。

### 2. 桌面运行

1. 克隆仓库：

   ```powershell
   git clone https://github.com/gitfav/LedgerMiniProgram.git
   cd LedgerMiniProgram
   ```

2. 用 Godot 4.8 打开 `project.godot`（项目管理器 → 导入 → 选择 `project.godot`），等待首次导入完成。
3. 按 **F5** 运行（主场景 `scenes/main.tscn` 已设好），或命令行：

   ```powershell
   godot --path .
   ```

首次运行会创建全新的 SQLite 数据库文件 `bookkeeping_v3.db`（应用自定义数据目录 `XiaoZhangBen`）。**旧版本 `bookkeeping.db` 不读取、不迁移**；新库初始只带默认账户 / 分类（余额为 0），请到「资产」页填入当前各账户的期初余额 / 期初欠款与信用额度。

已烘焙的字体资源（`assets/fonts/*.res`）与图标资源（`assets/*.res`）都在仓库里，**直接克隆即可运行，无需先下载原始字体**。

> 说明：仓库只跟踪了 `.godot/extension_list.cfg`（一行 GDExtension 注册路径，让新克隆不打开编辑器也能直接跑 headless 测试 / 导出）；其余 `.godot/` 缓存不入库，首次打开编辑器时会自动重建。

### 3. 运行测试

项目自带数据层测试与真实主场景交互测试，测试只在 `.cache/` 下创建临时数据库（已被忽略），不影响正常账本数据：

```powershell
godot --headless --path . --script res://tests/run_tests.gd   # 数据层：期望 passed=266 failed=0
godot --headless --path . --script res://tests/ui_test.gd      # 界面交互：期望 passed=302 failed=0
```

- 数据层覆盖：账户 / 信用消费 / 转账还款 / 应收应付 / 部分收付款 / 周月年统计 / 垫付借出统计 / 备份校验与恢复 / 快照 / v3→v4 迁移等
- 界面测试覆盖：四种记账、花呗与公司垫付、部分还款、修改应收与金额备注、收款 / 还款、`全部` 按钮、账单与垫付徽标、周 / 月 / 年统计、垫付借出统计与分类跳转、文本输入框与下拉框的触摸门槛、键盘避让（模拟高度）、分类页宽度、触摸滑动、备份合并、主题字体

界面截图巡览工具（开发者用，会运行真实主场景并写入 `.cache/screens/`）：

```powershell
godot --path . tools/ui_tour.tscn
```

### 4. Android 构建（装配 APK）

1. 在 Godot 编辑器「编辑器 → 管理导出模板」安装 **4.8 导出模板**（与所用 Godot 版本匹配）。
2. 在「编辑器 → 编辑器设置 → 导出 → Android」设置 Android SDK 路径和 JDK 17 路径；SDK 至少安装：
   - `platforms;android-36`
   - `build-tools;36.1.0`
3. 仓库**不包含**任何签名密钥与真实导出预设，只提供无密钥模板 `export_presets.example.cfg`。复制模板并填入你自己的签名信息：

   ```powershell
   Copy-Item export_presets.example.cfg export_presets.cfg
   ```

   可用 JDK 的 `keytool` 生成自己的发布密钥（示例，密码自己定）：

   ```powershell
   keytool -genkeypair -v -keystore keystore/my-release.keystore -alias xiaozhangben -keyalg RSA -keysize 2048 -validity 10000
   ```

   然后编辑本地 `export_presets.cfg` 中以下六项（debug 可选，release 必须）：

   ```ini
   keystore/debug=""
   keystore/debug_user=""
   keystore/debug_password=""
   keystore/release="D:/你的路径/my-release.keystore"
   keystore/release_user="xiaozhangben"
   keystore/release_password="你的密钥库密码"
   ```

   > `keystore/`、`*.keystore`、`export_presets.cfg` 都在 `.gitignore` 中，**永远不要把真实密钥或密码提交到 Git**。
4. 导出 release APK：

   ```powershell
   godot --headless --path . --export-release "Android" builds/xiaozhangben-release.apk
   ```

   也可以在编辑器「项目 → 导出」里添加预设并导出。生成的 APK 位于 `builds/`（已忽略，不入库）。
5. 可选验包（Android SDK build-tools）：

   ```powershell
   apksigner verify --verbose --print-certs builds/xiaozhangben-release.apk
   aapt2 dump badging builds/xiaozhangben-release.apk
   ```

预设要点（`export_presets.example.cfg`）：导出全部资源，但排除 `tests/ tools/ docs/ .cache/ .tooling/ builds/ keystore/`、Markdown、原始字体 `.ttf/.otf` 等开发文件；只打包 `arm64-v8a`；包名 `com.jerise.xiaozhangben`；应用名“小账本”；版本 `2.4.0 (9)`；`internet` / `access_network_state` 等权限全部关闭；启动图标使用 `assets/icon_main_192.res` 等烘焙资源。**仓库不包含导出模板、Android SDK、JDK，也不包含 APK。**

### 5. 字体与图标重建（可选）

运行时只读取烘焙后的 `.res`。仓库为了控制体积没有提交原始字体（约 44 MB），但保留了 `assets/fonts/OFL.txt`、`LICENSE-LXGWWenKai.txt` 与 `docs/third_party/` 授权文本。

如需重建字体，请从官方渠道下载三个 Regular 字体文件放到 `assets/fonts/`（文件名必须一致）：

- `NotoSansSC-Regular.otf`（Noto Sans SC，OFL）
- `NotoSerifSC-Regular.otf`（Noto Serif SC，OFL）
- `LXGWWenKai-Regular.ttf`（霞鹜文楷，OFL）

然后执行：

```powershell
godot --headless --path . --script res://tools/build_font.gd
```

会把它们烘焙成 `assets/fonts/*.res`。图标源文件在 `assets/icon_src/`；改动后可用 `godot --headless --path . --script res://tools/build_icons.gd` 重新生成 `assets/*.res`（`icon_512.res` 会生成在 `assets/icon_512.res`，如需用于项目图标可自行调整引用）。

### 6. 依赖与平台（仓库裁剪说明）

- **godot-sqlite v4.9（MIT）**：完整上游包约 300 MB，其中 iOS 的 `libgodot-cpp` 静态库占了绝大部分。本仓库只保留运行 / 导出本项目真正需要的原生库：
  - Windows x86_64：debug / release DLL
  - Android arm64：debug / release `.so`
  - `addons/godot-sqlite/gdsqlite.gdextension`、插件脚本、`LICENSE.md` 等
- 因此：**Windows 桌面运行 / 测试、Android arm64 导出开箱可用**。若要在 Linux / macOS 桌面开发，或导出 iOS / Web / Android x86_64，请从上游 <https://github.com/2shady4u/godot-sqlite>（v4.9）下载完整插件并覆盖 / 补全 `addons/godot-sqlite/`（对应文件已在 `.gitignore` 中，不会误提交）；或直接删除本地 `.gitignore` 中相应忽略规则后放入二进制文件。
- 如果 Godot 提示 GDExtension 找不到当前平台库，先检查是否在非 Windows 桌面平台运行；按上面方法补全对应平台库即可。

---

## 目录结构

```text
.
├─ project.godot                  Godot 项目配置（主场景、autoload App、窗口/渲染设置）
├─ export_presets.example.cfg     Android 导出预设模板（无任何密钥）
├─ scenes/
│  └─ main.tscn                   唯一主场景（Control + main.gd 动态搭建界面）
├─ scripts/
│  ├─ app.gd                      autoload App：数据库、设置、快照、主题字体、文件导入导出
│  ├─ db.gd                       BookkeepingDB：SQLite schema v4、账务、统计、备份校验
│  ├─ main.gd                     主界面：记账 / 账单 / 资产 / 统计 / 设置 / 分类 / 弹窗
│  ├─ ui_kit.gd                   配色、主题、通用控件、触摸 / 滚动辅助
│  ├─ date_util.gd / money.gd     日期时间、金额（分为单位的整数运算）
│  └─ widgets/
│     ├─ donut_chart.gd / daily_bars.gd   环形图、柱状图
│     ├─ touch_line_edit.gd      带 TapShield 的触摸输入框（松手仍在框内才弹键盘）
│     └─ touch_option_button.gd  带 TapShield 的下拉框（松手仍在框内才展开）
├─ assets/
│  ├─ fonts/                     烘焙字体 *.res、授权文本
│  ├─ icon_src/                  图标源 PNG；assets/*.res 为烘焙图标
├─ tests/
│  ├─ run_tests.gd               数据层测试（266 项）
│  └─ ui_test.gd                 界面交互测试（302 项）
├─ tools/
│  ├─ ui_tour.gd / ui_tour.tscn  开发者截图巡览（临时数据库）
│  ├─ build_font.gd              原始字体 → *.res
│  └─ build_icons.gd             图标 PNG → *.res
├─ addons/godot-sqlite/          SQLite GDExtension（已裁剪的平台库）
├─ docs/
│  ├─ screenshots/               README 截图
│  └─ third_party/               Noto Sans SC / Noto Serif SC / LXGW WenKai 的 OFL 文本
└─ README.md
```

### 不上传 / 被忽略的内容（以及原因）

| 路径 / 类型 | 是否入库 | 原因与处理 |
|---|---|---|
| `.godot/`（仅 `extension_list.cfg` 入库） | 部分 | `extension_list.cfg` 只有一行，用于让新克隆直接加载 godot-sqlite；其余是本机导入缓存，首次打开会自动重建 |
| `.cache/` | ❌ | 测试临时数据库、截图巡览输出 |
| `.tooling/` | ❌ | 本地 Android SDK 副本（约 874 MB），不要提交 |
| `builds/`、`*.idsig`、`*.apk` | ❌ | 构建产物（APK 约 56 MB），体积大且可重建；可在 GitHub Releases 另行发布 |
| `keystore/`、`*.keystore`、`*.jks`、`export_presets.cfg` | ❌ | **签名密钥与密码属于敏感信息，绝不入库**；用 `export_presets.example.cfg` 自行生成 |
| `assets/fonts/*.ttf`、`*.otf` 及其 `.import` | ❌ | 原始字体约 44 MB；运行时使用已提交的 `.res`，保留授权文本即可 |
| `addons/godot-sqlite/bin/` 的 iOS、Web、Linux、macOS 库与 Android x86_64 库 | ❌ | 本项目不需要，总体积约 280 MB；Windows x86_64 与 Android arm64 库已入库 |
| `docs/**/*.import`、`*.tmp`、`~*` 临时文件 | ❌ | 生成的 / 临时文件 |
| `tests/`、`tools/`、`docs/` | ✅（源码 / 文档） | 保留方便复现测试与截图；导出 APK 时通过 `exclude_filter` 排除 |

---

## 账务口径与功能细节

### 核心口径

| 指标 | 计算 |
|---|---|
| **现有资金（可用资金）** | 所有资金账户余额之和：现金、电子钱包（微信零钱 / 支付宝余额等）、银行卡、其他资金 |
| **别人 / 公司欠我（应收）** | 未结清应收的剩余金额：公司垫付待报销 + 借给他人 + 其他应收 |
| **我欠多少（负债）** | 信用账户欠款（期初欠款 + 信用消费 + 用信用垫付 − 还款）+ 私人借入未还 |
| **实际有多少（实际净资产）** | **现有资金 + 应收 − 负债** |
| 信用可用额度 | 信用额度 − 当前欠款（仅参考，不算资产） |

原则：**消费发生时就记支出；还款 / 转账不算支出也不算收入；垫付 / 借出不算个人消费；收回欠款 / 借入不算收入。**

| 操作 | 记在哪里 | 结果 |
|---|---|---|
| 现金 / 微信 / 支付宝 / 银行卡消费 | 记账 → 支出，选付款账户 | 可用资金 ↓，个人支出 ↑，净资产 ↓ |
| 花呗 / 信用卡消费 | 记账 → 支出，付款账户选花呗 / 信用卡 | 现金不变，信用欠款 ↑，个人支出 ↑，净资产 ↓ |
| 给公司垫付（现金或信用账户） | 记账 → 垫付/借出，选用途分类与来源账户 | 现金 / 信用按来源变化，应收 ↑，个人支出不变，净资产不变；账单里出现带「垫付」标记的流水 |
| 还花呗 / 信用卡（可部分） | 记账 → 还款/转账：资金账户 → 花呗 / 信用卡 | 可用资金 ↓，信用欠款 ↓，支出不变，净资产不变 |
| 公司报销 / 别人还钱（可分多次） | 资产页点开应收 → “＋ 收一笔款” | 收款账户 ↑，应收 ↓，不算收入，净资产不变；可直接还到花呗 / 信用卡 |
| 借给朋友 / 私人借入 / 归还私人借款 | 记账 → 垫付/借出，或资产页对应按钮 | 不计个人收支，只改变往来与账户余额，净资产不变；私人借入增加资金与负债 |

**还信用卡和公司报销互相独立**：还花呗只减少信用欠款，不会冲减公司应收；只要公司未报销，它就一直留在“公司待报销”里。应收资料（对方、金额、类型、用途分类、来源账户、日期、备注）随时可点开修改，改后全部余额自动重算；每笔收款 / 还款也可以单独修改或删除。

### 记账页
- **支出**：金额 → 两级分类（大类 → 小类，可选“不细分”）→ 付款账户（资金或信用账户）→ 日期时间 → 备注；用信用账户时提示现金不变、欠款增加
- **收入**：只能进资金账户
- **还款 / 转账**：转出、转入账户；转入信用账户即还款，可只还一部分；不计个人收支
- **垫付 / 借出**：金额 → 选现有支出分类（大类 / 可再选小类）→ 对方 → 类型（公司垫付待报销 / 借给他人 / 其他应收）→ 来源账户 → 日期时间 → 备注；生成一笔应收
- 默认 6 个账户：现金、微信零钱、支付宝余额、储蓄卡、花呗、信用卡（余额 / 欠款为 0，可在资产页改名、改图标颜色、分类、期初余额 / 期初欠款、信用额度、停用、删除未引用账户）
- 保存后金额与备注清空、日期时间回到现在；提示条单行显示

### 资产页
- 顶部「当前资产与负债」：实际净资产、现有资金、应收、负债、其中公司待报销
- 账户按“现金 / 电子钱包 / 银行卡 / 其他资金 / 信用账户”分组；信用账户显示欠款与可用额度
- 应收每条显示“对方 · 用途分类”、类型、已收 / 总额、进度条、剩余；编辑可改分类、对方、金额（不能低于已收）、来源账户、日期、备注；支持部分收款、“全部”按钮、修改 / 删除某笔收款
- 私人借入列表：记录借入、部分还款、修改 / 删除还款记录
- 还款 / 转账记录可查看与删除；被流水引用的账户 / 有收款记录的应收不可直接删除（提示原因）

### 账单页
- 混合显示个人收支与应收垫付 / 借出流水，按天分组、每日收支小计（垫付 / 借出不参与收支小计）
- 垫付带 `垫付` 徽标（借出 `借出`，其他应收 `应收`），显示对方、用途分类、来源账户、备注、金额、还欠 / 已结清；点击打开编辑应收弹窗
- 搜索覆盖备注、分类、账户、对方、金额；类型筛选含“只看垫付 / 借出”；从统计排行跳转时带上统计期间

### 统计页（周 / 月 / 年）
- 顶部切换周 / 月 / 年与前后翻页、对比上周 / 上月 / 上年；本期收支卡片与当前资产快照
- 本期资金动态：信用还款、其他转账、垫付 / 借出、收回款项、私人借入、归还借款（不计个人收支）
- **垫付 / 借出统计**：本期垫出合计与笔数；公司垫付 / 借给他人 / 其他应收分项金额与笔数；本期已收回；当前未收回（实时）；其中公司待报销；**按用途分类**（大类归集 + 小类构成，可点击跳到账单并自动筛选垫付 / 借出 + 分类 + 期间）；**按对方看**（本期笔数、累计已收、还欠 / 已结清）；无垫出时显示空态
- 支出 / 收入分析：环形构成、分类排行（点击跳账单）、周按天 / 月按天 / 年按月的柱状图

### 分类与备份
- 两级分类；内置 11 个支出大类（43 个小类）和 7 个收入大类；可新增、改名、图标字与 13 种颜色、同级排序、停用、删除（被引用时保护）
- 备份 JSON：`format_version: 2`，包含 categories、accounts、records、transfers、receivables（含用途分类 `category_id`）、receivable_payments、payables、payable_payments、settings
- 合并导入按 ID 跳过已存在；覆盖恢复清空后完整还原；导入前自动生成 SQLite 快照；导出 / 导入使用 Godot 原生文件对话框（Android SAF）
- 兼容旧 v2.0.x 的 v2 备份（无应收分类也可导入，旧应收显示“未分类”，点开保存时补选）；v2.1.0 之前的旧版 v1 备份不兼容
- 自动快照保存在应用数据目录 `snapshots/`（每天首次打开、导入前，保留最近 12 份）；卸载 App 或清除应用数据会清掉数据库与快照，换机前请先导出备份

### 触摸交互（v2.3 / v2.4）
- **文本输入框**：`TouchLineEdit` 在输入框上覆盖透明 TapShield；按下只记录，不聚焦、不弹键盘；松手时仍在框内且位移 ≤24px 才聚焦并请求虚拟键盘；滑出 / 拖动只滚动页面。键盘显示后恢复原生光标点选；失焦或关闭页面 / 弹窗自动收起键盘并重新武装盾牌
- **下拉框**：所有 OptionButton 均为 `TouchOptionButton`，规则相同——按下不展开，松手仍在框内才展开，滑走 / 滑动不展开且页面照常滚动
- **键盘避让**：`main._update_keyboard_avoidance()` 每帧读取虚拟键盘高度（并兼容 Android adjustResize 窗口缩放）；先滚动最近的 ScrollContainer，不够再上移当前页面或弹窗，使焦点输入框位于键盘上方；收起 / 失焦后恢复原位
- 弹窗：编辑应收 / 公司垫付、编辑私人借入的标题在顶部固定，中间表单可滚动，「取消 / 保存 / 删除」固定在底部；应收总额与备注是带明显边框的普通输入框

---

## 数据库与备份

- 数据库文件：`user://bookkeeping_v3.db`（应用自定义数据目录 `XiaoZhangBen`）；schema **v4**
- `_migrate()`：新库直接按 v4 建表；遇到 v3 库自动 `ALTER TABLE receivables ADD COLUMN category_id TEXT NOT NULL DEFAULT ''` 并升到 v4（只增列，不动其他数据）；更早的 `bookkeeping.db`（schema v1/v2）不读取 / 不迁移

| 表 | 作用 | 关键字段 |
|---|---|---|
| `categories` | 两级分类 | id, name, kind, glyph, color, sort_order, is_archived, parent_id（空串=大类） |
| `accounts` | 资金 / 信用账户 | id, name, kind(asset/credit), subtype, glyph, color, opening_balance_cents（带符号：信用欠款为负）, credit_limit_cents, sort_order, is_archived |
| `records` | 个人收入 / 支出 | id, kind, amount_cents, category_id, account_id, occurred_at, note |
| `transfers` | 账户互转 / 还款 | id, from_account_id, to_account_id, amount_cents, occurred_at, note |
| `receivables` | 应收（垫付 / 借出） | id, party, kind(company/lend/other), category_id（复用支出分类）, principal_cents, source_account_id, occurred_at, note |
| `receivable_payments` | 收回记录 | id, receivable_id, amount_cents, account_id, occurred_at, note |
| `payables` | 私人借入 | id, party, principal_cents, account_id, occurred_at, note |
| `payable_payments` | 还款记录 | id, payable_id, amount_cents, account_id, occurred_at, note |
| `settings` | 主题 / 字体 / 上次导出等 | key, value |

- 账户余额 = 期初 + 收入 + 转入 + 收回款 + 借入 − 支出 − 转出 − 垫付/借出 − 归还借款；净额 = 各账户余额之和 + 应收剩余 − 应付剩余
- 应收 / 应付剩余 = 本金 − 对应收付款记录合计；超收 / 超还由应用层拒绝；全部按“分”的整数计算
- 写操作使用事务；`VACUUM INTO` 生成一致快照

---

## 截图

| 记账·支出（选账户） | 记账·还款/转账 | 记账·垫付/借出 |
|---|---|---|
| ![支出](docs/screenshots/home_expense.png) | ![还款](docs/screenshots/home_transfer.png) | ![垫付](docs/screenshots/home_advance.png) |

| 资产总览 | 账户与应收应付 |
|---|---|
| ![资产](docs/screenshots/assets_top.png) | ![应收应付](docs/screenshots/assets_iou.png) |

| 编辑应收（标题/按钮固定、带边框金额框） | 编辑应收·滑到底（备注输入框） | 收一笔款（含全部按钮） | 还款/转账记录 |
|---|---|---|---|
| ![编辑应收](docs/screenshots/receivable_editor.png) | ![编辑应收底部](docs/screenshots/receivable_editor_bottom.png) | ![收款](docs/screenshots/receipt_modal.png) | ![转账记录](docs/screenshots/transfer_history.png) |

| 统计·月（顶部） | 统计·月（构成） | 统计·周 | 统计·年 |
|---|---|---|---|
| ![月统计](docs/screenshots/stats_month.png) | ![月统计图表](docs/screenshots/stats_month_charts.png) | ![周统计](docs/screenshots/stats_week.png) | ![年统计](docs/screenshots/stats_year.png) |

| 垫付 / 借出统计（按用途分类、按对方） |
|---|
| ![垫付借出统计](docs/screenshots/stats_advance.png) |

| 账单（含垫付） | 账单·搜索“垫付”（徽标与分类） |
|---|---|
| ![账单](docs/screenshots/bills.png) | ![账单垫付](docs/screenshots/bills_advance.png) |

| 设置 | 资产（深色） |
|---|---|
| ![设置](docs/screenshots/settings.png) | ![深色资产](docs/screenshots/assets_dark.png) |

更多：分类管理相关截图 `docs/screenshots/categories_light.png`、`categories_income.png`、`category_editor.png`、`category_add_child.png`、`date_picker.png`、字体预览 `font_system/sans/serif/wengkai.png`、账户编辑 `account_editor.png`。

---

## 已验证构建

维护者本地已构建并校验（**APK 不在仓库中**，下表信息仅用于核对构建结果）：

| 项目 | 值 |
|---|---|
| 版本 | `2.4.0 (9)` |
| 大小 | 58,513,901 bytes（约 55.8 MB） |
| SHA-256 | `b96535ed732937b1d1549e1a05330a4089da7eda3a419fcd8260709f1e49ec9b` |
| 签名 | APK Signature Scheme v2 / v3 校验通过（证书为本项目自用发布证书，不在仓库） |
| ABI / 权限 | arm64-v8a；无 `uses-permission` |
| 测试 | 数据层 `266 passed / 0 failed`；界面 `302 passed / 0 failed` |

> 你自己构建的 APK 会因签名密钥、构建时间不同而产生不同的哈希；`versionName / versionCode` 来自 `export_presets.cfg` 中的 `version/name`、`version/code`，升级发布时请递增它们。

**真机提示**：虚拟键盘高度与避让、触摸门槛逻辑在桌面通过模拟键盘高度 / 模拟触摸事件验证；不同 Android 机型输入法与 ROM 行为可能略有差异，建议在真机上检查文本输入、下拉框与键盘避让。

---

## 第三方与许可

- **godot-sqlite v4.9** — MIT，© 2019–2026 Piet Bronders & Jeroen De Geeter；许可全文见 `addons/godot-sqlite/LICENSE.md`，上游 <https://github.com/2shady4u/godot-sqlite>。
- **Noto Sans SC / Noto Serif SC** — SIL Open Font License 1.1；见 `assets/fonts/OFL.txt` 与 `docs/third_party/`。
- **LXGW WenKai（霞鹜文楷）** — SIL Open Font License 1.1；见 `assets/fonts/LICENSE-LXGWWenKai.txt` 与 `docs/third_party/LXGWWenKai-OFL.txt`。
- 本仓库目前未单独声明项目级开源许可证；如计划公开分发或接受外部贡献，请补充适合的 LICENSE。第三方组件与字体按其各自许可证分发。
