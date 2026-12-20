---
name: "轻影 Luma"
description: "克制、安静、可信的私人媒体播放器"
colors:
  light-rail-canvas: "#EFEFED"
  light-sunken: "#EAEAE7"
  light-canvas: "#F6F6F4"
  light-surface: "#FCFCFA"
  light-raised: "#FFFFFF"
  light-cta-bg: "#18181B"
  light-cta-fg: "#FAFAFA"
  dark-rail-canvas: "#0B0B0D"
  dark-sunken: "#0F0F12"
  dark-canvas: "#151518"
  dark-surface: "#1E1E22"
  dark-raised: "#28282E"
  dark-cta-bg: "#F5B700"
  dark-cta-fg: "#18181B"
  amber: "#F5B700"
  amber-bright: "#FFCC33"
  amber-text-light: "#1E1E22"
typography:
  headline:
    fontFamily: "MiSans"
    fontWeight: 600
    lineHeight: 1.2
    letterSpacing: "0px"
  title:
    fontFamily: "MiSans"
    fontWeight: 500
    lineHeight: 1.35
  body:
    fontFamily: "MiSans"
    fontWeight: 400
    lineHeight: 1.5
  label:
    fontFamily: "MiSans"
    fontWeight: 500
    lineHeight: 1.3
rounded:
  photo: "6px"
  poster: "12px"
  video: "14px"
  container-sm: "16px"
  container-md: "20px"
  container-lg: "28px"
  control-sm: "8px"
  control-md: "10px"
  control-lg: "12px"
  control-pill: "9999px"
spacing:
  xxs: "4px"
  xs: "8px"
  sm: "12px"
  md: "16px"
  lg: "24px"
  xl: "32px"
  xxl: "48px"
elevation:
  light-control: "0 1px 2px rgba(24,24,27,0.05)"
  light-card: "0 1px 2px rgba(24,24,27,0.04), 0 6px 18px rgba(24,24,27,0.05)"
  light-float: "0 2px 4px rgba(24,24,27,0.04), 0 10px 22px rgba(24,24,27,0.08)"
  dark-raised-rim: "1px solid rgba(239,239,237,0.06)"
components:
  ui-kit: "mobile/lib/shared/ui/ (14 个自研 Luma* 轻量基础组件)"
  button-primary-light:
    backgroundColor: "{colors.light-cta-bg}"
    textColor: "{colors.light-cta-fg}"
    playIconColor: "{colors.amber}"
    rounded: "{rounded.control-lg}"
    height: "44px"
  button-primary-dark:
    backgroundColor: "{colors.dark-cta-bg}"
    textColor: "{colors.dark-cta-fg}"
    rounded: "{rounded.control-lg}"
    height: "44px"
  control-sizes:
    large: "44px"
    medium: "36px"
    small: "30px"
    icon-button: "36px"
  player-hud:
    backgroundColor: "{colors.dark-surface}"
    textColor: "{colors.light-cta-fg}"
    rounded: "{rounded.container-sm}"
    padding: "12px 16px"
layout:
  page-padding-h: "20px"
  page-padding-bottom: "40px"
  navigation-bar-height: "64px"
  desktop-panel-radius: "20px"
  desktop-panel-inset: "8px 8px 8px 0"
  min-tap-target: "48px"
brand:
  concept: "方案 F 窗光：圆角画框 + 初升太阳，日心负形播放三角"
  palette: "石墨 #18181B / 画框白 #FAFAFA / 晨光 #FFD60A / 白底晨光 #F5B700"
  connection: "horizontal wordmark (56dp)"
  navigation-home: "手机首页顶部用 symbol 与问候并排；宽屏 ≥840px 仅在左侧导航栏展示品牌 Logo"
  about: "horizontal wordmark"
  app-icon: "石墨底板；Android 自适应含 monochrome，Windows .ico 带 1px #52525B 浅边"
---

# Design System: 轻影 Luma

## Overview

**Creative North Star: "清透画廊中性灰 / 中性石墨放映室"**

轻影的界面服务于私人媒体，不把设计本身变成主角。设计系统采用**「清透画廊中性灰（浅色）/ 中性石墨放映室（深色）+ 晨光黄 `#F5B700` 点缀 + 14 个自研 `Luma*` 轻量基础组件层（`mobile/lib/shared/ui/`）」**，全站对齐 Logo 的石墨 `#18181B`、画框白 `#FAFAFA` 与晨光 `#F5B700`。浅色主题以克制中性画廊灰真实还原照片与海报色彩，并与系统浅色窗口自然衔接；深色主题以低反光中性石墨托举画面；晨光黄只在进度、播放中、收藏与关键交互信号处以明快本色点亮，浅色界面不再使用压暗的褐色强调字。

系统继续拒绝营销落地页式的大标题、霓虹紫渐变、玻璃拟态和装饰性动效。响应式变化只解决设备尺寸与输入能力差异，状态变化使用 150–250ms 的克制过渡。

**Key Characteristics:**

- 清透画廊中性灰（浅色）与中性石墨放映室（深色）四层单调表面阶梯，不靠默认 1px 灰线框区分层级
- 晨光黄克制点缀与「选中靠高度，进行中靠颜色」的色彩分工（导航与分段选中采用中性浮起/浅灰胶囊）
- `mobile/lib/shared/ui/` 下的 14 个自研 `Luma*` 轻量基础组件层
- 浅色 `control` 贴地微影与 `card` / `float` 中性石墨弥散阴影 + 深色零阴影（明度阶梯配 `raised` 6% 微弱高光边）
- 精致圆角矩形控件（`30 / 36 / 44dp` 高、`8 / 10 / 12dp` 圆角、`1px` `controlBorder` 微边与宽屏 `240 / 200dp` 紧凑动作限宽），保留悬浮返回/媒体覆盖正圆钮与导航胶囊，配合 `16 / 20 / 28dp` 容器大圆角与分品类媒体封面圆角
- 150–250ms 的状态型动效

## Colors

色板以清透中性画廊表面为主体，避免刺眼纯白/纯黑、明显泛黄旧纸感与紫色容器；所有界面层级均建立在单调表面阶梯之上。

### Surface Ladder（四层单调表面阶梯）

禁止使用默认 1px 灰线框来区分表面层级；相邻区域的层次通过以下表面阶梯（配合对应主题的高度策略）自然拉开：

| 表面令牌 | 浅色（清透画廊中性灰） | 深色（中性石墨放映室） | 适用场景 |
| --- | --- | --- | --- |
| `railCanvas` | `#EFEFED` | `#0B0B0D` | 桌面/宽屏左侧无硬边导航栏底布 |
| `sunken` | `#EAEAE7` | `#0F0F12` | 凹槽底面（分段控件槽底、输入框、禁用按钮底、手机底栏选中胶囊、软底图标井） |
| `canvas` | `#F6F6F4` | `#151518` | 页面主画布；宽屏作为右侧浮起圆角主面板底色 |
| `surface` | `#FCFCFA` | `#1E1E22` | 卡片、分组列表、手机空气感底栏等主要承载表面 |
| `raised` | `#FFFFFF` | `#28282E` | 浮层、弹窗、菜单、分段选中滑块、浅色侧栏浮起选中胶囊等最高承载层 |

### Color Roles（「选中靠高度，进行中靠颜色」）

- **浅色主 CTA 按钮**：中性石墨 `#18181B` 底配画框白 `#FAFAFA` 字；播放类主 CTA 配晨光 `#F5B700` 播放三角，呼应品牌日心符号；禁用态使用 `sunken` 底配 `faint` 弱文字。
- **深色主 CTA 按钮**：晨光 `#F5B700` 底配石墨黑 `#18181B` 字；禁用态同样使用 `sunken` 底配 `faint` 弱文字。
- **常规选中态**：分段滑块 `LumaSegmented`、桌面侧栏与手机底栏当前目的地，均通过中性高度与明度差（浅色侧栏 `raised` 浮起白胶囊、浅色底栏 `sunken` 柔和灰胶囊、深色 `10%` 中性亮底胶囊配 `ink` 前景）建立选中态，不把普通导航或文本染成黄褐色。
- **晨光强调色**（全站统一为 `#F5B700`，深色小字提亮为 `#FFCC33`，浅色强调文字与图标保持高对比石墨 `#1E1E22`）：专留给进度条、正在播放、开启态、焦点环、收藏心形、评分星号与品牌点缀。

**The One Voice Rule.** 选中靠高度，进行中靠颜色。晨光 `#F5B700` 只承担进行中状态、开启态、焦点、收藏、评分星号与品牌点缀；浅色正文/导航不压暗成棕褐色，非交互装饰不得借用强调色。

## Typography

**Display Font:** MiSans
**Body Font:** MiSans

**Character:** MiSans 用于全部界面文字，带来跨 Android 与 Windows 设备一致、清晰而克制的中文体验；层级依靠字号与字重，而不是装饰字体。未覆盖的文字与 Emoji 回退到系统无衬线字体。

### Hierarchy

- **Headline**（24–32sp，600，1.2 行高）：页面主标题和重要区段。
- **Title**（14–20sp，500–600，1.3–1.4 行高）：卡片、工具栏与播放器标题。
- **Body**（12–16sp，400，1.5 行高）：说明、元数据和错误信息，长文限制在 65–75 个字符宽度。
- **Label**（11–14sp，500–600，1.25–1.3 行高）：按钮、筛选与状态标签。

**The One Family Rule.** 禁止在按钮、数据和播放器控制上使用第二套展示字体；令牌等机器可读字符串可保留系统等宽字体。中文界面字距保持 0，避免负字距造成拥挤。

MiSans 以官方原始可变字体随应用发布，许可协议保存在 `assets/fonts/MiSans-LICENSE.pdf`；“关于轻影”必须保留字体版权声明。

## Elevation

采用**分级高度策略**，替代旧版全域零阴影规则，并严禁使用默认 1px 灰线框区分表面层级：

- **浅色主题（中性石墨弥散阴影，`spread = 0`）**：
  - `control`：`0 1 2 @ 5%`（中性石墨基色 `#18181B`），配合 `1px` `controlBorder`（浅色 `11%` `onSurface`、深色 `10%` `onSurface`）仅用于次级按钮、表面图标钮、浮起筛选芯片与分段选中滑块等精致交互控件，按压时收起微影。
  - `card`：`0 1 2 @ 4%` + `0 6 18 @ 5%`（中性石墨基色 `#18181B`），用于结构性 UI 表面（如分组卡片、操作容器、宽屏侧栏浮起胶囊）。
  - `float`：`0 2 4 @ 4%` + `0 10 22 @ 8%`（中性石墨基色 `#18181B`），用于浮层、弹出菜单、对话框、海报近白悬浮圆钮与迷你播放器。
  - **媒体封面网格例外**：海报、视频卡片、瀑布流照片等媒体封面网格不常驻大阴影，避免密集内容墙产生视觉干扰。
- **深色主题（零阴影）**：
  - `control`、`card`、`float` 均不使用投影；严格依赖四层单调亮度阶梯建立景深，在 `raised` 与桌面浮起面板边缘叠加 `1px` `6%` 中性高光描边，次级控件以 `1px` `controlBorder`（`10%` `onSurface`）勾勒克制微边。
- **播放器 HUD**：保持不透明深色表面与清晰文字对比，不使用玻璃模糊（毛玻璃）。

## Shape & Sizing

- **精致圆角矩形交互控件（`8 / 10 / 12dp`）与克制尺寸阶梯**：
  - `L`（`44dp` 高，`12dp` 圆角 `controlLarge`）：主 CTA 按钮（如播放、连接服务器）及窄屏抽屉主确认动作。
  - `M`（`36dp` 高，`10dp` 圆角 `control`）：默认按钮、宽屏弹窗操作栏按钮与分段控件外层轨道。
  - `S`（`30dp` 高，`8dp` 圆角 `controlSmall`）：筛选芯片 `LumaPill`、横幅与内联紧凑次级操作；分段选中滑块内缩后为 `30dp` 高、`7dp` 同心圆角；弹层右上角关闭图标钮为 `32dp`（`8dp` 圆角）。
  - **常规图标钮**：默认视觉外观 `36×36dp`（`10dp` 圆角矩形）。
  - **正圆与胶囊（`999dp`）保留场景**：影视作品详情左上角返回钮与海报近白悬浮钮（`floating`）保持 `48×48dp` 正圆；媒体画面覆盖控制与主色强调图标钮（`accent`）保持正圆；底栏/侧栏导航选中胶囊、搜索框、抽屉把手、进度条与计数徽章继续使用全胶囊 `pill` / `badge`（`999dp`）。
  - **宽屏紧凑动作限宽（`≥ 600dp` 视口）**：主表单与空态操作通过 `AdaptiveActionWidth` 限制在 `actionMaxWidth: 240dp` 内（短操作 `shortActionMaxWidth: 200dp`），宽屏弹窗底部采用 `M 36dp` 紧凑右对齐动作组；窄屏（`< 600dp`）表单与底部抽屉主按钮可占满容器。
  - **触控热区下限**：所有尺寸（含 `30dp`、`32dp`、`36dp`、`44dp` 控件）的外层可点击/触控热区均必须补足至至少 `48dp`。
- **容器大圆角**：`16dp`（紧凑嵌套/分组容器）、`20dp`（标准卡片、对话框、桌面浮起内容面板）、`28dp`（大模态弹层与底部抽屉顶部圆角）。
- **媒体封面圆角（保持原画比例，严禁拉伸）**：
  - 电影/电视剧海报（`2:3`）：`12dp`
  - 个人视频/剧集缩略图（`16:9`）：`14dp`
  - 瀑布流照片（原比例）：`6dp`

## Components

普通端界面统一使用位于 `mobile/lib/shared/ui/` 的 **14 个自研 `Luma*` 轻量基础组件层**，取代 Material 3 默认重型视觉外观，并完整保留鼠标悬停、键盘焦点、无障碍语义与触控反馈。

### Buttons

- **Shape, Height & Width:** 采用圆角矩形，分 `L 44dp（12dp 圆角）` / `M 36dp（10dp 圆角）` / `S 30dp（8dp 圆角）` 三档；常规 `LumaIconButton` 默认 `36×36dp`（`10dp` 圆角矩形，弹层关闭钮 `32×32dp`、`8dp` 圆角），详情页 `48×48dp` 近白悬浮返回/收藏钮（`floating`）、媒体覆盖控制与 `accent` 强调钮保持正圆。所有控件外层触控热区均补足至 `48dp`；宽屏（`≥ 600dp`）独立主动作收敛至 `240dp`（短操作 `200dp`），宽屏弹窗采用 `M 36dp` 紧凑动作组。
- **Primary CTA:**
  - 浅色主题：中性石墨 `#18181B` 底配画框白 `#FAFAFA` 字；播放类按钮配晨光 `#F5B700` 播放三角。
  - 深色主题：晨光 `#F5B700` 底配石墨黑 `#18181B` 字。
  - 禁用态：统一使用 `sunken` 底配 `faint` 弱文字。
- **Secondary / Ghost / Destructive:** 次级按钮与 `surface` 图标钮采用浅色 `raised` / 深色 `surface` 底，叠加 `1px` `controlBorder`（浅色 `11%`、深色 `10%` `onSurface`）微边与浅色 `control`（`0 1 2 @ 5%`）贴地微影（深色零阴影）；幽灵按钮保持透明底与柔和悬停/按压态；破坏性按钮采用低饱和错误色底与同色系 `1px` 细描边，保持高对比文字且不产生布局抖动。
- **Hover / Focus:** 使用克制的表面明度与微边过渡，配合 2px 晨光琥珀焦点环（深色晨光主钮上切换为深墨焦点环），不使用 Material 水波纹。

### Filters & Selection（筛选与切换分工）

- **`≤ 4` 互斥选项**：使用凹槽分段控件 `LumaSegmented`。外层轨道为 `36dp` 视觉高、`10dp` 圆角的 `sunken` 表面（配 `1px` `hairline` 槽边），内缩 `3dp` 承载 `30dp` 视觉高、`7dp` 同心圆角的 `raised` 浮起选中滑块（配 `1px` `controlBorder` 微边，浅色落定后淡入 `control` `0 1 2 @ 5%` 微影、深色零阴影），遵循「选中靠高度」，触控热区补足 `48dp`。
- **开放集合 / 多标签筛选**：使用圆角矩形筛选芯片 `LumaPill`（`S 30dp` 视觉高度、`8dp` 圆角，触控热区补足 `48dp`；未选中态默认为 `sunken` 底，`elevated` 态叠加 `1px` `controlBorder` 与浅色 `control` 微影）。

### Grouped Settings & Info Rows

- 设置项与信息列表使用 `LumaGroup` 与 `LumaTile` 组织，容器落于 `surface` 层并采用大圆角（`16dp` / `20dp`）。
- 行首图标置于 `36–40dp` 软底图标井（`sunken` 柔和底色）中，行间依靠留白与轻内缩分隔，不堆砌 1px 全宽灰线框。

### Cards / Containers

- **Corner Style:** 容器使用 `16dp` / `20dp` / `28dp` 大圆角；媒体封面按海报 `12dp`（2:3）、视频 `14dp`（16:9）、瀑布流照片 `6dp`（原比例）区分。
- **Background:** 按表面阶梯选用 `canvas`、`surface` 或 `raised`。
- **Shadow Strategy:** 浅色结构性 UI 表面使用 `card` / `float` 两档暖墨弥散阴影，媒体封面网格不常驻大阴影；深色主题零阴影，仅 `raised` 层保留 1px 4%–5% 白边高光。
- **Internal Padding:** 标准为 `16px`，信息密集区域可使用 `12px`。

### Inputs / Fields

- **Style:** 落于 `sunken` 凹槽表面，配合胶囊或 `16dp` 柔和圆角，不依赖默认 1px 灰边线框。
- **Focus:** 晨光琥珀焦点描边，不使用扩散光晕。
- **Error / Disabled:** 通过清晰语义色、内联中文提示与禁用态（`sunken` + `faint`）共同表达。

### Navigation

- **手机端（`< 840px`）**：保持贴底空气感底栏（`64dp + 系统安全区`），四个主目的地（`首页`、`影视`、`照片`、`设置`）平分宽度且标签常显。底栏表面为实色 `surface` + 上沿 `20px` 向上渐隐过渡，**取消 1px 硬顶线**；保留横向胶囊平移动效（随目标分支首帧之后平滑滑动），悬停与按压仅在胶囊范围内反馈，不使用水波纹。
- **桌面 / 宽屏（`≥ 840px`）**：左侧无硬边侧栏落在 `railCanvas` 表面，顶部置品牌 Logo 与搜索入口，设置固定于底部（`≥ 1100px` 展开带文字标签）。右侧内容区作为 `canvas` 浮起圆角面板（`20dp` 圆角、上/右/下内缩 `8dp`、左 `0`），不靠 1px 竖直分割线分隔侧栏与内容。
- **沉浸与全屏路由**：详情页与播放器仍作为根路由铺满整个窗口，不嵌套在侧栏圆角面板内。
- **键盘焦点**：导航项与搜索入口均使用 2px 晨光琥珀焦点环。TV 左侧焦点导航独立实现，不受此规则影响。

### Brand Headers

- 取消旧版雾松青大面积渐变底块，页头自然落在 `canvas` 表面之上，只承载品牌、时段问候、状态副文案与既有入口。
- **首页顶部**：手机端保持 symbol Logo 与时段问候/副文案横向并排；宽屏（`≥ 840px`）因左侧导航栏已展示品牌 Logo，首页顶部不再重复 Logo，仅保留问候语与状态副文案。
- **连接页**：保留横版品牌 Logo（当前高度 `56dp`）。

### Player Feedback HUD

使用紧凑深色实面容器、白色图标与文字、文字胶囊控制与单条进度反馈（进行中进度采用晨光琥珀强调色）。HUD 只在手势持续期间和结束后的短暂时间出现，不使用玻璃模糊，不遮挡关键媒体区域。

### Television

- TV 端共享新版基础配色、圆角与表面令牌，保持独立十英尺布局与 D-pad 焦点导航不变。
- TV 按远距离观看和方向键组织页面，使用 `deviceProfile.isTelevision` 选择呈现分支；不要按窗口宽度推断电视设备。
- 左侧导航保持 `80dp` 内容占位，获焦后覆盖展开到 `224dp`；内容布局不随导航开合移动。首页使用内容主视觉与横向货架，影视页使用分类入口、海报货架与完整网格。
- 电视文字层级为主标题 `30–36sp`、区段标题 `24sp`、正文 `18–20sp`、辅助信息 `14–16sp`；控件最小高度 `56dp`，焦点描边 `3dp`（晨光琥珀）。这些值只覆盖 TV 分支，继续尊重系统文字缩放。
- 详情首屏突出播放动作，长简介和选集独立滚动；搜索标签与历史记录按需展开。连接与设置采用有界分栏，窄约束时重排。
- 只在确认后激活导航或编辑字段；离开详情恢复来源卡片及滚动位置。Back 依次退出编辑/弹层、页面、内容区与导航，不能把焦点留在隐藏控件上。
- 与普通端共用媒体模型、认证和播放器，仅改变呈现与输入层；不复制业务状态或网络协议。

## Terminology（全站统一中文术语表）

普通端全部导航、标题、按钮与空态文案必须严格遵守以下术语口径：

- **允许（统一采用）**：`首页`、`影视`、`照片`、`设置`、`电影`、`电视剧`、`个人视频`、`继续观看`、`最近加入`、`收藏`、`已收藏`。
- **禁用（普通端页面禁止再出现）**：`影音库`、`图片库`、`加入喜欢`、`媒体详情`。

| 旧表述（禁用） | 统一标准术语（允许） |
| --- | --- |
| `影音库` | `影视` |
| `图片库` | `照片` |
| `加入喜欢` | `收藏` / `已收藏` |
| `媒体详情` | 直接使用具体内容名称或类型（如 `电影` / `电视剧` / `个人视频` 对应标题） |

## Do's and Don'ts

### Do:

- **Do** 严格遵守四层单调表面阶梯与两档高度策略（浅色中性石墨弥散阴影、深色纯亮度阶梯配 `raised` 6% 中性白边高光）。
- **Do** 遵守「选中靠高度，进行中靠颜色」，把晨光 `#F5B700` 留给进度条、正在播放、开启态、焦点环、收藏、评分星号与品牌点缀。
- **Do** 保持所有交互控件的触控热区至少 `48dp`，并提供清晰中文语义标签。
- **Do** 使用 150–250ms 淡入淡出或平滑位移表达显隐与状态变化。
- **Do** 让播放器内容占据视觉中心，控制层按需出现。
- **Do** 使用现有 `4/8/12/16/24/32/48px` 间距节奏与统一中文术语表。

### Don't:

- **Don't** 用默认 1px 灰线框区分表面层级，或在手机底栏、宽屏侧栏处添加 1px 硬分隔线。
- **Don't** 在媒体封面网格（海报、视频卡片、瀑布流照片）上常驻大阴影，或在深色主题中添加投影。
- **Don't** 在普通端页面继续使用禁用术语（`影音库`、`图片库`、`加入喜欢`、`媒体详情`）。
- **Don't** 使用营销落地页式的大标题、霓虹紫渐变、玻璃拟态或高饱和色装饰播放器。
- **Don't** 使用冗长、弹跳或纯装饰动画打断观看。
- **Don't** 把关键功能做成只能猜到的手势；必须保留可见控件与语义说明。
- **Don't** 在卡片或提示上使用大于 1px 的彩色单侧边框。
