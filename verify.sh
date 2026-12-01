#!/usr/bin/env bash
# ACL.ini 自检：URL 可达性 + 分组引用闭环 + 结构完整性
# 用法: ./verify.sh [模板文件]
set -uo pipefail

FILE="${1:-$(dirname "$0")/ACL.ini}"
fail=0
ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1"; fail=1; }
head2() { printf '\n\033[1m%s\033[0m\n' "$1"; }

[ -f "$FILE" ] || { echo "找不到文件: $FILE"; exit 1; }
echo "检查: $FILE"

# ---------- 1. 结构 ----------
head2 "1. 结构"
grep -qx '\[custom\]' "$FILE" && ok "[custom] 段存在" || bad "缺少 [custom] 段"
grep -q '^enable_rule_generator=true' "$FILE" && ok "enable_rule_generator=true" || bad "enable_rule_generator 缺失"
grep -q '^overwrite_original_rules=true' "$FILE" && ok "overwrite_original_rules=true" || bad "overwrite_original_rules 缺失"

n_rule=$(grep -c '^ruleset=' "$FILE")
n_grp=$(grep -c '^custom_proxy_group=' "$FILE")
echo "  ruleset=$n_rule  custom_proxy_group=$n_grp"

last=$(grep '^ruleset=' "$FILE" | tail -1)
case "$last" in
  *'[]FINAL'*) ok "最后一条 ruleset 是 []FINAL（兜底规则在末尾）" ;;
  *) bad "最后一条 ruleset 不是 []FINAL: $last" ;;
esac

# ---------- 2. 分组引用闭环 ----------
head2 "2. 分组引用闭环"
defined=$(grep '^custom_proxy_group=' "$FILE" | sed 's/^custom_proxy_group=//' | cut -d'`' -f1)
# ruleset 第一列引用的分组
ref_ruleset=$(grep '^ruleset=' "$FILE" | sed 's/^ruleset=//' | cut -d',' -f1 | sort -u)
# custom_proxy_group 中 []分组 形式的内联引用
ref_inline=$(grep '^custom_proxy_group=' "$FILE" | grep -o '\[\][^`]*' | sed 's/^\[\]//' | sort -u)

while IFS= read -r g; do
  [ -z "$g" ] && continue
  printf '%s\n' "$defined" | grep -qxF "$g" && ok "ruleset 引用已定义: $g" || bad "ruleset 引用了未定义分组: $g"
done <<< "$ref_ruleset"

while IFS= read -r g; do
  [ -z "$g" ] && continue
  case "$g" in DIRECT|REJECT|REJECT-DROP|PASS|COMPATIBLE) continue ;; esac
  printf '%s\n' "$defined" | grep -qxF "$g" && ok "内联引用已定义: $g" || bad "内联引用了未定义分组: $g"
done <<< "$ref_inline"

n_dupe=$(printf '%s\n' "$defined" | sort | uniq -d)
[ -z "$n_dupe" ] && ok "无重名分组" || bad "分组重名: $n_dupe"

# ---------- 3. URL 可达性 ----------
# jsDelivr 偶发返回 000（连接层抖动，非 404），单次判定会误报，故每个 URL 最多试 3 次。
head2 "3. ruleset URL 可达性（并发拉取，失败重试 3 次）"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

fetch() { # $1=url $2=body输出路径 -> 回显 "code size"
  local url="$1" out="$2" code size n
  for n in 1 2 3; do
    code=$(curl -s -o "$out" -w '%{http_code}' --connect-timeout 8 --max-time 25 "$url" 2>/dev/null)
    size=$([ -f "$out" ] && wc -c < "$out" 2>/dev/null | tr -d ' ' || echo 0)
    [ "$code" = "200" ] && [ "${size:-0}" -gt 0 ] && { printf '%s %s' "$code" "$size"; return; }
    sleep "$n"
  done
  printf '%s %s' "${code:-000}" "${size:-0}"
}

i=0
while IFS= read -r url; do
  i=$((i+1))
  ( printf '%s|%s\n' "$(fetch "$url" "$tmp/body$i")" "$url" > "$tmp/r$i" ) &
done < <(grep '^ruleset=' "$FILE" | grep -o 'https\?://[^,[:space:]]*' )
wait

for f in "$tmp"/r*; do
  IFS='|' read -r res url <<< "$(cat "$f")"
  code=${res%% *}; size=${res##* }
  short=${url#*//}
  if [ "$code" = "200" ] && [ "${size:-0}" -gt 0 ]; then
    ok "$code ${size}B  $short"
  else
    # 花括号必须加：$code 紧跟全角括号时 bash 会把多字节字符并进变量名，
    # 在 set -u 下直接 unbound variable 崩溃（而不是正常报错）。
    bad "${code}（重试 3 次仍失败）${size}B  ${short}"
  fi
done

# ---------- 4. 相对基线有无条目丢失 ----------
# 背景：编辑操作曾无声删掉一条 ruleset 行（GoogleCN.list），而引用闭环、URL 可达性、
# 计数展示都发现不了——因为少一条规则不影响任何引用，只是分流悄悄变窄。
# 这里拿基线逐条比对，把"缺失"变成硬失败；有意删除的条目写进 ALLOW_MISSING。
BASE="$(dirname "$0")/ACL4SSR_Online_NoAuto.ini"
# 有意不再使用的基线条目（按 URL 路径后缀匹配）：
#   Clash/Telegram.list   → 换成 blackmatrix7 的同名规则
#   Clash/GoogleCN.list   → 主动移除，其 18 条独有域名的流量改由 🚀 节点选择 承载
#   Clash/Microsoft.list  → 连同 Ⓜ️ 微软服务 分组一起移除，微软流量改由 🚀 节点选择 承载
ALLOW_MISSING="Clash/Telegram.list Clash/GoogleCN.list Clash/Microsoft.list"
head2 "4. 相对基线是否丢条目"
if [ ! -f "$BASE" ]; then
  echo "  (跳过：找不到基线 $BASE)"
else
  # 输出 "分组|路径"，只在第一个逗号切分（[]GEOIP,CN 自身含逗号）
  pairs() {
    grep '^ruleset=' "$1" \
      | sed 's/^ruleset=//' \
      | sed -E 's/^([^,]*),(.*)$/\1|\2/' \
      | sed -E 's#\|https://raw\.githubusercontent\.com/ACL4SSR/ACL4SSR/master/#|#; s#\|https://cdn\.jsdelivr\.net/gh/ACL4SSR/ACL4SSR@master/#|#' \
      | sort -u
  }
  missing=0
  while IFS= read -r entry; do
    [ -z "$entry" ] && continue
    path=${entry#*|}
    skip=0
    for a in $ALLOW_MISSING; do
      case "$path" in *"$a"*) skip=1 ;; esac
    done
    [ "$skip" -eq 1 ] && continue
    missing=$((missing+1))
    bad "基线条目在模板中缺失: ${entry}"
  done < <(comm -23 <(pairs "$BASE") <(pairs "$FILE"))
  [ "$missing" -eq 0 ] && ok "基线条目齐全（有意替换的 ${ALLOW_MISSING} 除外）"
fi

# ---------- 5. 结果 ----------
echo
if [ "$fail" -eq 0 ]; then
  printf '\033[32m全部通过\033[0m\n'; exit 0
else
  printf '\033[31m存在失败项\033[0m\n'; exit 1
fi
