<#
.SYNOPSIS
  Claude Code & CC-Desk-Tunnel 环境 / IP 纯净度 / MAC 指纹综合检测脚本 (Windows 版)
.DESCRIPTION
  兼容 Windows PowerShell 5.1 与 PowerShell 7+，无需安装额外依赖。
  支持 -Proxy 参数在绑定前直接测试新购买的美国家宽代理。
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File .\check-claude-env.ps1
  powershell -ExecutionPolicy Bypass -File .\check-claude-env.ps1 -Proxy "http://user:pass@1.2.3.4:8080"
  powershell -ExecutionPolicy Bypass -File .\check-claude-env.ps1 -Proxy "socks5h://user:pass@1.2.3.4:1080"
#>

param(
    [string]$Proxy = $env:CLAUDE_CHECK_PROXY
)
if ($null -eq $Proxy) { $Proxy = "" }

$ErrorActionPreference = "SilentlyContinue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Write-Ok([string]$Msg)   { Write-Host "  [通过] " -ForegroundColor Green -NoNewline; Write-Host $Msg }
function Write-Warn([string]$Msg) { Write-Host "  [警告] " -ForegroundColor Yellow -NoNewline; Write-Host $Msg }
function Write-Fail([string]$Msg) { Write-Host "  [风险] " -ForegroundColor Red -NoNewline; Write-Host $Msg }
function Write-Info([string]$Msg) { Write-Host "  [信息] " -ForegroundColor Cyan -NoNewline; Write-Host $Msg }
function Write-Sec([string]$Title){ Write-Host "`n=== $Title ===" -ForegroundColor White }

function Invoke-CurlText([string]$Url, [string[]]$ExtraArgs = @()) {
    $argsList = @("-fsSL", "-m", "10")
    if ($Proxy -ne "") {
        $argsList += @("-x", $Proxy)
    }
    if ($ExtraArgs.Count -gt 0) {
        $argsList += $ExtraArgs
    }
    $argsList += $Url
    $out = & curl.exe @argsList 2>$null
    if ($LASTEXITCODE -ne 0 -or $null -eq $out) { return "" }
    return ($out -join "`n").Trim()
}

function Get-MacOuiType([string]$Mac) {
    $clean = $Mac.ToLower().Replace("-", ":")
    if ($clean.Length -lt 8) { return "未知" }
    $prefix = $clean.Substring(0, 8)
    $secondHex = $clean.Substring(1, 1)
    switch -Wildcard ($prefix) {
        "52:54:00" { return "QEMU/KVM 虚拟网卡" }
        "00:0c:29" { return "VMware 虚拟网卡" }
        "00:50:56" { return "VMware 虚拟网卡" }
        "00:05:69" { return "VMware 虚拟网卡" }
        "00:15:5d" { return "Hyper-V / WSL 虚拟网卡" }
        "08:00:27" { return "VirtualBox 虚拟网卡" }
        "0a:00:27" { return "VirtualBox 虚拟网卡" }
        "00:16:3e" { return "Xen 虚拟网卡" }
        "bc:24:11" { return "Proxmox VE 虚拟网卡" }
        "00:1c:42" { return "Parallels 虚拟网卡" }
        default {
            if ($secondHex -match "[26ae]") {
                return "本地管理/随机隐私或虚拟网卡 MAC (LAA)"
            }
            return "物理硬件厂商 OUI (真实网卡特征)"
        }
    }
}

Write-Host "======================================================================" -ForegroundColor White
Write-Host "   Claude 登录风控 & CC-Desk-Tunnel 客户端环境检测 (Windows 版)       " -ForegroundColor White
Write-Host "======================================================================" -ForegroundColor White
if ($Proxy -ne "") {
    Write-Info "当前启用指定代理测试出口: $Proxy"
}

# ==============================================================================
# 1. Windows 系统与客户端运行环境
# ==============================================================================
Write-Sec "1. 系统硬件与 CC-Desk-Tunnel 客户端环境"

$os = Get-CimInstance Win32_OperatingSystem
$cs = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$sysDrive = Get-PSDrive -Name ($env:SystemDrive.TrimEnd(':'))

$memTotalMB = [math]::Round($os.TotalVisibleMemorySize / 1024)
$memFreeMB  = [math]::Round($os.FreePhysicalMemory / 1024)
$diskFreeGB = [math]::Round($sysDrive.Free / 1GB, 1)
$arch       = $env:PROCESSOR_ARCHITECTURE

Write-Info "系统版本: $($os.Caption) ($($os.Version), $arch)"
Write-Info "处理器  : $($cpu.Name.Trim()) ($($cs.NumberOfLogicalProcessors) 逻辑核心) | 型号: $($cs.Manufacturer) $($cs.Model)"
Write-Info "内存磁盘: 总计 $memTotalMB MB (空闲 $memFreeMB MB) | 系统盘剩余: $diskFreeGB GB"

if ($arch -eq "AMD64") {
    Write-Ok "CPU 架构 x64：原生支持 CC-Desk-Tunnel Windows 桌面客户端与 ccdt 终端"
} else {
    Write-Warn "CPU 架构 $arch：Windows 官方安装包优先面向 x64"
}

$ccdtCmd = Get-Command ccdt -ErrorAction SilentlyContinue
if ($ccdtCmd) {
    Write-Ok "已检测到 ccdt 终端客户端: $($ccdtCmd.Source)"
} else {
    Write-Info "尚未安装 ccdt 客户端 (安装桌面版会自动内置)"
}

# ==============================================================================
# 2. 网卡 MAC 地址与虚拟化/隐私特征检测
# ==============================================================================
Write-Sec "2. 网卡 MAC 地址与硬件指纹检测"

$adapters = Get-NetAdapter | Where-Object { $_.Status -eq "Up" -and $_.MacAddress }
if (-not $adapters) {
    $adapters = Get-CimInstance Win32_NetworkAdapter | Where-Object { $_.NetEnabled -eq $true -and $_.MACAddress }
}

if ($adapters) {
    foreach ($nic in $adapters) {
        $mac = if ($nic.MacAddress) { $nic.MacAddress } else { $nic.MACAddress }
        $name = if ($nic.Name) { $nic.Name } else { $nic.NetConnectionID }
        $desc = $nic.InterfaceDescription
        $ouiType = Get-MacOuiType $mac
        Write-Info "接口 [$name] ($desc) -> MAC: $mac [$ouiType]"
    }
} else {
    Write-Warn "未能读取到活跃网卡 MAC 地址"
}

# ==============================================================================
# 3. 出口 IP 纯净度、Claude 信任分与 DNS 泄漏检测
# ==============================================================================
Write-Sec "3. 出口 IP 纯净度与 Claude 风控标准检测"

$claudeTrace = Invoke-CurlText "https://claude.ai/cdn-cgi/trace"
$cfTrace     = Invoke-CurlText "https://1.1.1.1/cdn-cgi/trace"

$claudeIp = ""; $claudeLoc = ""; $claudeColo = ""; $claudeWarp = ""; $cfIp = ""
foreach ($line in ($claudeTrace -split "`n")) {
    if ($line -match "^ip=(.+)$")   { $claudeIp   = $Matches[1].Trim() }
    if ($line -match "^loc=(.+)$")  { $claudeLoc  = $Matches[1].Trim() }
    if ($line -match "^colo=(.+)$") { $claudeColo = $Matches[1].Trim() }
    if ($line -match "^warp=(.+)$") { $claudeWarp = $Matches[1].Trim() }
}
foreach ($line in ($cfTrace -split "`n")) {
    if ($line -match "^ip=(.+)$")   { $cfIp = $Matches[1].Trim() }
}

$trustScore = 0
$isResidential = $false
$ipTz = ""

if ([string]::IsNullOrEmpty($claudeIp)) {
    Write-Fail "无法连接 https://claude.ai/cdn-cgi/trace，请确认已开启代理或检查代理地址！"
} else {
    Write-Info "Claude.ai 出口 IP : $claudeIp (国家/地区: $claudeLoc, CF 节点: $claudeColo, WARP: $claudeWarp)"
    if ($cfIp -ne "" -and $cfIp -ne $claudeIp) {
        Write-Warn "分流出口不一致: 访问 1.1.1.1 为 $cfIp，访问 claude.ai 为 $claudeIp (存在分流规则差异)"
    } else {
        Write-Ok "出口路由一致: 默认 Cloudflare 出口与 Claude.ai 出口均为 $claudeIp"
    }

    if (@("CN", "HK", "MO", "RU", "KP", "IR", "SY") -contains $claudeLoc) {
        Write-Fail "出口位于 Anthropic 受限封锁地区 ($claudeLoc)，严禁在此网络下登录或注册官方号！"
    } else {
        Write-Ok "出口国家/地区 ($claudeLoc) 在 Anthropic 支持范围内"
    }

    # 检查公网 IPv6 与 EUI-64 MAC 泄漏
    $ipv6Args = @("-6", "-fsSL", "-m", "5")
    if ($Proxy -ne "") { $ipv6Args += @("-x", $Proxy) }
    $ipv6Args += "https://api64.ipify.org"
    $ipv6Out = (& curl.exe @ipv6Args 2>$null) -join ""
    if ($ipv6Out -match ":.*ff:fe") {
        Write-Warn "检测到公网 IPv6 ($ipv6Out) 含 ff:fe (EUI-64)，会暴露物理网卡 MAC 地址！"
    } elseif ($ipv6Out -ne "") {
        Write-Info "公网 IPv6 出口: $ipv6Out (未发现 EUI-64 MAC 泄漏)"
    } else {
        Write-Info "公网 IPv6 出口: 未启用 (纯 IPv4，无 IPv6 旁路直连泄漏风险)"
    }

    # 查询 ip.net.coffee 评分接口
    $riskRaw = Invoke-CurlText "https://ip.net.coffee/api/iprisk/$claudeIp" @("-H", "Referer: https://ip.net.coffee/claude/")
    if ($riskRaw -ne "") {
        try {
            $risk = $riskRaw | ConvertFrom-Json
            if ($null -ne $risk.trust_score) { $trustScore = [int]$risk.trust_score }
            $isResidential = [bool]$risk.isResidential
            $isDatacenter  = [bool]$risk.is_datacenter
            $ipTz          = [string]$risk.timezone
            Write-Info "IP 归属详情   : $($risk.country) / $($risk.city) | 运营商: $($risk.company_name) (AS$($risk.asn), 类型: $($risk.company_type))"
            if ($risk.abuser_score) {
                Write-Info "历史滥用评分  : $($risk.abuser_score)"
            }

            if ($trustScore -ge 90) {
                Write-Ok "[标准1] ip.net.coffee 信任分: $trustScore / 100 (>= 90 达标，纯净度优异)"
            } elseif ($trustScore -ge 70) {
                Write-Warn "[标准1] ip.net.coffee 信任分: $trustScore / 100 (低于 90 分标准，存在一定风控风险)"
            } else {
                Write-Fail "[标准1] ip.net.coffee 信任分: $trustScore / 100 (远低于 90 分标准，不建议直接登录/注册官方号！)"
            }

            if ($isResidential -and (-not $isDatacenter)) {
                Write-Ok "IP 原生属性   : 住宅家宽 IP (Residential = True, Datacenter = False)"
            } else {
                Write-Fail "IP 原生属性   : 机房/非住宅 IP (Residential = $isResidential, Datacenter = $isDatacenter)"
            }

            if ($risk.is_vpn -or $risk.is_proxy -or $risk.is_tor -or $risk.is_abuser) {
                Write-Fail "高危黑名单标记: VPN=$($risk.is_vpn) | Proxy=$($risk.is_proxy) | Tor=$($risk.is_tor) | Abuser=$($risk.is_abuser)"
            } else {
                Write-Ok "黑名单标记检查: 未命中公开 VPN / Proxy / Tor / Abuser 标记"
            }
        } catch {
            Write-Warn "解析 ip.net.coffee 响应失败"
        }
    }
    Write-Info "[标准3] ping0.cc 可视核验链接 (需浏览器过真人验证): https://ping0.cc/ip/$claudeIp"
}

# DNS 泄漏检测
$randHex = -join ((1..12) | ForEach-Object { "{0:x}" -f (Get-Random -Max 16) })
$ednsRaw = Invoke-CurlText "http://$randHex.edns.ip-api.com/json"
$ednsPrinted = $false
if ($ednsRaw -ne "") {
    try {
        $edns = $ednsRaw | ConvertFrom-Json
        if ($edns.dns.ip) {
            $ednsPrinted = $true
            if ($edns.dns.geo -match "China|Hong Kong|Macau") {
                Write-Fail "[标准2] DNS 泄漏告警: 递归 DNS ($($edns.dns.ip) - $($edns.dns.geo)) 暴露中国/港澳地区！请开启代理 TUN/Fake-IP 或远程 DNS！"
            } else {
                Write-Ok "[标准2] DNS 出口检查: $($edns.dns.ip) ($($edns.dns.geo))，未发现中国大陆 DNS 泄漏"
            }
        }
    } catch {}
}
if (-not $ednsPrinted) {
    $localDns = (Get-DnsClientServerAddress -AddressFamily IPv4 | Where-Object { $_.ServerAddresses } | Select-Object -ExpandProperty ServerAddresses -Unique) -join ", "
    Write-Info "[标准2] 本机网卡配置 DNS: $localDns (代理模式下请确保开启远程 DNS / Fake-IP 防国内 DNS 抢答)"
}

# ==============================================================================
# 4. 本机环境“中国特征”风控评分 (对齐 fuck-claude.com 逻辑，目标 < 30)
# ==============================================================================
Write-Sec "4. 本机网页授权环境特征评分 (对齐 fuck-claude.com，目标 < 30)"

$envRisk = 0
$tz = Get-TimeZone
$utcHours = $tz.BaseUtcOffset.TotalHours
$culture = (Get-Culture).Name.ToLower()

# 4.1 时区检查
if ($tz.Id -match "China Standard Time" -or $utcHours -eq 8) {
    $envRisk += 35
    Write-Fail "系统时区为东八区 ($($tz.Id), UTC+$utcHours) [+35 分]"
} else {
    Write-Ok "系统时区检查: $($tz.Id) (UTC$utcHours) [+0 分]"
}

# 4.2 语言区域检查
if ($culture.StartsWith("zh-cn") -or $culture.Contains("hans")) {
    $envRisk += 30
    Write-Fail "系统语言区域为简体中文 ($culture) [+30 分]"
} elseif ($culture.StartsWith("zh")) {
    $envRisk += 15
    Write-Warn "系统语言区域含中文 ($culture) [+15 分]"
} else {
    Write-Ok "系统语言区域: $culture [+0 分]"
}

# 4.3 Windows 中文字体特征检查 (浏览器 Canvas 必测项)
$fontsDir = Join-Path $env:WINDIR "Fonts"
$cnFontFiles = @("msyh.ttc", "msyh.ttf", "simsun.ttc", "simhei.ttf", "deng.ttf", "HarmonyOS_Sans_SC_Regular.ttf")
$foundFonts = @()
foreach ($f in $cnFontFiles) {
    if (Test-Path (Join-Path $fontsDir $f)) { $foundFonts += $f }
}
if ($foundFonts.Count -gt 0) {
    $envRisk += 20
    Write-Warn "检测到本机含简体中文字体 ($($foundFonts -join ', ')) [+20 分] (普通浏览器打开网页会被 Canvas 识别为中文系统)"
} else {
    Write-Ok "本机字库检查: 未检出常见简体中文字库 [+0 分]"
}

$envRisk += 8 # Windows 平台基准分

if ($envRisk -lt 30) {
    Write-Ok "[标准4] 本机浏览器环境风控估算分: $envRisk / 100 (< 30 达标)"
} else {
    Write-Fail "[标准4] 本机浏览器环境风控估算分: $envRisk / 100 (>= 30 超标！)"
    Write-Info "提示: 本机是中文 Windows 时，跑 ccdt / 桌面客户端连远程服务器不受影响；但【注册账号、绑卡、点网页 OAuth 授权】建议在远程英文环境或防关联指纹浏览器(英文+对齐出口时区+禁 WebRTC)中进行！"
}

# ==============================================================================
# 5. 最终结论汇总
# ==============================================================================
Write-Sec "5. 最终评估结论"

if ($trustScore -ge 90 -and $isResidential -and $envRisk -lt 30) {
    Write-Ok "综合评估: 【全部达标】当前出口 IP 与本机环境均符合高标准 Claude 登录要求。"
} elseif ($trustScore -ge 90 -and $isResidential) {
    Write-Warn "综合评估: 【出口 IP 达标，但本机为中文桌面环境】代理 IP 纯净度优秀 ($trustScore 分家宽)，网页注册/授权时注意用指纹浏览器隔离中文时区与字体即可。"
} else {
    Write-Warn "综合评估: 【出口 IP 未达 90+ 家宽标准】不建议直接用当前出口注册或裸登 Claude 官方订阅号。"
}
Write-Host ""
