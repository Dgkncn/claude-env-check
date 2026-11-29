#!/usr/bin/env bash
# 若用户误用 sh 执行，自动切换为 bash
if [ -z "${BASH_VERSION:-}" ]; then
  exec bash "$0" "$@"
fi
# ==============================================================================
# Claude Code & CC-Desk-Tunnel 环境 / IP 纯净度 / MAC 指纹综合检测脚本
# 支持平台: Linux (Debian/Ubuntu/CentOS/Armbian/Alpine) & macOS
# 用法:
#   bash check-claude-env.sh
#   bash check-claude-env.sh --proxy http://user:pass@203.0.113.10:8080
#   bash check-claude-env.sh --proxy socks5h://user:pass@203.0.113.10:1080
# ==============================================================================

set -u

PROXY_URL="${CLAUDE_CHECK_PROXY:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    -p|--proxy)
      PROXY_URL="${2:-}"
      shift 2
      ;;
    -h|--help)
      echo "用法: bash $0 [--proxy <http://...|socks5h://...>]"
      exit 0
      ;;
    *)
      echo "未知参数: $1 (使用 --help 查看帮助)"
      exit 1
      ;;
  esac
done

# 颜色定义
if [ -t 1 ]; then
  C_RESET="\033[0m"
  C_BOLD="\033[1m"
  C_GREEN="\033[32m"
  C_YELLOW="\033[33m"
  C_RED="\033[31m"
  C_CYAN="\033[36m"
else
  C_RESET=""; C_BOLD=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_CYAN=""
fi

ok()   { printf "  ${C_GREEN}[通过]${C_RESET} %s\n" "$1"; }
warn() { printf "  ${C_YELLOW}[警告]${C_RESET} %s\n" "$1"; }
fail() { printf "  ${C_RED}[风险]${C_RESET} %s\n" "$1"; }
info() { printf "  ${C_CYAN}[信息]${C_RESET} %s\n" "$1"; }
sec()  { printf "\n${C_BOLD}=== %s ===${C_RESET}\n" "$1"; }

# 轻量 JSON 字段提取（无须安装 jq / python）
json_str() {
  printf '%s' "$1" | tr -d '\r\n' | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p" | head -n 1
}
json_raw() {
  printf '%s' "$1" | tr -d '\r\n' | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\([^,}[:space:]]*\).*/\1/p" | head -n 1
}

CURL_PROXY_ARGS=()
if [ -n "$PROXY_URL" ]; then
  CURL_PROXY_ARGS=(-x "$PROXY_URL")
fi

http_get() {
  local url="$1"
  shift
  curl -fsSL -m 10 "${CURL_PROXY_ARGS[@]}" "$@" "$url" 2>/dev/null || true
}

classify_mac_oui() {
  local mac_lc
  mac_lc="$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr '-' ':')"
  local prefix="${mac_lc:0:8}"
  local second_hex="${mac_lc:1:1}"
  case "$prefix" in
    52:54:00) echo "QEMU/KVM 虚拟网卡" ;;
    00:0c:29|00:50:56|00:05:69) echo "VMware 虚拟网卡" ;;
    00:15:5d) echo "Hyper-V 虚拟网卡" ;;
    08:00:27|0a:00:27) echo "VirtualBox 虚拟网卡" ;;
    00:16:3e) echo "Xen 虚拟网卡" ;;
    bc:24:11) echo "Proxmox VE 虚拟网卡" ;;
    02:42:ac*) echo "Docker 容器网桥" ;;
    00:1c:42) echo "Parallels 虚拟网卡" ;;
    *)
      case "$second_hex" in
        2|6|a|e) echo "本地管理/云平台虚拟或随机 MAC (LAA)" ;;
        *)       echo "物理硬件厂商 OUI (真实网卡特征)" ;;
      esac
      ;;
  esac
}

printf "${C_BOLD}======================================================================${C_RESET}\n"
printf "${C_BOLD}   Claude 登录风控 & CC-Desk-Tunnel 部署环境检测 (Linux / macOS)      ${C_RESET}\n"
printf "${C_BOLD}======================================================================${C_RESET}\n"
if [ -n "$PROXY_URL" ]; then
  info "当前启用指定代理测试出口: $PROXY_URL"
fi

# ==============================================================================
# 1. 系统硬件与 CC-Desk-Tunnel 兼容性检查
# ==============================================================================
sec "1. 系统与 CC-Desk-Tunnel 运行环境"

OS_TYPE="$(uname -s)"
ARCH="$(uname -m)"
KERNEL="$(uname -r)"
CCDT_READY=1

if [ "$OS_TYPE" = "Linux" ]; then
  OS_NAME="$(grep -E '^PRETTY_NAME=' /etc/os-release 2>/dev/null | cut -d= -f2- | tr -d '"' || uname -sr)"
  CPU_CORES="$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo 2>/dev/null || echo 1)"
  VIRT="$(systemd-detect-virt 2>/dev/null || echo "unknown")"
  MEM_TOTAL_MB="$(awk '/MemTotal:/ {print int($2/1024)}' /proc/meminfo 2>/dev/null || echo 0)"
  MEM_AVAIL_MB="$(awk '/MemAvailable:/ {print int($2/1024)}' /proc/meminfo 2>/dev/null || echo 0)"
  SWAP_TOTAL_MB="$(awk '/SwapTotal:/ {print int($2/1024)}' /proc/meminfo 2>/dev/null || echo 0)"
elif [ "$OS_TYPE" = "Darwin" ]; then
  OS_NAME="macOS $(sw_vers -productVersion 2>/dev/null || echo "")"
  CPU_CORES="$(sysctl -n hw.ncpu 2>/dev/null || echo 1)"
  HV_PRESENT="$(sysctl -n kern.hv_vmm_present 2>/dev/null || echo 0)"
  [ "$HV_PRESENT" = "1" ] && VIRT="macOS-VM" || VIRT="Apple-Physical"
  MEM_BYTES="$(sysctl -n hw.memsize 2>/dev/null || echo 0)"
  MEM_TOTAL_MB=$((MEM_BYTES / 1024 / 1024))
  MEM_AVAIL_MB="$MEM_TOTAL_MB"
  SWAP_TOTAL_MB=0
else
  OS_NAME="$OS_TYPE"
  CPU_CORES=1; VIRT="unknown"; MEM_TOTAL_MB=0; MEM_AVAIL_MB=0; SWAP_TOTAL_MB=0
fi

DISK_FREE_GB="$(df -Pk / 2>/dev/null | awk 'NR==2 {print int($4/1024/1024)}' || echo 0)"

info "系统版本: $OS_NAME ($ARCH, Kernel: $KERNEL)"
info "CPU / 虚拟化: ${CPU_CORES} 核 | 虚拟化类型: ${VIRT}"
info "内存 / 磁盘: 总计 ${MEM_TOTAL_MB} MB (可用 ${MEM_AVAIL_MB} MB) | Swap: ${SWAP_TOTAL_MB} MB | 根分区剩余: ${DISK_FREE_GB} GB"

case "$ARCH" in
  x86_64|amd64) ok "CPU 架构 x86_64：原生支持服务端与 ccdt 客户端" ;;
  aarch64|arm64) ok "CPU 架构 arm64：支持 ccdt 客户端与服务端预构建镜像 (实验性支持)" ;;
  *) warn "CPU 架构 $ARCH：非主流架构，可能需自行从源码构建" ; CCDT_READY=0 ;;
esac

if [ "$VIRT" = "openvz" ] || [ "$VIRT" = "lxc" ]; then
  warn "虚拟化为 $VIRT：运行 Docker 服务端可能受内核权限限制，仅推荐运行轻量 ccdt 客户端"
fi

if [ "$MEM_TOTAL_MB" -ge 1800 ]; then
  ok "内存充足 (${MEM_TOTAL_MB} MB)：可流畅运行多个并发会话"
elif [ "$MEM_TOTAL_MB" -ge 900 ]; then
  warn "小内存机型 (${MEM_TOTAL_MB} MB, 可用 ${MEM_AVAIL_MB} MB)：可运行服务端，建议在 service.env 设 PROXY_MAX_RUNS='1' 并保留 >=1GB Swap"
else
  warn "内存偏小 (${MEM_TOTAL_MB} MB)：不建议跑 Docker 服务端，仅建议作为被控端运行 ccdt online"
fi

if [ "$DISK_FREE_GB" -ge 5 ]; then
  ok "磁盘空间充足 (剩余 ${DISK_FREE_GB} GB)"
else
  fail "磁盘剩余不足 5 GB (${DISK_FREE_GB} GB)，拉取 Docker 镜像可能失败"
  CCDT_READY=0
fi

if command -v docker >/dev/null 2>&1; then
  DOCKER_VER="$(docker --version 2>/dev/null | head -n 1)"
  ok "已安装 Docker: $DOCKER_VER"
else
  info "未安装 Docker (若作为服务端需先安装 Docker；若仅装 ccdt 客户端则无需 Docker)"
fi

if command -v ss >/dev/null 2>&1 && ss -tln 2>/dev/null | grep -qE ':8787[[:space:]]'; then
  warn "TCP 8787 端口已被占用，部署服务端时需更换端口"
elif command -v lsof >/dev/null 2>&1 && lsof -iTCP:8787 -sTCP:LISTEN >/dev/null 2>&1; then
  warn "TCP 8787 端口已被占用，部署服务端时需更换端口"
else
  ok "默认控制端口 TCP 8787 空闲可用"
fi

# ==============================================================================
# 2. 网卡 MAC 地址与硬件/虚拟化指纹检测
# ==============================================================================
sec "2. 网卡 MAC 地址与硬件指纹检测"

FOUND_MAC=0
if [ "$OS_TYPE" = "Linux" ] && [ -d /sys/class/net ]; then
  for devpath in /sys/class/net/*; do
    dev="$(basename "$devpath")"
    [ "$dev" = "lo" ] && continue
    mac="$(cat "$devpath/address" 2>/dev/null || true)"
    state="$(cat "$devpath/operstate" 2>/dev/null || echo "unknown")"
    if [ -n "$mac" ] && [ "$mac" != "00:00:00:00:00:00" ]; then
      FOUND_MAC=1
      oui_type="$(classify_mac_oui "$mac")"
      info "接口 ${dev} (${state}) -> MAC: ${mac}  [${oui_type}]"
    fi
  done
elif [ "$OS_TYPE" = "Darwin" ]; then
  while IFS= read -r line; do
    if printf '%s' "$line" | grep -qE '^[a-z0-9]+: '; then
      cur_if="$(printf '%s' "$line" | cut -d: -f1)"
    elif printf '%s' "$line" | grep -qE '^[[:space:]]*ether '; then
      mac="$(printf '%s' "$line" | awk '{print $2}')"
      FOUND_MAC=1
      oui_type="$(classify_mac_oui "$mac")"
      info "接口 ${cur_if:-unknown} -> MAC: ${mac}  [${oui_type}]"
    fi
  done < <(ifconfig 2>/dev/null)
fi

[ "$FOUND_MAC" -eq 0 ] && warn "未能读取到活跃网卡 MAC 地址"

# ==============================================================================
# 3. 出口 IP 纯净度、Claude 信任分与 DNS 泄漏检测
# ==============================================================================
sec "3. 出口 IP 纯净度与 Claude 风控标准检测"

CLAUDE_TRACE="$(http_get "https://claude.ai/cdn-cgi/trace")"
CF_TRACE="$(http_get "https://1.1.1.1/cdn-cgi/trace")"

CLAUDE_IP="$(printf '%s\n' "$CLAUDE_TRACE" | sed -n 's/^ip=//p' | head -n 1)"
CLAUDE_LOC="$(printf '%s\n' "$CLAUDE_TRACE" | sed -n 's/^loc=//p' | head -n 1)"
CLAUDE_COLO="$(printf '%s\n' "$CLAUDE_TRACE" | sed -n 's/^colo=//p' | head -n 1)"
CLAUDE_WARP="$(printf '%s\n' "$CLAUDE_TRACE" | sed -n 's/^warp=//p' | head -n 1)"
CF_IP="$(printf '%s\n' "$CF_TRACE" | sed -n 's/^ip=//p' | head -n 1)"
IPV6_OUT="$(curl -6 -fsSL -m 5 "${CURL_PROXY_ARGS[@]}" "https://api64.ipify.org" 2>/dev/null || true)"

if [ -z "$CLAUDE_IP" ]; then
  fail "无法连接 https://claude.ai/cdn-cgi/trace，请检查网络或代理连通性！"
  TRUST_SCORE=0
  IS_RESIDENTIAL="false"
  IP_TZ=""
else
  info "Claude.ai 出口 IP : ${CLAUDE_IP} (国家/地区: ${CLAUDE_LOC}, CF 节点: ${CLAUDE_COLO}, WARP: ${CLAUDE_WARP})"
  if [ -n "$CF_IP" ] && [ "$CF_IP" != "$CLAUDE_IP" ]; then
    warn "出口分流不一致: 访问 1.1.1.1 为 ${CF_IP}，访问 claude.ai 为 ${CLAUDE_IP}"
  else
    ok "出口路由一致: 默认 Cloudflare 出口与 Claude.ai 出口均为 ${CLAUDE_IP}"
  fi

  case "$CLAUDE_LOC" in
    CN|HK|MO|RU|KP|IR|SY)
      fail "出口位于 Anthropic 受限封锁地区 (${CLAUDE_LOC})，严禁直接登录官方号！"
      ;;
    *)
      ok "出口国家/地区 (${CLAUDE_LOC}) 在 Anthropic 支持范围内"
      ;;
  esac

  # 检查 IPv6 EUI-64 MAC 泄漏
  if [ -n "$IPV6_OUT" ] && printf '%s' "$IPV6_OUT" | grep -qi ':.*ff:fe'; then
    warn "检测到公网 IPv6 (${IPV6_OUT}) 含 ff:fe (EUI-64)，会对外暴露真实网卡 MAC 地址，建议开启 IPv6 隐私扩展(tempaddr)"
  elif [ -n "$IPV6_OUT" ]; then
    info "公网 IPv6 出口: ${IPV6_OUT} (未发现 EUI-64 MAC 硬件泄漏)"
  else
    info "公网 IPv6 出口: 未启用 (纯 IPv4，无 IPv6 旁路泄漏风险)"
  fi

  # 请求 ip.net.coffee 评分接口
  IPRISK_JSON="$(http_get "https://ip.net.coffee/api/iprisk/${CLAUDE_IP}" -H "Referer: https://ip.net.coffee/claude/")"
  TRUST_SCORE="$(json_raw "$IPRISK_JSON" "trust_score")"
  IS_DATACENTER="$(json_raw "$IPRISK_JSON" "is_datacenter")"
  IS_RESIDENTIAL="$(json_raw "$IPRISK_JSON" "isResidential")"
  IS_PROXY="$(json_raw "$IPRISK_JSON" "is_proxy")"
  IS_VPN="$(json_raw "$IPRISK_JSON" "is_vpn")"
  IS_TOR="$(json_raw "$IPRISK_JSON" "is_tor")"
  IS_ABUSER="$(json_raw "$IPRISK_JSON" "is_abuser")"
  COMPANY_TYPE="$(json_str "$IPRISK_JSON" "company_type")"
  COMPANY_NAME="$(json_str "$IPRISK_JSON" "company_name")"
  ASN_NUM="$(json_raw "$IPRISK_JSON" "asn")"
  ABUSER_SCORE="$(json_str "$IPRISK_JSON" "abuser_score")"
  IP_COUNTRY="$(json_str "$IPRISK_JSON" "country")"
  IP_CITY="$(json_str "$IPRISK_JSON" "city")"
  IP_TZ="$(json_str "$IPRISK_JSON" "timezone")"

  # 备用回退 ip-api.com
  if [ -z "$IP_TZ" ]; then
    IPAPI_JSON="$(http_get "http://ip-api.com/json/${CLAUDE_IP}?fields=country,city,timezone,isp,org,as,proxy,hosting")"
    IP_COUNTRY="$(json_str "$IPAPI_JSON" "country")"
    IP_CITY="$(json_str "$IPAPI_JSON" "city")"
    IP_TZ="$(json_str "$IPAPI_JSON" "timezone")"
    COMPANY_NAME="$(json_str "$IPAPI_JSON" "isp")"
  fi

  info "IP 归属详情   : ${IP_COUNTRY} / ${IP_CITY} | 运营商: ${COMPANY_NAME:-未知} (AS${ASN_NUM:-?}, 类型: ${COMPANY_TYPE:-未知})"
  [ -n "$ABUSER_SCORE" ] && info "历史滥用评分  : ${ABUSER_SCORE}"

  if [ -n "$TRUST_SCORE" ] && [ "$TRUST_SCORE" != "null" ]; then
    if [ "$TRUST_SCORE" -ge 90 ] 2>/dev/null; then
      ok "[标准1] ip.net.coffee 信任分: ${TRUST_SCORE} / 100 (>= 90 达标，纯净度优异)"
    elif [ "$TRUST_SCORE" -ge 70 ] 2>/dev/null; then
      warn "[标准1] ip.net.coffee 信任分: ${TRUST_SCORE} / 100 (低于 90 分标准，存在一定风控风险)"
    else
      fail "[标准1] ip.net.coffee 信任分: ${TRUST_SCORE} / 100 (远低于 90 分标准，不建议直登官方订阅号！)"
    fi
  else
    warn "[标准1] ip.net.coffee 暂未返回该 IP 评分数据"
    TRUST_SCORE=0
  fi

  if [ "$IS_RESIDENTIAL" = "true" ] && [ "$IS_DATACENTER" = "false" ]; then
    ok "IP 原生属性   : 住宅家宽 IP (Residential = true, Datacenter = false)"
  else
    fail "IP 原生属性   : 机房/非住宅 IP (Residential = ${IS_RESIDENTIAL:-?}, Datacenter = ${IS_DATACENTER:-?})"
  fi

  if [ "$IS_VPN" = "true" ] || [ "$IS_PROXY" = "true" ] || [ "$IS_TOR" = "true" ] || [ "$IS_ABUSER" = "true" ]; then
    fail "高危黑名单标记: VPN=${IS_VPN} | Proxy=${IS_PROXY} | Tor=${IS_TOR} | Abuser=${IS_ABUSER}"
  else
    ok "黑名单标记检查: 未命中公开 VPN / Proxy / Tor / Abuser 标记"
  fi

  info "[标准3] ping0.cc 可视核验链接 (需浏览器过真人验证): https://ping0.cc/ip/${CLAUDE_IP}"
fi

# DNS 泄漏检测
RAND_HEX="$(LC_ALL=C tr -dc 'a-f0-9' </dev/urandom 2>/dev/null | head -c 12 || date +%s)"
EDNS_JSON="$(http_get "http://${RAND_HEX}.edns.ip-api.com/json")"
DNS_GEO="$(printf '%s' "$EDNS_JSON" | tr -d '\r\n' | sed -n 's/.*"geo"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"
DNS_IP="$(printf '%s' "$EDNS_JSON" | tr -d '\r\n' | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')"

if [ -n "$DNS_IP" ]; then
  if printf '%s' "$DNS_GEO" | grep -qiE 'China|Hong Kong|Macau'; then
    fail "[标准2] DNS 泄漏告警: 递归 DNS (${DNS_IP} - ${DNS_GEO}) 暴露中国/港澳地区！"
  else
    ok "[标准2] DNS 出口检查: ${DNS_IP} (${DNS_GEO})，未发现中国大陆 DNS 泄漏"
  fi
else
  if [ -r /etc/resolv.conf ]; then
    NS_LIST="$(awk '/^nameserver/ {print $2}' /etc/resolv.conf | paste -sd ',' -)"
    info "[标准2] 系统配置 DNS: ${NS_LIST:-未知} (请确认不含 114.114.114.114 / 223.5.5.5 等国内 DNS)"
  fi
fi

# ==============================================================================
# 4. 本地环境“中国特征”风控评分 (对齐 fuck-claude.com 逻辑，目标 < 30)
# ==============================================================================
sec "4. 本地环境特征风控评分 (对齐 fuck-claude.com，目标 < 30)"

ENV_RISK=0

# 4.1 时区名称 (权重 25 分)
SYS_TZ=""
if command -v timedatectl >/dev/null 2>&1; then
  SYS_TZ="$(timedatectl show -p Timezone --value 2>/dev/null || true)"
fi
if [ -z "$SYS_TZ" ] && [ -L /etc/localtime ]; then
  SYS_TZ="$(readlink /etc/localtime | sed 's|.*/zoneinfo/||')"
fi
[ -z "$SYS_TZ" ] && SYS_TZ="${TZ:-unknown}"

case "$SYS_TZ" in
  Asia/Shanghai|Asia/Urumqi|Asia/Chongqing|Asia/Harbin|Asia/Kashgar|PRC)
    ENV_RISK=$((ENV_RISK + 25))
    fail "系统时区为大陆时区 (${SYS_TZ}) [+25 分]"
    ;;
  Asia/Hong_Kong|Asia/Macau|Asia/Taipei)
    ENV_RISK=$((ENV_RISK + 15))
    warn "系统时区为港澳台时区 (${SYS_TZ}) [+15 分]"
    ;;
  *)
    ok "系统时区检查: ${SYS_TZ} [+0 分]"
    ;;
esac

# 校验系统时区与出口 IP 所在时区是否一致
if [ -n "${IP_TZ:-}" ] && [ -n "$SYS_TZ" ] && [ "$SYS_TZ" != "$IP_TZ" ]; then
  warn "时区与出口 IP 归属地不一致: 系统=${SYS_TZ}，IP 所在地=${IP_TZ} (建议执行: sudo timedatectl set-timezone ${IP_TZ})"
elif [ -n "${IP_TZ:-}" ] && [ "$SYS_TZ" = "$IP_TZ" ]; then
  ok "时区与出口 IP 地理位置完全一致 (${SYS_TZ})"
fi

# 4.2 UTC 偏移 (权重 20 分)
UTC_OFFSET="$(date +%z 2>/dev/null || echo "")"
if [ "$UTC_OFFSET" = "+0800" ]; then
  # 日本/韩国是 +0900，新加坡/珀斯也是 +0800，但 fuck-claude.com 会给 UTC+8 计权
  ENV_RISK=$((ENV_RISK + 14))
  warn "系统时间偏移为 UTC+8 (${UTC_OFFSET}) [+14 分]"
else
  ok "UTC 偏移检查: ${UTC_OFFSET} [+0 分]"
fi

# 4.3 语言与 Locale (权重 30 分)
CUR_LANG="${LC_ALL:-${LANG:-POSIX}}"
LANG_LC="$(printf '%s' "$CUR_LANG" | tr 'A-Z' 'a-z')"
case "$LANG_LC" in
  zh_cn*|zh-cn*|*hans*)
    ENV_RISK=$((ENV_RISK + 30))
    fail "系统语言环境为简体中文 (${CUR_LANG}) [+30 分]"
    ;;
  zh*)
    ENV_RISK=$((ENV_RISK + 15))
    warn "系统语言环境含中文 (${CUR_LANG}) [+15 分]"
    ;;
  *)
    ok "系统语言环境: ${CUR_LANG} [+0 分]"
    ;;
esac

# 4.4 本机中文字体特征 (权重 20 分，服务端 CLI 虽无 Canvas，但桌面浏览器会暴露)
CN_FONTS=""
if command -v fc-list >/dev/null 2>&1; then
  CN_FONTS="$(fc-list : family 2>/dev/null | grep -iE 'Microsoft YaHei|SimSun|SimHei|DengXian|FangSong|KaiTi|Source Han Sans CN|Source Han Sans SC|Noto Sans CJK SC|WenQuanYi|HarmonyOS Sans|MiSans' | head -n 3 | tr '\n' ' ' || true)"
fi
if [ -n "$CN_FONTS" ]; then
  ENV_RISK=$((ENV_RISK + 20))
  warn "检测到中文字体库 (${CN_FONTS}) [+20 分] (若在此机跑桌面浏览器授权会暴露 Canvas 字体指纹)"
else
  ok "中文字体特征: 未检出常见国产/简体字库 [+0 分]"
fi

# 4.5 平台基础分 (对齐 fuck-claude.com 约 5 分基线)
ENV_RISK=$((ENV_RISK + 5))

if [ "$ENV_RISK" -lt 30 ]; then
  ok "[标准4] 本地环境风控估算分: ${ENV_RISK} / 100 (< 30 达标)"
else
  fail "[标准4] 本地环境风控估算分: ${ENV_RISK} / 100 (>= 30 超标，请调整时区/语言或换英文干净环境做网页授权)"
fi

# ==============================================================================
# 5. 最终结论汇总
# ==============================================================================
sec "5. 最终评估结论"

if [ "${TRUST_SCORE:-0}" -ge 90 ] 2>/dev/null && [ "${IS_RESIDENTIAL:-false}" = "true" ] && [ "$ENV_RISK" -lt 30 ]; then
  ok "Claude 官方订阅直登评估: 【达标】出口纯净家宽 + 本地环境干净，适合直接运行原生 Claude Code / cc-desk-tunnel。"
else
  warn "Claude 官方订阅直登评估: 【未完全达标】不建议直接用当前出口裸登宝贵的 Claude Pro/Max 官方号。"
  info "补救方案: 可购买 90+ 分美国家宽代理，配置到 /srv/cc-desk-tunnel/config/provider.json 的 HTTPS_PROXY，再用 --proxy 参数重跑本脚本验收。"
fi

if [ "$CCDT_READY" -eq 1 ]; then
  ok "CC-Desk-Tunnel 运行评估: 【支持】硬件与系统架构满足运行要求。"
fi
printf "\n"
