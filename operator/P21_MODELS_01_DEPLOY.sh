#!/usr/bin/env bash
# P21-MODELS-01 v2 — BLOC OPÉRATEUR UNIQUE : déploiement de la graine d'agents GPT-6.2 (agent-workspace).
# À COLLER dans un shell de codex-admin :  P21_MODE=check bash <<'EOS' … EOS   puis P21_MODE=apply.
# Root n'exécute que systemctl, journalctl, ps, curl, grep ; tout code Node/git qui lit l'espace de codex-qualif tourne sous codex-qualif (sudo -u).
# Une seule unité est touchée (agent-workspace.service). Aucun reboot PC/VM, aucun arrêt forcé de job.
# Effet attendu : le checkout vivant passe de fdc9882 à CANDIDATE ; le registre vivant (engine_agents) ne change PAS (seed idempotent).
set -euo pipefail
umask 077
cd /
MODE=${P21_MODE:-check}; [[ $MODE == check || $MODE == apply ]] || { echo "P21_MODE=check|apply"; exit 2; }
SVC=agent-workspace; P=/home/codex-qualif/projects/agent-workspace; U=codex-qualif
NODE=/opt/codex-stack/node-v24.22.2-linux-x64/bin/node
OLD=fdc9882; CANDIDATE=14d9aafe092636db04822f46640341c798e5d9ea
BK=/home/codex-qualif/.codex/backups/p21-models-01-deploy-$(date -u +%Y%m%dT%H%M%SZ)
[[ $(id -un) == "$U" ]] && Q=() || Q=(sudo -u "$U" -H)
[[ $(id -u) -ne 0 ]] || { echo "STOP : lancer en codex-admin (sudo interne), pas en root"; exit 2; }
LOG=$(mktemp /var/tmp/p21-models01-XXXXXX.log); exec > >(tee -a "$LOG") 2>&1
echo "== P21-MODELS-01 deploy mode=$MODE $(date -u +%FT%TZ) log=$LOG"
ok(){ echo "  OK   $*"; }; ko(){ echo "  STOP $*"; exit 1; }
STOPPED=0; trap '[[ $STOPPED -eq 1 ]] && ! systemctl is-active --quiet $SVC && { echo "  reprise : redémarrage de $SVC"; sudo systemctl start $SVC; }' EXIT

quiescence(){  # exit 0 = SAFE
"${Q[@]}" "$NODE" --input-type=commonjs - <<'JS'
const Database=require('/home/codex-qualif/projects/agent-workspace/node_modules/better-sqlite3');
const db=new Database('/home/codex-qualif/projects/agent-workspace/data/workspace.db',{readonly:true,timeout:15000});
const q=s=>db.prepare(s).all();
const t=q("SELECT t.key,t.status FROM engine_tasks t JOIN engine_jobs j ON j.id=t.job_id WHERE t.status IN ('ready','dispatching','dispatched','running','uncertain','pending') AND j.status NOT IN ('completed','cancelled','failed')");
const m=q("SELECT id,status FROM engine_missions WHERE status IN ('active','waiting')");
const u=q('SELECT task_id FROM engine_uncertain_launches WHERE resolved_at IS NULL');
const r=q("SELECT id,status FROM runs WHERE status IN ('queued','running','starting')");
const n=t.length+m.length+u.length+r.length;
console.log(JSON.stringify({tasks:t,missions:m,uncertain:u.length,runs:r.length}));
console.log(n?`NOT SAFE: ${n} élément(s) actif(s)`:'SAFE');process.exit(n?1:0);
JS
}
registry_fingerprint(){  # empreinte du registre vivant + comptes historiques (lecture seule)
"${Q[@]}" "$NODE" --input-type=commonjs - <<'JS'
const Database=require('/home/codex-qualif/projects/agent-workspace/node_modules/better-sqlite3');
const c=require('node:crypto');
const db=new Database('/home/codex-qualif/projects/agent-workspace/data/workspace.db',{readonly:true,timeout:15000});
const a=db.prepare('SELECT id,provider,model,effort,tier,selection,max_concurrent,enabled FROM engine_agents ORDER BY id').all();
const n=t=>db.prepare(`SELECT count(*) c FROM ${t}`).get().c;
console.log(`agents=${a.length} jobs=${n('engine_jobs')} tasks=${n('engine_tasks')} runs=${n('runs')} sha=${c.createHash('sha256').update(JSON.stringify(a)).digest('hex').slice(0,16)}`);
JS
}

echo "== 0. Garde-fous"
[[ $(systemctl show -p User --value $SVC) == "$U" ]] && ok "le service tourne sous $U" || ko "le service ne tourne pas sous $U"
CUR=$("${Q[@]}" git -C $P rev-parse --short HEAD); echo "  HEAD vivant : $CUR (attendu $OLD avant, ${CANDIDATE:0:7} après)"
"${Q[@]}" git -C $P cat-file -e "$CANDIDATE^{commit}" && ok "candidat présent dans le dépôt local" || ko "candidat absent"
"${Q[@]}" git -C $P merge-base --is-ancestor "$OLD" "$CANDIDATE" && ok "$OLD est ancêtre du candidat (fast-forward)" || ko "candidat non descendant de $OLD"
[[ -z $("${Q[@]}" git -C $P status --porcelain --untracked-files=no) ]] && ok "checkout vivant propre (aucune modification locale)" || ko "modifications locales non commitées dans le checkout vivant"
"${Q[@]}" git -C $P diff --stat "$OLD" "$CANDIDATE" | tail -5

echo "== 1. Quiescence de TOUTES les sessions (base partagée)"
quiescence | tail -2 || ko "travaux actifs : ne pas redémarrer, ne rien annuler ; reprendre plus tard"
FP0=$(registry_fingerprint); echo "  avant : $FP0"

if [[ $MODE == apply ]]; then
  echo "== 2. Sauvegarde vérifiée (code + base + config) dans $BK"
  "${Q[@]}" mkdir -p "$BK"
  "${Q[@]}" git -C $P bundle create "$BK/agent-workspace-$OLD.bundle" HEAD >/dev/null 2>&1 && "${Q[@]}" git bundle verify "$BK/agent-workspace-$OLD.bundle" >/dev/null 2>&1 && ok "bundle du code vivant vérifié" || ko "bundle du code"
  "${Q[@]}" "$NODE" --input-type=commonjs - "$BK" <<'JS' && ok "copie de la base (API backup) + integrity_check ok" || ko "sauvegarde de la base"
const Database=require('/home/codex-qualif/projects/agent-workspace/node_modules/better-sqlite3');
const bk=process.argv[2]+'/workspace.db';
(async()=>{const src=new Database('/home/codex-qualif/projects/agent-workspace/data/workspace.db',{readonly:true,timeout:15000});
await src.backup(bk);src.close();
const d=new Database(bk,{readonly:true});const r=d.pragma('integrity_check',{simple:true});
const n=d.prepare('SELECT count(*) c FROM engine_agents').get().c;console.log('  integrity_check=%s agents=%d',r,n);process.exit(r==='ok'&&n>0?0:1)})().catch(e=>{console.error(e.message);process.exit(1)});
JS
  "${Q[@]}" cp -a /home/codex-qualif/.codex/config.toml "$BK/codex-config.toml" && "${Q[@]}" cp -a /home/codex-qualif/.codex/agents "$BK/codex-agents" && ok "config et profils Codex copiés"

  echo "== 3. Arrêt, passage au candidat, redémarrage ciblé de $SVC.service"
  T0=$(date -u '+%Y-%m-%d %H:%M:%S'); sudo systemctl stop $SVC; STOPPED=1
  ! systemctl is-active --quiet $SVC && ok "service arrêté : plus d'admission ni de dispatch"
  quiescence | tail -2 || ko "du travail est apparu pendant l'arrêt : service relancé par le garde-fou, aucun changement de code"
  "${Q[@]}" git -C $P checkout -q --detach "$CANDIDATE" && ok "checkout vivant -> ${CANDIDATE:0:7}"
  sudo systemctl start $SVC; STOPPED=0
  for i in $(seq 1 60); do curl -fsS -m 3 http://127.0.0.1:8787/api/health >/dev/null 2>&1 && break; sleep 1; [[ $i -lt 60 ]] || ko "service non sain après 60 s : appliquer le retour arrière ci-dessous"; done
fi

echo "== 4. Vérifications"
systemctl is-active --quiet $SVC && ok "$SVC actif (PID $(systemctl show -p MainPID --value $SVC))" || ko "$SVC inactif"
curl -fsS -m 5 http://127.0.0.1:8787/api/health | head -c 160; echo
if [[ $MODE == apply ]]; then
  [[ $("${Q[@]}" git -C $P rev-parse HEAD) == "$CANDIDATE" ]] && ok "HEAD vivant = candidat" || ko "HEAD vivant différent du candidat"
  FP1=$(registry_fingerprint); echo "  après : $FP1"
  [[ "${FP0##* }" == "${FP1##* }" ]] && ok "registre vivant inchangé (empreinte identique)" || ko "empreinte du registre différente : comparer avec $BK/workspace.db"
  a0=${FP0%% jobs=*}; a1=${FP1%% jobs=*}; [[ $a0 == "$a1" ]] && ok "nombre d'agents identique ($a1)" || ko "nombre d'agents modifié"
  n=$(journalctl -u $SVC --since "$T0" --no-pager 2>/dev/null | grep -ci 'SQLITE_BUSY' || true); [[ $n -eq 0 ]] && ok "aucun SQLITE_BUSY depuis le redémarrage" || ko "$n SQLITE_BUSY au journal"
  echo "  note : jobs/tâches/runs historiques : comptes dans l'empreinte ci-dessus (jobs/tasks/runs doivent être ≥ avant)"
else
  echo "  (check) rien modifié. Sauvegarde et déploiement seulement avec P21_MODE=apply."
fi
echo "== FIN ($MODE) — journal $LOG"
# Retour arrière (service) : sudo systemctl stop agent-workspace && sudo -u codex-qualif git -C /home/codex-qualif/projects/agent-workspace checkout --detach fdc9882 && sudo systemctl start agent-workspace
#   (aucune migration de données : le registre n'a pas été modifié ; la base sauvegardée reste dans $BK pour référence).
# Retour arrière (agents) : restaurer les lignes engine_agents depuis /home/codex-qualif/.codex/backups/p21-models-01-20261205/engine_agents.json (état avant P21-MODELS-01).
