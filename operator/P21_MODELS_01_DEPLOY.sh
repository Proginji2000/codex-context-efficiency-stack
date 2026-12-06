#!/usr/bin/env bash
# P21-MODELS-01 v3 — BLOC OPÉRATEUR UNIQUE : déploiement de la graine d'agents GPT-6.2 (agent-workspace).
# Coller dans un shell de codex-admin :  P21_MODE=check bash <<'EOS' … EOS   puis, si tout est OK, P21_MODE=apply.
# Root n'exécute que systemctl/curl/journalctl/ps ; tout code Node/git qui lit l'espace de codex-qualif tourne sous codex-qualif (sudo -u).
# Une seule unité est touchée : agent-workspace.service. Aucun reboot, aucun arrêt forcé de job, aucune restauration de base.
# Effet : le checkout vivant passe de fdc9882 à 14d9aaf (fast-forward ; diff = graine d'agents). Le registre vivant (engine_agents) ne change PAS.
set -euo pipefail
umask 077
MODE=${P21_MODE:-check}; [[ $MODE == check || $MODE == apply ]] || { echo "P21_MODE=check|apply"; exit 2; }
SVC=agent-workspace; P=/home/codex-qualif/projects/agent-workspace; U=codex-qualif; EXPECT_HOST=codex-ubuntu-9501
NODE=/opt/codex-stack/node-v24.22.2-linux-x64/bin/node
OLD=fdc98828022b330fd18b0dcf3d20066ce72bc558; CAND=14d9aafe092636db04822f46640341c798e5d9ea
PRC=/home/codex-qualif/projects/rw-real-p21/.p21/scripts/pre-restart-check.mjs   # contrôle officiel P21 (lecture seule)
QSC=$P/scripts/aw-quiescence.mjs                                                  # quiescence V6 qualifiée (check/compare, lecture seule)
TS=$(date -u +%Y%m%dT%H%M%SZ); BK=/home/codex-qualif/.codex/backups/p21-models-01-deploy-$TS
[[ $(id -un) == "$U" ]] && Q=() || Q=(sudo -u "$U" -H)
[[ $(id -u) -ne 0 ]] || { echo "STOP : lancer en codex-admin (sudo interne), pas en root"; exit 2; }
cd /
LOG=$(mktemp /var/tmp/p21-models01-XXXXXX.log); exec > >(tee -a "$LOG") 2>&1
echo "== P21-MODELS-01 v3 deploy mode=$MODE $(date -u +%FT%TZ) log=$LOG"
SWITCHED=0; STOPPED=0
ok(){ echo "  OK   $*"; }
health(){ for i in $(seq 1 60); do curl -fsS -m 3 http://127.0.0.1:8787/api/health >/dev/null 2>&1 && return 0; sleep 1; done; return 1; }
rollback(){  # code précédent seulement ; la base n'est JAMAIS restaurée (aucune migration)
  echo "  ROLLBACK : retour au code $OLD"
  sudo systemctl stop $SVC || true
  "${Q[@]}" git -C $P checkout -q --detach "$OLD" || { echo "  ROLLBACK ECHEC checkout : intervention manuelle, voir $BK"; exit 3; }
  SWITCHED=0
  if sudo systemctl start $SVC; then STOPPED=0; else echo "  ROLLBACK ECHEC systemctl start : intervention manuelle, voir $BK"; exit 3; fi
  if health && [[ $("${Q[@]}" git -C $P rev-parse HEAD) == "$OLD" ]]; then echo "  ROLLBACK OK : service sain sur $OLD"; else echo "  ROLLBACK : service non sain, journalctl -u $SVC -n 50"; fi
}
ko(){ echo "  STOP $*"; [[ $SWITCHED -eq 1 ]] && rollback; exit 1; }
trap '[[ $STOPPED -eq 1 ]] && ! systemctl is-active --quiet $SVC && { echo "  reprise : redémarrage de $SVC"; sudo systemctl start $SVC; }' EXIT

official_quiescence(){  # $1 = fichier snapshot ; 0 seulement si les DEUX contrôles disent SAFE
  "${Q[@]}" "$NODE" "$PRC" | tail -1 | grep -qx 'SAFE: no active work (blocked/cancelled/completed items ignored)' || { "${Q[@]}" "$NODE" "$PRC" | tail -3; return 1; }
  "${Q[@]}" "$NODE" "$QSC" check --snapshot "$1" | tail -1 | grep -q '^SAFE' || { "${Q[@]}" "$NODE" "$QSC" check | tail -2; return 1; }
}
hist(){  # hist save F | hist verify F : jobs/tasks/runs réellement comparés (terminaux identiques, non terminaux présents)
"${Q[@]}" "$NODE" --input-type=commonjs - "$1" "$2" <<'JS'
const Database=require('/home/codex-qualif/projects/agent-workspace/node_modules/better-sqlite3'),fs=require('fs');
const [cmd,file]=process.argv.slice(2);
const db=new Database('/home/codex-qualif/projects/agent-workspace/data/workspace.db',{readonly:true,timeout:15000});
const rows=()=>({jobs:db.prepare('SELECT id,status FROM engine_jobs').all(),tasks:db.prepare('SELECT id,status FROM engine_tasks').all(),runs:db.prepare('SELECT id,status FROM runs').all(),
  agents:db.prepare('SELECT id,provider,model,effort,tier,selection,max_concurrent,enabled FROM engine_agents ORDER BY id').all()});
const TERM=new Set(['completed','failed','cancelled','blocked','done','error','succeeded']);
if(cmd==='save'){const r=rows();fs.writeFileSync(file,JSON.stringify(r),{mode:0o600});console.log(`  histoire sauvegardée : jobs=${r.jobs.length} tasks=${r.tasks.length} runs=${r.runs.length} agents=${r.agents.length}`);process.exit(0)}
const b=JSON.parse(fs.readFileSync(file,'utf8')),n=rows();let bad=0;
for(const t of ['jobs','tasks','runs']){const m=new Map(n[t].map(x=>[x.id,x.status]));
  for(const x of b[t]){if(!m.has(x.id)){bad++;console.log(`  MANQUANT ${t} ${x.id}`)}else if(TERM.has(x.status)&&m.get(x.id)!==x.status){bad++;console.log(`  STATUT MODIFIÉ ${t} ${x.id} ${x.status}->${m.get(x.id)}`)}}
  console.log(`  ${t} : avant=${b[t].length} après=${n[t].length}`)}
const same=JSON.stringify(b.agents)===JSON.stringify(n.agents);if(!same){bad++;console.log('  REGISTRE engine_agents modifié')}else console.log(`  registre engine_agents identique (${n.agents.length} agents)`);
process.exit(bad?1:0);
JS
}

echo "== 0. Garde-fous (aucune écriture)"
[[ $(hostname) == "$EXPECT_HOST" ]] && ok "hostname $EXPECT_HOST" || ko "hostname $(hostname) différent de $EXPECT_HOST"
[[ $(systemctl show -p User --value $SVC) == "$U" ]] && ok "le service tourne sous $U" || ko "le service ne tourne pas sous $U"
for f in "$PRC" "$QSC"; do [[ -r $f ]] && ok "outil présent : ${f##*/}" || ko "outil absent : $f"; done
HEAD0=$("${Q[@]}" git -C $P rev-parse HEAD)
ALREADY=0
if [[ $HEAD0 == "$CAND" ]]; then ALREADY=1; ok "HEAD vivant = candidat : vérification sans redéploiement"
elif [[ $HEAD0 == "$OLD" ]]; then ok "HEAD vivant = $OLD (attendu avant déploiement)"
else ko "HEAD vivant inattendu $HEAD0 (attendu $OLD ou $CAND) : rien n'est modifié"; fi
if [[ $ALREADY -eq 0 ]]; then
  "${Q[@]}" git -C $P cat-file -e "$CAND^{commit}" && ok "candidat présent dans le dépôt local" || ko "candidat absent"
  "${Q[@]}" git -C $P merge-base --is-ancestor "$OLD" "$CAND" && ok "fast-forward $OLD -> candidat" || ko "candidat non descendant"
  [[ -z $("${Q[@]}" git -C $P status --porcelain --untracked-files=no) ]] && ok "checkout vivant propre" || ko "modifications locales dans le checkout vivant"
  "${Q[@]}" git -C $P diff --stat "$OLD" "$CAND" | tail -5
fi

echo "== 1. Quiescence officielle (pre-restart-check + aw-quiescence V6)"
SNAP=$("${Q[@]}" mktemp /var/tmp/p21-models01-snap-XXXXXX.json)   # créé par codex-qualif (écrit par aw-quiescence sous cette identité)
if ! official_quiescence "$SNAP"; then
  if [[ $MODE == check ]]; then echo "  NON SAFE maintenant : du travail est actif. Rien n'est modifié ; relancer le check plus tard. Ne rien annuler."; exit 1; fi
  ko "travaux actifs : aucun arrêt, aucune modification"
fi
ok "SAFE (les tâches en attente seront préservées)"
HB=$("${Q[@]}" mktemp /var/tmp/p21-models01-hist-XXXXXX.json); hist save "$HB"

if [[ $MODE == check ]]; then
  echo "== FIN (check) : rien modifié. Étape suivante : P21_MODE=apply — journal $LOG"; exit 0
fi
if [[ $ALREADY -eq 1 ]]; then
  echo "== 2. Déjà au candidat : aucun arrêt ni redéploiement"
  health && ok "service sain" || ko "service non sain"
  hist verify "$HB" && ok "histoire et registre cohérents" || ko "incohérence"
  echo "== FIN (apply, sans changement) — journal $LOG"; exit 0
fi

echo "== 2. Sauvegarde vérifiée dans $BK"
"${Q[@]}" mkdir -p "$BK"
"${Q[@]}" git -C $P bundle create "$BK/agent-workspace-${OLD:0:7}.bundle" HEAD >/dev/null 2>&1
"${Q[@]}" git -C $P bundle verify "$BK/agent-workspace-${OLD:0:7}.bundle" >/dev/null 2>&1 && ok "bundle du code vivant vérifié (dans le dépôt vivant)" || ko "bundle du code"
"${Q[@]}" "$NODE" --input-type=commonjs - "$BK" <<'JS' && ok "copie de la base + integrity_check ok" || ko "sauvegarde de la base"
const Database=require('/home/codex-qualif/projects/agent-workspace/node_modules/better-sqlite3');const bk=process.argv[2]+'/workspace.db';
(async()=>{const s=new Database('/home/codex-qualif/projects/agent-workspace/data/workspace.db',{readonly:true,timeout:15000});await s.backup(bk);s.close();
const d=new Database(bk,{readonly:true});const r=d.pragma('integrity_check',{simple:true});const n=d.prepare('SELECT count(*) c FROM engine_agents').get().c;
console.log('  integrity_check=%s agents=%d',r,n);process.exit(r==='ok'&&n>0?0:1)})().catch(e=>{console.error(e.message);process.exit(1)});
JS
"${Q[@]}" cp -a /home/codex-qualif/.codex/config.toml "$BK/codex-config.toml" && "${Q[@]}" cp -a /home/codex-qualif/.codex/agents "$BK/codex-agents" && ok "config et profils Codex copiés"

echo "== 3. Arrêt confirmé, contrôle sous arrêt, bascule du code, redémarrage"
T0=$(date -u '+%Y-%m-%d %H:%M:%S'); sudo systemctl stop $SVC; STOPPED=1
for i in $(seq 1 30); do systemctl is-active --quiet $SVC || break; sleep 1; done
if systemctl is-active --quiet $SVC; then ko "le service ne s'est pas arrêté en 30 s : rien n'a été modifié"; fi
ok "service arrêté : plus d'admission ni de dispatch"
SNAP2=$("${Q[@]}" mktemp /var/tmp/p21-models01-snap2-XXXXXX.json)
official_quiescence "$SNAP2" || ko "du travail est apparu pendant l'arrêt : service relancé sur le code précédent, aucune modification"
SWITCHED=1
"${Q[@]}" git -C $P checkout -q --detach "$CAND" && [[ $("${Q[@]}" git -C $P rev-parse HEAD) == "$CAND" ]] && ok "checkout vivant -> ${CAND:0:7}" || ko "checkout du candidat"
if sudo systemctl start $SVC; then STOPPED=0; else ko "systemctl start a échoué"; fi
health && ok "API saine" || ko "service non sain après 60 s"

echo "== 4. Vérifications après démarrage (échec = retour au code précédent, base intacte)"
systemctl is-active --quiet $SVC && ok "$SVC actif (PID $(systemctl show -p MainPID --value $SVC))" || ko "$SVC inactif"
MPID=$(systemctl show -p MainPID --value $SVC); UIDN=$(id -u "$U")
PROC_UID=$(ps -o uid= -p "$MPID" 2>/dev/null | tr -d ' ' || true)
[[ $MPID =~ ^[1-9][0-9]*$ && $PROC_UID == "$UIDN" ]] && ok "processus $MPID sous UID $UIDN ($U)" || ko "processus $MPID UID '${PROC_UID:-?}' différent de $UIDN ($U)"
[[ $("${Q[@]}" git -C $P rev-parse HEAD) == "$CAND" ]] && ok "HEAD vivant = candidat" || ko "HEAD vivant différent du candidat"
hist verify "$HB" && ok "jobs/tasks/runs préservés, registre identique" || ko "histoire ou registre modifié"
"${Q[@]}" "$NODE" "$QSC" compare "$SNAP" >/dev/null && ok "tâches en attente préservées (aw-quiescence compare)" || ko "tâche en attente perdue ou modifiée"
n=$(journalctl -u $SVC --since "$T0" --no-pager 2>/dev/null | grep -ci 'SQLITE_BUSY' || true); [[ $n -eq 0 ]] && ok "aucun SQLITE_BUSY" || ko "$n SQLITE_BUSY au journal"
SWITCHED=0
echo "== FIN (apply) : déployé ${CAND:0:7}, sauvegarde $BK, journal $LOG"
# Retour arrière manuel (si nécessaire plus tard) : sudo systemctl stop agent-workspace && sudo -u codex-qualif git -C /home/codex-qualif/projects/agent-workspace checkout --detach fdc98828022b330fd18b0dcf3d20066ce72bc558 && sudo systemctl start agent-workspace
# Aucune restauration de base : le déploiement n'écrit pas dans la base. Les agents (avant P21-MODELS-01) : /home/codex-qualif/.codex/backups/p21-models-01-20261205/engine_agents.json
