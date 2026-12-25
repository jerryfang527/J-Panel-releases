#!/usr/bin/env bash
set -euo pipefail

# J-Panel Linux 一键安装 / 升级 / 卸载脚本 (systemd)
# 仓库: https://github.com/jerryfang527/J-Panel-releases
#
# 用法:
#   全新安装或原地升级（保留 /opt/jpanel/data）:
#     sudo bash install.sh
#     curl -fsSL https://raw.githubusercontent.com/jerryfang527/J-Panel-releases/main/install.sh | sudo bash
#
#   自定义环境变量:
#     sudo JPANEL_PORT=3002 ALLOW_LAN_FETCH=true bash install.sh
#     sudo JPANEL_VERSION=v1.0.0 bash install.sh
#     sudo HTTP_PROXY=http://127.0.0.1:7890 HTTPS_PROXY=http://127.0.0.1:7890 NO_PROXY=127.0.0.1,localhost bash install.sh
#     sudo GH_PROXY=https://ghfast.top/ bash install.sh
#
#   卸载（默认保留 /opt/jpanel/data）:
#     sudo bash install.sh --uninstall
#     sudo bash install.sh --uninstall --purge-data

REPO="jerryfang527/J-Panel-releases"
INSTALL_DIR="/opt/jpanel"
DATA_DIR="${INSTALL_DIR}/data"
SERVICE_NAME="jpanel"
SERVICE_FILE="/etc/systemd/system/${SERVICE_NAME}.service"
ENV_FILE="${INSTALL_DIR}/jpanel.env"

JPANEL_PORT="${JPANEL_PORT:-3002}"
ALLOW_LAN_FETCH="${ALLOW_LAN_FETCH:-true}"
JPANEL_VERSION="${JPANEL_VERSION:-latest}"
GH_PROXY="${GH_PROXY:-}"

UNINSTALL=false
PURGE_DATA=false

for arg in "$@"; do
  case "$arg" in
    --uninstall)
      UNINSTALL=true
      ;;
    --purge-data)
      PURGE_DATA=true
      ;;
    -h|--help)
      sed -n '3,22p' "$0"
      exit 0
      ;;
    *)
      echo "未知参数: $arg" >&2
      exit 1
      ;;
  esac
done

log() { echo "[J-Panel] $*"; }
err() { echo "[J-Panel ERROR] $*" >&2; }

if [[ "${EUID}" -ne 0 ]]; then
  err "请使用 root 或 sudo 运行此脚本"
  exit 1
fi

if ! command -v systemctl >/dev/null 2>&1; then
  err "未检测到 systemd (systemctl)，本脚本仅支持基于 systemd 的 Linux 发行版"
  exit 1
fi

if [[ "${UNINSTALL}" == "true" ]]; then
  log "正在卸载 ${SERVICE_NAME}..."
  systemctl stop "${SERVICE_NAME}" 2>/dev/null || true
  systemctl disable "${SERVICE_NAME}" 2>/dev/null || true
  rm -f "${SERVICE_FILE}"
  systemctl daemon-reload
  if [[ "${PURGE_DATA}" == "true" ]]; then
    log "正在删除程序与数据目录 ${INSTALL_DIR}..."
    rm -rf "${INSTALL_DIR}"
  else
    log "正在删除程序文件（保留数据目录 ${DATA_DIR}）..."
    rm -rf "${INSTALL_DIR}/jpanel" "${INSTALL_DIR}/web" "${ENV_FILE}"
  fi
  log "卸载完成。"
  exit 0
fi

# 检查依赖
for cmd in curl tar sha256sum; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "缺少依赖命令: $cmd，请先安装后重试"
    exit 1
  fi
done

# 检测架构
RAW_ARCH="$(uname -m)"
case "${RAW_ARCH}" in
  x86_64|amd64)
    ARCH="amd64"
    ;;
  aarch64|arm64)
    ARCH="arm64"
    ;;
  *)
    err "暂不支持的 CPU 架构: ${RAW_ARCH}（支持 amd64 / arm64）"
    exit 1
    ;;
esac

# 解析目标版本
if [[ "${JPANEL_VERSION}" == "latest" ]]; then
  log "正在查询最新版本..."
  LATEST_TAG="$(curl -fsSL --connect-timeout 10 --max-time 20 \
    -H "Accept: application/vnd.github+json" \
    "https://api.github.com/repos/${REPO}/releases/latest" \
    | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1 || true)"
  if [[ -z "${LATEST_TAG}" ]]; then
    err "无法从 GitHub API 获取最新版本，请手动指定 JPANEL_VERSION=v1.0.0 或设置代理/GH_PROXY"
    exit 1
  fi
  VERSION_TAG="${LATEST_TAG}"
else
  VERSION_TAG="${JPANEL_VERSION}"
  [[ "${VERSION_TAG}" != v* ]] && VERSION_TAG="v${VERSION_TAG}"
fi

ASSET_NAME="jpanel-linux-${ARCH}-${VERSION_TAG}.tar.gz"
DOWNLOAD_BASE="https://github.com/${REPO}/releases/download/${VERSION_TAG}"
if [[ -n "${GH_PROXY}" ]]; then
  GH_PROXY="${GH_PROXY%/}/"
  DOWNLOAD_BASE="${GH_PROXY}${DOWNLOAD_BASE}"
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

log "正在下载 ${ASSET_NAME} ..."
curl -fL --retry 3 --connect-timeout 15 -o "${TMP_DIR}/${ASSET_NAME}" "${DOWNLOAD_BASE}/${ASSET_NAME}"

# 校验 SHA256（若发布页提供 SHA256SUMS.txt）
if curl -fsSL --connect-timeout 10 -o "${TMP_DIR}/SHA256SUMS.txt" "${DOWNLOAD_BASE}/SHA256SUMS.txt"; then
  EXPECTED_SUM="$(grep "  ${ASSET_NAME}$" "${TMP_DIR}/SHA256SUMS.txt" | awk '{print $1}' | head -n 1 || true)"
  if [[ -n "${EXPECTED_SUM}" ]]; then
    ACTUAL_SUM="$(sha256sum "${TMP_DIR}/${ASSET_NAME}" | awk '{print $1}')"
    if [[ "${EXPECTED_SUM}" != "${ACTUAL_SUM}" ]]; then
      err "SHA256 校验失败！期望 ${EXPECTED_SUM}，实际 ${ACTUAL_SUM}"
      exit 1
    fi
    log "SHA256 校验通过。"
  fi
fi

# 停止旧服务（原地升级）
IS_UPGRADE=false
if [[ -f "${INSTALL_DIR}/jpanel" ]]; then
  IS_UPGRADE=true
  log "检测到已安装的 J-Panel，执行原地升级（保留 ${DATA_DIR}）..."
  systemctl stop "${SERVICE_NAME}" 2>/dev/null || true
fi

mkdir -p "${INSTALL_DIR}" "${DATA_DIR}" "${TMP_DIR}/extract"
tar -xzf "${TMP_DIR}/${ASSET_NAME}" -C "${TMP_DIR}/extract"

# 兼容压缩包根目录平铺或带单层目录
SRC_DIR="${TMP_DIR}/extract"
if [[ ! -f "${SRC_DIR}/jpanel" ]]; then
  FOUND_BIN="$(find "${TMP_DIR}/extract" -maxdepth 2 -type f -name 'jpanel' | head -n 1 || true)"
  if [[ -z "${FOUND_BIN}" ]]; then
    err "压缩包中未找到 jpanel 可执行文件"
    exit 1
  fi
  SRC_DIR="$(dirname "${FOUND_BIN}")"
fi

# 仅替换二进制与前端静态资源，绝不覆盖 data/
cp -f "${SRC_DIR}/jpanel" "${INSTALL_DIR}/jpanel"
chmod +x "${INSTALL_DIR}/jpanel"
if [[ -d "${SRC_DIR}/web" ]]; then
  rm -rf "${INSTALL_DIR}/web"
  cp -a "${SRC_DIR}/web" "${INSTALL_DIR}/web"
fi

# 生成默认配置（若不存在）
mkdir -p "${DATA_DIR}/conf" "${DATA_DIR}/uploads" "${DATA_DIR}/database"
if [[ ! -f "${DATA_DIR}/conf/conf.ini" ]]; then
  cat > "${DATA_DIR}/conf/conf.ini" <<EOF
[base]
http_port=${JPANEL_PORT}
database_drive=sqlite
source_path=${DATA_DIR}/uploads
source_temp_path=${DATA_DIR}/temp
runtime_path=${DATA_DIR}/runtime

[sqlite]
file_path=${DATA_DIR}/database/database.db
EOF
fi

# 写入环境变量文件（升级时保留已有，若不存在则创建）
if [[ ! -f "${ENV_FILE}" || "${IS_UPGRADE}" == "false" ]]; then
  {
    echo "JPANEL_PORT=${JPANEL_PORT}"
    echo "ALLOW_LAN_FETCH=${ALLOW_LAN_FETCH}"
    echo "SUN_PANEL_DATA_DIR=${DATA_DIR}"
    [[ -n "${HTTP_PROXY:-}" ]] && echo "HTTP_PROXY=${HTTP_PROXY}"
    [[ -n "${HTTPS_PROXY:-}" ]] && echo "HTTPS_PROXY=${HTTPS_PROXY}"
    [[ -n "${NO_PROXY:-}" ]] && echo "NO_PROXY=${NO_PROXY}"
  } > "${ENV_FILE}"
fi

# 生成 systemd 服务文件
cat > "${SERVICE_FILE}" <<EOF
[Unit]
Description=J-Panel Self-Hosted Navigation Panel
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
WorkingDirectory=${INSTALL_DIR}
EnvironmentFile=-${ENV_FILE}
ExecStart=${INSTALL_DIR}/jpanel
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable "${SERVICE_NAME}" >/dev/null 2>&1
systemctl restart "${SERVICE_NAME}"

# 健康检查
ACTUAL_PORT="$(grep '^http_port=' "${DATA_DIR}/conf/conf.ini" | cut -d= -f2 | tr -d '[:space:]' || echo "${JPANEL_PORT}")"
[[ -z "${ACTUAL_PORT}" ]] && ACTUAL_PORT="${JPANEL_PORT}"
HEALTH_URL="http://127.0.0.1:${ACTUAL_PORT}/"

log "正在等待服务就绪 (${HEALTH_URL})..."
OK=false
for _ in $(seq 1 15); do
  if curl -fsS --max-time 2 "${HEALTH_URL}" >/dev/null 2>&1; then
    OK=true
    break
  fi
  sleep 1
done

HOST_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || echo "127.0.0.1")"
[[ -z "${HOST_IP}" ]] && HOST_IP="127.0.0.1"

if [[ "${OK}" == "true" ]]; then
  log "=========================================="
  log "J-Panel ${VERSION_TAG} (${ARCH}) 部署成功！"
  log "访问地址: http://${HOST_IP}:${ACTUAL_PORT}/"
  if [[ "${IS_UPGRADE}" == "false" ]]; then
    log "默认账号: admin"
    log "默认密码: admin  （登录后请及时修改密码）"
  else
    log "已原地升级并保留数据目录: ${DATA_DIR}"
  fi
  log "常用命令: systemctl status|restart|stop ${SERVICE_NAME}"
  log "卸载命令: sudo bash install.sh --uninstall"
  log "=========================================="
else
  err "服务已启动但健康检查暂未通过，请查看日志: journalctl -u ${SERVICE_NAME} -n 50 --no-pager"
  exit 1
fi
