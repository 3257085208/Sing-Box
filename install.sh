#!/bin/bash
# HY2 + VLESS+Reality 共用443 一键安装脚本
# 默认域名: node1.080112.xyz

DOMAIN="node1.080112.xyz"

# 检查root
if [ "$(id -u)" != "0" ]; then
   echo "请用root权限运行脚本"
   exit 1
fi

# 检查系统
if ! command -v apt &>/dev/null; then
    echo "本脚本仅支持Debian/Ubuntu"
    exit 1
fi

# 安装依赖
apt update -y
apt install -y curl unzip qrencode

# 安装 sing-box
SB_VERSION=$(curl -s https://api.github.com/repos/SagerNet/sing-box/releases/latest | grep tag_name | cut -d '"' -f4)
curl -L -o sing-box.zip https://github.com/SagerNet/sing-box/releases/download/${SB_VERSION}/sing-box-${SB_VERSION}-linux-amd64.zip
unzip -o sing-box.zip -d /usr/local/bin/
chmod +x /usr/local/bin/sing-box
rm -f sing-box.zip

# 创建目录
mkdir -p /etc/sing-box

# 生成随机密码和uuid
HY2_PASS=$(openssl rand -base64 12)
HY2_OBFS=$(openssl rand -base64 8)
UUID=$(cat /proc/sys/kernel/random/uuid)

# 生成 Reality 密钥对
REALITY_OUTPUT=$(/usr/local/bin/sing-box generate reality-keypair)
PRIV_KEY=$(echo "$REALITY_OUTPUT" | grep PrivateKey | awk '{print $2}')
PUB_KEY=$(echo "$REALITY_OUTPUT" | grep PublicKey | awk '{print $2}')
SHORT_ID=$(head -c 8 /dev/urandom | xxd -ps)

# 写入配置文件
cat > /etc/sing-box/config.json <<EOF
{
  "inbounds": [
    {
      "type": "hysteria2",
      "listen": "::",
      "listen_port": 443,
      "users": [
        {
          "password": "${HY2_PASS}"
        }
      ],
      "obfs": {
        "type": "salamander",
        "password": "${HY2_OBFS}"
      }
    },
    {
      "type": "vless",
      "listen": "::",
      "listen_port": 443,
      "users": [
        {
          "uuid": "${UUID}",
          "flow": "xtls-rprx-vision"
        }
      ],
      "tls": {
        "enabled": true,
        "server_name": "www.cloudflare.com",
        "reality": {
          "enabled": true,
          "handshake": {
            "server": "www.cloudflare.com",
            "server_port": 443
          },
          "private_key": "${PRIV_KEY}",
          "short_id": ["${SHORT_ID}"]
        }
      }
    }
  ],
  "outbounds": [
    {
      "type": "direct"
    }
  ]
}
EOF

# 创建systemd服务
cat > /etc/systemd/system/sing-box.service <<EOF
[Unit]
Description=Sing-Box Service
After=network.target

[Service]
ExecStart=/usr/local/bin/sing-box run -c /etc/sing-box/config.json
Restart=on-failure
LimitNOFILE=51200

[Install]
WantedBy=multi-user.target
EOF

# 开启服务
systemctl daemon-reload
systemctl enable sing-box
systemctl restart sing-box

# 开放防火墙端口
apt install -y ufw
ufw allow 443/tcp
ufw allow 443/udp

# 输出节点信息
echo "✅ 安装完成！"
echo
echo "[HY2 节点链接]"
echo "hysteria2://${HY2_PASS}@${DOMAIN}:443/?obfs=salamander&obfs-password=${HY2_OBFS}"
echo
echo "[VLESS+Reality 节点链接]"
echo "vless://${UUID}@${DOMAIN}:443?encryption=none&flow=xtls-rprx-vision&security=reality&pbk=${PUB_KEY}&fp=chrome&sid=${SHORT_ID}&type=tcp&host=www.cloudflare.com&sni=www.cloudflare.com"
