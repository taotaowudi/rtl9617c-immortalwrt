#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part2.sh
# Description: RTL9617C OpenWrt DIY script part 2（在 .config 加载之后运行，cwd = openwrt 根目录）
#
#   1) 时区 Asia/Shanghai (CST-8)
#   2) 校验 files/www/iptv.m3u8 是否被带入（只校验，不生成）
#   3) Vantage APK 源与公钥
#   4) apk 官方源切换 NJU 国内镜像，并过滤无效自定义源
#
# 本仓库原则：除上面几项外，保持 ponwrt 上游默认。

set -euo pipefail

echo "=========================================="
echo "默认值定制：时区 / APK 源 (diy-part2.sh)"
echo "=========================================="

# ---------------------------------------------------------
# 1. 修改 config_generate 的默认值（首次开机生成的 /etc/config/system）
# ---------------------------------------------------------
CFG="package/base-files/files/bin/config_generate"

if [ -f "$CFG" ]; then
  sed -i "s/set system.@system\[-1\].timezone=.*/set system.@system[-1].timezone='CST-8'/" "$CFG"
  sed -i "s/set system.@system\[-1\].zonename=.*/set system.@system[-1].zonename='Asia\/Shanghai'/" "$CFG"

  if grep -q "set system.@system\[-1\].timezone='CST-8'" "$CFG" && \
     grep -q "set system.@system\[-1\].zonename='Asia\/Shanghai'" "$CFG"; then
    echo "✅ config_generate 默认时区 -> CST-8 / Asia/Shanghai"
  else
    echo "::error::config_generate 时区替换失败"
    grep -n 'timezone\|zonename' "$CFG" || true
    exit 1
  fi
else
  echo "::warning::未找到 $CFG，跳过默认值修改"
fi

# ---------------------------------------------------------
# 2. 校验 IPTV 列表已随 files/ 带入
# ---------------------------------------------------------
IPTV="files/www/iptv.m3u8"

if [ -f "$IPTV" ]; then
  if head -n 1 "$IPTV" | grep -q '^#EXTM3U'; then
    echo "✅ IPTV 列表已带入: /www/iptv.m3u8 ($(grep -c '^#EXTINF' "$IPTV") 个频道, $(wc -c < "$IPTV") 字节)"
  else
    echo "::error::$IPTV 首行不是 #EXTM3U，文件可能损坏"
    exit 1
  fi
else
  echo "::warning::files/www/iptv.m3u8 不存在，固件将不含 IPTV 列表"
fi

# ---------------------------------------------------------
# 3. Vantage APK 源与公钥
# ---------------------------------------------------------
mkdir -p files/etc/apk/keys files/etc/apk/repositories.d

wget -O files/etc/apk/keys/vantage-signing.pem \
  https://anothadev.github.io/luci-theme-vantage/vantage-signing.pem

echo 'https://anothadev.github.io/luci-theme-vantage/25.12/packages.adb' \
  > files/etc/apk/repositories.d/customfeeds.list

# ---------------------------------------------------------
# 4. 替换 apk 官方源为 NJU 镜像，并过滤无效自定义源
# ---------------------------------------------------------
MIRROR="https://mirror.nju.edu.cn/immortalwrt"
TEST_URL="$MIRROR/snapshots/packages/aarch64_cortex-a53/base/packages.adb"
REPO_DIR="files/etc/apk/repositories.d"

if curl -fsI --max-time 10 "$TEST_URL" >/dev/null 2>&1; then
  echo "✅ NJU 镜像可用，替换默认 apk 源"
  # 若模板文件里已有官方域名，直接替换
  grep -rl 'downloads.immortalwrt.org' package/base-files/files/ 2>/dev/null \
    | xargs -r sed -i "s|https://downloads.immortalwrt.org|$MIRROR|g" || true

  # 同时覆盖/补充 repositories.d 下的静态列表（若存在）
  for f in "$REPO_DIR"/*.list; do
    [ -f "$f" ] || continue
    sed -i "s|https://downloads.immortalwrt.org|$MIRROR|g" "$f"
  done
else
  echo "::warning::NJU 镜像不可用，保留官方源"
fi

# 过滤掉已知无效源（只清掉在线源条目，不影响已经编译进固件的包）
for f in "$REPO_DIR"/*.list; do
  [ -f "$f" ] || continue
  sed -i -E '/targets\/taurus\/generic/d; /packages\/aarch64_cortex-a53\/fttr(\/|_core)/d; /rtl9617c_toys/d' "$f"
done

# 如果构建模板中硬编码了这些无效路径，也一并从模板中过滤掉
if [ -d package/base-files/files/etc/apk/repositories.d ]; then
  sed -i -E '/targets\/taurus\/generic/d; /packages\/aarch64_cortex-a53\/fttr(\/|_core)/d; /rtl9617c_toys/d' \
    package/base-files/files/etc/apk/repositories.d/*.list 2>/dev/null || true
fi

echo "=========================================="
echo "diy-part2.sh 完成"
echo "=========================================="
