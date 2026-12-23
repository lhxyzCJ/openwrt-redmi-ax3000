# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=mihomo
PKG_VERSION:=1.19.35
PKG_RELEASE:=1

PKG_SOURCE:=mihomo-linux-arm64-v$(PKG_VERSION).gz
PKG_SOURCE_URL:=https://github.com/MetaCubeX/mihomo/releases/download/v$(PKG_VERSION)
PKG_HASH:=c905e5b269be631c0b0335ea23e26693d168f01ffc6bedcd818f6e7fa86fcf94

PKG_LICENSE:=GPL-3.0-only
PKG_MAINTAINER:=lhxyzCJ

PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk

# The UPX-packed ELF must not be stripped again: stripping removes its
# section headers and breaks the UPX loader stub.
RSTRIP:=:
STRIP:=:

define Package/mihomo
  SECTION:=net
  CATEGORY:=Network
  TITLE:=Mihomo (Clash Meta) rule-based proxy core
  URL:=https://github.com/MetaCubeX/mihomo
  DEPENDS:=@aarch64
endef

define Package/mihomo/description
  Mihomo (formerly Clash Meta) is a rule-based proxy core written in Go.
  This package installs the official linux-arm64 release binary.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	gzip -dc $(DL_DIR)/$(PKG_SOURCE) > $(PKG_BUILD_DIR)/mihomo
	chmod 0755 $(PKG_BUILD_DIR)/mihomo
endef

define Build/Compile
	@command -v upx >/dev/null 2>&1 || { \
		echo "ERROR: upx is required to build mihomo (install upx-ucl)"; \
		exit 1; \
	}
	upx --best --lzma -q $(PKG_BUILD_DIR)/mihomo
endef

define Package/mihomo/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/mihomo $(1)/usr/bin/mihomo
endef

$(eval $(call BuildPackage,mihomo))
