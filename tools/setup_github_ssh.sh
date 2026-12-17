#!/usr/bin/env bash
set -euo pipefail

KEY_NAME="id_ed25519"
NO_PASSPHRASE=0
COMMENT=""

usage() {
  cat <<'EOF'
用法: setup_github_ssh.sh [选项] [邮箱或备注]

生成 Ed25519 SSH 密钥对，自动配置 ~/.ssh/config 与 macOS ssh-agent/钥匙串，
并将公钥输出与复制到剪贴板以便添加到 GitHub。

选项:
  --key-name <name>   指定 ~/.ssh/ 下的密钥文件名（默认: id_ed25519）
  --no-passphrase     不设置密钥密码（默认会提示交互输入，可直接回车跳过）
  -h, --help          显示本帮助信息
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --key-name)
      if [[ $# -lt 2 || -z "${2:-}" ]]; then
        echo "错误: --key-name 需要一个文件名参数" >&2
        exit 1
      fi
      KEY_NAME="$2"
      shift 2
      ;;
    --no-passphrase)
      NO_PASSPHRASE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "错误: 未知选项 $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      if [[ -n "$COMMENT" ]]; then
        echo "错误: 多余的位置参数: $1" >&2
        usage >&2
        exit 1
      fi
      COMMENT="$1"
      shift
      ;;
  esac
done

if [[ -z "$COMMENT" ]]; then
  COMMENT="$(git config --get user.email 2>/dev/null || true)"
fi
if [[ -z "$COMMENT" ]]; then
  COMMENT="$(whoami)@$(hostname -s)"
fi

SSH_DIR="$HOME/.ssh"
KEY_PATH="$SSH_DIR/$KEY_NAME"
PUB_PATH="${KEY_PATH}.pub"
SSH_CONFIG="$SSH_DIR/config"

mkdir -p "$SSH_DIR"
chmod 700 "$SSH_DIR"

if [[ -e "$KEY_PATH" ]]; then
  echo "警告: 密钥已存在，未覆盖: $KEY_PATH"
  if [[ ! -f "$PUB_PATH" ]]; then
    echo "错误: 找不到对应的公钥文件: $PUB_PATH" >&2
    exit 1
  fi
else
  if [[ "$NO_PASSPHRASE" -eq 1 ]]; then
    ssh-keygen -t ed25519 -C "$COMMENT" -f "$KEY_PATH" -N ""
  else
    ssh-keygen -t ed25519 -C "$COMMENT" -f "$KEY_PATH"
  fi
  chmod 600 "$KEY_PATH"
  chmod 644 "$PUB_PATH"
  echo "已生成 Ed25519 密钥对: $KEY_PATH"
fi

touch "$SSH_CONFIG"
chmod 600 "$SSH_CONFIG"

if ! grep -qE '^[[:space:]]*Host[[:space:]]+github\.com([[:space:]]|$)' "$SSH_CONFIG"; then
  if [[ -s "$SSH_CONFIG" ]]; then
    printf '\n' >> "$SSH_CONFIG"
  fi
  cat >> "$SSH_CONFIG" <<EOF
Host github.com
  AddKeysToAgent yes
  UseKeychain yes
  IdentityFile ~/.ssh/${KEY_NAME}
EOF
  echo "已向 $SSH_CONFIG 添加 github.com 配置"
else
  echo "检测到 $SSH_CONFIG 已存在 github.com 配置，保持不变"
fi

if [[ -z "${SSH_AUTH_SOCK:-}" ]]; then
  eval "$(ssh-agent -s)" >/dev/null
fi

if ! ssh-add --apple-use-keychain "$KEY_PATH" 2>/dev/null; then
  ssh-add "$KEY_PATH"
fi

if command -v pbcopy >/dev/null 2>&1; then
  pbcopy < "$PUB_PATH"
  echo "公钥已复制到剪贴板。"
fi

echo ""
echo "=== 你的 GitHub SSH 公钥 ($PUB_PATH) ==="
cat "$PUB_PATH"
echo "========================================="
echo ""
echo "后续步骤："
echo "1. 打开 https://github.com/settings/ssh/new 添加上述公钥；"
echo "2. 运行 ssh -T git@github.com 验证连接；"
echo "3. 如需将当前仓库改为 SSH 推送，运行："
echo "   git remote set-url origin git@github.com:w12z/Fincard.git"
echo "   git push origin main"
