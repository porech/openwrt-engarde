include $(TOPDIR)/rules.mk

PKG_NAME:=engarde
PKG_VERSION:=2.1.0_pre1
PKG_RELEASE:=1
ENGARDE_REV:=33bb108e4336bd6578817b301d2d9ca74f0150cf
PKG_SOURCE:=engarde-$(ENGARDE_REV).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/porech/engarde/tar.gz
PKG_SOURCE_URL_FILE:=$(ENGARDE_REV)
PKG_HASH:=5b7dbc328defb796ab589565e1fcfd2aec0d8dd564f2603bab44869e4f383a50
PKG_BUILD_DIR:=$(BUILD_DIR)/engarde-$(ENGARDE_REV)
PKG_LICENSE:=GPL-2.0-only
PKG_LICENSE_FILES:=LICENSE.txt

include $(INCLUDE_DIR)/package.mk
include $(TOPDIR)/feeds/packages/lang/golang/golang-values.mk

define Package/engarde/Default
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=VPN
  TITLE:=Engarde v2
  URL:=https://github.com/porech/engarde/tree/v2
  DEPENDS:=$(GO_ARCH_DEPENDS)
endef

define Package/engarde-client
  $(call Package/engarde/Default)
  TITLE+= relay client and UCI service
endef

define Package/engarde-client/conffiles
/etc/config/engarde
endef

define Package/engarde-server
  $(call Package/engarde/Default)
  TITLE+= relay server
  DEPENDS+= +engarde-client
endef

define Package/wg-engarde
  $(call Package/engarde/Default)
  TITLE+= managed WireGuard profiles
  DEPENDS+= +engarde-client +kmod-tun +bash +wireguard-tools +ip-full +coreutils-stat
endef

GO_BUILD=env GOOS=linux GOARCH=$(GO_ARCH) GOARM=$(GO_ARM) GOMIPS=$(GO_MIPS) GOMIPS64=$(GO_MIPS64) CGO_ENABLED=0 go build -buildvcs=false -trimpath -ldflags="-s -w -X main.Version=$(ENGARDE_REV)"

define Build/Configure
endef

define Build/Compile
	if [ -f "$(TOPDIR)/frontend-assets/index.html" ]; then \
		mkdir -p "$(PKG_BUILD_DIR)/internal/assets/browser"; \
		cp -R "$(TOPDIR)/frontend-assets/." "$(PKG_BUILD_DIR)/internal/assets/browser/"; \
	else $(MAKE) -C "$(PKG_BUILD_DIR)" frontend; fi
	cd "$(PKG_BUILD_DIR)" && $(GO_BUILD) -o engarde-client ./cmd/engarde-client
	cd "$(PKG_BUILD_DIR)" && $(GO_BUILD) -o engarde-server ./cmd/engarde-server
	cd "$(PKG_BUILD_DIR)/experiments/wg-bind" && $(GO_BUILD) -o "$(PKG_BUILD_DIR)/wg-engarde" ./cmd/wg-engarde
endef

define Package/engarde-client/install
	$(INSTALL_DIR) $(1)/usr/bin $(1)/etc/init.d $(1)/etc/config
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/engarde-client $(1)/usr/bin/
	$(INSTALL_BIN) ./files/engarde.init $(1)/etc/init.d/engarde
	$(INSTALL_CONF) ./files/engarde.config $(1)/etc/config/engarde
endef

define Package/engarde-server/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/engarde-server $(1)/usr/bin/
endef

define Package/wg-engarde/install
	$(INSTALL_DIR) $(1)/usr/bin $(1)/usr/libexec/engarde $(1)/etc/wireguard
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/wg-engarde $(1)/usr/bin/
	$(INSTALL_BIN) ./files/profile-service $(1)/usr/libexec/engarde/
endef

$(eval $(call BuildPackage,engarde-client))
$(eval $(call BuildPackage,engarde-server))
$(eval $(call BuildPackage,wg-engarde))
