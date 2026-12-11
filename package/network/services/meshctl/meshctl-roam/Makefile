include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl-roam
PKG_VERSION:=0.1
PKG_RELEASE:=1

PKG_MAINTAINER:=zh8416
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/meshctl-roam
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl roam engine (双阈值+滞回)
  DEPENDS:=+meshctl-common +dawn +hostapd-common
endef

define Build/Compile
endef

define Package/meshctl-roam/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/meshctl-roam $(1)/usr/sbin/meshctl-roam
	$(INSTALL_DIR) $(1)/usr/share/meshctl
	$(INSTALL_DATA) ./files/roam.conf $(1)/usr/share/meshctl/roam.conf
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/meshctl-roam.init $(1)/etc/init.d/meshctl-roam
endef

$(eval $(call BuildPackage,meshctl-roam))