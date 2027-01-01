#!/usr/bin/env bash
set -euo pipefail

P=profil
cp -r /usr/share/archiso/configs/releng "$P"
A="$P/airootfs"
S="$A/etc/systemd/system"

echo >> "$P/packages.x86_64"
tr -d '\r' < pakiety.txt >> "$P/packages.x86_64"

# Siec: NetworkManager zamiast systemd-networkd i iwd z profilu releng
find "$S" \( -name 'systemd-networkd*' -o -name 'iwd.service' \
  -o -name 'dbus-org.freedesktop.network1.service' \) -prune -exec rm -rf {} +

mkdir -p "$S/multi-user.target.wants" "$A/etc/sddm.conf.d" \
  "$A/etc/sudoers.d" "$A/etc/skel/.config/autostart" "$A/usr/local/bin"

ln -sf /usr/lib/systemd/system/NetworkManager.service "$S/multi-user.target.wants/"
ln -sf /usr/lib/systemd/system/bluetooth.service "$S/multi-user.target.wants/"
ln -sf /usr/lib/systemd/system/sddm.service "$S/display-manager.service"
ln -sf /usr/lib/systemd/system/graphical.target "$S/default.target"

# Uzytkownik live
cat > "$S/live-user.service" <<'UNIT'
[Unit]
Description=Uzytkownik live
Before=display-manager.service
ConditionPathExists=!/home/live

[Service]
Type=oneshot
ExecStart=/usr/bin/useradd -m -G wheel -s /usr/bin/bash live
ExecStart=/usr/bin/passwd -d live

[Install]
WantedBy=multi-user.target
UNIT
ln -sf /etc/systemd/system/live-user.service "$S/multi-user.target.wants/"

printf '[Autologin]\nUser=live\nSession=plasma\n' > "$A/etc/sddm.conf.d/autologin.conf"
echo '%wheel ALL=(ALL:ALL) NOPASSWD: ALL' > "$A/etc/sudoers.d/live"

# Wyszukiwarka na srodku ekranu (Alt+Spacja)
printf '[General]\nFreeFloating=true\n' > "$A/etc/skel/.config/krunnerrc"

# Gorny pasek i plywajacy dock, ustawiane przy pierwszym logowaniu
cat > "$A/usr/local/bin/ustaw-pulpit" <<'SCRIPT'
#!/usr/bin/env bash
znacznik="$HOME/.config/pulpit-ustawiony"
[[ -e $znacznik ]] && exit 0

js='
panels().forEach(function (p) { p.remove(); });

var gora = new Panel;
gora.location = "top";
gora.height = 30;
gora.floating = false;
["org.kde.plasma.kickoff", "org.kde.plasma.appmenu",
 "org.kde.plasma.panelspacer", "org.kde.plasma.systemtray",
 "org.kde.plasma.digitalclock"].forEach(function (w) { gora.addWidget(w); });

var dock = new Panel;
dock.location = "bottom";
dock.height = 64;
dock.floating = true;
dock.alignment = "center";
dock.lengthMode = "fit";
var ikony = dock.addWidget("org.kde.plasma.icontasks");
ikony.currentConfigGroup = ["General"];
ikony.writeConfig("launchers", [
  "applications:org.kde.dolphin.desktop",
  "applications:firefox.desktop",
  "applications:org.kde.konsole.desktop",
  "applications:systemsettings.desktop"
]);
dock.addWidget("org.kde.plasma.trash");
'

for _ in {1..60}; do
  if busctl --user call org.kde.plasmashell /PlasmaShell \
       org.kde.PlasmaShell evaluateScript s "$js" >/dev/null 2>&1; then
    touch "$znacznik"
    exit 0
  fi
  sleep 1
done
exit 1
SCRIPT

cat > "$A/etc/skel/.config/autostart/ustaw-pulpit.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Ustaw pulpit
Exec=bash /usr/local/bin/ustaw-pulpit
X-KDE-autostart-phase=2
DESKTOP

mkarchiso -v -w /tmp/work -o out "$P"
