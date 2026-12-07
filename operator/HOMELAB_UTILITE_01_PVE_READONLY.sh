#!/bin/bash
# HOMELAB-UTILITE-01 — relevé sur pve-homelab (root). Consultation seulement.
# Aucun arrêt, démarrage, réglage, suppression, montage, activation de stockage ni sauvegarde.
# pvesm n'est pas utilisé : il peut activer (monter) un stockage.
# Écritures : le rapport (nouveau fichier privé sous /root) et les journaux habituels du système.
# "qm guest exec" lance des commandes de consultation dans les VM Linux déjà allumées.
# Le rapport décrit le réseau interne : le transmettre uniquement à la session privée.
set -u
export LC_ALL=C
[ "$(id -u)" -eq 0 ] || { echo "STOP : exécuter en root"; exit 1; }
[ "$(hostname -s)" = "pve-homelab" ] || { echo "STOP : hôte inattendu $(hostname -s)"; exit 1; }
umask 077
OUT=$(mktemp /root/homelab-utilite-01-XXXXXX.txt) || { echo "STOP : rapport impossible à créer"; exit 1; }

h() { printf '\n===== %s =====\n' "$*"; }
# Noms de snapshots seulement : les descriptions (texte libre) sont retirées.
snapnames() { sed -E 's/^[^A-Za-z0-9]*//' | awk '{print $1}' | paste -sd' ' -; }

report() {
  NODE=$(hostname -s)
  h "HOTE"; date -Is; uptime; pveversion; free -m; swapon --show
  h "VM / CT"; qm list | awk '{$NF=""; print}'; pct list

  h "CONFIG (champs autorisés seulement)"
  for id in $(qm list | awk 'NR>1{print $1}'); do
    echo "--- VM $id : $(qm status "$id")"
    qm config "$id" | grep -E '^(name|memory|balloon|cores|sockets|onboot|agent|ostype|template|scsi[0-9]+|virtio[0-9]+|sata[0-9]+|ide[0-9]+|efidisk0|tpmstate0|unused[0-9]+|net[0-9]+|hostpci[0-9]+|parent|protection):' \
      | sed -E 's/(virtio|e1000|e1000e|vmxnet3|rtl8139)=([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/\1=xx/g; s/serial=[^,]*/serial=xx/g'
    echo "snapshots: $(qm listsnapshot "$id" | snapnames)"
  done
  for id in $(pct list | awk 'NR>1{print $1}'); do
    echo "--- CT $id : $(pct status "$id")"
    pct config "$id" | grep -E '^(hostname|memory|swap|cores|onboot|rootfs|mp[0-9]+|template):'
    echo "snapshots: $(pct listsnapshot "$id" | snapnames)"
  done

  h "USAGE 30 JOURS (RRD ; les max sont des max de moyennes)"
  { qm list | awk 'NR>1{print "qemu",$1}'; pct list | awk 'NR>1{print "lxc",$1}'; } | while read -r kind id; do
    pvesh get "/nodes/$NODE/$kind/$id/rrddata" --timeframe month --cf AVERAGE --output-format json 2>/dev/null \
    | python3 -I -c '
import json,sys,datetime
try: d=json.load(sys.stdin)
except Exception: print("%s : NON MESURE" % sys.argv[1]); sys.exit()
up=[x for x in d if x.get("mem")]
def vals(k): return [x[k] for x in up if x.get(k) is not None]
def f(k,scale,agg):
    v=vals(k)
    if not v: return "NM"
    return "%.2f" % ((sum(v)/len(v) if agg=="moy" else max(v))*scale)
last=datetime.date.fromtimestamp(up[-1]["time"]).isoformat() if up else "aucun"
print("%s points_avec_mem=%d/%d dernier=%s mem_moy_Mio=%s mem_max_Mio=%s cpu_moy_pct=%s cpu_max_pct=%s netin_moy_Bps=%s netout_moy_Bps=%s" % (sys.argv[1],len(up),len(d),last,f("mem",1/1048576,"moy"),f("mem",1/1048576,"max"),f("cpu",100,"moy"),f("cpu",100,"max"),f("netin",1,"moy"),f("netout",1,"moy")))
' "$kind/$id"
  done

  h "RAM RESIDENTE PAR VM ALLUMEE (processus QEMU)"
  for f in /var/run/qemu-server/*.pid; do
    [ -e "$f" ] || continue
    id=$(basename "$f" .pid); pid=$(cat "$f")
    awk -v id="$id" '/^(VmRSS|VmSwap):/{printf "VM %s %s %.0f Mio\n", id, $1, $2/1024}' "/proc/$pid/status" 2>/dev/null
  done

  h "STOCKAGE (configuration et montages présents)"
  grep -E '^([a-z]+:[[:space:]]|[[:space:]]+(path|content|vgname|thinpool|prune-backups|disable|is_mountpoint)([[:space:]]|$))' /etc/pve/storage.cfg
  df -hTl -x tmpfs -x devtmpfs
  vgs --nolocking; pvs --nolocking
  lvs --nolocking -a -o vg_name,lv_name,pool_lv,origin,lv_size,data_percent,metadata_percent,lv_time
  h "SAUVEGARDES, ISO ET MODELES (stockages de type dir, déjà accessibles localement)"
  awk '/^dir:/{d=1;next} /^[a-z]+:/{d=0} d && $1=="path"{print $2}' /etc/pve/storage.cfg | while read -r p; do
    p=$(printf '%s' "$p" | tr -s '/'); p=${p%/}
    case "/$p/" in */../*|*/./*) echo "$p : NON MESURE (chemin non canonique)"; continue;; esac
    case "$p" in /?*) ;; *) echo "$p : NON MESURE (chemin non absolu)"; continue;; esac
    verdict=$(python3 -I -c '
import sys,re
p=sys.argv[1]
def dec(x): return re.sub(r"\\([0-7]{3})", lambda g: chr(int(g.group(1),8)), x)
local={"ext2","ext3","ext4","xfs","btrfs","zfs"}
m=[]
for line in open("/proc/self/mountinfo"):
    left,right=line.split(" - ",1)
    m.append((dec(left.split()[4]), right.split()[0]))
above=[(mp,t) for mp,t in m if p==mp or p.startswith(mp.rstrip("/")+"/")]
below=[mp for mp,t in m if mp.startswith(p.rstrip("/")+"/")]
if any(t not in local and t!="rootfs" for mp,t in above if mp!="/"): print("NON MESURE (montage non local)")
elif below: print("NON MESURE (sous-montage present)")
else: print("OK")
' "$p")
    [ "$verdict" = "OK" ] || { echo "$p : $verdict"; continue; }
    [ -L "$p" ] && { echo "$p : NON MESURE (lien symbolique)"; continue; }
    echo "--- $p"
    for sub in dump template images; do
      [ -L "$p/$sub" ] && { echo "$p/$sub : NON MESURE (lien symbolique)"; continue; }
      [ -d "$p/$sub" ] && find "$p/$sub" -xdev -maxdepth 3 -type f -printf '%s\t%TY-%Tm-%Td\t%p\n' | awk -F'\t' '{printf "%.2f Gio %s %s\n", $1/1073741824, $2, $3}'
    done
  done
  h "JOBS DE SAUVEGARDE (champs autorisés)"
  pvesh get /cluster/backup --output-format json 2>/dev/null | python3 -I -c '
import json,sys
try: jobs=json.load(sys.stdin)
except Exception: print("NON MESURE"); sys.exit()
print("%d job(s)" % len(jobs))
for j in jobs: print({k:j[k] for k in ("id","enabled","schedule","vmid","all","exclude","storage","mode","prune-backups") if k in j})
'
  h "GROS REPERTOIRES HOTE"
  du -xhd2 /var/lib/vz /var/log /var/tmp 2>/dev/null | sort -h | tail -n 30
  journalctl --disk-usage

  h "PREUVES F02 SUR L'HOTE (tailles et empreintes, aucun contenu)"
  du -sh /var/tmp/f02-* 2>/dev/null
  find /var/tmp -maxdepth 3 -type f -name 'evidence-r3*.tar' -exec sha256sum {} + 2>/dev/null
  systemd-tmpfiles --cat-config 2>/dev/null | grep -E '^[^#]*[[:space:]]/var/tmp([[:space:]]|$)' || echo "aucune règle explicite /var/tmp affichée"

  h "RESEAU ET ACCES (hôte)"
  ip -br a; ip route
  echo "règles pare-feu et NAT : NON RELEVEES (commentaires libres ; consultation séparée par l'opérateur si nécessaire)"
  echo "--- ports en écoute"; ss -Htlnp | awk '{print $4, $6}'
  echo "--- connexions SSH et interface web établies (local, pair)"; ss -Htn state established '( sport = :22 or dport = :22 or sport = :8006 )' | awk '{print $3, $4}'
  echo "--- connexions SSH acceptées depuis 30 jours (nombre, méthode, compte, source)"
  journalctl --since "-30 days" -t sshd -t sshd-session --no-pager 2>/dev/null | grep -oE 'Accepted [a-z-]+ for [^ ]+ from [^ ]+' | sort | uniq -c
  systemctl is-active --quiet tailscaled && tailscale status

  for id in $(qm list | awk 'NR>1 && $3=="running"{print $1}'); do
    h "INTERIEUR VM $id"
    os=$(qm config "$id" | sed -n 's/^ostype: //p')
    case "$os" in l26|l24) ;; *) echo "invité non Linux ou inconnu ($os) : NON MESURE"; continue;; esac
    if ! timeout 8 qm agent "$id" ping >/dev/null 2>&1; then echo "agent invité absent ou muet : NON MESURE"; continue; fi
    qm guest exec "$id" --timeout 90 -- /usr/bin/timeout 75 /bin/bash -c '
export LC_ALL=C
echo "## identite"; hostname; uptime
echo "## memoire"; free -m
echo "## disques"; df -hTl -x tmpfs -x devtmpfs -x overlay -x squashfs
echo "## services actifs"; systemctl list-units --type=service --state=running --no-legend --no-pager --plain | awk "{print \$1}"
echo "## services actives au demarrage"; systemctl list-unit-files --type=service --state=enabled --no-legend --no-pager --plain | awk "{print \$1}"
echo "## timers"; systemctl list-timers --no-legend --no-pager --plain | grep -oE "[^ ]+\.timer"
echo "## ecoute"; ss -Htlnp | awk "{print \$4, \$6}"
echo "## connexions etablies, 40 premieres (local, pair)"; ss -Htn state established | awk "{print \$3, \$4}" | head -n 40
echo "## SSH accepte 30 jours"; journalctl --since "-30 days" -t sshd -t sshd-session --no-pager 2>/dev/null | grep -oE "Accepted [a-z-]+ for [^ ]+ from [^ ]+" | sort | uniq -c
echo "## relais sshd (directives de transfert)"; grep -hE "^[[:space:]]*(PermitOpen|AllowTcpForwarding|PermitListen|PermitTTY)[[:space:]]" /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null
echo "ForceCommand presents : $(cat /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf 2>/dev/null | grep -cE "^[[:space:]]*ForceCommand")"
echo "## cles autorisees (nombre et destinations permises)"; for f in /home/*/.ssh/authorized_keys /root/.ssh/authorized_keys /etc/ssh/authorized_keys/*; do [ -f "$f" ] || continue; echo "$f : $(grep -cvE "^[[:space:]]*(#|$)" "$f") cle(s)"; grep -oE "(permitopen|permitlisten)=\"[A-Za-z0-9.:*\[\]-]+\"" "$f" | sort | uniq -c; done
if systemctl is-active --quiet tailscaled; then echo "## tailscale"; tailscale status; tailscale debug prefs 2>/dev/null | grep -E "\"(RouteAll|ExitNodeID|RunSSH|ShieldsUp|WantRunning)\""; tailscale debug prefs 2>/dev/null | grep -A4 "\"AdvertiseRoutes\""; fi
if systemctl is-active --quiet docker; then echo "## docker"; docker ps -a --format "{{.Names}} {{.Image}} {{.Status}}"; docker system df; else echo "## docker : service inactif ou absent, non interroge"; fi
echo "## repertoires principaux"; du -xhd1 /opt /srv /var/lib /var/log /home 2>/dev/null | sort -h | tail -n 15
echo "## SONDE COMPLETE"
' 2>/dev/null | python3 -I -c '
import json,sys
try: d=json.loads(sys.stdin.read())
except Exception: print("reponse illisible : NON MESURE"); sys.exit()
if not d.get("exited"): print("commande non terminee : NON MESURE"); sys.exit()
out=d.get("out-data","")
print(out)
complete = d.get("exitcode")==0 and not d.get("out-truncated") and "## SONDE COMPLETE" in out
print("sonde : %s (exitcode=%s, tronquee=%s)" % ("COMPLETE" if complete else "PARTIELLE", d.get("exitcode"), bool(d.get("out-truncated"))))
'
  done
  h "FIN"
}

report > "$OUT" 2>&1
if [ -s "$OUT" ] && tail -n 3 "$OUT" | grep -q '===== FIN ====='; then
  echo "Rapport : $OUT ($(wc -l < "$OUT") lignes)"
  echo "Relire, masquer toute ligne sensible, puis transmettre à la session Claude."
else
  echo "STOP : rapport incomplet ($OUT)"; exit 1
fi
