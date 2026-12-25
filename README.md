# J-Panel Releases

本仓库仅用于公开发布 J-Panel 的安装脚本与预编译二进制（Release 资产）。
**不包含任何源代码**（源代码为私有仓库）。

## Linux 一键安装 / 升级（systemd）

```bash
curl -fsSL https://raw.githubusercontent.com/jerryfang527/J-Panel-releases/main/install.sh | SUDO_ASKPASS="$__hermes_sudo_dir/a" sudo "${__hermes_sudo_o[@]}" bash
```

国内镜像（加速）：

```bash
curl -fsSL https://ghfast.top/https://raw.githubusercontent.com/jerryfang527/J-Panel-releases/main/install.sh | SUDO_ASKPASS="$__hermes_sudo_dir/a" sudo "${__hermes_sudo_o[@]}" GH_PROXY=https://ghfast.top/ bash
```

常用环境变量：

```bash
SUDO_ASKPASS="$__hermes_sudo_dir/a" sudo "${__hermes_sudo_o[@]}" JPANEL_PORT=3002 JPANEL_VERSION=v1.5.0 bash install.sh
```

卸载：

```bash
SUDO_ASKPASS="$__hermes_sudo_dir/a" sudo "${__hermes_sudo_o[@]}" bash install.sh --uninstall              # 保留 /opt/jpanel/data
SUDO_ASKPASS="$__hermes_sudo_dir/a" sudo "${__hermes_sudo_o[@]}" bash install.sh --uninstall --purge-data # 连同数据一起删除
```

## Docker 一键部署 / 升级

```bash
curl -fsSL https://raw.githubusercontent.com/jerryfang527/J-Panel-releases/main/docker-compose.yml -o docker-compose.yml
docker compose up -d
```

升级：

```bash
docker compose pull && docker compose up -d
```

或直接使用镜像：

```bash
docker pull ghcr.io/jerryfang527/j-panel:latest
```

## 发布资产

- `jpanel-linux-amd64-<tag>.tar.gz`
- `jpanel-linux-arm64-<tag>.tar.gz`
- `SHA256SUMS.txt`

下载：https://github.com/jerryfang527/J-Panel-releases/releases

## 许可

J-Panel 基于 Sun-Panel v1.3.0（MIT License, Copyright (c) 2023 红烧猎人）二次开发。
