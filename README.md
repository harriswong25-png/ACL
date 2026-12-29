# ACL · OpenClash 分流模板

适用于 Mihomo 内核。[ACL.ini](ACL.ini) 定义分流规则和策略组，[clash-base.yaml](clash-base.yaml) 提供 DNS 配置。

## 使用

1. 在 OpenClash「配置订阅 → 编辑订阅」中启用在线订阅转换，选择「自定义模板」，填入转换后端可访问的 `ACL.ini` 地址。
2. 更新订阅，确认生成的配置包含 `DNS-Proxy` 策略组，且 `dns.nameserver` 中的地址均以 `#DNS-Proxy` 结尾。
3. 在「覆写设置 → DNS 设置」关闭自定义 DNS、追加上游 DNS、追加默认 DNS 和自定义 Nameserver-Policy，保留遵循规则、DNS 劫持和 Fake-IP。
4. 应用配置，为 `DNS-Proxy` 选择可用节点。

国内域名（`geosite:cn`）和代理节点域名直连阿里 DoH。其他查询通过 `DNS-Proxy` 访问 Cloudflare 和 Google DoH。所选节点不可用时，这些查询可能失败。

**隐私提示**　转换后端可以读取订阅地址和节点凭据。请使用可信后端，避免提交订阅链接、转换结果和日志。

## 自检

在仓库根目录运行 `./verify.sh`，检查规则链接、分组引用和本地 DNS 配置。上线后还需验证实际解析路径。
