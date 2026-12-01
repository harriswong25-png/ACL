# ACL — OpenClash 分流模板

基于 [ACL4SSR_Online_NoAuto.ini](../../ACL4SSR/Clash/config/ACL4SSR_Online_NoAuto.ini) 的轻改版订阅转换模板，内核 **Clash Meta / mihomo**。

## 文件

| 文件 | 作用 |
|---|---|
| `ACL.ini` | **成品模板**，OpenClash 实际使用的那份 |
| `ACL4SSR_Online_NoAuto.ini` | 上游原样副本，仅作 diff 基线，不要修改 |
| `verify.sh` | 自检脚本：结构、分组引用闭环、URL 可达性 |

## 用法

1. OpenClash → 全局设置 → 订阅转换 → 模板管理，把 `ACL.ini` 导入为自定义模板（或上传到可被路由器访问的 URL）。
2. 在订阅里选用该模板后执行转换。
3. 转换出的配置中应有 10 个策略组，顺序为：
   `🚀 节点选择` · `🌍 国外媒体` · `📲 电报信息` · `Ⓜ️ 微软服务` · `🍎 苹果服务` · `📢 谷歌FCM` · `🎯 全球直连` · `🛑 全球拦截` · `🍃 应用净化` · `🐟 漏网之鱼`

## 相比上游的唯一改动

`ruleset=` 的地址前缀换成了 jsDelivr：

```
https://raw.githubusercontent.com/ACL4SSR/ACL4SSR/master/   →
https://cdn.jsdelivr.net/gh/ACL4SSR/ACL4SSR@master/
```

**为什么必须换**：规则列表是转换时由路由器去拉取的，国内直连 `raw.githubusercontent.com` 大概率超时。拉不到规则的后果不是"少了点规则"，而是规则区为空、整份配置近乎失效。这不是提速问题，是可用性问题。

已验证 14 个列表全部 HTTP 200（jsDelivr 返回 `x-jsd-version-type: branch`，确认 `@master` 指针有效）。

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

预期输出**只有 14 行 ruleset 的 URL 前缀不同**。若出现其他差异，说明上游改了规则或分组，需要逐条判断是否同步。

## 自检

```bash
./verify.sh            # 检查 ACL.ini
./verify.sh 某个.ini    # 检查指定文件
```

检查项：

1. `[custom]` 段、两个必须的开关、`[]FINAL` 位于末尾
2. `ruleset` 第一列与 `custom_proxy_group` 中 `[]分组` 的引用是否都能找到定义，有无重名
3. 16 条 ruleset 的 URL 是否全部可达且非空

jsDelivr 偶发返回 `000`（连接层抖动，非 404），所以每个 URL 最多重试 3 次再判失败，避免把网络抖动误报成坏链接。

失败时退出码为 1。

脚本本身做过反向测试：改坏 URL、删掉被引用的分组定义、去掉必须的开关、换不存在的分支指针，四种情况都能正确报错并以 1 退出（且不会崩在 `set -u` 上）。
