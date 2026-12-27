#!/bin/bash
# Run this once in a freshly installed Ubuntu. Usage: sudo bash start.sh
# Firewall -> wait for the network cable -> updates -> no sleep -> allow SSH from the home network
# It deletes no files and is safe to run more than once.
set -u; export LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=l
say(){ echo; echo "[$1] $2"; }
die(){ echo; echo "STOP: $*"; echo "Take a photo of this screen and look up the reason."; exit 1; }
[ "$(id -u)" = 0 ] || die "please put sudo in front"
U=${SUDO_USER:-}; [ -n "$U" ] && [ "$U" != root ] || die "log in as your own user and run: sudo bash start.sh"

say 1/5 "Turning on the firewall"
ufw default deny incoming >/dev/null && ufw default allow outgoing >/dev/null && ufw --force enable >/dev/null || die "could not turn on the firewall"
ufw status verbose | grep -q '^Status: active' || die "the firewall is not active"
ufw status verbose | grep -q '^Default: deny (incoming)' || die "incoming connections are not blocked"
echo "   OK incoming connections are blocked"

say 2/5 "Waiting for the internet"
i=0
until ip -4 route | grep -q '^default'; do
  [ $i -ne 0 ] || echo "   >>> Plug in the network cable now. Waiting up to 10 minutes <<<"
  i=$((i+1)); [ $i -le 300 ] || die "no network. Plug in the cable and run the same command again"; sleep 2
done
echo "   OK network route found"

say 3/5 "Installing updates. This takes a few minutes. Please wait even if the text seems stuck"
A="apt-get -y -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
$A update || die "could not get the package list. Try again in a little while"
$A upgrade || die "the upgrade failed"
$A install curl tree openssh-server || die "could not install the tools"
L=en_US.UTF-8   # Screen language. An offline install cannot download language packs, so they are added here
if ! grep -q "^LANG=.*$L" /etc/default/locale; then
  $A install $(check-language-support -l "${L%%.*}") && locale-gen "$L" >/dev/null && update-locale LANG="$L" \
    && echo "   OK the language $L is used after a restart" || echo "   ! could not add the language $L. Carrying on with the rest"
fi

say 4/5 "Keeping the computer awake"
T="sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target"
systemctl mask $T >/dev/null 2>&1
for t in $T; do [ "$(systemctl is-enabled "$t" 2>/dev/null)" = masked ] || die "could not mask $t"; done
I=$(id -u "$U"); g(){ sudo -u "$U" env XDG_RUNTIME_DIR="/run/user/$I" DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$I/bus" gsettings set "$@"; }
g org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type nothing && g org.gnome.desktop.session idle-delay 300 \
  && echo "   OK it will not sleep. Only the screen goes dark after 5 minutes" || echo "   ! could not change the screen settings. Change them in Settings by hand"

say 5/5 "Allowing SSH with a key from the home network"
mkdir -p /run/sshd; sshd -t || die "the SSH settings are wrong"
sshd -T | grep -qx 'passwordauthentication no' || die "password login is still on, so SSH was not allowed"
D=$(ip -4 route | awk '/^default/{for(i=1;i<NF;i++) if($i=="dev"){print $(i+1); exit}}')
N=$(ip -4 route show dev "$D" scope link | awk '$1 ~ /\//{print $1; exit}')
case "$N" in
  10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*)
    ufw allow from "$N" to any app OpenSSH >/dev/null || die "could not add the firewall rule"; echo "   OK SSH works from the home network only, with a key only" ;;
  *) echo "   ! This is not a private home address, so SSH was not allowed. This computer may be connected straight to the internet" ;;
esac
systemctl enable --now ssh >/dev/null 2>&1 || die "could not start the SSH server"
echo; echo "ALL OK. Everything is done."
echo "To log in from another computer:  user $U   address $(ip -4 -o addr show dev "$D" | awk '{split($4,a,"/"); print a[1]; exit}')"
[ ! -e /var/run/reboot-required ] || echo "Restart once to finish the updates."
