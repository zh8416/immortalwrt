include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl-topomon
PKG_VERSION:=0.1
PKG_RELEASE:=1

PKG_MAINTAINER:=zh8416
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/meshctl-topomon
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl path selection (抄 topomon 逻辑)
  DEPENDS:=+meshctl-common
endef

define Build/Compile
endef

define Package/meshctl-topomon/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/topomon $(1)/usr/sbin/meshctl-topomon
endef

$(eval $(call BuildPackage,meshctl-topomon))