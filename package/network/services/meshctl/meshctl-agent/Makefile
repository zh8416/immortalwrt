include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl-agent
PKG_VERSION:=0.1
PKG_RELEASE:=1

PKG_MAINTAINER:=zh8416
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/meshctl-agent
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl RE agent (配置同步+选路+漫游)
  DEPENDS:=+meshctl-common +mosquitto-client-ssl +libjson-c
endef

define Build/Compile
endef

define Package/meshctl-agent/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/meshctl-agent $(1)/usr/sbin/meshctl-agent
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/meshctl-agent.init $(1)/etc/init.d/meshctl-agent
endef

$(eval $(call BuildPackage,meshctl-agent))