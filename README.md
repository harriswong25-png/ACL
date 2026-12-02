# ACL — OpenClash 分流模板

基于 [ACL4SSR_Online_NoAuto.ini](../../ACL4SSR/Clash/config/ACL4SSR_Online_NoAuto.ini) 的轻改版订阅转换模板，内核 **Clash Meta / mihomo**。

## 文件

| 文件 | 作用 |
|---|---|
| `ACL.ini` | **成品模板**，OpenClash 实际使用的那份 |
| `ACL4SSR_Online_NoAuto.ini` | 上游原样副本，仅作 diff 基线，不要修改 |
| `verify.sh` | 自检脚本：结构、分组引用闭环、URL 可达性 |

## 怎么给到 OpenClash

**先说结论：这份 `.ini` 不能当配置文件上传。** 它是"订阅转换模板"，OpenClash 只接受它的 **URL**，且这个 URL 是发给**订阅转换后端**去下载的。

LuCI 路径：**服务 → OpenClash → 配置订阅 → 编辑订阅**

| 表单字段 | UCI key | 要填什么 |
|---|---|---|
| 在线订阅转换 | `sub_convert` | 勾选 |
| 转换地址 | `convert_address` | `https://api.asailor.org/sub`（默认）或自建后端 |
| 模板名称 | `template` | 选 **Custom Template（自定义模板）** |
| 自定义模板地址 | `custom_template_url` | `ACL.ini` 的公网 URL |

保存后更新配置。转换出的配置应有 11 个策略组，顺序为：
`🚀 节点选择` · `🌍 国外媒体` · `📲 电报信息` · `🍎 苹果服务` · `📢 谷歌FCM` · `🤖 Gemini` · `🤖 OpenAI` · `🎯 全球直连` · `🛑 全球拦截` · `🍃 应用净化` · `🐟 漏网之鱼`

### 为什么必须是公网 URL

OpenClash 把订阅地址和模板地址拼成一个请求发给后端：

```
https://api.asailor.org/sub?target=clash&new_name=true&url=<订阅>&config=<模板URL>&...
```

后端拿到 `config` 后自己去下载模板、再按模板里的 `ruleset=` 逐条下载规则列表，最后返回完整 YAML。所以：

- `file://`、本机路径、路由器本地路径**都不行** —— 后端看不见你的硬盘
- 私有仓库**不行** —— 后端是匿名拉取
- 模板所在位置必须公网可访问，这是官方文档的原话（"upload it to the accessible location of the external network"）

好处是：`ACL.ini` 里没有订阅地址、没有节点、没有密钥，公开托管不泄露任何东西。

### 三种托管方式

1. **GitHub 仓库 + jsDelivr**（本仓库即此方案）
   `https://cdn.jsdelivr.net/gh/harriswong25-png/ACL@main/ACL.ini`
   刚推送后 jsDelivr 可能短暂 404，等几分钟，或先用 `raw.githubusercontent.com` 地址过渡。

   **改了模板后 `@main` 不会立刻更新**（分支指针有 CDN 缓存，`s-maxage=43200`，最长约 12 小时）。实测 `purge.jsdelivr.net` 对这个分支指针**不保证生效**——同一路径有时刷得动、有时刷不动，别把它当可靠手段。

   要立即生效，就把地址钉到 commit：

   ```bash
   git rev-parse --short HEAD
   # → https://cdn.jsdelivr.net/gh/harriswong25-png/ACL@<sha>/ACL.ini
   ```

   commit 号是不可变路径，取到的一定是那一刻的内容。日常用 `@main` 设一次就不管；改完要当场验证时，临时换 `@<sha>`。
2. **公开 Gist**，用 `https://gist.githubusercontent.com/<用户名>/<id>/raw/ACL.ini`
3. **自建后端 + 局域网 URL**：后端跑在自己的 NAS/软路由上时，模板放路由器 `/www/ACL.ini`，填 `http://192.168.1.1/ACL.ini` 即可。

### 公共后端的两个代价

- **隐私**：订阅地址会明文发给第三方后端，LuCI 里也有 "There is A Risk of Privacy Leakage in Online Convert" 的警告。在意就用自建后端。
- **拉取位置**：规则列表由后端所在的网络去拉。若后端在海外，`raw.githubusercontent.com` 本来就能通，换 jsDelivr 只是更稳；**只有后端在境内或自建在路由器上时，jsDelivr 才是必需的**。

## 相比上游的六处改动

**1. `ruleset=` 的地址前缀换成了 jsDelivr**（12 条 ACL4SSR 列表）：

```
https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/   →
https://cdn.jsdelivr.net/gh/ACL4SSR/ACL4SSR@master/
```

已验证全部 HTTP 200（jsDelivr 返回 `x-jsd-version-type: branch`，确认 `@master` 指针有效）。拉不到规则的后果不是"少了点规则"，而是规则区为空、整份配置近乎失效。

**2. `📲 电报信息` 改用 [blackmatrix7/ios_rule_script](https://github.com/blackmatrix7/ios_rule_script) 的 Telegram 列表**：

```
https://cdn.jsdelivr.net/gh/blackmatrix7/ios_rule_script@master/rule/Clash/Telegram/Telegram.list
```

改动前后：13 条 → 46 条，域名覆盖从 6 个后缀扩到 22 个后缀 + 2 个精确域名 + 1 个关键词。但有三项代价，写在了 `ACL.ini` 的注释里：

- **5 条 `IP-ASN` 会被静默丢弃**。subconverter 的 `ClashRuleTypes` 白名单（`src/generator/config/ruleconvert.cpp:173`）不含 `IP-ASN`，不匹配的规则行直接 `continue`，不报错、不打日志。实际生效 46 条中的 41 条。
- **6 条 `PROCESS-NAME` 在网关模式下永不命中**。mihomo 的进程名匹配只作用于运行 mihomo 的那台机器；OpenClash 跑在路由器上，看不见手机/电脑上的 Telegram 进程。规则无害但无效。
- **相对 ACL4SSR 原表少了 2 条网段**：`IP-CIDR,95.161.64.0/20` 和 `IP-CIDR6,2001:b28:f23d::/48`。这两条是 ACL4SSR 独有、blackmatrix7 没有的。若某些网络下 Telegram 连不上，优先怀疑它们——想保住就把原 `Telegram.list` 那行以**追加**方式加回来（`ruleset=` 是累加的，重复无害）。

**3. 移除了 `GoogleCN.list`（原 29 条）**

这条列表的名字有误导性，它并不含 `google.cn`，而是"国内应当直连的 Google 服务域名"：FCM 推送通道（`mtalk.google.com`）、Chrome 组件更新（`dl.google.com`、`cache.pack.google.com`）、证书校验（`ocsp.pki.goog`、`crl.pki.goog`）、验证码（`recaptcha.net`）、统计（`googletagmanager.com` 等）。

移除的实际影响，按条目归位算过：

| 分类 | 条数 | 移除后 |
|---|---|---|
| 已被 `📢 谷歌FCM` 先行命中 | 9（`mtalk` + `alt1-8-mtalk`） | **无影响** |
| 已被其他列表覆盖 | 2 | 无影响 |
| 仅此表独有 | 18 | 去向分散，见下表 |

那 18 条**并不是都变成走代理**。按当前全集规则逐条模拟核对的结果：

| 真实去向 | 条数 | 例子 |
|---|---|---|
| `🚀 节点选择` | 10 | `googletagmanager.com`、`tools.google.com`、`dl.l.google.com` |
| `🐟 漏网之鱼` | 6 | `ocsp.pki.goog`、`crl.pki.goog`、`recaptcha.net`、`265.com` |
| `🎯 全球直连` | 1 | **`dl.google.com`** —— 被 `UnBan.list` 强制直连 |
| `🍎 苹果服务` | 1 | `settings.crashlytics.com` —— 被 `Apple.list` 接管 |

**`dl.google.com` 是个容易误判的点**：它看起来该跟着 `GoogleCN` 一起走，实际上 `UnBan.list` 第 3 条就是 `DOMAIN,dl.google.com`，而 UnBan 在规则顺序里排第 2 位，比一切都早。所以移除 `GoogleCN.list` **并没有改变它的去向**，它一直都是直连。

实测（2026-12，本机走 fake-ip Clash 环境）：`dl.google.com` 直连返回 HTTP 206，500KB 拉取速度约 1MB/s，文件头是正常的 ZIP 魔数——**这份网络的直连是通的**，所以"Play 下载失败"不能简单归因到这里。若你的网络确实访问不了 `dl.google.com`，才需要加覆盖规则（它不在 `BanAD`/`BanProgramAD` 中，覆盖 UnBan 不会被广告拦截误杀）：

```ini
ruleset=🚀 节点选择,[]DOMAIN,dl.google.com
```

该行必须插在 `UnBan` 那行**之前**，否则不生效。

想恢复 `GoogleCN.list` 就在 `📢 谷歌FCM` 那行之后加回：

```ini
ruleset=🎯 全球直连,https://cdn.jsdelivr.net/gh/ACL4SSR/ACL4SSR@master/Clash/GoogleCN.list
```

**4. 移除了 `Ⓜ️ 微软服务` 分组及 `Microsoft.list`（原 79 条）**

做法与上游 `ACL4SSR_NoMicrosoft.ini` 一致：**规则行和分组一起删**，不做重指向。策略组从 10 个减到 9 个。

微软域名此后落到 `🚀 节点选择`。这里有个容易忽略的点：`🚀 节点选择` 的第一项是 `DIRECT`，所以**没手选节点时微软仍然直连**；一旦选了节点，Office 365 / Teams / Outlook 登录会跟着走代理。移除前后并不是简单的"都走代理"，取决于你选了什么。

原来 `Ⓜ️ 微软服务` 组的默认值是 `🎯 全球直连`，也就是说这个分组此前的实际作用是"给微软一个独立开关"，默认行为和直连一样。移除后你失去的是这个开关，而不是直连本身。

想恢复，两行都要加回来：

```ini
ruleset=Ⓜ️ 微软服务,https://cdn.jsdelivr.net/gh/ACL4SSR/ACL4SSR@master/Clash/Microsoft.list
custom_proxy_group=Ⓜ️ 微软服务`select`[]🎯 全球直连`[]🚀 节点选择`.*
```

第一条放回 `SteamCN` 之后、`Apple` 之前；第二条放回分组区对应位置。

**5. 新增 `🤖 Gemini` 分组**

规则来自 [blackmatrix7 的 Gemini 列表](https://github.com/blackmatrix7/ios_rule_script/tree/master/rule/Clash/Gemini)：

```ini
ruleset=🤖 Gemini,https://cdn.jsdelivr.net/gh/blackmatrix7/ios_rule_script@master/rule/Clash/Gemini/Gemini.list
custom_proxy_group=🤖 Gemini`select`[]🚀 节点选择`[]🎯 全球直连`.*
```

13 条，全是 `DOMAIN` / `DOMAIN-SUFFIX` / `DOMAIN-KEYWORD`，没有 `IP-ASN` 也没有 `PROCESS-NAME`，所以不像 Telegram 那份会被 subconverter 过滤掉一部分。

**位置是这条改动的关键。** 它必须位于 `ProxyLite` 和 `[]FINAL` 之前，现放在 `Apple` 之后、电报之前。原因是这 13 条里有 3 条（`apis.google.com` 等）已经被 `ProxyLite` 覆盖：如果插在后面，这 3 条会被 `ProxyLite` 抢先命中，规则永久失效；其余 10 条则会掉到 `🐟 漏网之鱼` 兜底——能用，但没法单独给 Gemini 指定节点。

给独立分组的意义就在这里：Gemini 有区域限制，可以把它单独钉到某个可用区域的节点，而不用把整台设备的流量都切过去。

**6. 新增 `🤖 OpenAI` 分组**

```ini
ruleset=🤖 OpenAI,https://cdn.jsdelivr.net/gh/blackmatrix7/ios_rule_script@master/rule/Clash/OpenAI/OpenAI.list
custom_proxy_group=🤖 OpenAI`select`[]🚀 节点选择`[]🎯 全球直连`.*
```

35 条，其中 1 条 `IP-ASN` 会被 subconverter 丢弃（同 Telegram 那次），实际生效 34 条。同样必须放在 `ProxyLite` 之前——**这次更吃位置：35 条里有 15 条已经在 `ProxyLite` 里**（`chatgpt.com`、`openai.com`、`oaistatic.com`、`oaiusercontent.com`、`stripe.com`、`auth0.com`、`sentry.io`、`identrust.com` 等）。插在后面这 15 条会被抢先命中，规则等于没写。

也就是说在此之前 ChatGPT 其实一直能走代理（靠 `ProxyLite` → `🚀 节点选择`），这次新增买到的是**独立开关**，而不是"从不通到通"。

**这份列表有个必须知道的副作用**：它包含一批与 OpenAI 无关的通用域名——

| 域名 | 用途 |
|---|---|
| `stripe.com` | 支付网关，大量网站结账在用 |
| `auth0.com` | 通用登录服务 |
| `sentry.io` / `segment.io` / `statsig` | 埋点与报错上报 |
| `algolia.net` | 通用搜索 |
| `intercom.io` | 客服组件 |
| `identrust.com` | 证书颁发机构 |
| `static.cloudflareinsights.com` / `browser-intake-datadoghq.com` | 统计与大屏采集 |

把它们放进 `🤖 OpenAI` 组，意味着**这些域名的全部流量都跟着 OpenAI 组走**，而不只是 ChatGPT 的流量。blackmatrix7 收录它们是有意的——`auth0` 关系到 ChatGPT 登录、`identrust` 关系到证书、`stripe` 关系到订阅付款，剔掉会让 ChatGPT 功能残缺。所以保持完整，但你要清楚代价：给 OpenAI 组钉一个节点，等于顺带把 Stripe 支付和各站点的登录上报也指到那个节点上。

### 镜像失效怎么办

```
sed 's#cdn.jsdelivr.net#fastly.jsdelivr.net#g'    ACL.ini
sed 's#cdn.jsdelivr.net#gcore.jsdelivr.net#g'     ACL.ini
sed 's#cdn.jsdelivr.net#testingcf.jsdelivr.net#g' ACL.ini
```

改完跑一次 `./verify.sh` 确认全绿再导入。

## 刻意没做的事

模板里有几处看起来"不规范"、实际不能碰的地方，改了就出故障：

**1. 不重排 ruleset 顺序**
`LocalAreaNetwork` → `UnBan` → `BanAD` 的先后是刻意的。内网白名单和 UnBan 白名单必须先于去广告生效，否则 `BanAD` 里那些宽泛的 `DOMAIN-KEYWORD` 会把内网域名和登录域名一并误杀。顺序即语义。

**2. 不给 `custom_proxy_group` 行尾补反引号**
第 7–9 行（`🎯 全球直连` / `🛑 全球拦截` / `🍃 应用净化`）结尾没有反引号，看着像是手滑。但行尾反引号之后的部分是**节点匹配正则**，补一个空正则，行为取决于 subconverter 如何解释空串——若解释为"匹配全部"，全部节点就会被塞进 `🛑 全球拦截`（REJECT）。收益为零、风险极高，因此保持原样。

**3. 不改分组名**
`🚀 节点选择` 共被引用 8 处（7 处 `[]分组` 内联 + 1 条 `ruleset`），`🎯 全球直连` 共 13 处（6 处内联 + 7 条 `ruleset`）。改名必须全部同步，漏一处就是整份配置白板。

**4. 不加 urltest / 地区组**
`NoAuto` 变体的定义就是不含自动测速组。要加属于中改，需另开工单。

## 维护

上游更新后对比差异：

```bash
diff <(grep -v '^;' ACL4SSR_Online_NoAuto.ini) <(grep -v '^;' ACL.ini)
```

预期输出：14 行是 URL 前缀不同，外加 `📲 电报信息` 那 1 行整体不同（换成 blackmatrix7）。若出现其他差异，说明上游改了规则或分组，需要逐条判断是否同步。

## 自检

```bash
./verify.sh            # 检查 ACL.ini
./verify.sh 某个.ini    # 检查指定文件
```

检查项：

1. `[custom]` 段、两个必须的开关、`[]FINAL` 位于末尾
2. `ruleset` 第一列与 `custom_proxy_group` 中 `[]分组` 的引用是否都能找到定义，有无重名
3. 16 条 ruleset 的 URL 是否全部可达且非空
4. **相对基线有无丢条目** —— 逐条比对 `ACL4SSR_Online_NoAuto.ini`，缺失即失败

第 4 项是踩坑后补的：编辑时一条 `ruleset` 行被无声删掉过（`GoogleCN.list`），而前面三项全都发现不了——少一条规则不影响任何引用、不影响 URL 可达性，只是分流范围悄悄变窄。有意删除的条目写进脚本顶部的 `ALLOW_MISSING` 白名单。

jsDelivr 偶发返回 `000`（连接层抖动，非 404），所以每个 URL 最多重试 3 次再判失败，避免把网络抖动误报成坏链接。

失败时退出码为 1。

脚本本身做过反向测试：改坏 URL、删掉被引用的分组定义、去掉必须的开关、换不存在的分支指针、删掉 base 里的某条 ruleset，五种情况都能正确报错并以 1 退出（且不会崩在 `set -u` 上）。
