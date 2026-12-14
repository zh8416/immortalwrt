# meshctl - mesh 套件单包版（四机型通用：BE7000/BE10000/AX3600/AX1800）
#
# 设计要点：
#   - 单包安装，避免多子包漏装 / 版本不一致
#   - 运行时自适应：按 board_name + 驱动类型 + role 决定行为
#   - 回程：802.11s mesh，仅 5GHz（中国大陆无 6GHz 频段）
#     （WDS 4addr 在 ath12k/WiFi7 上不可用，实机验证后改用 mesh）
#   - CAP 跑 server（MQTT broker + 拓扑汇总），RE 跑 agent（配置同步 + 状态上报）
#   - 本地选路（topomon）、有线防环（loopdetect）、漫游（roam）分文件保留
#   - PKGARCH:=all：纯 shell 脚本，一份包通用于所有架构

include $(TOPDIR)/rules.mk

PKG_NAME:=meshctl
PKG_VERSION:=0.2
PKG_RELEASE:=1

PKG_MAINTAINER:=zh8416
PKG_LICENSE:=GPL-2.0-or-later

include $(INCLUDE_DIR)/package.mk

define Package/meshctl
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Mesh
  TITLE:=meshctl mesh suite (CAP/RE auto-role, 802.11s 5G backhaul)
  URL:=https://github.com/zh8416/immortalwrt
  DEPENDS:=+ubus +ubusd +libopenssl +openssl-util +wpad-mesh-openssl +mosquitto-ssl +hostapd-common +iw
  PKGARCH:=all
endef

define Package/meshctl/description
 OpenWrt native mesh control suite aligned with Xiaomi stock layout:
 CAP distributes config and aggregates topology; RE does local path
 selection and roaming. Backhaul uses 802.11s mesh on 5GHz only.
endef

define Package/meshctl/conffiles
/etc/config/meshctl
endef

define Build/Compile
endef

define Package/meshctl/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/meshctl-server $(1)/usr/sbin/meshctl-server
	$(INSTALL_BIN) ./files/meshctl-agent $(1)/usr/sbin/meshctl-agent
	$(INSTALL_BIN) ./files/meshctl-roam $(1)/usr/sbin/meshctl-roam
	$(INSTALL_BIN) ./files/topomon $(1)/usr/sbin/meshctl-topomon
	$(INSTALL_BIN) ./files/loopdetect $(1)/usr/sbin/meshctl-loopdetect
	$(INSTALL_BIN) ./files/meshctl-uplinkd $(1)/usr/sbin/meshctl-uplinkd
	$(INSTALL_BIN) ./files/meshctl-status $(1)/usr/sbin/meshctl-status
	$(INSTALL_BIN) ./files/meshctl-clients $(1)/usr/sbin/meshctl-clients
	$(INSTALL_BIN) ./files/meshctl-setupd $(1)/usr/sbin/meshctl-setupd
	$(INSTALL_BIN) ./files/meshctl-setup-cgi $(1)/usr/sbin/meshctl-setup-cgi
	$(INSTALL_BIN) ./files/meshctl-rollback.sh $(1)/usr/sbin/meshctl-rollback

	$(INSTALL_DIR) $(1)/usr/share/meshctl
	$(INSTALL_DATA) ./files/meshctl-common.sh $(1)/usr/share/meshctl/meshctl-common.sh
	$(INSTALL_DATA) ./files/roam.conf $(1)/usr/share/meshctl/roam.conf

	$(INSTALL_DIR) $(1)/www/meshctl-setup/cgi-bin
	$(INSTALL_DATA) ./files/meshctl-setup-index.html $(1)/www/meshctl-setup/index.html
	$(INSTALL_BIN) ./files/meshctl-setup-cgi $(1)/www/meshctl-setup/cgi-bin/setup

	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/meshctl.config $(1)/etc/config/meshctl

	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/meshctl-server.init $(1)/etc/init.d/meshctl-server
	$(INSTALL_BIN) ./files/meshctl-agent.init $(1)/etc/init.d/meshctl-agent
	$(INSTALL_BIN) ./files/meshctl-roam.init $(1)/etc/init.d/meshctl-roam
	$(INSTALL_BIN) ./files/meshctl-uplinkd.init $(1)/etc/init.d/meshctl-uplinkd
	$(INSTALL_BIN) ./files/meshctl-setupd.init $(1)/etc/init.d/meshctl-setupd

	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/meshctl-defaults $(1)/etc/uci-defaults/99-meshctl-defaults
endef

$(eval $(call BuildPackage,meshctl))
