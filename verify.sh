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
head2 "3. ruleset URL 可达性（并发拉取）"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
i=0
while IFS= read -r url; do
  i=$((i+1))
  (
    code=$(curl -s -o "$tmp/$i" -w '%{http_code}' --max-time 25 "$url" 2>/dev/null)
    printf '%s\t%s\t%s\n' "$code" "$(wc -c < "$tmp/$i" | tr -d ' ')" "$url" > "$tmp/r$i"
  ) &
done < <(grep '^ruleset=' "$FILE" | grep -o 'https\?://[^,[:space:]]*' )
wait

for f in "$tmp"/r*; do
  IFS=$'\t' read -r code size url <<< "$(cat "$f")"
  short=${url#*//}
  if [ "$code" = "200" ] && [ "${size:-0}" -gt 0 ]; then
    ok "$code ${size}B  $short"
  else
    bad "HTTP ${code:-超时} ${size:-0}B  $short"
  fi
done

# ---------- 4. 结果 ----------
echo
if [ "$fail" -eq 0 ]; then
  printf '\033[32m全部通过\033[0m\n'; exit 0
else
  printf '\033[31m存在失败项\033[0m\n'; exit 1
fi
