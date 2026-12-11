include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl-server
PKG_VERSION:=0.1
PKG_RELEASE:=1

PKG_MAINTAINER:=zh8416
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/meshctl-server
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl CAP server (config分发+拓扑汇总)
  DEPENDS:=+meshctl-common +mosquitto-ssl +libjson-c
endef

define Build/Compile
endef

define Package/meshctl-server/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/meshctl-server $(1)/usr/sbin/meshctl-server
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/meshctl-server.init $(1)/etc/init.d/meshctl-server
endef

$(eval $(call BuildPackage,meshctl-server))