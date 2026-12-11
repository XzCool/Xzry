<div align="center">

# Xzry

**Linux 上的 HTTP / SOCKS5 TCP 转发管理器**

一条命令安装，菜单式管理，自动生成节点链接和二维码

[![Release](https://img.shields.io/github/v/release/XzCool/Xzry?style=flat-square&color=2ea44f)](https://github.com/XzCool/Xzry/releases/latest)
![Platform](https://img.shields.io/badge/platform-Linux-FCC624?style=flat-square&logo=linux&logoColor=black)
![systemd](https://img.shields.io/badge/systemd-%E2%89%A5%20247-30D475?style=flat-square)
![Python](https://img.shields.io/badge/python-%E2%89%A5%203.8-3776AB?style=flat-square&logo=python&logoColor=white)
![Shell](https://img.shields.io/badge/shell-POSIX%20sh-4EAA25?style=flat-square&logo=gnubash&logoColor=white)

**简体中文** · [English](#english)

</div>

---

## ✨ 特性

- 🔀 **一端口一上游**：每个转发端口对应一个上游 HTTP 或 SOCKS5 代理，入口沿用所选协议
- 🔑 **独立入口账密**：每条规则自动生成独立的客户端用户名和密码，不暴露上游账密
- 📱 **链接 + 二维码**：创建后直接输出节点链接和终端二维码，可随时重新查看
- ✅ **创建即自检**：经由新转发请求 `https://example.com/`，通过后才启用
- 🛡️ **systemd 守护**：进程异常退出或看门狗 30 秒无心跳时自动重启，支持开机自启
- 🌐 **中英双语菜单**：默认中文，一键切换英文

## 📋 环境要求

| 项目 | 要求 |
| --- | --- |
| 系统 | Linux，systemd 247+ 作为 PID 1 |
| 权限 | root |
| Python | 3.8+ |
| 依赖 | `python3`、`curl`、`qrencode`（缺少时脚本通过 `apt-get` / `dnf` / `yum` 自动安装） |

## 🚀 安装

在 root 终端运行：

```sh
wget -O Xzry.sh https://github.com/XzCool/Xzry/releases/latest/download/Xzry.sh && bash Xzry.sh
```

安装后随时运行：

```sh
sudo XZF        # 中文菜单
sudo XZF --en   # 英文菜单
```

## 📖 使用

### 创建转发

1. **选择协议**：在菜单中选「创建新的转发」，选 HTTP 或 SOCKS5。
2. **粘贴上游代理**：支持以下格式（输入隐藏）：
   ```text
   主机:端口:账号:密码
   账号:密码:主机:端口
   socks5://账号:密码@主机:端口
   http://账号:密码@主机:端口
   ```
   账密含分隔符时，请使用 URI 并对特殊字符做百分号编码。
3. **设置入口地址**：默认使用公网 IPv4（通过 ipify 检测，回车采用或手动输入）；已绑定域名可选「域名」。
4. **设置入口端口**：手动指定，或留空自动分配。
5. **获取节点**：连通性检查通过后，显示节点链接和二维码（只含新生成的入口账密）。

> [!IMPORTANT]
> 记得在云防火墙或安全组中放行该入口端口。

### 菜单一览

| 编号 | 功能 |
| :---: | --- |
| 1 | 查看服务器状态 |
| 2 | 创建新的转发 |
| 3 | 删除指定转发 |
| 4 | 停止所有转发（保留规则，关闭开机启动） |
| 5 | 恢复所有转发（重新开启开机启动） |
| 6 | 查看节点链接和二维码 |
| 7 | 切换到英文 |
| 0 | 退出 |

在子菜单中直接回车即可返回。

## 🔧 协议说明

- **SOCKS5**：支持 TCP CONNECT。
- **HTTP**：支持 CONNECT 和带 `Content-Length` 的普通请求，每条非 CONNECT 连接仅处理一个请求。
- 客户端若把 HTTP 链接识别为订阅，可手动选 HTTP，填写入口地址、端口及入口账密。

> [!WARNING]
> HTTP 和 SOCKS5 入口本身不加密。上游网络中断时，连接仍会受影响。

## ⬆️ 从旧版升级

升级时脚本会为已有规则生成新的入口账密，并重启正在运行的转发。

1. 在菜单第 **6** 项重新获取链接或二维码，导入客户端。
2. 如果曾分享过旧链接，请在上游平台更换原代理账密。

---

<a id="english"></a>

<div align="center">

## English

</div>

Xzry manages HTTP and SOCKS5 TCP relays on Linux. Each listening port forwards to one upstream proxy. Clients connect to the relay server's public address and port using the same protocol and newly generated relay credentials.

### ✨ Features

- 🔀 **One port, one upstream**: each listening port relays to a single upstream HTTP or SOCKS5 proxy
- 🔑 **Separate relay credentials**: every rule gets its own generated username and password
- 📱 **Link + QR code**: prints a node link and a terminal QR code, viewable again at any time
- ✅ **Built-in check**: requests `https://example.com/` through the new relay before enabling it
- 🛡️ **systemd supervision**: restarts on crash or after 30 s without a watchdog heartbeat; starts at boot
- 🌐 **Chinese and English menus**

### 📋 Requirements

| Item | Requirement |
| --- | --- |
| OS | Linux with systemd 247+ as PID 1 |
| Access | root |
| Python | 3.8+ |
| Packages | `python3`, `curl`, `qrencode` (installed automatically via `apt-get` / `dnf` / `yum` if missing) |

### 🚀 Install

Run in a root shell:

```sh
wget -O Xzry.sh https://github.com/XzCool/Xzry/releases/latest/download/Xzry.sh && bash Xzry.sh
```

Then open the menu with:

```sh
sudo XZF --en
```

Or select option 7 in the Chinese menu to switch languages.

### 📖 Usage

1. Select **Create a relay** and choose HTTP or SOCKS5.
2. Paste the upstream proxy as `host:port:user:password`, `user:password:host:port`, or a proxy URI. Use a URI with percent-encoding if credentials contain separators.
3. Choose the relay address: public IPv4 (detected via ipify; press Enter to accept or type the inbound IPv4) or a domain pointing to the server.
4. Enter a listening port, or leave it blank to allocate one automatically.
5. After the connection check passes, Xzry prints a node link and QR code that contain only the relay credentials.

> [!IMPORTANT]
> Allow client traffic to the listening port in your cloud firewall or security group.

| Option | Action |
| :---: | --- |
| 1 | View server status |
| 2 | Create a relay |
| 3 | Delete a relay |
| 4 | Stop all relays (rules kept, startup at boot disabled) |
| 5 | Resume all relays |
| 6 | Show node link and QR code |
| 7 | Switch to Chinese |
| 0 | Exit |

### 🔧 Protocol notes

- **SOCKS5**: TCP CONNECT.
- **HTTP**: CONNECT, plus plain requests with `Content-Length`; one request per non-CONNECT connection.

> [!WARNING]
> Client-to-relay traffic and authentication are unencrypted.

### ⬆️ Upgrading

Upgrades generate new relay credentials for existing rules and restart running relays. Use menu option **6** to export the new links. Rotate upstream credentials if you previously shared legacy links.
