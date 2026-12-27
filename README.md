# 几何墨迹 · M3 3.18

**M3 3.18 第三阶段整体验收，武器平衡与系统稳定性优化**

[整体验收报告](docs/history/M3阶段测试文档/M3-3.18-整体验收报告.md) · [武器实测与平衡](docs/history/M3阶段测试文档/M3-3.18-武器平衡性测试报告.md) · [问题修复记录](docs/history/M3阶段测试文档/M3-3.18-问题修复记录.md) · [真人试玩检查清单](docs/history/M3阶段测试文档/M3-3.18-真人试玩检查清单.md)

本版保留 60 份工程原稿、54 种独立轮廓与 56 个命名实战范本。修复五角星交点拆笔、连环扣不等间距、镜像图纸补画、近距离空挥和损坏存档保护。超过范本跨度的轨迹与多边形场域仍会扩大，增幅逐渐降低。近战笔迹仍按每格 30 px 计算。

用 Godot 4.7.2 导入本工程后按 F5。Windows 本地试玩版为 `builds/GeometryInk-M3.18.exe`，可按文末命令导出。

主菜单选「墨屋试炼」，在第十波前使用「造墨屋」分别放入完整三角与正方，另付 2 彩墨。试炼提供材料，可先撤销再决定。出发后消耗两件实物，墨屋占 2 格出战位，每局限造一次。走动留下能射击、挡弹的墨屋，最多同时存在两座，有效命中或拦弹会解锁配方图纸。试炼单独使用第 4 波的出怪时间表和第 10 波强度。正式流程仍为四波。

画板左侧可扩容。武器栏从 2 格增至 4 格，两次分别花 12、18 黑墨。备用素材从 4 格增至 6 格，分别花 4、6 黑墨。费用在出发时一并结算，撤销或取消不会扣墨，已购容量在本局保留。第三、第四件武器平时显示为肩侧浮印，攻击依次错开。

打开画板上的「画法参考」，按开放、闭合、圆弧或三笔以内筛选，也可搜索武器名或攻击说明，查看逐笔演示和墨价。3.15 有 54 种独立轮廓、56 条实战范本。新增回墨环、弧刃、日蚀、双轮、准星、朝阳、弦月、潮汐、鸣钟、星轨和泡泡杖。回墨环收圈时会牵引场上已有的墨滴，实际拾取才到账。

3.14 新增纸鸢、飞笺、冰窗、晶石、沙漏、灯笼、王冠、帆船、战旗、双峰与连环扣。试试方框加十字的冰窗，或在斜放方框下接尾线放纸鸢。

3.13 可以用三到八笔画音叉、裁纸剪、倒钩枪、折扇、折梯、竹梳、捕兽夹、线轴、锯齿、风车和双刺。试着围着线轴转圈，比较横移拉线和原地施放的差别。[画法、走位与实测](docs/design/玩家武器攻击方式.md)

正式四波在波间打开「图纸」。长棍默认可查，其他武器出战并真正命中或挡弹后记录，失败局也保留。选择空栏生成范本，已有草稿可增量补齐，冲突时先确认再替换。按手绘同价结算，出发前可以撤销。发现保存在 `user://blueprints.json`，沙盒练习与备用栏不会解锁。长棍与接长共用一张图纸。

3.11 增加 Y 型分叉、正方环盾、长方挡板、六边战鼓和八边阵。打开「试笔沙盒」按 Tab，从「画法参考」选择并载入。正式四波在波间按格点手绘。详见[走位和数值](docs/design/玩家武器攻击方式.md)。

开发者可在 Godot 中打开 [规则编辑器](scenes/pattern_editor.tscn)，按 F6 运行。选择规则或新建，复制形态库原稿后编辑正例和反例，选择已注册的几何判定和战斗档，再查看匹配、优先级和错误。确认发布会同时更新[正式范本](data/weapons/patterns/slice.json)和[测试反例](tests/fixtures/workshop/pattern_negatives.json)，保留创作原稿。此工具不打入游戏。

锤子举起时看淡圈微调走位，下砸时朝向锁定。手杖落印前跟随目标，落印后把第二批敌人带进同一圈。杨桃正面的亮心星弹伤害 21，四路侧弹仍为 17。

**四向识别。** 鱼可以向上、下、左、右画，交点拆笔仍能识别。眼睛可横画或竖画。折角与雷电按图形自身选取握点和出手方向。[竖鱼实机画面](docs/specs/m3-7-vertical-fish.png) · [画法与反例](docs/design/十四种简笔画法.md) · [添加与修改识别规则](docs/design/武器形态识别规则.md)

**试笔沙盒连续出怪。** 进沙盒点左上角「连续出怪」，用 WASD 走位，按 Tab 暂停换装。每 15 秒升一档，105 秒后保持第 8 档，清场重置。[实战画面](docs/specs/m3-7-stream.png) · [20 种武器与 5 组双持实测](docs/design/试笔沙盒-连续出怪武器实测.md)

**M3 3.7 新增12种实战武器与圆规工具，优化武器攻击机制及角色动作**

[3.7 标签源码](https://github.com/xlwy77/geometric-ink/tree/3.7)可用 Godot 4.7.2 导入，按 F5 启动。12 件简笔武器已从形态库接入正式四波和试笔沙盒。标签对应的旧构建 `builds/GeometryInk-M3.7-preview-Compass.exe` 保留手动放怪，连续出怪在后续开发版中加入。

![3.7 武器动作与双持对照](docs/specs/m3-7-motion.png)

- **绘制容错**　鱼身和三角尾可分开画。五笔交叉、六笔分段、七笔共用交点都能识别为鱼。
- **武器调整**　伞开面推敌挡弹，大刀蓄力直劈，干草叉伸出三格，手杖落圈减速两次，弓箭在射程内全穿透。双臂固定长度，非近战手持图等比缩小。
- **快速试打**　进入「试笔沙盒」按 Tab，在右侧「画法参考」选形态，点「载入当前栏」和「应用」，再点「按预设生成」。替换草稿后可按 Ctrl+Z 撤销。选另一个武器栏可以双持。
- **正式四波**　波间选择空栏，按金色参考线手绘。圆规默认可用，点圆心再点圆周，也可拖动。三点弧依次点起点、经过点和终点。右键取消未完成的一笔，或擦除已有笔画。每个圆或弧占一笔，按实际曲线长度计墨。
- **第一次画圆**　画半径一格的圆，再从顶部向外接一格引线，空栏共 29.15 墨。右边显示「炸弹」就可以出战。参见[全部攻击方式](docs/design/玩家武器攻击方式.md)和[逐件画法与墨价](docs/design/十四种简笔画法.md)。

**M3 3.6.1 武器形态库收录12件简笔定稿，更新交互图册**。在[工程版形态库](打开武器形态库.cmd)搜索「简笔定稿」即可查看。[逐件画法](docs/design/十四种简笔画法.md)和[离线交互图册](docs/design/十四种简笔画法.html)用于设计与试画，[单件 JSON 包](docs/design/M3-简笔定稿-12.zip)供其他形态库导入。[修订前的 14 份原稿](docs/design/M3-简笔修订前原稿-14.zip)已归档。此版本保留了接入实战前的设计稿。

**M3 3.6 武器与素材自由融合，新增拼法预览和简笔设计**。历史试玩文件为 `builds/GeometryInk-M3.6-Fusion.exe`。进入「试笔沙盒」按 **Tab**，也可在正式四波的波间画板使用。先在空素材栏画一条线，再点「融合」比较不同拼法。[查看操作图](docs/specs/m3-fusion.png)

各版 EXE 的本地文件名见[构建目录说明](builds/目录说明.txt)。

**M3 3.5 双武器与备用素材栏，支持多件图形共享画板**。正式四波和试笔沙盒共用 9×7 格点画板，可同时摆放两件武器和四件备用素材。标签 3.5 保留共享画板初版，以下 3.4 下载仍是此前的发布包。

**M3 3.4 武器形态库优化，增加可分享版本**。形态库改用三栏大画板，支持单件 JSON 导入和导出。独立版内置九份可供改画的参考原稿。[3.4 发布页](https://github.com/xlwy77/geometric-ink/releases/tag/3.4)

| 3.4 版 Windows x64 下载 | 用途 |
| --- | --- |
| [独立形态库 EXE](https://github.com/xlwy77/geometric-ink/releases/download/3.4/GeometryInk-ShapeLibrary.exe) | 只发这一个文件给朋友。双击打开，画好后用「导出 JSON」回传单件作品。 |
| [游戏试玩 ZIP](https://github.com/xlwy77/geometric-ink/releases/download/3.4/GeometryInk-3.4-Windows-x64.zip) | 解压后双击 EXE，进入正式四波或试笔沙盒。本版沿用 3.3 的玩法与攻击范围。 |

## 开发交接

设计、已完成的内容、验证记录和接下来的开发顺序统一收录在[总设计蓝图](docs/几何墨迹-总设计蓝图.md)。要浏览阶段路线与详细章节，可在浏览器打开由主文档生成的[离线可视版](docs/几何墨迹-总设计蓝图.html)。

更新蓝图后，在项目根目录运行 `python docs/render_blueprint.py` 重新生成 HTML。生成端使用 Python 和 Python-Markdown（`python -m pip install Markdown`）；分享和阅读只需这一个 HTML 文件及浏览器。

在这个仓库里开启新的 Codex 会话，直接说「接手并汇报当前状态」或「按当前状态继续开发」。Codex 会通过根目录的 [AGENTS.md](AGENTS.md) 找到主文档。准备换会话时，说「更新开发进度，准备交接」，让当前会话原地更新总设计蓝图。换到另一份检出或另一台机器时，把蓝图与相关改动一并带过去。

## M3 武器形态库

### 把形态库发给朋友

只需发送发布页的 `GeometryInk-ShapeLibrary.exe` 这一个文件。朋友在 Windows x64 上双击即可使用，无需安装 Godot 或下载工程。图墙自带九份参考原稿，包括长棍、接长长棍、折角、多节鞭、尖束三角、广角三角、广角三角 · 单尾、不规则重锤和锤子。长棍和接长长棍属于同一轮廓，所以显示为九份原稿、八种形态。

![独立形态库中打开锤子参考稿的界面，中央为大画板，右侧可筛选个人作品和内置参考](docs/specs/m3-shape-library-standalone.png)

在图墙上方切换「全部作品」「个人作品」或「内置参考」。点带「参考」字样的卡片可以查看完整笔画和描述。可以点「复制改画」来设计变体，或直接改动后点「另存为新稿」。两种方式都会生成个人作品。参考原稿随 EXE 提供，始终保留，更新程序也不会向个人分册重复写入参考稿。

1. **朋友画好后**，填写名称、设计分册、标签和武器描述，点「保存入库」方便下次继续编辑。再点「导出 JSON」，选择桌面等方便找到的位置，把生成的 `.json` 发回来。每次导出当前一件作品，包含画板上已完成的笔画和刚修改的文字。
2. **收到作品后**，用[打开武器形态库.cmd](打开武器形态库.cmd)启动工程版，点「导入 JSON」选择文件。检查画板、描述和分册，点「保存入库」收录到工程。首次保存导入的草稿时会分配新 ID，保留已有原稿。分享文件不带正式游戏规则关联。

独立版的「保存入库」写入当前 Windows 账户的 `%APPDATA%\Godot\app_userdata\GeometryInkShapeLibrary\weapon_shapes`。点「打开原稿文件夹」可以备份个人分册。替换 EXE 后仍可使用原来的个人库。

### 工程版与绘图操作

Windows 双击仓库根目录的[打开武器形态库.cmd](打开武器形态库.cmd)。它使用上次打开本工程的 Godot，或从 PATH 查找 Godot。首次使用可用 Godot 4.7.2 打开一次 `project.godot`。也可在编辑器打开[形态库场景](scenes/weapon_shape_library.tscn)按 **F6**，或运行 `godot --path . res://scenes/weapon_shape_library.tscn`。

1. 在中央画板的 13×13 个格点上作画。每隔三格有一条较深的参考线。**直线**可拖动或分两次点击；**圆**先点圆心再点圆周；**三点弧**依次点起点、经过点和终点。右键可取消未完成的一笔，或擦除已有笔迹；**Ctrl+Z** 撤销。圆和弧的轮廓须落在画框内。
2. 画板下方实时显示「新形态」或匹配的「同形原稿」。把同一图形换到其他格点、改笔顺、反向绘制或整体等比放大，仍归到同一形态。点**保存入库**（Ctrl+S）保留当前坐标和笔迹，名称和标签可后补。点**复制改画**（Ctrl+D）可另存一份原稿，图墙分别统计原稿数和不同形态数。
3. 在左栏的**武器描述**中分段写下核心轮廓、部件关系和允许的形状变种。向右拖动画板左侧分隔条可以加宽描述框；拖动画板右侧分隔条可以调整图墙宽度。保存时，文字和换行原样写入这份原稿 JSON 的 `description` 字段，供后续开发读取。复制改画会带上描述，副本可以独立修改。
4. 在右侧搜索名称、标签或描述中的关键词（Ctrl+F），也可用标签筛选。右键卡片可删除该件原稿，确认后同册其他作品继续保留。点击**刷新**可载入其他窗口的改动。保存时遇到版本冲突，可以载入磁盘版本、另存当前草稿为副本，或继续编辑。

**按设计分册。** 左侧「设计分册」和右侧图墙使用同样的四阶。新草稿默认一阶，可自行选择。作品被改为其他阶后，点击「保存入库」会把整份原稿移入对应 JSON，沿用原 ID、描述及正式判定关联。复制改画沿用原阶，可在保存前改选。右侧「全部分册」可以切到任一阶，还可叠加关键词和标签。

| 分册 | 文件 | 当前范例 |
| --- | --- | --- |
| 一阶 · 开放线段 | `tier_1_open_lines.json` | Y 型分叉、 长棍、接长长棍、折角、多节鞭、干草叉、手杖 |
| 二阶 · 闭合几何 | `tier_2_closed_geometry.json` | 尖束三角、广角三角、广角三角 · 单尾、不规则重锤、锤子、杨桃、启明星、伞、大刀、雷电、正方环盾、长方挡板、六边战鼓、八边阵 |
| 三阶 · 组合或含弧形态 | `tier_3_composite_curves.json` | 鱼、眼睛、炸弹、弓箭、船锚 |
| 四阶 · 特殊彩蛋 | `tier_4_secrets.json` | 留给带有特定寓意或触发设计的图样 |

**保存与备份。** 四个文件在 [design/weapon_shapes](design/weapon_shapes/) 下，每册的 `shapes` 按原稿 ID 索引。每份记录的 `tier` 是 1 至 4 的设计阶别，`description` 和 `strokes` 保存描述原文和可编辑笔画。图墙按「M2 规则卡」可找回八份范例。已接入游戏的原稿可记录 `binding.form` 和命名规则的 `binding.pattern_id`。游戏配置见[识别规则](data/weapons/patterns/slice.json)与[战斗配置](data/workshop/slice.json)。

备份时关闭形态库，复制整个目录。导入旧版单件 JSON 或 ID 分册后，旧稿可直接浏览；缺少阶别时编辑器暂选一阶。选定分册并保存编辑后会归入对应册。不同来源使用同一个 ID 时会提示核对。若写入中断并提示占用，先关闭所有使用该目录的形态库窗口，再移除提示指定的 `.lock` 目录，重新打开。保留临时文件、备份和换册记录供恢复。

## 启动与操作

游戏和独立武器形态库默认以 **1920×1080** 窗口启动。

用 Godot **4.7.2 标准版**导入 `project.godot` 后按 **F5**，在启动菜单选择「正式四波」「试笔沙盒」或「墨屋试炼」。正式四波用 **WASD 或方向键**移动，靠近墨滴自动收集，武器自动攻击。有效战斗共 72 秒，不含安全回收和波间编辑。胜利或失败后按 **Enter** 重开同一模式。

### 在同一张画板上摆放多件图形

![锤子、折角、广角三角和接长长棍同时留在共享画板上。实色标签标出当前编辑的锤子。](docs/specs/m3-shared-board.png)

1. **另画一件。** 起手长棍在「武器 1」。点「素材 1」空栏，再在格点间连线，两件就能留在同一张画板上。每件最多 12 笔。继续画线会添加到标有「编辑中」的图形。
2. **摆放和选中。** 依次将已有卡片拖到画板上的目标位置，或点卡片按原位置上板。拖动标签或格点之间的线身可移动整件，贴边会自动停住。初始可放六件，扩满后最多十件，可以相接、重叠，各自独立识别和计费。即使完全重合，也能点各自的标签切换编辑。当前版本不会自动融合。
3. **修改和收起。** 从格点开始拖动或依次点两个格点连线，右击擦除当前件的笔画，也可用「选笔」加粗或擦除。点「收起当前图形」或拖回原栏，只收这一件。拖到其他栏可换栏，目标有图时两件交换。**Esc** 取消拖动，**Ctrl+Z** 撤销。
4. **投入战斗。** 出战看已开放的武器栏，至少保留一件。备用素材放在画板上也不出战。移动、收起和换栏免费。点「出发」或「应用」后统一结算所有已开放栏位的画线、加粗、删笔及扩容费用，保留本局摆放位置。若全部收起，下次开板自动显示第一件出战武器。

### 在画板上融合两件图形

![长棍与矩形在画板上试拼，接点亮起，右边可对比锤子和不规则重锤的拼法](docs/specs/m3-fusion.png)

1. **选两件。** 点卡片或标签选定要固定的图形，再点画板下方的「融合」。只有两件时自动配对。多于两件时，点另一件的线身、标签或卡片。收在栏里的图形也能用。
2. **比较结果。** 已摆好且能接通时优先展示原位，否则先试推荐拼法。点右边的缩略图可看出手方式、范围、单击伤害与间隔。也可以拖动拼入件，按 **R** 旋转 90°，用「原位」或「交换固定件」重试。绿色圆圈标出连接处。
3. **确认或退出。** 所有笔画须接成一件，总计最多 12 笔。端点能接在线身上，两条线只在中途交叉不会接通。同线不能重叠。点「取消预览」、右键画板或按 **Esc** 原样返回。
4. **继续修改。** 「确认融合」将两件变为一件，可继续作画、换栏或再次融合。含武器时放入武器栏，两件同类则留在固定件的栏位，另一栏腾空。拼接免费，保留原笔画的实付和加粗。出发或应用前按 **Ctrl+Z** 可恢复两件及各自位置。

试试两条两格长的线，比较接长长棍、折角和多节鞭。也可以给两格长棍拼上一个 2×1 格的矩形，让柄接在长边中点，查看锤子预演。当前融合按合并后的实际笔迹重新识别，不会解锁高级配方造物。

### 画板与战斗规则

- 每栏按整幅图识别一件武器。较淡的笔画与其他笔画一起收纳，战斗只使用生效的笔画。
- 可以让免费长棍接长或变成折角，也可以补成尖束／广角三角；未命中的开放图与有环图分别给多节鞭与不规则重锤。推荐先给起手横线接一条斜边，第二次开板时对照补三角和保留折角的攻击预览。
- 「出发」才提交编辑、装备和黑墨变动。结构线初测 4 墨／格，按欧氏长度计价，共线整笔与拆笔同价。删历史笔按原实付结构墨返 60%，精确到 0.01 墨；免费起手笔和加粗费用不返。没有改动也能直接出发。
- 近战笔迹可大于角色，躯干和手臂随武器出手，武器不遮头。长棍／鞭的可见尖端与扫迹标出真实外边界；重锤用落点冲击圈，三角从可见枪口发弹。近战原图每格 30 战场像素，射击、施法和投掷武器手持时跨度上限为 36 像素，右侧两栏按同一标尺比较已装备武器与草稿。两格棍身和两格锤柄同为 60 像素。
- 正式折角会自动掷出再飞回当前的手；横移可把返程线拉向不同目标。原型中同一投掷对同一目标至多命中一次，去返程共用去重，不自动追加伤害。这是技术占位；伤害、出手节奏和相对强度留到 M4 细调。
- 连线时下方的「拟画」会先显示这一笔的价格、预计形态与距离，或提示不参战、余额不足。虚线随指针预览当前候选，不会自动补线或提交。
- `data/workshop/slice.json`（schema v4）定义格点和统一世界格距、厘墨（0.01 墨）经济、攻击动作与尺寸曲线、固定敌群；`data/weapons/patterns/slice.json` 仍用 v2 识别规则、优先级和格点范本。`WorkshopLedger.expand_grid()` 可在两次编辑之间独立扩格，保留已有笔画坐标、ID 和实付墨水；本切片不开放扩格购买。

**旧三分钟 MVP** 可在编辑器打开 `scenes/game.tscn` 后按 **F6** 运行。原版是六波、满墨暂停并用鼠标或数字键 1–3 选牌。下文的旧节点结构及玩法参数仍是它的回归基线。

## 试笔沙盒

在启动菜单选择「试笔沙盒」。开发时也可在 Godot 编辑器打开 [`scenes/weapon_sandbox.tscn`](scenes/weapon_sandbox.tscn) 后按 **F6**，或在工程目录运行 `godot --path . res://scenes/weapon_sandbox.tscn`，跳过菜单直接启动。

**连续实战。** 点「连续出怪」，四边持续来敌。每 15 秒增加密度与新敌人的强度，第 2 档开始加入狙击，第 3 档开始加入壁垒。第 8 档持续补怪，同场最多 40 个自动敌人。仍可另外手放最多 16 个木桩或敌人。

- 「暂停出怪」暂停计时和入场，场内仍会战斗并计数。「继续出怪」接着原来的进度。**Tab** 打开画板才会冻结全部战斗。换装会保留本轮读数。
- 顶栏的入场数、场上数、击杀和实伤只统计自动敌人。实伤按实际扣血累计。承伤、倒下和首次倒下时间包含手动敌人的影响。暂停出怪期间首次倒下记作暂停时的出怪时刻。
- 比较两套装备时，记录读数后依次点「清场」「复位玩家」，再换装开启新一轮。清场会停止出怪，重置强度、统计和入场序列，保留武器、黑墨与当前耐久。复位玩家只重置角色状态与站位。

**试画二阶锤子。** 在全新的沙盒按 **Tab**。保留起手的两格横线作柄。在它的右端画一根两格竖线，让柄端正好接在竖线中点。再向右画一格，把矩形封闭，按「应用」。右侧可直接比较原木棍和新锤柄的长度。选择「普通木桩」「正前」，点「按预设生成」，即可看角色双手抡锤并在落点打出冲击圈。把柄接长会砸得更远，把锤头画大则扩大冲击圈。正式四波沿用同一画法和黑墨报价。

- **Tab** 或工具栏「画板」随时暂停作画。「应用」原地换装，留住目标和敌方射击，清掉旧武器的连击、回旋镖、其他玩家弹和残影；「取消」或再次按 **Tab** 按原样返回。画板里仍可用 **Ctrl+Z** 撤销。
- **双武器试用。** 保留起手长棍，点击「武器 2」画出折角。按「应用」后放置普通木桩，观察横扫和回旋镖分别命中。多持时距离预设以主手为准。「正前」会避开弦月等武器的内圈空隙，锤击取落点，盾取防线。索敌距离之外仍可能受到冲击波或回程伤害。再把折角拖入备用栏，应用后只剩长棍出手。
- 可选普通木桩、壁垒正面／背面木桩，或真实的点怪／狙击／壁垒 AI。「按预设生成」以纸面十字为起点，可放正前、正前加两翼、射程内外；「场内点放」可用左键指定一个位置，右键取消。场内标注各目标命中数和实扣伤害，工具栏显示最近命中的坐标。
- 「复位玩家」恢复耐久并回到测试十字，保留目标；「清场」清除目标、弹体和计数，保留武器和黑墨。耐久归零时原地补满，不结束测试。
- 折角默认用正式回旋镖；旧定时双翼扫仅在沙盒作可选对照，不出现在正式局或正式画板，不产生解锁或持久进度。
- 默认「无限试画」仍显示真实报价，允许模拟余额为负。「有限黑墨」可输入本地余额并正常扣返款；切换模式不重置装备或购买历史。沙盒没有正式波次、存档或解锁。

## 1. 项目目录树

```text
res://
├── project.godot
├── export_presets.cfg
├── README.md
├── data/
│   ├── weapons/{shapes.json,patterns/slice.json}
│   ├── enemies/archetypes.json
│   ├── recipes/fusion.json
│   ├── waves/timelines.json
│   └── workshop/slice.json
├── design/weapon_shapes/
├── scenes/
│   ├── battle_run.tscn
│   ├── weapon_shape_library.tscn
│   ├── game.tscn
│   ├── main_menu.tscn
│   ├── workshop_game.tscn
│   ├── weapon_sandbox.tscn
│   ├── actors/
│   │   ├── player.tscn
│   │   └── enemy.tscn
│   ├── combat/
│   │   └── projectile.tscn
│   ├── weapons/
│   │   └── ink_weapon.tscn
│   ├── world/
│   │   └── ink_pickup.tscn
│   └── ui/
│       ├── hud.tscn
│       ├── upgrade_board.tscn
│       └── run_result.tscn
├── scripts/
│   ├── battle_run.gd
│   ├── shape_library/
│   ├── game.gd
│   ├── workshop_game.gd
│   ├── weapon_sandbox.gd
│   ├── actors/
│   │   ├── player.gd
│   │   └── enemy.gd
│   ├── combat/
│   │   ├── health_component.gd
│   │   ├── hitbox_component.gd
│   │   ├── hurtbox_component.gd
│   │   └── projectile.gd
│   ├── core/
│   │   ├── config/
│   │   ├── ink_art.gd
│   │   └── ink_rules.gd
│   ├── progression/workshop/
│   ├── weapons/
│   │   ├── ink_weapon.gd
│   │   ├── workshop_attack.gd
│   │   ├── workshop_weapon.gd
│   │   ├── recipe_book.gd
│   │   ├── weapon_rack.gd
│   │   └── weapon_recipe.gd
│   ├── world/
│   │   ├── ink_pickup.gd
│   │   ├── ink_spark.gd
│   │   └── paper_arena.gd
│   └── ui/
│       ├── main_menu.gd
│       ├── free_workshop.gd
│       ├── workshop_grid.gd
│       ├── workshop_attack_preview.gd
│       ├── ink_hud.gd
│       ├── ink_type.gd
│       ├── run_result.gd
│       ├── upgrade_board.gd
│       └── upgrade_card.gd
└── tests/
    ├── run.py
    ├── shape_{library,store,identity,bindings}_test.gd
    ├── config_test.gd
    ├── main_menu_test.gd
    ├── smoke_test.gd
    ├── workshop_attack_test.gd
    ├── workshop_test.gd
    ├── weapon_sandbox_test.gd
    └── workshop_run_test.gd
```

### Git 仓库范围

- **纳入版本控制：**`project.godot`、`export_presets.cfg`、`scenes/`、`scripts/`、`data/`、`design/weapon_shapes/`、`tests/`、`docs/` 和项目说明。引擎生成的 `*.gd.uid` 是脚本的稳定标识，跟脚本一起提交。
- **本地构建产物**保存在 `builds/`。顶层是日常构建，`3.4/` 存放 3.4 发布时的形态库 EXE 和游戏 ZIP，`archive/M2/` 存放旧版与试玩 ZIP，`previews/` 存放截图和设计预览，`qa/` 存放测试资料。版本库只维护目录说明和 Godot 导入忽略标记。干净检出可用 F5 运行，或按文末命令重新导出。[构建目录说明](builds/目录说明.txt)
- `docs/几何墨迹-总设计蓝图.md` 是现行设计与进度的唯一维护源。`docs/history/` 保存历史记录，`docs/specs/` 保存设计样例，游戏运行只读 `data/`。

## 2. 项目设置

- **Application → Run → Main Scene**：`res://scenes/main_menu.tscn`（模式选择）。`workshop_game.tscn`、`weapon_sandbox.tscn` 和旧 `game.tscn` 仍可用 F6 单独运行。
- **Display → Window**：默认窗口 `1920 × 1080`，游戏逻辑画布 `1280 × 720`，独立形态库逻辑画布 `1600 × 900`，`canvas_items` 拉伸，保留宽高比；渲染器为 Compatibility。
- **Input Map**：`move_left` = A / ←，`move_right` = D / →，`move_up` = W / ↑，`move_down` = S / ↓。画板数字键和 Esc 仅在画板可见时处理；结算按钮用 Godot 默认 `ui_accept`（Enter）。
- **Layer Names → 2D Physics**：1 `PlayerBody`；2 `EnemyBody`；3 `PlayerHitbox`；4 `EnemyHitbox`；5 `PlayerHurtbox`；6 `EnemyHurtbox`；7 `EnemyProjectile`；8 `ShieldInterceptor`；9 `InkPickup`。
- **Mask 分工**：敌人身体仅和其他敌人碰撞，敌人接触伤害检测 5；玩家攻击检测 6；敌方射线检测 5 和 8；墨滴只检测 1。投射物按每物理帧的运动段扫射线，不靠高速弹体恰好在某一帧与目标重叠。场地边界由 `InkRules` 限制，不另设墙碰撞。
- **资源**：图形、网格、预警、墨滴、UI 预览和命中反馈全由 `_draw()` 绘制，没有外部图片。线条用抗锯齿线段和圆形端点拼接，没有 `Line2D` 子节点或需手调的 `joint_mode`。中文 UI 优先使用系统字体（Windows 首选微软雅黑）。

## 3. 场景节点树与脚本挂载

```text
game.tscn
Game (Node2D) — scripts/game.gd
  Paper (Node2D, z_index=-3) — world/paper_arena.gd
  Camera (Camera2D, position=576,360；受击时短暂偏移)
  Drops (Node2D, z_index=-1) — 运行时加入墨滴
  Enemies (Node2D) — 运行时加入敌人
  Player (player.tscn 实例, position=576,398)
  Shots (Node2D) — 双方弹体和命中特效
  UI (CanvasLayer, Process Mode=Always)
    HUD (hud.tscn 实例)
    UpgradeBoard (upgrade_board.tscn 实例)
    RunResult (run_result.tscn 实例)

player.tscn
Player (CharacterBody2D, Floating, 层 1 / 掩码空) — actors/player.gd
  BodyShape (CollisionShape2D, 圆半径 10)
  Health (Node, 100 HP, 受击无敌 0.62 秒) — combat/health_component.gd
  Hurtbox (Area2D, 层 5 / 掩码空, Monitoring=false, Health 指向 ../Health) — combat/hurtbox_component.gd
    Shape (CollisionShape2D, 圆半径 13)
  WeaponRack (Node2D) — weapons/weapon_rack.gd；运行时加入武器

enemy.tscn
Enemy (CharacterBody2D, Floating, 层 2 / 掩码 2) — actors/enemy.gd
  BodyShape (CollisionShape2D, 圆半径按敌人种类调整)
  Health (Node, 血量按种类及波次调整) — combat/health_component.gd
  Hurtbox (Area2D, 层 6 / 掩码空, Health 指向 ../Health) — combat/hurtbox_component.gd
    Shape (CollisionShape2D, 圆)
  Contact (Area2D, 层 4 / 掩码 5, Monitoring=true) — combat/hitbox_component.gd
    Shape (CollisionShape2D, 圆)

ink_weapon.tscn
InkWeapon (Node2D, z_index=1) — weapons/ink_weapon.gd
  Hitbox (Area2D, 层 3 / 掩码 6, Monitoring=false；主动查碰撞) — combat/hitbox_component.gd
  ShieldInterceptor (Area2D, 闭合成盾后才启用层 8 / 掩码空)
    Shape (CollisionShape2D, 矩形，Local To Scene=true)

projectile.tscn
Projectile (Node2D) — combat/projectile.gd
  Hitbox (Area2D, 无子碰撞形状，创建时设为层 3 或 7) — combat/hitbox_component.gd

ink_pickup.tscn
InkPickup (Area2D, 层 9 / 掩码 1, Monitoring=true) — world/ink_pickup.gd
  Shape (CollisionShape2D, 圆半径 10)

hud.tscn
HUD (Control, Full Rect, Mouse Filter=Ignore) — ui/ink_hud.gd

upgrade_board.tscn
UpgradeBoard (Control, Full Rect, 初始隐藏) — ui/upgrade_board.gd
  Shade (ColorRect, Full Rect, 半透明遮罩)
  Sheet (Panel, 居中 912×434)
    Heading (Label)
    Meta (Label)
    Slots (HBoxContainer)
      Slot1 (Button, Toggle Mode)
      Slot2 (Button, Toggle Mode)
      Slot3 (Button, Toggle Mode)
    Cards (HBoxContainer)
      Card1 (Button, Expand Fill) — ui/upgrade_card.gd
      Card2 (Button, Expand Fill) — ui/upgrade_card.gd
      Card3 (Button, Expand Fill) — ui/upgrade_card.gd
    Footer (Label)
    Back (Button)

run_result.tscn
RunResult (Control, Full Rect, 初始隐藏) — ui/run_result.gd
  Shade (ColorRect, Full Rect, 半透明遮罩)
  Sheet (Panel, 居中 562×252)
    Heading (Label)
    Stats (Label)
    Hint (Label)
    Restart (Button)
```

脚本简写路径以上都位于 `res://scripts/`。升级与结算时只有 `UI` 继续处理输入，敌人、波次计时、墨滴和武器动画一并暂停。

## 4. 完整源码索引

先读这 5 个文件，就能跟着走完一轮：

1. [game.gd](scripts/game.gd) — 刷怪、掉落、暂停扣墨、波次、结算。
2. [player.gd](scripts/actors/player.gd) — 移动、速度平滑、火柴人动画、受击反馈。
3. [enemy.gd](scripts/actors/enemy.gd) — 三种敌人、狙击预警和开火。
4. [weapon_recipe.gd](scripts/weapons/weapon_recipe.gd) — 强类型配方、闭合线段、未来组合轮廓。
5. [ink_weapon.gd](scripts/weapons/ink_weapon.gd) — `OPEN → CLOSING → CLOSED`，笔画 Tween 与四种自动攻击。

其余完整文件：

- 战斗：[health_component.gd](scripts/combat/health_component.gd)、[hitbox_component.gd](scripts/combat/hitbox_component.gd)、[hurtbox_component.gd](scripts/combat/hurtbox_component.gd)、[projectile.gd](scripts/combat/projectile.gd)。
- 武器：[recipe_book.gd](scripts/weapons/recipe_book.gd)、[weapon_rack.gd](scripts/weapons/weapon_rack.gd)。
- 世界：[paper_arena.gd](scripts/world/paper_arena.gd)、[ink_pickup.gd](scripts/world/ink_pickup.gd)、[ink_spark.gd](scripts/world/ink_spark.gd)。
- UI：[ink_hud.gd](scripts/ui/ink_hud.gd)、[ink_type.gd](scripts/ui/ink_type.gd)、[upgrade_board.gd](scripts/ui/upgrade_board.gd)、[upgrade_card.gd](scripts/ui/upgrade_card.gd)、[run_result.gd](scripts/ui/run_result.gd)。
- 公共：[ink_art.gd](scripts/core/ink_art.gd)、[ink_rules.gd](scripts/core/ink_rules.gd)。
- 测试：[smoke_test.gd](tests/smoke_test.gd)。

### 玩法与调参入口

- **墨水**：点怪掉落的普通墨滴值 1，狙击和壁垒的普通墨滴值 2，稀有彩墨值 5 且吸附范围稍大。阈值从 8 起步，每次加 2，最高 22。超额墨水保留，可连续开画板。掉率和价值在 `data/enemies/archetypes.json` 的 `mvp.drop` 改，阈值在 `ink_rules.gd` 改。
- **结构笔画**：开场 1 笔，每次结构升级只加 1 笔。3 / 4 / 8 笔是三种闭合终点，不是强制依序晋级。达到闭合笔数前仍是长棍，也可改去尚未越过的目标形状；闭合后的槽继续强化，想尝试另一形态就给别的槽添笔。最多 3 个画框。
- **武器数值**：在 `data/weapons/shapes.json` 改伤害、射程、节奏等。加粗增加伤害与击退，延长提高有效距离，平行线提高攻击频率、环盾转速或法阵跳伤频率。三角弹可以穿透第二目标，方盾只拦截真正经过盾面的射线，八角阵留在落笔地点且无视方形敌人的正面减伤。武器 ID 保留为 `stick`、`triangle`、`square`、`octagon`。
- **融合配置**使用 `data/recipes/fusion.json`。材料通过正式形态 ID 查找，旧武器标识可兼容读取。当前正式配方表为空，双框墨屋待后续接入。
- **通关目标**：6 波，每波 30 秒，进入下一波恢复少量耐久；三分钟到即完成草稿。本阶段不含 Boss、永久成长、外部美术或 Steam SDK。

### M1 配置入口

主菜单以及直接启动的游戏场景调用 `ContentBootstrap`，一次性读取 `data/` 下的正式 JSON，校验后发布强类型 `ContentCatalog`；查询返回快照，不会改写目录。配置错误会报告文件、条目和字段，游戏停止启动。形态库独立读取设计原稿，正式规则尚在修改时也能打开。现有三类敌人的基础值、随波成长、狙击预警和掉落可在 `data/enemies/archetypes.json` 调整。

`data/recipes/fusion.json` 已登记墨屋配方，`data/waves/timelines.json` 已接入校验，十五波正式表仍为空。四波切片使用自己的数据，六波 MVP 继续使用 `InkRules` 和现有刷怪流程。`docs/specs/` 是设计夹具，不进发布包；图纸解锁、备战仓库、融合和完整 15 波不在 M2。

### 重跑验证

在项目根目录运行 `python tests/run.py`。可用 `--godot "引擎可执行文件路径"` 指定 Godot 4.7.2。脚本导入工程、自动发现每个 `*_test.gd`，核对退出码、完成标记和超时，并在临时副本中验证正式配置损坏时各入口的行为。单独调试某个套件可运行如下命令。

```powershell
godot --headless --path . --fixed-fps 60 --script res://tests/shape_library_test.gd
```

额外的[连续出怪对比脚本](tests/sandbox_trials.gd)按固定走位复测武器，不随日常回归自动运行。例如用干草叉和弓箭双持跑 90 秒，每 30 秒输出一行累计读数。编号、对照方法和限制见[实测报告](docs/design/试笔沙盒-连续出怪武器实测.md)。

```powershell
godot --headless --path . --fixed-fps 60 --script res://tests/sandbox_trials.gd -- --seconds=90 --interval=30 --pair=14,18 --path=clockwise
```

3.18 在独立工程通过 37 套、13,599 项断言和启动隔离。下列额外检查需先完成工程导入。首行请把引擎路径换成本机实际文件，输出选新文件以保留旧数据。图形压力测试需约 150 秒，最后一行为无界面加速模拟。

```powershell
python tests/benchmark_m3.py --godot "E:/programming/Godot/Godot_v4.7.2-stable_win64.exe" --output "builds/qa/replay318.csv"
godot --headless --path . --fixed-fps 60 --script res://tests/target_trials.gd
godot --path . --resolution 1920x1080 --max-fps 60 --disable-vsync --script res://tests/stability_trials.gd -- 150
godot --headless --path . --fixed-fps 60 --script res://tests/stability_trials.gd -- 600
```

回归覆盖三个菜单入口、配方、波次、切片和形状配置。画板检查包含格点等价、整笔与拆笔同价、扩格、T 接点、原笔退款与撤销。战斗检查包含笔迹比例、投掷碰撞、枪口与锤头落点。沙盒和四波重点复查回旋镖去返程、当前手位接回、单次投掷去重、换装／切波清理、旧双翼对照隔离、两档三角射击、波末安全回收和同帧死亡优先。旧 `smoke_test.gd` 仍用于验证三分钟胜局、旧武器闭合与原有暂停升级。

真人复验建议先在沙盒用「射程内外」对照棍尖、锤击圆和枪口，用「正前＋两翼」以及真实追兵试回旋镖：掷出后横移，观察返程是否朝当前手位改变。再打一局最新正式四波，确认不同武器的动作与范围一眼可辨、接长后差别明显，以及知道怎么补成三角后是否还愿意留折角、用走位接回。技术检查与自动通关不替代这轮真人复验。

### 导出 Windows x64 程序

构建时需安装与编辑器版本一致的 Windows x86_64 Release 导出模板。

**独立形态库**在项目根目录运行 `python tools/build_shape_library.py`，也可用 `--godot "引擎可执行文件路径"` 指定编辑器。[构建脚本](tools/build_shape_library.py)按 `REFERENCE_IDS` 从工程分册提取九份原稿，与形态库场景及依赖一起打包。后来收录的其他作品不会自动加入。脚本在隔离的用户目录验证启动后生成 `builds/GeometryInk-M3.4-ShapeLibrary.exe`。

**游戏试玩版**使用 `Windows Desktop` 预设把正式 JSON 打进单文件 EXE。导出后可以双击，也可以把 EXE 放到工程外，用 `--headless --fixed-fps 60 --quit-after 180 --log-file <日志路径>` 验证启动。

```powershell
New-Item -ItemType Directory -Force builds
godot --headless --path . --export-release "Windows Desktop" builds/GeometryInk-M3.18.exe
```
