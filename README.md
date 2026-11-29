# Claude Env Check

[![Twitter Contact](https://img.shields.io/badge/Twitter_%2F_X-@zixunclub-000000?style=for-the-badge&logo=x&logoColor=white)](https://x.com/zixunclub)
[![AI Store](https://img.shields.io/badge/AI_商店-51xueai.org-10B981?style=for-the-badge)](https://51xueai.org)
[![Platform](https://img.shields.io/badge/Platform-Linux_%7C_macOS_%7C_Windows-0078D6?style=for-the-badge)](#)
[![License](https://img.shields.io/badge/License-MIT-F59E0B?style=for-the-badge)](./LICENSE)

> 🐦 **有任何问题联系推特：[https://x.com/zixunclub](https://x.com/zixunclub)（`@zixunclub`）**  
> 🛒 **AI 商店：[https://51xueai.org](https://51xueai.org)**  
> ✦ **作者 / 归属**：`nnnnbbbplus`（[@Dgkncn](https://github.com/Dgkncn)）原创开源

跨平台、零额外依赖的 **Claude 登录风控环境 / 家宽 IP 纯净度 / 网卡 MAC 指纹 / CC-Desk-Tunnel 部署兼容性** 一键检测脚本。

支持 **Linux**（Debian / Ubuntu / Armbian / CentOS / Alpine）、**macOS** 与 **Windows 10/11**，全程只读检测，不修改任何系统配置。

---

## 一、快速一键运行

### 1. Linux / macOS

**免下载一键检测当前机器出口：**
```bash
curl -fsSL https://raw.githubusercontent.com/Dgkncn/claude-env-check/main/check-claude-env.sh | bash
```

**指定新购买的家宽代理（HTTP / SOCKS5）直接预检评分（无需先改任何业务配置）：**
```bash
# 测试 HTTP 代理
curl -fsSL https://raw.githubusercontent.com/Dgkncn/claude-env-check/main/check-claude-env.sh | bash -s -- --proxy "http://user:pass@203.0.113.10:8080"

# 测试 SOCKS5 代理
curl -fsSL https://raw.githubusercontent.com/Dgkncn/claude-env-check/main/check-claude-env.sh | bash -s -- --proxy "socks5h://user:pass@203.0.113.10:1080"
```

**下载到本地反复使用：**
```bash
curl -fsSLO https://raw.githubusercontent.com/Dgkncn/claude-env-check/main/check-claude-env.sh
chmod +x check-claude-env.sh
./check-claude-env.sh
```

---

### 2. Windows (PowerShell 5.1 / PowerShell 7)

**免下载一键检测本机与当前网络：**
```powershell
irm https://raw.githubusercontent.com/Dgkncn/claude-env-check/main/check-claude-env.ps1 | iex
```

**指定本地代理端口或远程家宽代理一键测试：**
```powershell
$env:CLAUDE_CHECK_PROXY = "http://127.0.0.1:7890"
irm https://raw.githubusercontent.com/Dgkncn/claude-env-check/main/check-claude-env.ps1 | iex
Remove-Item Env:\CLAUDE_CHECK_PROXY -ErrorAction SilentlyContinue
```

**下载到本地运行：**
```powershell
Invoke-WebRequest -Uri "https://raw.githubusercontent.com/Dgkncn/claude-env-check/main/check-claude-env.ps1" -OutFile "check-claude-env.ps1"
powershell -ExecutionPolicy Bypass -File .\check-claude-env.ps1 -Proxy "http://user:pass@203.0.113.10:8080"
```

---

## 二、检测指标与达标标准

| 检测模块 | 具体检查项 | 推荐达标标准（官方订阅直登） |
| :--- | :--- | :--- |
| **1. IP 信任分与原生属性** | 调用 `ip.net.coffee` 风险接口，检查 `trust_score`、住宅属性（`isResidential`）、机房标记（`is_datacenter`）、历史滥用分（`abuser_score`）及黑名单（VPN/Proxy/Tor/Abuser） | **信任分 >= 90 分**，且 `Residential = true`、`Datacenter = false` |
| **2. 路由一致性与 DNS 泄漏** | 对比 `claude.ai/cdn-cgi/trace` 与 `1.1.1.1/cdn-cgi/trace` 出口 IP 是否一致、是否落入受限地区（CN/HK/MO/RU 等），并通过随机子域探测实际递归 DNS 归属地 | 出口 IP 完全一致、位于支持地区、**递归 DNS 不含中国大陆/港澳节点** |
| **3. 纯净度可视复核** | 自动生成当前实际出口对应的 `ping0.cc/ip/<IP>` 直达链接 | 浏览器过人机验证后确认 **原生 IP + 家庭宽带 + AI 适用性绿色** |
| **4. 本地环境中国特征分** | 对齐 `fuck-claude.com` 检测逻辑：评估系统时区（如 `Asia/Shanghai`）、`UTC+8` 偏移、系统语言（`zh-CN`）、中文字体库（微软雅黑/苹方/思源黑体等），并**核对系统时区与出口 IP 城市时区是否一致** | **环境风控分 < 30 分**，且系统时区与出口 IP 归属地一致 |
| **5. 网卡 MAC 与硬件指纹** | 枚举活跃网卡 MAC 地址，自动识别虚拟化网卡 OUI（`QEMU/KVM`、`VMware`、`Hyper-V`、`VirtualBox`、`Proxmox`、Docker）与物理厂商 OUI；检测公网 IPv6 是否含 `ff:fe`（SLAAC EUI-64 真实硬件 MAC 暴露） | 知悉当前虚拟化暴露特征；若启用公网 IPv6，**不应包含 `ff:fe` 硬件地址泄漏** |
| **6. CC-Desk-Tunnel 环境** | 检查 CPU 架构（`x86_64` / `arm64`）、虚拟化限制（如 OpenVZ/LXC）、可用物理内存与 Swap、剩余磁盘、Docker 状态及 `8787` 端口占用 | 磁盘剩余 >= 5 GB；1 GB 小内存机型建议保留 >= 1 GB Swap 并限制单并发 |

---

## 三、廉价 VPS 挂载美国家宽静态住宅 IP 配置方案

如果你手头的云服务器（如普通机房 VPS）与国内连接速度快，但自身机房 IP 信任分偏低（如 50～85 分），无需更换服务器，只需为服务端挂载一条 **90+ 分的美国家宽静态住宅代理（ISP Proxy）** 作为模型请求落地出口：

### 方案 A：家宽服务商提供 `HTTP` 代理（最省事）

1. 先在 VPS 上用本脚本带 `--proxy` 验收家宽 IP 达标（`>= 90` 分且 `Residential = true`）。
2. 将 VPS 系统时区对齐到该家宽 IP 所在时区（脚本会自动提示对应时区名）：
   ```bash
   sudo timedatectl set-timezone America/Los_Angeles
   ```
3. 编辑 `/srv/cc-desk-tunnel/config/provider.json`（**务必保留 `NO_PROXY` 排除本机回环**）：
   ```json
   {
     "env": {
       "HTTPS_PROXY": "http://user:pass@203.0.113.10:8080",
       "HTTP_PROXY": "http://user:pass@203.0.113.10:8080",
       "NO_PROXY": "127.0.0.1,localhost"
     }
   }
   ```
4. 重启服务生效：
   ```bash
   sudo cc-desk-tunnel restart
   ```

### 方案 B：家宽服务商仅提供 `SOCKS5` 协议

Claude Code 底层基于 Bun 构建，**不支持直接在 `HTTPS_PROXY` 中填 `socks5://`**，否则会报协议不支持错误。解决方法：

1. 在宿主机用 `xray` / `sing-box` / `gost` 创建一个仅监听 Docker 网桥地址 `172.17.0.1`（如 `172.17.0.1:10808`，切勿绑 `0.0.0.0` 暴露到公网）的本地 **HTTP 入站**，出站转发至你购买的 **SOCKS5 家宽代理**。
2. 在 `/srv/cc-desk-tunnel/config/provider.json` 中填写：
   ```json
   {
     "env": {
       "HTTPS_PROXY": "http://172.17.0.1:10808",
       "HTTP_PROXY": "http://172.17.0.1:10808",
       "NO_PROXY": "127.0.0.1,localhost,172.17.0.1"
     }
   }
   ```
3. 重启 `cc-desk-tunnel` 即可。

---

## 四、⚠️ 注意事项与防封避坑指南（必读）

1. **严格区分「服务端 CLI 环境」与「本地浏览器网页授权环境」**
   - Linux 服务器命令行跑出来环境分 `< 10` 分，**不代表你在自己的中文 Windows / Mac 普通浏览器里点登录链接就安全**！
   - 当你在浏览器打开 `claude.ai` 注册、绑卡或完成 `claude auth login` 网页授权时，网页会采集浏览器的 **Canvas 中文字体（微软雅黑等）、`Asia/Shanghai` 时区、`zh-CN` 语言头以及 WebRTC 本机 IP**。
   - **正确做法**：网页注册、绑卡和点 OAuth 授权链接时，请使用英文无痕环境或防关联指纹浏览器（语言设为 `en-US`、时区对齐出口 IP、禁用 WebRTC），并走**与服务端完全相同的那条家宽出口 IP**。
2. **保持「注册 IP、支付账单地址、日常请求出口」三处一致**
   - 避免注册用节点 A、绑卡账单填地区 B、日常请求走机房节点 C，更不要同一账号多地 IP 同时并发在线。
3. **配置代理时切勿遗漏 `NO_PROXY`**
   - 在 `cc-desk-tunnel` 中设置 `HTTP_PROXY` / `HTTPS_PROXY` 时，必须加上 `"NO_PROXY": "127.0.0.1,localhost"`（若经 Docker 网桥本地转发则再加上 `172.17.0.1`），否则容器内回环通信（设备 SSH 隧道和本地 OpenTelemetry 用量统计）会被错误发往外部代理而中断。
4. **小内存服务器（1 GB RAM）防爆内存设置**
   - 单个活跃 Claude Code 进程约占 300 MB 内存。若服务器仅 1 GB 内存（尤其是同时还运行着代理/内网穿透等其他服务），请在 `/srv/cc-desk-tunnel/config/service.env` 中添加 `PROXY_MAX_RUNS='1'` 并确保开启至少 1 GB Swap 或 `zram`。
5. **控制 5 小时窗口使用频率，长任务优先用 `ccdt` 终端**
   - 避免使用定时脚本 24 小时卡点连续跑满每个 5 小时额度窗口（极易触发反滥用/共享审查）。
   - 在 `cc-desk-tunnel` 中，经 Agent SDK（图形界面）消耗 5 小时窗口额度的比例约为交互式 CLI 的两倍；额度紧张或执行长任务时，优先使用 `ccdt` 终端打开同一会话。
6. **单个官方订阅号不要套娃第三方 API 反代**
   - 如果你只有一个自用的 Claude Pro/Max 官方订阅号且只用 Claude Code，请直接在 `cc-desk-tunnel` 中原生登录使用；不要先用 API 转换网关把订阅转成 API 再喂回给 Claude Code，以免平白引入无头模式与外部工具桥接特征。
7. **开启公网 IPv6 时注意 EUI-64 硬件 MAC 泄漏**
   - 部分系统默认通过 SLAAC EUI-64 生成公网 IPv6 地址（地址中间带 `ff:fe`），会把网卡真实物理 MAC 地址直接暴露给目标网站。若脚本提示该警告，建议在系统中开启 IPv6 隐私临时地址（Linux 设置 `net.ipv6.conf.all.use_tempaddr = 2`）。
8. **凭据与隐私安全**
   - 本脚本纯本地只读运行，不会向第三方上报任何服务器信息。
   - 分享运行截图或提交 Issue 时，请务必打码遮盖你的**真实服务器 IP、家宽代理账号密码、网卡 MAC 地址以及 `cc-desk-tunnel` 服务凭据**。

---

## 五、📬 联系方式与问题反馈 (Contact & Links)

- 🐦 **有问题联系推特 / X**：[https://x.com/zixunclub](https://x.com/zixunclub)（`@zixunclub`）
- 🛒 **AI 商店**：[https://51xueai.org](https://51xueai.org)
- 🤝 **友情链接**：[LinuxDo 开源社区 (https://linux.do/)](https://linux.do/)
- ⭐ 如果本项目对你有帮助，欢迎点个 **Star** 支持！

---

## License

[MIT](LICENSE)

<div align="center">

### 📢 **有任何问题联系推特：[https://x.com/zixunclub](https://x.com/zixunclub)**

[![Twitter Follow](https://img.shields.io/badge/X%20(Twitter)-%40zixunclub-000000?style=for-the-badge&logo=x&logoColor=white)](https://x.com/zixunclub)
[![AI Store](https://img.shields.io/badge/AI%20商店-51xueai.org-10B981?style=for-the-badge)](https://51xueai.org)

</div>
