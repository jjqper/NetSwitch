# 2026-12-21

## macOS 网卡 IP 快捷设置工具
- 交付文件：`macnet.py`（单文件 Python 3，仅标准库，已 chmod +x）
- 功能：`list` 列出服务、`show` 查看配置、`static` 设固定 IP/掩码/网关/DNS、`dhcp` 切 DHCP+自动 DNS、`profile` 预设管理（save/use/list/remove/init）
- 设计要点：服务名部分匹配（如 eth → Ethernet）、IP/掩码 ipaddress 校验、`--dry-run` 预览等效 networksetup 命令、预设存于 `~/.macnet.json`（可用 MACNET_CONFIG 覆盖）
- 底层命令：`networksetup -setmanual` + `-setdnsservers`；DHCP 用 `-setdhcp` + `-setdnsservers ... Empty`
- 验证：list/show/dry-run/预设流程均通过；未实际修改系统网络配置

## 原生 macOS App：NetSwitch
- 源码：`NetSwitchApp.swift`（SwiftUI，Xcode 自带 swiftc 编译）；成品：`NetSwitch.app`（ad-hoc 签名，含自制 icns 图标）
- 交互：自动识别有线网卡（解析 networksetup -listnetworkserviceorder + -listallhardwareports，排除 Wi-Fi/VPN/WireGuard），可下拉切换；网段 192.168.2 / 掩码 255.255.255.0 / DNS 192.168.2.2 为固定只读；两个地址槽各可设末位数字与网关、可切 DHCP，一键应用切换
- 授权：生成临时 sh 脚本后用 osascript `do shell script ... with administrator privileges` 弹系统密码框，避免 App 本身以 root 运行
- 状态持久化：`~/Library/Application Support/NetSwitch/state.json`（仅存两个槽位、激活槽、首选网卡）
- 注意：网段字段最初做成可编辑，启动时焦点误输入把 base 改成了 " aa"，已改为固定常量 NET_BASE/NET_MASK/NET_DNS，只允许改末位和网关
- 验证：UI 截图确认自动识别 Ethernet·en0、只读参数显示正确、两个应用按钮就位；未实际执行网络变更

### 迭代 v2（用户反馈）
- "88" 只是随手示例值、无特殊含义；地址 2 改为**默认 DHCP**，实现固定 IP ↔ DHCP 真正一键切换
- 网卡识别从仅有线扩展为**有线 + 无线**（isPhysicalNIC：排除 VPN/WireGuard/Bridge/VLAN，保留 Ethernet/Wi-Fi/USB/Thunderbolt）；实测检测到 Ethernet(en0) 与 Wi-Fi(en1)
- 加入 Saved.version=2 迁移逻辑：旧配置的 slot2 自动升级为 DHCP 并写回；旧/异常末位数字修复为 53
- 输入框加字符过滤（末位仅数字最多3位、网关仅数字和点），避免窗口启动时焦点误输入污染配置
- 重新编译签名并截图验证：地址 1 固定 192.168.2.53，地址 2 DHCP 选中

### 迭代 v3（用户再次反馈）
- 当前 IP 配置改为自动获取 + 分项展示（模式/IP/掩码/网关/DNS），每 5 秒定时刷新，点「刷新」也立即更新；模式简化为「DHCP 自动 / 固定 IP」，无 DNS 显示「未设置」
- 网关与 DNS 统一固定为 192.168.2.2：新增 NET_GATEWAY 常量，Slot 移除 gateway 字段，槽位内不再有网关输入框，固定参数卡展示「网段/掩码/网关/DNS」四项
- 验证：按窗口 ID 截图确认自动获取显示 DHCP 自动 / 192.168.1.106 / 255.255.255.0 / 192.168.1.1 / 未设置，固定参数与两个按钮就位；未实际改网络

### 迭代 v4（主旁路由调试场景）
- 用途明确：固定 IP 走旁路由（网关/DNS 192.168.2.2），DHCP 走主路由（DNS 192.168.2.1）；新增 NET_DHCP_DNS 常量，buildCommand 按 mode 选择 DNS，已用测试 harness 打印两条命令核对
- 地址 1 默认固定 IP 末位 48（192.168.2.48）；地址 2 改为固定 IP，末位在启动时自动取当前网卡 IP 的末位（本机当前 192.168.1.106 → 192.168.2.106），并加「取当前 IP」按钮手动重取；只自动捕获一次，避免应用后被 5 秒定时刷新覆盖
- Saved 版本升到 3：旧配置 slot1 改回固定 IP、slot0 末位改 48，自动写回；实测 state.json = {"slots":[{"mode":0,"octet":"48"},{"mode":0,"octet":"106"}],...,"version":3}
- 固定参数卡分两行展示：网段/掩码/网关（旁路由）、DNS·固定IP（旁路由）/DNS·DHCP（主路由）
- 验证：截图确认地址1=48、地址2=106（取当前 IP 按钮在）、两种模式 DNS 命令正确；未实际改网络

### 迭代 v5（美观度）
- 用户反馈：顶部标题被标题栏盖住、固定参数两行排列不美观、地址卡片上方留白过多
- 处理：WindowGroup 加 `.windowStyle(.hiddenTitleBar)`，整体顶部留白 30pt 避开红绿灯按钮，自定义标题完整显示；参数卡改为单行 5 个等宽小卡（网段/掩码/网关/DNS·静态/DNS·DHCP，短标签+12pt 值）；VStack 间距 14→11、卡片内间距 10→8、卡片 padding 12→10 并去掉 minHeight 190
- 截图验证：顶部标题完整、参数单行整齐、卡片紧凑；功能未变，未实际改网络

### 迭代 v6（按用户截图微调）
- 顶部：onAppear 里对 NSApp.keyWindow 设 titlebarAppearsTransparent + .fullSizeContentView，整体 `.padding(.top, -14)`，标题与红绿灯同一水平；header 加 `.padding(.leading, 58)` 避开红绿灯
- 左右：水平 padding 16→20，卡片定宽 264、定高 168
- 等高：固定 IP 与 DHCP 两种模式的内容区统一 `.frame(height: 58)`，两张卡片完全同高
- 最终截图确认：标题与红绿灯齐平、边距均匀、两卡等高；功能未变

### 迭代 v7（重构：两个地址 → 两种路由模式）
- 用户质疑「为什么要搞 2 个地址，意义何在」——确有必要但表达错了：调试主旁路由本质是两套配置切换，旧界面叫「地址 1/2」且每个还能切固定/DHCP（4 种组合）把意图埋没了
- 彻底重构：删掉 Slot 数组与双槽模型，改为两张明确的模式卡「旁路由」「主路由」一键切换；旁路由卡仅保留 IP 末位（默认 48），主路由卡 DHCP 无输入；buildCommand(mode:octet:service) 按 mode 选 DNS
- Saved 精简为 sideOctet/active/preferredService（无 version 迁移，旧 state.json 多余字段被 JSONDecoder 忽略）
- 布局：header 去掉 padding(.leading,58) 改为左对齐，刷新按钮移入网卡卡 label，右侧留白；窗口宽 580→600
- 验证命令：旁路由 = setmanual 192.168.2.48 mask gw 192.168.2.2 + DNS 192.168.2.2；主路由 = setdhcp + DNS 192.168.2.1；未实际改网络

### 迭代 v8（按用户截图微调布局）
- 卡片对调：主路由在左、旁路由在右（用户要求）
- 标题上移：VStack 加 `.ignoresSafeArea(.container, edges: .top)` + top padding 2，标题与红绿灯同一行；红绿灯无法可靠移到右上（hiddenTitleBar 下 setFrameOrigin 无效），改为 header 加 `.padding(.leading, 52)` 避开左上红绿灯
- 右侧不留白：卡片从定宽 264 改为 `.frame(maxWidth: .infinity)`，HStack 也加 maxWidth，两卡撑满内容区
- 底部压缩：messageView 去掉 minHeight 32，窗口高 414→392、bottom padding 12→8，底部留白与顶部一致
- 截图验证：四项目标达成；功能未变，未实际改网络

### 迭代 v9（修重叠 + 卡片留白）
- 标题重叠：hiddenTitleBar 下红绿灯是内容层渲染，standardWindowButton 的 isHidden/removeFromSuperview 均无效（API 拿不到），最终放弃移除，保留 `.padding(.leading, 52)` 让标题与红绿灯同行不重叠；去掉上一版加的自定义关闭按钮（红绿灯自带关闭）
- 卡片下方留白：去掉撑开的 Spacer(minLength:2) 与 minHeight 168，按钮紧贴内容；窗口高 392→356→320，bottom padding 10，messageView 无占位高度
- 顺手修正 state.json 遗留旧值 sideOctet=53（v1 默认遗留，用户从未要求）→ 48，并补上 preferredService=Ethernet
- 截图确认：标题不重叠红绿灯、卡片紧凑、旁路由末位=48；未实际改网络

### 迭代 v10（顶部居中 + 出错态修复）
- 用户截图1：建议顶部居中更美观 → header 去掉 padding(.leading,52)，改 `.frame(maxWidth: .infinity, alignment: .center)`，标题水平居中，天然远离左上红绿灯
- 用户截图2：出错后标题又与红绿灯重叠且被裁 → 根因是 frame height 写死 320，错误消息出现撑高内容导致 VStack 压缩顶部；改为 `.frame(height: message.isEmpty ? 320 : 366)` + `.animation(.easeOut, value: message.isEmpty)`，窗口随消息动态增高
- 验证：用预设错误消息的测试版编译运行，截图确认标题仍居中不重叠、消息完整显示无裁切；随后恢复正式版二进制并重新签名

### 迭代 v11（IP 输入就地显示）
- 用户建议把「IP 末位 [48] → 192.168.2.48」改成完整 IP 内嵌输入框 → 实现为 `IP  192.168.2.[48]`：固定前缀 `NET_BASE + "."` 与 TextField 紧密贴合（内层 HStack spacing 0），与「IP」标签间隔 4
- 截图确认完整地址一眼可见、末位直接填方框；功能未变

### 迭代 v12（末位加减按钮，纯鼠标操作）
- 用户要求末位方框右侧加上下加减符号，做到全鼠标点击不用手输 → 实现 `IP 192.168.2. [48] ▲▼`：末位改只读 Text（带边框），右侧 VStack 两个 chevron.up/down 按钮，点击 stepOctet(±1) 限幅 1-254
- 关键修复：末位此前是 TextField，窗口重建时焦点落入输入框导致键盘事件误改（曾从 48 变成 33/35）；改只读 Text 后彻底杜绝误输入
- 测试中发现失焦窗口截图按钮变灰属正常 macOS 行为，activate 后恢复正常
- 截图确认最终布局；功能未变，未实际改网络

### 迭代 v13（DHCP DNS 改回自动获取）
- 用户指出 DHCP 模式不应手动钉死 DNS 192.168.2.1（硬编码会覆盖 DHCP 下发、主路由地址一变即失效）→ 改回 `setdhcp` + `setdnsservers ... Empty`
- buildCommand 中 mode==1 分支直接返回 Empty 命令；删掉 NET_DHCP_DNS 常量；主路由卡标注改为「DHCP 自动获取地址、网关与 DNS」「DNS 由主路由自动下发（清空手动设置）」
- 验证命令：主路由 = `setdhcp` + `setdnsservers 'Ethernet' Empty`（与用户给的 sudo 命令一致）；旁路由不变；未实际改网络

### 迭代 v14（网关/DNS 改为可编辑默认值）
- 用户要求旁路由模式的网关与 DNS 不强制指定，改为默认 192.168.2.2 + 可编辑方框，扩大适用场景；并去掉主路由标注括号内的实现细节
- Saved 新增 sideGateway/sideDNS 字段，自定义 init(from:) 用 decodeIfPresent 兼容旧配置（缺字段回退默认值），补 init() 因自定义解码器会抑制合成构造器
- 加 isValidIPv4 校验（禁前导 0）；buildCommand 增加 gateway/dns 参数，仅 mode==0 使用并校验，mode==1 仍 Empty；apply 传入并更新错误提示
- 界面：旁路由卡加网关/DNS 两个 TextField（字符过滤仅数字和点、15 字符上限）；主路由 detail 简化为「DNS 由主路由自动下发」
- 布局：窗口高 320→384（出错 430），两卡固定 270×218 等高、按钮经 Spacer 底部对齐
- 验证 harness：自定义网关 10.0.0.1/DNS 8.8.8.8 生效、非法网关返回 nil、旧配置回退默认；截图确认；未实际改网络

### 迭代 v15（精简按钮/尾行 + 动态网段）
- 按钮文案「切换到主路由/旁路由」→ 统一「切换」
- 两张卡片的 detail 尾行删除（主路由「DNS 由主路由自动下发」、旁路由「默认值…可修改」）
- IP 前 3 位改为跟随网关实时变化：新增 ipPrefix(from:) 取网关前三段，界面显示与 buildCommand 均用它（网关 10.0.5.1 → IP 10.0.5.48），网关未填完回退 NET_BASE
- 三行输入区（IP/网关/DNS）改为右对齐（Spacer + 右缘对齐），IP 末位框用强调色作为视觉焦点
- 修复 state.json 中 sideGateway 被误输入污染为 192.168.1.1 → 重置 192.168.2.2，IP 前缀恢复 192.168.2
- 验证 harness：动态网段命令正确、主路由仍 Empty；截图确认；未实际改网络
- 最后微调：标题下移（top 18、窗口 358/404）不再顶天；旁路由末位 48 框蓝色高亮+光晕作唯一焦点，网关/DNS 改下划线样式并用 @FocusState + 窗口激活通知清除默认焦点，消除蓝色选中高亮；编译截图确认
- 末位可输入：48 从只读 Text 改回 TextField（plain+方框高亮），EditField 增加 octet，onAppear 与窗口激活通知均设 editField=.octet，打开即聚焦可键入；底部留白收紧（bottom 12→8，窗口 348/394）；截图确认 48 呈选中态、网关/DNS 下划线无焦点
- 文案改为：主路由「DHCP 自动获取 IP、网关与 DNS 地址」、旁路由「自定义 IP、网关与 DNS 地址」
- 末位样式做了方框版/下划线版对比，用户选下划线版：末位下划线聚焦时强调色加粗(2pt)、非聚焦 1pt 灰线，与网关/DNS 统一；App 已装下划线版并签名
- 注意：末位默认可聚焦，截图/窗口激活时键盘事件曾把 sideOctet 误改成 44，已重置回 48 并重启确认
- 下划线统一：末位下划线改为固定 1pt 灰色，与网关/DNS 一致，焦点靠蓝色加粗数字体现；底部留白减半（bottom 8→4，窗口 348→328 / 394→374）；截图确认标题卡片完整
- IP 前三位活动式：Saved 增加 sideNetPrefix(默认192.168.2)，IP 行前三位改可编辑下划线框(prefixBinding)；改前缀时自动同步网关为「前缀.2」(末位固定2)；buildCommand 增 prefix 参数并用它拼 IP；加 isValidNetPrefix 校验；旧配置缺字段回退默认。harness 验证默认/改前缀/非法/旧配置均正确
- 顶部留白对称：top 18→40、窗口 344→350 / 390→396，截图测量上下留白均 29px 对称

### 迭代 v16（演员表对齐 + 去留白）
- 主路由「无需填写，地址由主路由分配」行删除
- 卡片高度 218→175、窗口 384→340（出错 430→386），减少下方留白
- 旁路由三行改为演员表式对齐：标签（IP/网关/DNS）固定宽 30 右对齐、值左对齐、整组 `.frame(maxWidth:.infinity, alignment:.center)` 在卡片内居中
- 截图确认：标签右对齐成一列、值左对齐成一列、整组居中；IP 前缀仍随网关动态；未实际改网络

### 迭代 v17（IP 行字号统一 + 48 不反白）
- 旁路由 IP 行三行（IP/网关/DNS）字号统一为 13pt（prefix 12→13、点号 12→13、末位去 bold 改 13 常规、网关/DNS 显式 13），prefix 框宽 72→78
- 48 末位取消自动聚焦反白：去掉 onAppear 与窗口激活通知里的 editField=.octet，改为 editField=nil + window.makeFirstResponder(window)；prefix 也纳入 EditField 焦点管理避免被系统默认选中；48 保留 .accentColor 蓝色常规字重
- 编译签名并截图确认：IP 行整体居中、三行字号一致、48 蓝色文字不反白、前三位不再被默认选中；未实际改网络

### 迭代 v18（IP 行三值对齐 + 两下划线统一）
- 根因：三行所在 VStack 未设 alignment（默认 center），各行按自身宽度居中；IP 行因含箭头最宽，导致网关/DNS 行的值相对 IP 行整体右移、三列值没对齐
- 修复：VStack 改 `alignment: .leading`，三个标签统一 `frame(width: 34, alignment: .trailing)`，值全部从同一 x 起；外层 `.frame(maxWidth:.infinity, alignment:.center)` 让整组在卡片居中
- IP 行两处下划线统一：prefix 框加 `height:20`（原本只有 width），与 octet 框 height:20 一致，overlay 均 1pt bottom；两处字号均 13pt；对齐成 `aaa / bb` 演员表式
- 编译签名并放大截图确认：IP/网关/DNS 三值左端对齐、两下划线齐平、48 蓝色不反白；未实际改网络

### 迭代 v19（修复网关联动 + 末位焦点）
- 问题1「先填网关 IP 前三位不联动」：gatewayBinding 原先只过滤字符，未反向同步前缀（ipPrefix(from:) 定义了却没用）→ 在 setter 里 `if isValidIPv4(g) { saved.sideNetPrefix = ipPrefix(from: g) }`，网关填完整才联动（未填完/非法保持原值，避免逐字输入时抖动）
- 问题2「打开焦点不在 48」：v17 为消除反白把焦点改成 editField=nil + makeFirstResponder(window) 彻底清空 → 改为新增 focusOctet()：editField=.octet 聚焦 + 延迟 0.08s 取 NSApp.keyWindow?.firstResponder as? NSTextView 调 setSelectedRange 到末尾(length 0)，光标落在 48 后可键入但不选中、不反白；onAppear 与 didBecomeKey 均调用
- harness 验证联动：10.0.5.1→前缀 10.0.5、172.16.4.9→172.16.4、非法/残缺保持原值，均正确
- 修正 state.json 遗留脏数据 sideNetPrefix=10.10.3 → 192.168.2（与网关一致）
- 编译签名并截图确认：48 后有光标竖线、蓝色不反白、前缀与网关网段一致；未实际改网络

### 迭代 v20（48 反白可直接输入 + 两处加子网掩码）
- 问题「48 定位正确但不能直接输入、需先删 48」：v19 把光标移到末尾(length 0)不选文字，输入变成追加 → 改 focusOctet 用 setSelectedRange(0..<length) 全选反白，输入数字直接替换
- 子网掩码加到两处：
  1) 当前网卡信息区 HStack 增 infoItem("子网掩码", current.mask)，spacing 14→10，5 项排布协调（current.mask 早已在 currentConfig 解析但未显示）
  2) 旁路由卡片增第 4 行「掩码」输入框（默认 255.255.255.0，字符过滤、下划线样式一致）
- 掩码纳入实际命令：Saved 增 sideMask(默认 NET_MASK，CodingKeys/init(from:)/load 校验兼容旧配置)；buildCommand 增 mask 参数并校验 isValidIPv4、setmanual 用 mask 替代 NET_MASK；apply 传 mask 并更新错误提示；EditField 增 .mask
- 布局：卡片 175→200、窗口 350→375 / 396→421（容纳新增一行，底部留白不变）
- harness 验证：默认掩码命令用 255.255.255.0、自定义 255.255.0.0 生效、非法掩码返 nil、主路由不受影响，均正确
- 更新 state.json 补 sideMask；编译签名截图确认：48 反白、网卡区 5 项、旁路由 4 行掩码、两卡等高；未实际改网络

### 迭代 v21（掩码移到第二行 + 网卡信息按 macOS 规范）
- 旁路由卡片行序 IP/网关/DNS/掩码 → IP/掩码/网关/DNS（掩码移到第二行）
- 网卡显示信息按用户给的 macOS 网络设置截图重做：从横向 5 列（模式/IP地址/子网掩码/网关/DNS）改为纵向 4 行「标签：值」，措辞用规范说法——IP 地址、子网掩码、路由器(原网关)、DNS 服务器(原DNS)，标签右对齐带全角冒号、值左对齐(infoItem 改 HStack firstTextBaseline：标签宽72右对齐+值宽170左对齐)；去掉「模式」项
- 整组先做右对齐导致贴边+左空白过多，改回左对齐更贴合截图
- 编译签名截图确认：网卡区 4 行标签带冒号按 macOS 表述、旁路由掩码在第二行、48 仍反白；未实际改网络

### 迭代 v22（网卡信息恢复一行 + 措辞规范）
- 用户否定竖行（太占空间）→ 网卡信息区恢复 v20 的一行 5 列（模式/IP地址/子网掩码/路由器/DNS服务器），每列标签在上值在下，infoItem 恢复 VStack 样式、标签带冒号
- 措辞按 macOS 规范：网关→路由器、DNS→DNS 服务器（网卡区与旁路由卡片均改）
- 旁路由 4 行标签改规范说法：IP→IP 地址、掩码→子网掩码、网关→路由器、DNS→DNS 服务器；标签列宽 34→68 容纳长标签，保持右对齐成列、值左对齐、整组居中
- 编译签名截图确认：网卡区一行 5 列规范标签、旁路由 4 行规范标签、48 仍反白；未实际改网络

### 迭代 v23（模式措辞 + 冒号 + 白底蓝字）
- 模式措辞：currentConfig 里 manual 分支「固定 IP」→「自定义 IP」；临时把 preferredService 切到 Wi-Fi（当前 Manual Configuration）截图确认显示「自定义 IP」，随后恢复 Ethernet
- 旁路由卡片 4 行标签全部加全角冒号（IP 地址：/子网掩码：/路由器：/DNS 服务器：），标签列宽 68→84 容纳加长后的文本，保持右对齐成列、值左对齐、整组居中
- 末位改白底蓝字不反白：SwiftUI 的 `_SystemTextFieldFieldEditor` 忽略 selectedTextAttributes（试过 backgroundColor/foregroundColor 与 cell 改色均无效，NSTextView/NSTextFieldCell 也无 selectionColor API）→ focusOctet 改为 setSelectedRange(末尾, length 0) 显示蓝色普通文字；新增 OctetFocusState + NSEvent.addLocalMonitorForEvents(.keyDown)：末位聚焦且首次键入数字时清空编辑器原值再放行按键，兼容“直接输入即替换”，无需先删除；onDisappear 移除 monitor
- 辅助功能权限仍拒绝 osascript 模拟按键，替换逻辑靠代码路径确认；编译签名截图确认末位为白底蓝字、标签冒号齐全；未实际改网络

### 迭代 v24（绿色状态按实测配置统一）
- 用户场景：手动把 Wi-Fi 改成 192.168.2.53 后重启 App，下拉默认仍是以太网，但旁路由卡却显示「使用中」绿色——徽标来自持久化的 saved.active，与当前显示网卡的实际配置脱节
- 新增 matchesSideConfig(_:)：模式为「自定义 IP」且 IP/掩码/路由器/DNS 四项与旁路由输入完全一致才判定匹配（4 项全比对，避免仅 IP 相同就变绿）
- 「使用中」改由 shownActive 决定：匹配自定义→旁路由卡；DHCP 自动→主路由卡；都识别不出才回退 saved.active
- 当前网卡信息卡后 4 项（IP/掩码/路由器/DNS）加 highlight 参数，匹配自定义时值文字变绿（模式项保持默认色）
- refresh() 启动时（service 为空）优先自动选中与自定义配置一致的网卡，解决「默认显示以太网看不到绿色」；用户手动切换后再点刷新不会被覆盖（仅在 service 为空时自动匹配）
- 网卡选项顺序来自 networksetup -listnetworkserviceorder 的系统顺序，不是字母排序（Ethernet 恰好在前）
- 正例截图：Wi-Fi(en1) 自动选中、后 4 项全绿、旁路由卡「使用中」绿；反例（临时把末位改 49）截图：以太网 DHCP、主路由卡绿、信息全默认色；随后恢复 state.json 原值并重编译重启；未实际改网络

### 迭代 v25（DHCP 也绿 + 恢复末位反白）
- 用户问「DHCP 有线网卡时 4 行没变绿，有必要也绿吗」→ 回答有必要：绿色语义统一为「当前网卡配置已被识别为使用中的模式」，新增 currentConfigMatchesShown = 匹配自定义 || mode == DHCP 自动，infoItem 的 highlight 改用它；两种模式的徽标与 4 项信息现在同步变绿
- 用户反馈「打开后 48 处反白失效」→ v23 为白底蓝字引入的 OctetFocusState + NSEvent 本地按键监听整体移除，focusOctet 恢复 setSelectedRange(0..<length) 全选反白；全选本身就支持直接键入替换，不再需要按键监听
- 现状：Wi-Fi 已被用户改成 DHCP（192.168.101.170），启动自动匹配不到自定义配置，按 preferredService 回落到 Ethernet，主路由卡绿且 4 项信息绿；末位 53 呈蓝色反白可直接输入；编译签名截图确认，未实际改网络

### 迭代 v26（白底蓝字 + 绿色判定放宽 + 模式蓝色）
- 用户澄清「48 处反白要求是白底蓝色」→ 再恢复 v23 方案：focusOctet 把光标移到末尾不选中（蓝色普通文字、白底），OctetFocusState + NSEvent.addLocalMonitorForEvents(.keyDown) 在首次键入数字时清空原值，保持直接输入替换；移除全选逻辑
- 用户反馈「关闭再打开信息不再绿色」→ 根因是绿色要求 4 项与旁路由输入完全一致，重开时若网卡是手动 IP 但与卡片值有差异就丢绿；放宽为只要识别出模式（DHCP 自动 / 自定义 IP）就绿，shownActive 同样按实测模式决定徽标；匹配判定不再影响绿色，只用于启动自动选网卡
- 另修复：preferredService 此前只读不写，用户切换网卡后重启不会保留 → onChange(of: service) 里写回 saved.preferredService
- 模式值颜色：用户问是否改红色，判断红色有错误含义不宜用，改为强调色蓝（.accentColor），与按钮/图标/末位蓝字呼应；其余 4 项仍按状态绿/默认灰
- 截图验证：重开后绿色保持；临时把 sideOctet 改 45 造成与 Wi-Fi IP 44 不完全匹配时仍能识别模式、信息全绿、旁路由徽标绿；恢复 state.json 原值（sideOctet=44, preferredService=Wi-Fi）并重启；未实际改网络

### 迭代 v27（末位真选中白底蓝字 + 模式双色）
- 用户反馈：光标闪烁让人以为要先删除才能输入 → 根因是之前用「光标在末尾 + 本地按键监听模拟替换」并非真选中；改为自定义 NSTextView（OctetField/NSViewRepresentable）替代 SwiftUI TextField：
  - `selectedTextAttributes = [.backgroundColor: .white, .foregroundColor: .controlAccentColor]`；focusOctet 里 `makeFirstResponder` + `setSelectedRange(0..<length)` 真实全选 → 无光标闪烁、输入即替换
  - NSTextViewDelegate 的 shouldChangeTextIn 过滤非数字/限 3 位并回写 binding
  - 调试日志确认 `editor=OctetTextEditor first=... selected=0,2`；截图放大确认白底蓝字、无反白蓝块；调试代码已移除
  - SwiftUI 的 `_SystemTextFieldFieldEditor` 忽略 selectedTextAttributes，所以必须自建 NSTextView；SDK 里 NSTextView 无 drawSelection(in:)/selectionColor API（responds 探测均为 false）
- 模式值双色：DHCP 自动用橙色（比纯黄在浅色背景可读）、自定义 IP 用强调蓝；infoItem 增 valueColor 参数
- 编译签名截图确认：模式「DHCP 自动」橙、4 项信息绿、末位白底蓝字；未实际改网络

### 迭代 v28（双击反白 + macOS 模式措辞 + 免密切换）
- 末位双击反白：OctetTextEditor 重写 mouseDown，clickCount>=2 时 setSelectedRange 全选；selectedTextAttributes 背景从纯白（不可见）改 controlAccentColor 0.18 浅蓝，蓝字不变，双击可见反白且输入即替换
- 模式措辞按 macOS：currentConfig manual→「手动」、dhcp→「使用 DHCP」；matchesSideConfig/currentConfigMatchesShown/modeColor/shownActive 全部同步新措辞；卡片副标题改为「使用 DHCP 自动获取 IP、网关与 DNS 地址」「手动设置 IP、网关与 DNS 地址」
- 免密切换：新增 buildSteps() 生成 [[String]] 参数供 runSudo() 用 `/usr/bin/sudo -n /usr/sbin/networksetup` 静默执行（配好规则后不弹密码）；apply 先试 sudo -n，失败回退原 osascript administrator 密码框；界面网卡卡 label 区加「免密」按钮（setupNopasswd 写 /etc/sudoers.d/netswitch 规则 `<user> ALL=(root) NOPASSWD: /usr/sbin/networksetup`，visudo -cf 校验，仅一次管理员密码），checkNopasswd 用 sudo -n listnetworkserviceorder 探测并显示绿勾「免密」
- visudo -cf 规则语法验证通过；编译签名截图确认：模式「手动」蓝、4 项绿、卡片副标题新措辞、48 浅蓝底蓝字、免密按钮就位；当前 sudo -n 仍 NEEDS_PASSWORD（规则未安装，需用户点按钮）；未实际改网络

### 迭代 v29（末位蓝底白字 + 免密改开关）
- 用户反馈浅蓝底蓝字不如之前好看 → selectedTextAttributes 改回经典反白：backgroundColor=.controlAccentColor（实蓝）、foregroundColor=.white；双击全选仍有效（OctetTextEditor.mouseDown clickCount>=2）
- 免密从按钮改成开关式 Toggle：网卡卡 label 区用 `Toggle(isOn: Binding(get:nopasswdReady, set:setNopasswd))`，.toggleStyle(.switch)、.controlSize(.mini)、key 图标+「免密」文字；开启灵活、可随时关闭
- setNopasswd(_ enable: Bool) 统一处理：enable 写 /etc/sudoers.d/netswitch 规则并 visudo -cf 校验，disable 则 rm -f 删除规则；两者均走 osascript administrator 一次密码；失败时 checkNopasswd() 复位开关
- 截图确认：末位（当前 53）蓝底白字、免密开关呈开启态（用户已启用，sudoers.d/netswitch 文件已存在且 49 字节）；命令行 sudo -n 显示 operation not permitted 是沙箱限制，App 内无沙箱故开关状态正确；未实际改网络

### 迭代 v30（修复免密开关关闭报错）
- 用户反馈关闭开关报错 `0:101: execution error: Brokered program policy check unavailable (13)`（来自 osascript 授权 broker，非 shell 命令本身）
- 根因：v29 关闭时也要 osascript `do shell script ... with administrator privileges` 去 rm root 拥有的规则文件，授权 broker 不稳定导致失败
- 重构：Saved 增 nopasswdEnabled(Bool) 持久化开关偏好；开关绑定 saved.nopasswdEnabled；关闭仅置 false（不发任何授权请求、不改规则文件，瞬时生效、切换回退密码框）；开启时若 sudoRuleInstalled 直接置 true，否则写规则一次（保留 osascript）
- apply() 的 sudo -n 分支加 `saved.nopasswdEnabled &&` 前置条件，确保关闭后切换真正走密码框
- checkNopasswd() 改只探测 sudoRuleInstalled，规则被外部移除时自动关开关；抽 canSudoNetworksetup() 复用探测
- state.json 补 nopasswdEnabled=true 保留用户原开启态；编译签名重启截图确认开关正常显示、无报错；osascript 点击开关受辅助功能权限限制未能脚本实测，但关闭分支已无任何授权调用，错误路径被消除；未实际改网络

### 迭代 v31（免密开关真删规则 + 重设 Dock 图标）
- 用户反馈 v30 的「关闭仅改偏好」形同虚设：规则文件仍在、开关关了系统仍免密 → 恢复真实删除
- setNopasswd 重写：开启写规则（规则内容扩展到同时允许 `/bin/rm -f /etc/sudoers.d/netswitch` 以便后续静默自删，visudo -cf 验证通过）；关闭先试 `sudo -n /bin/rm -f` 静默删除，失败再回退 osascript 授权删除且遇 Brokered 错误重试一次；最终以 canSudoNetworksetup() 实测为准，成功才提交开关状态，失败时开关复位到规则真实状态（规则在=开、不在=关），避免显示假状态
- 新增通用 runSudoTool(tool,args) 供非 networksetup 命令免密调用
- Dock 图标重设：Python/PIL+numpy 生成 1024 渐变紫蓝圆角方 + 白色地球经纬线 + 底部两节点弧线（呼应标题栏 🌐 与主旁路由拓扑），iconutil 生成多尺寸 icns 写入 AppIcon.icns；lsregister -f + killall Dock 后截图确认 Dock 显示新图标
- 编译签名重启截图确认：新图标生效、窗口标题栏与 Dock 图标一致；未实际改网络

### 迭代 v32（切换前判重，避免无变化却报失败）
- 用户反馈：点「切换」但配置未变时仍弹授权框，取消后误报「失败」→ 应先判断要素是否已一致
- apply() 开头先 refreshInfo() 取最新配置再判重：旁路由用 matchesSideConfig（模式=手动且 IP/掩码/路由器/DNS 四项完全一致），主路由用 current.mode == "使用 DHCP"；已一致则设「当前已是...无需切换」并直接 return，不执行任何 sudo/osascript
- messageView 加第三种中性提示样式：非「成功」「失败」前缀用 info.circle.fill + 强调色（此前一律按失败显橙色警告）
- 因辅助功能权限无法脚本点击，改用临时测试构建在 onAppear 自动触发 apply(1) 验证：截图确认显示蓝色「当前已是主路由 DHCP 模式，无需切换」、未弹密码框；测试副本已清理，正式 App 重新编译签名重启，未实际改网络

### 迭代 v33（免密开关记住退出前状态）
- 用户反馈：免密开着时退出 App 再打开变回关闭 → 根因是 checkNopasswd() 启动探测 sudo -n 失败（沙箱下必为 operation not permitted）时把 saved.nopasswdEnabled 清零并写回
- checkNopasswd() 改为只更新内部 sudoRuleInstalled 参考值，不再改写用户保存的开关状态
- setNopasswd() 开头判定改为 `enable == saved.nopasswdEnabled` 直接返回；开启成功以授权命令结果 r.ok 为准（install+visudo 已校验），关闭成功以 rm/授权删除结果为准（探测确认不免密时也视为已关，不需弹密码）；失败保持点击前状态，不再用探测值复位
- 验证：state.json 置 nopasswdEnabled=true 后重启 App，状态仍为 true、截图开关保持蓝色开启；编译签名重启正式 App 完成；未实际改网络

### 迭代 v34（Dock 图标换成通用简洁款）
- 用户反馈 v31 自制渐变地球+弧线图标太丑，要求换一款通用简洁的图标
- 选型：Lucide 开源图标库 `arrow-left-right`（ISC 许可，可自由商用/修改），语义即「切换/双向」，通用且小尺寸辨识度高；放弃地球、节点等复杂元素
- 重做：`tools/icon/render_icon.swift` 用 CoreGraphics 矢量绘制（非 PIL 位图），1024 画布按 macOS 标准网格 824×824、圆角 185 的圆角方，蓝色三段对角渐变（#4FA8FF→#2563EB→#1A46C9）+ 顶部柔光 + 内描边高光 + 投影；白色双箭头居中占底块 56%，线宽 2.35（比线性图标 2.0 略粗适配 Dock），带轻微投影
- 10 个尺寸（16–1024）全部由矢量按目标像素直接渲染，避免缩放发虚；`iconutil -c icns` 生成 AppIcon.icns 写回 NetSwitch.app，`codesign --force --deep --sign -` 重新 ad-hoc 签名，`lsregister -f` + `killall Dock` 刷新缓存
- 验证：截图确认 Dock 中显示蓝底白色左右箭头图标，与相邻系统图标体量一致；16/32/64px 放大检查双箭头仍可辨认；App 启动正常，未实际改网络
- 备份：旧图标留存在工作目录 `iconwork/AppIcon.old.icns`（未放进交付包）

### 迭代 v35（图标加网络节点 + 修 macOS 26 留白失衡 + 修正绿色判定）
- 图标：保留左右双向箭头，新增左右两个白色圆点作为网络节点（上箭头指向左节点、下箭头指向右节点，语义=两个网络节点间双向切换）；节点半径 62、圆心距箭头尖端 96、箭头边长占比 0.46→图形整体居中。试过四角电路走线 / 左右端口框 / 网格底纹等变体，端口框小尺寸偏挤、走线与底纹 Dock 里几乎看不见，最终选节点方案
- 问题1「macOS 26 上下留白失衡」根因：macOS 26 上 WindowGroup 不再按 `.frame(width:600,height:...)` 定初始窗口，而是给出默认 900×450（minSize 600×407、resizable），600 宽内容被居中 → 上下各多 ~37.5pt，叠加内容 padding 后上重下轻；macOS 12 初始窗口直接是内容尺寸所以平衡
  - 尝试 `.windowResizability(.contentSize)`（实测窗口 600×407、提示消息时 600×453，效果正确），但 SceneBuilder 不支持 `if #available` 且该 API 需 macOS 13+，会丢掉 macOS 12 兼容
  - 最终方案：ContentView 扩展 `fitWindowToContent(animated:)`，`guard #available(macOS 13.0, *)` 后在 onAppear 按「内容高度 375/421 + 标题栏高度（frame.height - contentLayoutRect.height，26 上为 32）」显式 setFrame 并去掉 .resizable；提示消息出现/消失时 onChange(of: message.isEmpty) 动画伸缩。macOS 12 不进该分支，行为不变
  - 验证：macOS 26 首次启动窗口 600×407（标题顶距约 25.5pt、卡片底距约 19pt），临时副本注入消息后 600×453 排布正常
  - 另将 build.sh 改为 `-target "${ARCH}-apple-macos12.0"`：本机 SDK 26 默认会产出 minos 26 二进制，加 -target 后 minos 保持 12.0，兼容旧系统
- 问题2「本机 .53 与旁路由卡片 .48 不一致却 4 项全绿」根因：v26 把 `currentConfigMatchesShown` 放宽成"只要识别出模式（DHCP/手动）就绿"，`shownActive` 也是手动即判旁路由"使用中"，与具体数值脱节
  - 改回逐项比对：新增 `sideMatchDetails` 返回 IP/掩码/路由器/DNS 四项各自是否与旁路由卡片一致；`infoColor` 手动模式下一致绿、不一致橙（DHCP 仍全绿，模式项保持蓝/橙）；悬停不一致项提示「与旁路由卡片不一致：当前 x，卡片设定 y」
  - `shownActive`：DHCP→主路由；手动且四项全等→旁路由；手动但不一致→-1（两卡都不标"使用中"）；模式为空才回退 saved.active；apply 判重仍用严格 matchesSideConfig 不变
  - 验证：本机 Ethernet 手动 192.168.2.53、卡片 48 → 截图显示 IP 橙色、掩码/路由器/DNS 绿色、无"使用中"徽标；未实际改网络

### 迭代 v36（不一致改红色 + 网卡下拉恢复通栏长条 + 标题栏用 App 图标）
- 颜色语义：`infoColor` 手动模式下不一致项由橙改红（.red），橙色只保留给「使用 DHCP」模式，避免两种含义撞色；README 同步
- 网卡下拉：macOS 26 的 SwiftUI `Picker` 渲染成小胶囊（宽约 220pt），不再是 macOS 12 的全宽长条
  - 先试 SwiftUI `Menu` 自绘：`.menuStyle(.borderlessButton)` 会丢掉自定义背景且文字居中、箭头跑到左边，不成
  - 最终新增 `ServicePicker`（NSViewRepresentable 包 NSPopUpButton，low hugging 横向拉伸），在 600 宽布局里恢复「左文字 + 右上下箭头」的通栏长条；选择变更通过 Binding 回写 service，原有 preferredService 保存/refreshInfo 逻辑不变
- 标题图标：header 里 `Image(systemName:"network")` 换成 `Image(nsImage: NSImage(named: NSImage.applicationIconName))`，resizable + 36×36，与 Dock 图标一致
- 验证：截图确认标题左侧为蓝底双节点箭头 App 图标、网卡下拉为通栏长条；临时把 state.json 的 sideOctet 改为 49 重启截图确认 IP 192.168.2.48 显示为红色且无「使用中」徽标，随后还原 state.json（48、免密开启）并重启；未改网络配置

### 迭代 v37（网卡下拉加有线/无线图标 + 整体放大字号）
- 需求：下拉里的网卡项左侧加图标区分有线/无线；核查 Tahoe 下字号是否偏小；解释刷新按钮
- 图标：`NetService.isWireless` 按 port/name 关键字（wi-fi / wifi / airport / wlan / wireless / 无线）判断；`ServicePicker` 给每个 NSMenuItem 设 image：无线用 `wifi`（缺失退回 `antenna.radiowaves.left.and.right`），有线用 `cable.connector`（本机实测 `ethernet` 符号不存在；缺失退回 `network`），SymbolConfiguration(pointSize: 13, weight: .medium)；下拉字号 13→14、高度 28→30
- 字号核查（本机 macOS 26.7.3 实测）：NSFont/SwiftUI 的 caption、caption2 仍为 10pt（caption2 Medium）、footnote 10、subheadline 11、body/headline 13，与 HIG 及 Monterey 相同，Tahoe 并没有缩小系统文本样式；偏小的真实原因是 App 自身大量用 10–11pt（标签 caption2、值 11pt），且本机为 27 寸 LG UltraFine 5K（looks like 2560×1440，约 218 PPI），同样 pt 在 13 寸 MacBook Pro 15,2（looks like 1440×900/1680×1050）上物理尺寸大约 1.5 倍，所以回到 Monterey 笔记本「貌似正常」
- 调整：标题 18→19、副标题 10→11、免密 10→11、下拉 13→14、信息标签 10→11、信息值 11→12、卡片标题 13→15 semibold、副说明 10→11、使用中徽标 10→11、字段标签 10→11、切换按钮 13→14 semibold、提示消息 10→12、未检测到网卡 10→12；卡片高 200→214
- 窗口高度重新按 SwiftUI 理想内容高度校准：临时去掉固定 frame 实测内容高度 435，最终取 431（空提示）/ 476（有提示），顶部 padding 40→36；本机实测窗口 600×463（标题顶距 39pt、卡片底距 35.5pt），临时副本注入提示消息后 600×508 排版正常
- 刷新按钮 help 文案补充为「重新扫描网卡并立即读取当前配置（配置本身每 5 秒自动刷新一次）」；功能未改
- 验证：独立小窗口弹出 NSMenu 截图确认 Ethernet 项为插头图标、Wi-Fi 项为波纹图标；正式 App 截图确认下拉与整体字号；未改网络配置（state.json 中用户已把旁路由末位改为 53）

### 迭代 v38（自绘 PCIe 有线网卡图标 + 4:3 比例 + 主题切换）
- 有线图标：`cable.connector` 插头不像网卡，改为 `ServicePicker.pcieNICIcon()` 用 CoreGraphics/NSBezierPath 自绘 PCIe 网卡（19×15.2 模板图，20×16 坐标系：左侧挡板、卡身、evenOdd 挖出台阶状 RJ45 网口与两颗指示灯、底部金手指），`isTemplate = true` 随菜单文字在浅色/深色下自动反色；无线仍用系统 `wifi` 符号（缺失退回 `antenna.radiowaves.left.and.right`）
- 4:3 比例：窗口 600×450（内容布局高 418 + 标题栏 32）。为此 VStack 间距 12→10、顶部 padding 36→30、底部 4→1；卡片高度 214 保持，但需注意 600×450 时内容刚好填满
  - 排障：macOS 26 会按 SwiftUI 内容固有高度/窗口记忆把窗口撑回 463×600；且 `fitWindowToContent` 若在插入 `.fullSizeContentView` 之前执行，测到的 chrome 为 45 而不是 32。改为在 onAppear 的 0.15s 块里先设置标题栏样式再校准，并在 +0.3s 补校一次；`guard` 去掉 `isVisible` 条件（改为找带 `.titled` 的窗口），避免启动早期窗口未就绪时跳过校准
  - 实测：600×450（比例 1.3333），标题顶距 33pt、卡片底距 32.5pt；提示消息时 600×495 排版正常
- 主题切换：`Saved` 增加 `theme`（system/light/dark，缺省与非法值回落 system）；ContentView `.preferredColorScheme(themeScheme)`；header 改 ZStack：标题图标居中、右侧 `themePicker` 三枚图标按钮（circle.lefthalf.filled / sun.max / moon），选中蓝底白图标，带 help 与 accessibilityLabel
- 验证：深色模式截图确认窗口背景、GroupBox、NSPopUpButton（含白色模板 PCIe 图标）、卡片、输入框下划线、主题控件均正常；浅色截图确认 4:3 与图标；测试时临时改 state.json 的 theme=dark，随后已还原为原状态（末位 53、active 0、免密开启、无 theme 字段即跟随系统）

### 迭代 v39（网卡图标改 Tahoe 风格 + 主题控件对齐 + 修主题切换显示异常）
- 图标：用户提供 Tahoe 系统设置「网络」截图，要求有线/无线改用系统同款样式。采样截图色值后自绘 `ServicePicker.tileIcon(wireless:)`（20×20 画布，方块 18×18、圆角 4.6）：无线 = 蓝底渐变 #66AAFA→#3C86F6（0.66 处到 #3A84F5）+ 白色 `wifi` 符号（pointSize 13、bold、paletteColors 白，宽 11.6，缺失时手绘弧线兜底）；有线 = 灰底渐变 #B1B2B6→#8E8E93→#8C8C91 + 白色 `<•••>`（左右尖括号线宽 1.05 圆头 + 三圆点 r0.72、间距 2.75）；顶部柔光；彩色图非模板图，深色菜单同样蓝/灰底白符号。删除旧 `pcieNICIcon()` 与 `cable.connector`
  - 验证：独立小窗口 `popuptest2` 在浅/深外观下弹出 NSMenu 截图，Ethernet 为灰底 `<•••>`、Wi‑Fi 为蓝底波纹，与系统截图一致
- 主题控件对齐：`themePicker` 加 `.padding(.trailing, THEME_PICKER_TRAILING_PAD=11)`；实测主题控件 bbox x=482.5..569pt，「免密」钥匙图标最左像素 x=482.5pt，左边缘对齐
- 主题切换异常：截图表现为窗口背景变浅、卡片仍是深色、`primary/secondary` 文字消失（白字画在白底上）。根因：`.preferredColorScheme` 从 dark 切回 nil 时 SwiftUI 局部仍按深色解析 NSColor 语义色
  - 修复：移除 `.preferredColorScheme(themeScheme)` 与 `themeScheme`；新增全局 `applyAppTheme(_:)` 直接设 `NSApp.appearance`（light→aqua / dark→darkAqua / system→nil）并同步各 titled 窗口 appearance；`NetSwitchApp.init()` 启动即应用（避免首帧闪烁），ContentView `.onAppear` 与 `.onChange(of: saved.theme)` 再次调用
  - 验证：临时副本注入 `saved.theme` 定时切换，dark→system 截图全浅色正常；连续 system→dark→light→system→dark 四帧截图均一致（背景/卡片/文字/下拉/开关同步换色），每次切换状态正常持久化
- 测试用 state.json 已还原为消息前的原始内容（末位 53、theme dark、免密开启等），未改任何网络配置

### 迭代 v40（主题控件与下一行左右齐平）
- 需求：主题控件不只左对齐钥匙图标，右边也要与下一行刷新按钮上下对齐
- 实测（2x 截图，600pt 宽）：下一行钥匙图标最左像素 x=965px（482.5pt），刷新按钮 arrow.clockwise 最右像素 x=1157px（右沿 579pt）；旧主题控件描边为 965..1139px（482.5..569.5pt），右边短 9.5pt
- 改动：`THEME_BUTTON_WIDTH=29`（原 26，三枚按钮各自 +3pt）、`THEME_PICKER_WIDTH=95.5`（按钮组 3×29+2×2 间距+2×2 内边距=95，靠左留 0.5pt 补齐小数，图标仍落在整数 pt 保持锐利）、`THEME_PICKER_TRAILING_PAD=1.5`（原 11），控件框 x=483..578.5pt，1pt 描边外沿 482.5..579pt
- 验证：浅色与深色截图均实测主题控件描边 x=965..1157px，钥匙图标最左 965px、刷新图标最右 1157px，三者像素级对齐；选中蓝胶囊宽 58px（29pt）仍为整数像素；深色测试后已还原 state.json（theme=system）并重启

### 迭代 v41（「当前网卡」标题放大到与「主路由」同规格）
- 需求：「当前网卡」字号偏小，与下方「主路由」卡片标题一致
- 改动：`interfaceCard` 的 `Label("当前网卡", systemImage: "network")` 加 `.font(.system(size: 15, weight: .semibold))`（原为默认 13pt regular），地球图标随字体同比放大
- 布局回补：标题行高约 +1.5pt，顶部 `padding(.top)` 30→28.5，使内容仍落在 418pt 内容高内；实测 600×450 窗口底部留白 32.5→31.5pt，无裁切；临时副本注入提示消息实测 600×495 下提示行与底边距正常（随后删除临时副本）
- 验证：浅色/深色截图确认「当前网卡」与「主路由 / 旁路由」标题大小、字重一致，主题控件与钥匙/刷新仍保持 v40 的左右齐平；state.json 已还原为 theme=system 并重启正式版

### 迭代 v42（底部操作提示按时自动收起）
- 需求：底部提示行显示后一直留在窗口里，询问是否需要延时消除
- 方案：成功 / 普通提示（「无需切换」等）5 秒后自动消失，窗口高度按既有 `onChange(of: message.isEmpty)` 动画弹回 450；失败提示（`失败：` 开头）不自动消失，保留到下一次操作，便于阅读原因或选中复制文字；空字符串立即清空
- 实现：新增 `@State messageDismissItem: DispatchWorkItem?` 与 `showMessage(_:)`（所有 `message = …` 赋值点统一改走它）；新提示先 cancel 旧任务、并用 `if message == text` 防止旧定时器误清后续新提示；`.onDisappear` 取消待执行任务；新增常量 `MESSAGE_AUTO_DISMISS_SECONDS = 5`
- 验证（临时副本注入 `showMessage`）：普通提示 t=2.2s 窗口 600×495、t=7.7s 回到 600×450；失败提示 t=8.5s 仍为 495 且底部橙色文字保留；t=0.6s 普通提示 + t=2.6s 成功提示，t=6.2s 仍显示后一条（旧定时器未误清）、t=8.5s 弹回 450。临时副本已删除，state.json 未改动（用户已把末位改为 53）

### 迭代 v43（提示行改页脚原位淡入淡出 + 「使用中」与模式同色 + 版本/作者/邮箱）
- 需求：提示行自动消失时整个界面“跳一下”，询问是否改弹出窗口；模式取值与卡片「使用中」是否统一颜色；加上版本、作者 jjqper、邮箱 jjqper@gmail.com
- 提示行不跳：不采用独立弹出窗口（多一个浮动窗口要管层级/焦点/主题，收益不大）。根因是窗口随提示 450↔495 伸缩，改为**窗口固定 600×450**，把提示放进窗口底部原本空着的 32pt 留白带做常驻页脚（左侧提示 + 右侧署名，高 18pt，`offset(y: 428.5)` 画在主体 418pt 之外，不参与布局）：提示出现/消失只做 `.opacity` 淡入淡出（0.25s easeInOut）；页脚提示改单行（`lineLimit(1)` + tail 截断，`.help` 悬停看全文，保留 `textSelection`），去掉原来的圆角底色块
  - 排障：先把外层 `.frame(height: 450)` 并放页脚进 VStack，窗口变成 600×482（WindowGroup 实际是「视图高 + 32 标题栏」）；改回主体 `.frame(height: 418)` + ZStack 内 offset 画页脚后窗口回到 600×450，页脚正常显示在底部留白带
  - 移除 `.onChange(of: message.isEmpty) { fitWindowToContent(animated: true) }`；`fitWindowToContent` 固定按 418+chrome 校准（保留 animated 参数以少改调用点）
- 颜色统一：「使用中」徽标由绿色改为与信息区「模式」同色——`mode == 1 ? .orange : .accentColor`（主路由=使用 DHCP 橙，旁路由=手动 蓝，底色同色 14% 透明度）；绿/红继续专用于配置一致/不一致
- 署名：页脚右侧 `v1.0 · 作者：jjqper · 邮箱：jjqper@gmail.com`（10.5pt 次要色，可选中，悬停显示完整信息）；`Info.plist` 增加 `CFBundleGetInfoString` 与 `NSHumanReadableCopyright`（作者 + 邮箱）；README 顶部补充版本/作者/邮箱
- 验证（2x 截图）：窗口始终 600×450；注入成功提示 t=2.2s 页脚左侧绿色「成功：Ethernet 已切换到…」+ 右侧署名同排，t=7.7s 提示淡出、窗口高度不变；注入超长失败提示显示橙色单行截断、署名仍右对齐不重叠且 5s 后仍在；深色主题下页脚署名可读、旁路由「使用中」徽标为蓝色与「手动」一致；模拟 active=1 因「使用中」以实测配置为准未改变归属（逻辑未强测橙色态，代码为三元色）
- 临时副本已删除；state.json 保持用户当前值（末位 53、theme=system、active=0），未改网络

### 迭代 v44（去掉右下角署名 + 标准“关于”面板 + 提炼开源工程）
- 去掉窗口右下角「v1.0 · 作者 · 邮箱」署名（用户反馈为败笔）：删除 `creditView`，页脚只保留左侧操作提示（提示淡入淡出与窗口固定 450 不变）
- 「关于」面板：`NetSwitchApp` 场景加 `.commands { CommandGroup(replacing: .appInfo) { Button("关于 NetSwitch") { showAboutPanel() } } }`；`showAboutPanel()` 调 `NSApp.orderFrontStandardAboutPanel(options:)`——`applicationName: NetSwitch`、`applicationVersion: CFBundleShortVersionString`、`version: CFBundleVersion`、`credits`（作者：jjqper · 电子邮箱：jjqper@gmail.com，11pt secondaryLabelColor）、`applicationIcon`（AppIcon）；`Info.plist` 的 `NSHumanReadableCopyright` 改为 `Copyright © 2026 jjqper. MIT License.`，`CFBundleGetInfoString` 改为 `NetSwitch 1.0 (1) · 作者：jjqper · 电子邮箱：jjqper@gmail.com`，新增 `LSApplicationCategoryType = public.app-category.utilities`
  - 验证：临时副本自动弹出面板截图 `about_panel.png`（284×213 pt），版式同参考截图：图标 / 加粗 NetSwitch / Version 1.0 (1) / 作者邮箱 / 版权行
- 开源工程提炼：新建 `work/NetSwitch` 仓库（git init -b main，提交 df121e1）：`NetSwitchApp.swift`（加文件头注释）、`build.sh`（可无成品独立构建：按 ARCH 编译 + 拷 `Resources/Info.plist` 与 `AppIcon.icns` + ad-hoc 签名，修 bash 中文全角括号前 `$APP` 需写 `${APP}`）、`Resources/`、`tools/icon/`、`legacy/macnet.py`、`docs/dev-log.md`、`docs/images/{screenshot-light,screenshot-dark,about}.png`、`LICENSE`（MIT, 2026 jjqper）、`.gitignore`（忽略 NetSwitch.app/.DS_Store 等）、重写面向 GitHub 的 README（截图、特性、构建、使用、安全权限、数据文件、结构、图标、致谢）
- 验证：仓库内 `./build.sh` 独立构建通过（x86_64，ad-hoc 签名）；正式版截图确认右下角已无署名，浅/深色正常；state.json 保持用户值（末位 53、system）
- GitHub 上传：本机无 gh CLI、无 PAT、SSH 公钥未注册到 GitHub（ssh.github.com:443 Permission denied publickey），钥匙串也无凭据 → 已在对话中推荐 GitHub 连接器并等待用户授权后推送

### 迭代 v45（底部提示行在留白带内垂直居中）
- 反馈：提示行没在底部留白带里上下居中，太贴近窗口底边，不美观
- 根因：页脚高 18pt 的框用 `offset(y: 428.5)` 放在 418..450pt 留白带内，顶部离卡片 10.5pt、底部只剩 3.5pt；实测提示墨迹上留白 26px（13pt）、下留白 13px（6.5pt）
- 改动：新增常量 `FOOTER_TOP_OFFSET = 425`（418 + (32 − 18) / 2），页脚占 y 425..443pt，上下各 7pt；同步修正注释（移除已删署名相关描述）
- 验证（临时副本注入提示，2x 截图）：普通提示墨迹上留白 19px（9.5pt）/ 下留白 20px（10pt）；失败提示 20px / 20px，居中对称；窗口仍为 600×450；临时副本已删除，正式版已重启，state.json 未改

### 迭代 v46（提示文案通俗化 + 失败提示同样自动淡出）
- 反馈：原始系统报错（如「失败：0:156: execution error: 用户已取消。 (-128)」）太专业、没必要；失败提示也改为与成功提示相同的延时自动消失
- 新增 `friendlyFailure(_:fallback:)` 翻译系统/命令原始错误（不再原样展示）：
  - 含 `-128` / `-60005` / 用户已取消 / user canceled → 「已取消管理员授权，未做任何更改」
  - 含 broker / timed out / connection is invalid → 「系统授权服务没有响应，请再试一次」
  - 含 a password is required / no tty present / incorrect password / sorry, try again → 「免密授权已失效，请重新开启免密，或再试一次并输入管理员密码」
  - 含 not in sudoers / permission denied / operation not permitted / must be root / not authorized → 「没有修改网络设置的权限，请再试一次并允许管理员授权」
  - 含 is not a valid / invalid / nothing changed / netsetup → 「系统没有接受新的网络参数，请检查 IP、子网掩码、路由器和 DNS 后再试」
  - 其他 → 保底文案（切换：「切换没有完成，请再试一次」；免密：「免密设置没有生效，请再试一次」）
- 其余提示文案核查并统一为通俗说法：
  - 开启免密成功：「成功：已开启免密，以后切换网络不用再输密码」
  - 关闭免密成功：「成功：已关闭免密，以后切换网络需要输入密码」（加上「成功：」前缀，改为绿色对勾）
  - 无需切换：「当前已是旁路由（192.168.2.x），无需切换」「当前已是主路由（自动获取 IP），无需切换」
  - 切换成功：「成功：Ethernet 已切换到旁路由（192.168.2.x）」「成功：Ethernet 已切换到主路由（自动获取 IP）」（去掉 DHCP 术语）
  - 参数校验：「失败：填写的 IP 地址、子网掩码、路由器或 DNS 有误，请检查后再试」
- 自动收起：`showMessage` 移除 `!text.hasPrefix("失败")` 条件，任意非空提示统一 `MESSAGE_AUTO_DISMISS_SECONDS = 5` 秒后淡出；同步更新注释
- 验证：脚本单测 `friendlyFailure` 8 组输入符合预期；临时副本注入原始取消报错 → 截图显示橙色「失败：已取消管理员授权，未做任何更改」，t=2.5s 在页脚垂直居中，t=7.7s 已淡出且窗口始终 600×450；注入最长失败文案单行完整显示未截断；临时副本已删除，正式版已重启，state.json 未改

### 迭代 v47（「当前网卡」图标改为 Tahoe「网络」风格）
- 需求：把「当前网卡」的 SF Symbol 纯线条图标换成与 macOS 26「系统设置 → 网络」一致的图标（参考截图：蓝色圆角方块 + 白色经纬网地球）
- 参考测量（用户截图 2x）：方块 40×40px = 20×20pt，顶部色 #61A5F8、底部 #3B86F6，与现有无线图标蓝色渐变（#66AAFA → #3A84F5）一致；地球直径约方块的 69%
- 实现：拆分 `ServicePicker.tileIcon` 的绘制逻辑为 `drawTile(colors:glyph:)`（共用圆角方块底：20×20 画布 / 18×18 方块 / 圆角 4.6 / 竖向渐变 + 顶部柔光）、`drawWiFiGlyph()`、`drawEthernetGlyph()`；新增 `networkTileIcon()`（同款蓝底 + 白色地球：优先用系统 `network` 符号，白色、目标宽 12.8pt 居中，另有手绘经纬网兜底）与 `drawGlobeGlyph()`
- 标题行：`Label("当前网卡", systemImage: "network")` 改为 `HStack(spacing: 5)` + `Image(nsImage: networkTileIcon())` + `Text("当前网卡").font(15pt semibold)`；标题行高增加约 1.5pt，`.padding(.top)` 28.5 → 27 抵消，主体底边回到 418pt（2x 实测卡片底边 y=836px）
- 验证：浅色/深色截图均显示蓝底白地球、与文字垂直居中（图标 x 62..97、文字 x 113..226，间距约 7.5pt）；注入提示实测页脚墨迹上留白 19px / 下留白 20px（居中保持）；窗口 600×450；临时副本已删，正式版已重启，state.json 仅做过 theme 临时切换并已还原

### 迭代 v48（关于面板邮箱行 + 体积精简 + 开源文档定稿）
- 关于面板 credits 行改为 `email: jjqper@gmail.com`（去掉「作者：… · 电子邮箱：…」），`CFBundleGetInfoString` 同步为 `NetSwitch 1.0 (1) · email: jjqper@gmail.com`；截图实测关于面板：图标 / NetSwitch / Version 1.0 (1) / email: jjqper@gmail.com / Copyright © 2026 jjqper. MIT License.
- 体积 2.0 MB → 1.1 MB：
  - 二进制：编译加 `-Xlinker -dead_strip`，随后 `strip -x` 去本地符号（740 KB → 约 340 KB），重新 ad-hoc 签名；验证启动、界面截图、`codesign -v` 均正常
  - 图标：`tools/icon/pack_icns.py` 直接把 iconset PNG 以 `icns` 块打包，不经 `iconutil` 重编码；PNG 经 zopfli 无损压缩后图标 1.30 MB → 0.73 MB（保留 16–1024 全部 10 档，NSImage 读取到完整 10 个 representation）
- 开源文档（供 GitHub 上传前审阅，未推送）：
  - 重写 `README.md`：徽章、浅/深色与关于截图、功能特性、系统要求、安装（Release 成品 / 源码构建）、使用说明、安全与权限、数据与系统文件、常见问题、项目结构、图标生成、开发提示、更新日志、贡献、协议与致谢、作者；新增 `CHANGELOG.md`（v1.0.0）、`SECURITY.md`（漏洞反馈与权限范围）、`CONTRIBUTING.md`（Issue/PR 约定）
  - 更新 `docs/images/` 截图（浅/深/关于）为当前界面

### 迭代 v49（关于面板去掉邮箱行，版权行补邮箱）
- 按用户要求：`showAboutPanel()` 去掉 `.credits`（不再传 `email: jjqper@gmail.com` 行），只保留图标 / 名称 / `Version 1.0 (1)` / 底部版权；同步删除 `credits` 变量与相关注释
- `Info.plist`：`NSHumanReadableCopyright` 改为 `Copyright © 2026 jjqper@gmail.com. MIT License.`；`CFBundleGetInfoString` 去掉邮箱，改为 `NetSwitch 1.0 (1)`
- 文档同步：README「关于面板」、CHANGELOG 1.0.0 条目改为「图标、名称、`Version 1.0 (1)`、版权行 `Copyright © 2026 jjqper@gmail.com. MIT License.`」；更新 `docs/images/about.png`
- 验证：临时副本自动弹出关于面板截图，实测显示 图标 / NetSwitch / Version 1.0 (1) / Copyright © 2026 jjqper@gmail.com. MIT License.（无 email 行），窗口 284×191；仓库 `./build.sh` 与工作目录构建二进制哈希一致，`codesign -v` 通过，正式版已重启

### 迭代 v50（GitHub 开源发布：v1.0.0 tag、Release 工作流与 x86_64 修正）
- 推送到 GitHub：本机 22 端口不通，走 `ssh://git@ssh.github.com:443/jjqper/NetSwitch.git`；`main` 7 个提交（HEAD 85d4fc3）推送成功，新克隆核对 tree 哈希（ac79185…）与 4 个二进制文件 sha256 全部一致
- 新增 `.github/workflows/release.yml`（提交 bd4986a）：push `v*` 标签 → macOS 运行器 `./build.sh` → `ditto` 打包 → `gh release create` 上传附件并写安装说明；首次 tag 推送未触发工作流，删除远端 tag 重推后 Release #1 success
- 附件架构修正：首次 Release 由 `macos-latest`（ARM64）按 `uname -m` 编成 ARM64，与本机验证的 x86_64 不符；工作流固定 `BUILD_ARCH: x86_64` 交叉编译并打印 `lipo -archs`，附件更名 `NetSwitch-v1.0.0-x86_64.zip`，发布步骤改为先删同名 Release（`--cleanup-tag=false`）再重建（提交 bbe4010）；tag 移到 bbe4010 重推，Release #2 success
- 附件校验：`NetSwitch-v1.0.0-x86_64.zip` 871,068 字节、sha256 `66dc459e…b69f`；解压后二进制 `Mach-O 64-bit executable x86_64`、`codesign -v` 通过，二进制 sha256 `c52eec7c…01aa` 与本机验证版逐字节一致
- 发布地址：https://github.com/jjqper/NetSwitch/releases/tag/v1.0.0

### 迭代 v51（配色语义统一 + macOS 12/14 小图标花屏修复）
- 配色：信息区「模式」的「使用 DHCP」「手动」统一橙色（`modeColor` 两分支均 `.orange`）；两张卡片「使用中」徽标统一绿色（`activeColor = .green`），语义拆分为「橙色 = 获取方式、绿色 = 使用中 / 配置一致」
- 小图标花屏定位（本机 macOS 12.7.6 复现）：旧 `pack_icns.py` 手工把 16/32 的 PNG 写进 `icp4/icp5` 块，macOS 26 正常，但 macOS 12/14 按旧式像素数据解析 → `NSWorkspace.icon(forFile:)` 在 16/32px 绘制出彩色噪点（64px 及以上正常）；`iconutil` 解包同样得到花图
- 修复：`pack_icns.py` 改为委托 `/usr/bin/iconutil -c icns`，16x16/32x32 写入旧式 `ic04/ic05`（ARGB）块 + `info` 元数据（`iconutil` 输出块序：ic12/ic07/ic13/ic08/ic04/ic14/ic09/ic05/ic10/ic11/info）；重新生成 `Resources/AppIcon.icns`（1,296,549 字节，App 约 1.6 MB），同步更新 README / CHANGELOG
- 验证：新 Bundle ID 副本用 `NSWorkspace` 取图放大检查，16px（蓝底方块 + 节点/箭头）、32px、64px 全部正常；正式 App 在 macOS 12 上 `lsregister -f -R` + `killall iconservicesagent/Dock/Finder` 并 touch bundle 后，`NSWorkspace` 取到新图标、Dock 显示蓝色双向箭头；重启 App 截图确认手动模式下「模式：手动」橙色、旁路由「使用中」绿色、4 项信息绿色

### 迭代 v52（截图更新、推送 GitHub 与重新存档）
- 以本机 macOS 12.7.6 正式版 App 重新截取浅色 / 深色 / 关于三张界面图：浅色为「跟随系统」、深色经 `state.json` 切换主题后重启捕获、关于面板用临时副本自动弹出捕获，随后恢复 `theme=system` 与原有状态
- 截图内容为当前真实配置：Wi‑Fi · en1、手动 192.168.2.49、四项全绿、「模式：手动」橙色、旁路由「使用中」绿色、免密开启；与本机 1x 屏幕原始 600×446（关于 284×187）经 Lanczos 2× 放大为 1200×892（关于 568×374），替换 `docs/images/` 三张图，同步 CHANGELOG [Unreleased]
- 工作区提交并通过 `origin`（GitHub `main`，HTTPS）推送；重新运行 `./build.sh` 构建 x86_64 App 并打包 `NetSwitch-2026-12-22.zip` 存档

### 迭代 v53（发布 v1.0.1：版本号、Release 说明自动生成与 Release 上传）
- 版本号提升：`Resources/Info.plist` 的 `CFBundleShortVersionString` 1.0 → 1.0.1、`CFBundleVersion` 1 → 2、`CFBundleGetInfoString` 改为 `NetSwitch 1.0.1 (2)`；`showAboutPanel()` 默认回退值、README「关于面板」描述同步更新
- 重新构建后以临时副本自动弹出关于面板捕获（深色主题），`docs/images/about.png` 更新为 `Version 1.0.1 (2)`，窗口 284×187、Lanczos 2× 放大为 568×374
- `CHANGELOG.md` 将 `[Unreleased]` 归档为 `[1.0.1] - 2026-12-22` 并补版本链接
- 新增 `tools/release_notes.py`：按 tag 从 `CHANGELOG.md` 自动提取当前版本段落生成 Release 说明（含统一安装说明），`.github/workflows/release.yml` 的 `Write release notes` 步骤改为调用该脚本，避免发布说明写死旧版本
- 提交并推送 `main`（`fd2da87`）；打 tag `v1.0.1` 推送触发 Release 工作流（run `50962473708`，38s 成功），自动构建 x86_64 附件 `NetSwitch-v1.0.1-x86_64.zip`（1,417,129 字节，sha256 `1253402500b5ea63fc71ee5275d6d542ab60a579d1f659c797a543a8906c2bc2`）并发布 Release：https://github.com/jjqper/NetSwitch/releases/tag/v1.0.1
- 附件校验：解压后 `codesign --verify --deep --strict` 通过、`lipo -archs` 为 `x86_64`、`Info.plist` 为 `1.0.1 (2)`；Release 列表显示 `v1.0.1` 为 Latest
- 同步重新构建本机 `NetSwitch.app`（1.0.1 (2)）并重新打包工作区存档 `NetSwitch-2026-12-22.zip`
