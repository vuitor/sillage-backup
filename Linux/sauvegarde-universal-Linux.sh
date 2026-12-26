#!/bin/zsh
#
# Sillage backup – sauvegarde-universal-Linux.sh
# Sauvegarde incrémentale vers un disque dur chiffré (Linux). Version 1.0.9 · Licence MIT
# Incremental backup to an encrypted drive (Linux). Documentation in French and English: README.md
#
# Lancement :  zsh sauvegarde-universal-Linux.sh
#   zsh est nécessaire : sudo apt install zsh (Debian, Ubuntu), sudo dnf install zsh (Fedora)…
#
# En bref : le script compare chaque dossier source à sa sauvegarde sur le disque, affiche ce qui va changer (dans Terminal et dans un rapport HTML), puis, seulement après trois confirmations, copie les nouveautés, déplace ce qui a été déplacé et met de côté ce qui a été supprimé. Rien n'est modifié avant de taper « oui ».
#
# Pour l'adapter, il suffit en principe de modifier la partie CONFIGURATION ci-dessous.
#
# ═══════════════════════════════ CONFIGURATION ═══════════════════════════════
# À adapter avant le premier lancement : DISQUE et les quatre listes NOMS, SOURCES, DESTINATIONS et EXCLUSIONS (lignes marquées « À MODIFIER »). Le reste peut garder ses valeurs par défaut. Le README détaille chaque réglage.

# Disque de sauvegarde : son point de montage. Un disque USB est en général monté dans /media/$USER/NOM_DU_DISQUE (Debian, Ubuntu) ou /run/media/$USER/NOM_DU_DISQUE (Fedora, Arch).
# La commande « findmnt -l » ou « lsblk -f » affiche les points de montage. À MODIFIER.
DISQUE="/media/$USER/NOM_DU_DISQUE"

# Les quatre listes se lisent en colonnes : la 1re valeur de chaque liste décrit le 1er dossier à sauvegarder, la 2e valeur le 2e dossier, etc. Valeurs entre guillemets, séparées par des espaces.
#   NOMS          nom court affiché, qui sert aussi de sous-dossier dans la corbeille (un simple nom, sans « / »)
#   SOURCES       dossier d'origine (chemin complet ; $HOME = ton dossier de départ)
#   DESTINATIONS  dossier de sauvegarde, RELATIF au disque ci-dessus (créé s'il n'existe pas)
#   EXCLUSIONS    sous-dossiers de la source à ignorer, relatifs à la source, séparés par « ; » (ils ne sont ni copiés ni supprimés côté disque). "" = aucun.
# Ajouter un dossier : ajoute une valeur à la fin de CHACUNE des quatre listes (mets "" dans EXCLUSIONS s'il n'y a rien à exclure).
# Retirer un dossier : supprime sa valeur dans CHACUNE des quatre listes. Sa sauvegarde déjà sur le disque n'est pas effacée.
# À MODIFIER : par défaut, seul le dossier Documents est sauvegardé.
NOMS=(          "Documents" )
SOURCES=(       "$HOME/Documents" )
DESTINATIONS=(  "Documents" )
EXCLUSIONS=(    "" )

# Deux destinations ne peuvent pas être l'une dans l'autre (« Cloud » et « Cloud/Coffre », par exemple) : le script refuse de démarrer.
#
# Exemple avec trois dossiers : Documents (sans les machines virtuelles), un dossier cloud synchronisé (sans le dossier chiffré d'un coffre Cryptomator) et ce coffre une fois déverrouillé (son point de montage est indiqué dans Cryptomator, dans les options du coffre).
#   NOMS=(          "Documents"            "Cloud"                      "Coffre" )
#   SOURCES=(       "$HOME/Documents"      "$HOME/CHEMIN/DOSSIER_CLOUD" "$HOME/CHEMIN/COFFRE_MONTE" )
#   DESTINATIONS=(  "Documents"            "Cloud/Fichiers"             "Cloud/Coffre" )
#   EXCLUSIONS=(    "Machines virtuelles"  "DOSSIER_CHIFFRE_DU_COFFRE"  "" )
#   COFFRE="Coffre"

# Nom (dans NOMS) du coffre Cryptomator, vérifié à la confirmation 2. Vide = aucun.
COFFRE=""

# Dossier, à la racine du disque, qui reçoit les fichiers supprimés et les anciennes versions des fichiers modifiés. Il est vidé au début de la sauvegarde suivante.
CORBEILLE_NOM="_Corbeille de la derniere sauvegarde"

# Sauvegarde locale de l'iPhone. Sous Linux, elle se fait avec idevicebackup2 (paquet libimobiledevice-utils) : « idevicebackup2 backup DOSSIER ». Indique ici ce DOSSIER : chaque appareil y a un sous-dossier à son identifiant (par exemple 00008110-XXXXXXXXXXXXXXXX).
# À la fin du script, une question propose de la copier sur le disque. Vide = jamais proposé.
IPHONE_SOURCE=""   # par exemple "$HOME/Sauvegardes iPhone"
IPHONE_DESTINATION="Sauvegarde iPhone"   # relatif au disque

# Alerte si une sauvegarde retirerait plus de ce pourcentage de fichiers d'une destination (par exemple si une source est incomplète ou mal montée).
SEUIL_ALERTE=30

# Fichiers ignorés partout, à la source comme sur le disque (* = n'importe quoi).
# Ce sont des fichiers techniques du système ou d'applications, inutiles dans une sauvegarde.
FICHIERS_IGNORES=(
  .DS_Store         # réglages d'affichage des dossiers du Finder
  '._*'             # métadonnées macOS écrites sur certains disques
  .localized        # nom traduit des dossiers système
  $'Icon\r'         # icône personnalisée d'un dossier
  '~$*'             # fichiers de verrouillage de Microsoft Office
  '.~lock.*#'       # fichiers de verrouillage de LibreOffice
  '*.crdownload'    # téléchargements Chrome non terminés
  .apdisk           # fichier réseau de macOS
  '*.part'          # téléchargements Firefox non terminés
  '.goutputstream-*' # fichiers temporaires de GNOME
)
# Dossiers système ignorés partout, avec tout leur contenu.
DOSSIERS_IGNORES=(
  .Spotlight-V100 .fseventsd .Trashes .TemporaryItems
  .DocumentRevisions-V100 .PKInstallSandboxManager .MobileBackups
  lost+found '.Trash-*'      # dossiers système des disques sous Linux
)
# ══════════════════════════════════════════════════════════════════════════════

# À partir d'ici, rien n'a besoin d'être modifié pour un usage normal.

emulate -R zsh
# Les outils du système d'abord, avant d'éventuelles versions installées ailleurs.
PATH="/usr/bin:/bin:/usr/sbin:/sbin${PATH:+:$PATH}"; export PATH
setopt NO_NOMATCH
zmodload zsh/datetime

SEP=$'\037'      # séparateur interne (caractère invisible, absent des noms de fichiers)
NP=${#NOMS}       # nombre de dossiers à sauvegarder
# Couleurs dans Terminal (désactivées si la sortie est redirigée vers un fichier).
if [[ -t 1 ]]; then R=$'\e[31m'; V=$'\e[32m'; J=$'\e[33m'; B=$'\e[1m'; G=$'\e[2m'; N=$'\e[0m'
else R= V= J= B= G= N=; fi

# Les caractères de contrôle (séquences d'échappement d'un nom de fichier piégé, par exemple) sont remplacés par « ? » avant affichage : un nom de fichier ne peut pas piloter le terminal.
propre() { print -r -- "${*//[[:cntrl:]]/?}"; }
erreur() { print -r -- "${R}⛔ $(propre "$*")${N}"; }
alerte() { print -r -- "${J}⚠️  $(propre "$*")${N}"; }
ok()     { print -r -- "${V}✓${N} $(propre "$*")"; }
titre()  { print -r -- ""; print -r -- "${B}$*${N}"; }

# Dossier temporaire privé pour les listes de fichiers et le rapport. Il est supprimé à la fin du script, quoi qu'il arrive (fin normale, erreur ou Ctrl + C).
TMP=$(mktemp -d "${TMPDIR:-/tmp}/sauvegarde.XXXXXX") || { print "Impossible de créer un dossier temporaire."; exit 1; }
chmod 700 "$TMP"
CP_PID=""; FICHIER_TMP=""; CAF_PID=""; RAPPORT_VUE=""
nettoyer() {
  [[ -t 1 ]] && printf '\033[?25h'   # curseur de nouveau visible (masqué pendant la copie)
  [[ -n $CAF_PID ]] && kill $CAF_PID 2>/dev/null
  [[ -n $TMP && -d $TMP ]] && rm -rf "$TMP"
  [[ -n $RAPPORT_VUE ]] && rm -f "$RAPPORT_VUE"
}
# Ctrl + C : on arrête la copie en cours, on supprime le fichier à moitié copié, et on laisse le reste tel quel. La sauvegarde suivante reprendra là où elle s'est arrêtée.
interrompre() {
  [[ -n $CP_PID ]] && kill $CP_PID 2>/dev/null && wait $CP_PID 2>/dev/null
  local p; for p in $INV_PIDS; do tuer_arbre $p; done   # lectures en arrière-plan
  [[ -n $FICHIER_TMP && -f $FICHIER_TMP ]] && rm -f "$FICHIER_TMP"
  print ""; print ""; (( EN_BARRE )) && print ""   # sous les 3 lignes de la barre
  alerte "Sauvegarde interrompue. Ce qui a déjà été copié est conservé : relance le script pour terminer."
  nettoyer; exit 130
}
trap nettoyer EXIT
trap interrompre INT TERM

# ─────────────────────────────── Outils ───────────────────────────────
demander() {   # demander "question" → 0 si oui
  local rep
  while true; do
    print -rn -- "${B}$1${N} (o/n) : "
    read -r rep || exit 1
    case ${rep:l} in o|oui|y|yes) return 0;; n|non|no) return 1;; esac
    print "Réponds o ou n."
  done
}

lire_chemin() {   # lire_chemin VARIABLE "invite" : accepte un dossier glissé ; Entrée seule = inchangé (code 1)
  local rep
  print -rn -- "$2 "
  read -r rep || exit 1
  rep="${rep%"${rep##*[![:space:]]}"}"; rep="${rep#"${rep%%[![:space:]]*}"}"
  [[ -z $rep ]] && return 1
  rep="${rep//\\/}"; rep="${rep#\'}"; rep="${rep%\'}"; rep="${rep#\"}"; rep="${rep%\"}"
  [[ $rep != / ]] && rep="${rep%/}"
  typeset -g "$1=$rep"
}

taille() {  # octets → texte lisible (base 1000, comme la plupart des gestionnaires de fichiers)
  local -F o=${1:-0}; local -a u=(o ko Mo Go To); local -i i=1; local s
  while (( o >= 1000 && i < 5 )); do (( o /= 1000 )); (( ++i )); done
  if (( i == 1 )); then print -r -- "${o%.*} o"; else s=$(printf '%.1f' $o); print -r -- "${s/./,} ${u[i]}"; fi
}
# 12345 → « 12 345 »
nombre() { print -r -- "$1" | sed -e :a -e 's/\([0-9]\)\([0-9]\{3\}\)\($\| \)/\1 \2\3/;ta'; }
# secondes → « 3 min 20 s », « 1 h 45 » : temps restant estimé
duree()  { local s=${1%.*}; (( s < 60 )) && { print -r -- "${s} s"; return; }
           (( s < 3600 )) && { print -r -- "$((s/60)) min $((s%60)) s"; return; }; printf '%d h %02d\n' $((s/3600)) $((s%3600/60)); }   # 1 h 45
# secondes → « 42 s », « 3 min 05 s », « 1 h 02 min 05 s » : temps d'une étape
chrono() { local -i s=${1%.*}
           if (( s >= 3600 )); then printf '%d h %02d min %02d s\n' $(( s / 3600 )) $(( s % 3600 / 60 )) $(( s % 60 ))
           elif (( s >= 60 )); then printf '%d min %02d s\n' $(( s / 60 )) $(( s % 60 )); else printf '%d s\n' $s; fi; }
temps()  { print -r -- "  $1 : $(chrono $(( EPOCHREALTIME - $2 )))"; }   # temps "Temps de copie" DÉBUT
dans()   { [[ "$1/" == "$2/"* ]]; }                       # dans A B : A est B ou se trouve dans B
monte()  { mountpoint -q -- "$1" 2>/dev/null; }          # un volume est monté sur ce chemin

# Rend un dossier supprimable : cp -p conserve les droits des fichiers d'origine (un dossier en lecture seule, par exemple), ce qui empêcherait rm de les effacer. On redonne le droit d'écriture. Les liens symboliques ne sont pas suivis.
deverrouiller() { chmod -R u+w "$1" 2>/dev/null; return 0; }
# Déplace un élément sur le disque de sauvegarde. Un élément ne peut pas être déplacé si son dossier est sans droit d'écriture. Dans ce cas seulement, on redonne ce droit à l'élément, puis aux dossiers de départ et d'arrivée, et on réessaie. En cas d'échec, l'erreur du système est ajoutée à $TMP/cp.err.
deplacer() {  # deplacer ANCIEN NOUVEAU
  mv "$1" "$2" 2>/dev/null && return 0
  [[ -e $1 ]] || return 1
  deverrouiller "$1"; mv "$1" "$2" 2>/dev/null && return 0
  chmod u+w "${1:h}" "${2:h}" 2>/dev/null
  mv "$1" "$2" 2>>"$TMP/cp.err"
}

# Supprime un dossier (corbeille, ancienne sauvegarde iPhone), en 3 essais espacés de 2 secondes. Le Finder ou Spotlight peuvent recréer un fichier caché (.DS_Store, par exemple) dans un dossier ouvert pendant sa suppression : rm échoue alors avec « Directory not empty », et un nouvel essai suffit. En cas d'échec, la cause est dans $TMP/rm.err.
supprimer() {  # supprimer DOSSIER
  local n
  for n in 1 2 3; do
    deverrouiller "$1"
    rm -rf "$1" 2>"$TMP/rm.err" && return 0
    (( n < 3 )) && sleep 2
  done
  return 1
}
# Message d'échec : la 1re erreur de rm et ce qui reste dans le dossier (l'élément le plus profond d'abord, souvent le fichier en cause).
echec_suppression() {  # echec_suppression DOSSIER
  local reste=$(find "$1" -mindepth 1 -depth 2>/dev/null | head -1) nb=$(find "$1" -mindepth 1 2>/dev/null | wc -l | tr -d ' ')
  print -r -- "  Détail : $(propre "$(head -1 "$TMP/rm.err")")"
  [[ -n $reste ]] && print -r -- "  Reste : $(propre "${reste#$1/}")$( (( nb > 1 )) && print -r -- " et $(( nb - 1 )) autre(s) élément(s)")"
}

# Témoins d'opération en cours : un fichier caché dans la corbeille, posé au début d'une opération et retiré à la fin. S'il est encore là au lancement suivant, c'est que l'opération a été interrompue (Ctrl + C, disque débranché, coupure…) : la corbeille n'est alors PAS vidée, pour ne rien perdre de ce qui y avait déjà été mis.
marque_pose()   { mkdir -p "$CORBEILLE" && : > "$CORBEILLE/.en_cours_$1"; }   # dossiers | iphone
marque_retire() { rm -f "$CORBEILLE/.en_cours_$1"; }
interrompue()   { [[ -e "$CORBEILLE/.en_cours_dossiers" || -e "$CORBEILLE/.en_cours_iphone" ]]; }

# Empreinte d'un fichier, pour confirmer qu'un fichier déplacé est bien le même :
# tout le contenu s'il fait 2 Mo ou moins, sinon le premier et le dernier mégaoctet (assez fiable une fois la taille et la date identiques, et bien plus rapide).
empreinte() {  # empreinte FICHIER TAILLE
  if (( $2 <= 2097152 )); then md5sum < "$1" 2>/dev/null | cut -d ' ' -f1
  else { head -c 1048576 < "$1"; tail -c 1048576 < "$1"; } 2>/dev/null | md5sum | cut -d ' ' -f1; fi
}

# ───────────────────────── Inventaire d'un dossier ─────────────────────────
# Liste tous les fichiers d'un dossier avec leur taille et leur date de modification, sans ouvrir leur contenu. Les noms ne sont jamais interprétés : espaces, accents, guillemets ou « & » ne posent pas de problème.
# Fichiers produits :
#   PREFIXE.f    une ligne par fichier : taille␟date␟chemin relatif
#   PREFIXE.d    la liste des sous-dossiers
#   PREFIXE.l    les liens symboliques (ignorés, signalés)
#   PREFIXE.err  les éléments illisibles (autorisations)
#   PREFIXE.nl   le nombre de noms contenant un retour à la ligne (ignorés, signalés)
inventaire() {  # inventaire RACINE EXCLUSIONS PREFIXE
  local racine=$1 excl=$2 pre=$3 e
  # Dossiers à ne pas parcourir : dossiers système, fichiers temporaires du script, noms avec retour à la ligne, puis les exclusions propres à ce dossier.
  local -a prune=( -name '.~sauv-*' -o -name $'*\n*' )
  for e in "${DOSSIERS_IGNORES[@]}"; do prune+=( -o -name "$e" ); done
  for e in ${(s:;:)excl}; do e=${e%/}; e=${e#/}; [[ -n $e ]] && prune+=( -o -path "./$e" ); done
  # Fichiers à ignorer (liste FICHIERS_IGNORES de la configuration).
  local -a ignore=()
  for e in "${FICHIERS_IGNORES[@]}"; do ignore+=( ${ignore:+-o} -name "$e" ); done
  : > "$pre.err"
  ( cd "$racine" && find . \( "${prune[@]}" \) -prune -o -type f ! \( "${ignore[@]}" \) -print0 2>>"$pre.err" \
      | xargs -0 -r stat -c $'%s\t%Y\t%n' 2>>"$pre.err" ) \
    | awk -v S="$SEP" '{i=index($0,"\t");sz=substr($0,1,i-1);r=substr($0,i+1);j=index(r,"\t");
                       p=substr(r,j+1);sub(/^\.\//,"",p);print sz S substr(r,1,j-1) S p}' > "$pre.f"
  ( cd "$racine" && find . \( "${prune[@]}" \) -prune -o -type d ! -name . -print 2>/dev/null ) | sed 's#^\./##' > "$pre.d"
  ( cd "$racine" && find . \( "${prune[@]}" \) -prune -o -type l -print 2>/dev/null ) | sed 's#^\./##' > "$pre.l"
  ( cd "$racine" && find . -name $'*\n*' -print0 2>/dev/null | tr -cd '\0' | wc -c | tr -d ' ' ) > "$pre.nl"
}

# ─────────────────── Comparaison source / sauvegarde ───────────────────
# Compare les deux inventaires et écrit le « plan » : une ligne par action à faire.
#   Format : TYPE␟taille␟date␟ancienne taille␟ancienne date␟chemin␟ancien chemin
#   A  nouveau fichier, à copier
#   M  fichier modifié (taille ou date différente), à recopier ; l'ancienne version va à la corbeille
#   C  fichier déplacé ou renommé : on le déplace sur le disque, sans le recopier
#   D  fichier supprimé de la source : il va à la corbeille
#   R  dossier à créer · X dossier à retirer (dossiers vides compris)
#
# Comment un déplacement est reconnu : un fichier a disparu d'un endroit de la sauvegarde et un fichier de même taille et de même date est apparu ailleurs dans la source.
#   1. on associe d'abord ceux qui ont aussi le même nom (cas d'un dossier renommé ou déplacé) ;
#   2. puis ceux qui sont seuls dans leur cas (cas d'un fichier renommé) ;
#   3. s'il reste plusieurs candidats possibles, on ne devine pas : le fichier sera recopié.
# Ces déplacements présumés sont ensuite confirmés par leur contenu (verifier_deplacements).
comparer() {  # comparer PREFIXE_SOURCE PREFIXE_DEST PLAN
  awk -v S="$SEP" -v DF="$2.f" -v ST="$3.stats" '
    function base(p, n,a){ n=split(p,a,"/"); return a[n] }
    BEGIN { FS=S; OFS=S }
    # Lecture de la sauvegarde (fichier DF), puis de la source
    FILENAME==DF { dsz[$3]=$1; dmt[$3]=$2; next }
    { p=$3; ns++
      if (p in dsz) { vu[p]=1; if (dsz[p]!=$1 || dmt[p]!=$2) print "M",$1,$2,dsz[p],dmt[p],p,""; else id++ }
      else { na++; asz[na]=$1; amt[na]=$2; ap[na]=p } }
    END {
      # Fichiers présents seulement dans la sauvegarde, indexés par taille + date
      for (p in dsz) { nd2++; if (!(p in vu)) { nd++; zs[nd]=dsz[p]; zm[nd]=dmt[p]; zp[nd]=p
          if (dsz[p]>0) { k=dsz[p] SUBSEP dmt[p]; nk[k]++; lk[k,nk[k]]=nd } } }
      # Étape 1 : même taille, même date et même nom de fichier
      for (i=1;i<=na;i++) { if (asz[i]==0) continue; k=asz[i] SUBSEP amt[i]; if (!(k in nk)) continue; b=base(ap[i])
        for (j=1;j<=nk[k];j++) { d=lk[k,j]; if (pris[d]) continue; if (base(zp[d])==b) { pris[d]=1; dep[i]=d; break } } }
      # Étape 2 : même taille et même date, et un seul candidat de chaque côté
      for (i=1;i<=na;i++) { if ((i in dep) || asz[i]==0) continue; k=asz[i] SUBSEP amt[i]; if (k in nk) ra[k]++ }
      for (k in nk) for (j=1;j<=nk[k];j++) if (!pris[lk[k,j]]) { rd[k]++; dern[k]=lk[k,j] }
      for (i=1;i<=na;i++) { if ((i in dep) || asz[i]==0) continue; k=asz[i] SUBSEP amt[i]
        if (ra[k]==1 && rd[k]==1) { pris[dern[k]]=1; dep[i]=dern[k] } }
      # Écriture du plan, et des compteurs (inchangés, fichiers source, fichiers sauvegarde)
      for (i=1;i<=na;i++) if (i in dep) print "C",asz[i],amt[i],"","",ap[i],zp[dep[i]]; else print "A",asz[i],amt[i],"","",ap[i],""
      for (d=1;d<=nd;d++) if (!pris[d]) print "D",zs[d],zm[d],"","",zp[d],""
      print (id+0), (ns+0), (nd2+0) > ST
    }' "$2.f" "$1.f" > "$3"
  # Dossiers : à créer s'ils n'existent que dans la source, à retirer s'ils n'existent que sur le disque
  awk -v S="$SEP" -v DF="$2.d" 'BEGIN{OFS=S} FILENAME==DF{dd[$0]=1;next} {sd[$0]=1; if(!($0 in dd)) print "R","","","","",$0,""}
       END{for(x in dd) if(!(x in sd)) print "X","","","","",x,""}' "$2.d" "$1.d" >> "$3"
}

# Confirme chaque déplacement présumé en comparant l'empreinte des deux fichiers.
# Si elles diffèrent, ce n'est pas le même fichier : il sera recopié, et l'ancien ira à la corbeille.
verifier_deplacements() {  # verifier_deplacements PLAN SOURCE DESTINATION
  local plan=$1 src=$2 dst=$3 t sz mt osz omt p p2 n=0 total h1 h2
  total=$(grep -c "^C$SEP" "$plan")
  (( total == 0 )) && return 0
  while IFS=$SEP read -r t sz mt osz omt p p2; do
    if [[ $t == C ]]; then
      (( ++n )); (( n % 20 == 0 || n == total )) && printf '\r\033[K    Vérification des déplacements : %d / %d' $n $total >&2
      h1=$(empreinte "$src/$p" $sz); h2=$(empreinte "$dst/$p2" $sz)
      if [[ -n $h1 && $h1 == $h2 ]]; then print -r -- "C$SEP$sz$SEP$mt$SEP$SEP$SEP$p$SEP$p2"
      else print -r -- "A$SEP$sz$SEP$mt$SEP$SEP$SEP$p$SEP"; print -r -- "D$SEP$sz$SEP$mt$SEP$SEP$SEP$p2$SEP"; fi
    else print -r -- "$t$SEP$sz$SEP$mt$SEP$osz$SEP$omt$SEP$p$SEP$p2"; fi
  done < "$plan" > "$plan.v"
  mv "$plan.v" "$plan"; print "" >&2
}

# ───────────────── Résumé (Terminal) et rapport (HTML) ─────────────────
# Ce programme awk lit le plan d'un dossier et produit soit un résumé texte pour Terminal (MODE=texte), soit une section du rapport HTML (MODE=html). Il écrit aussi les totaux dans le fichier STATS, utilisés ensuite pour le contrôle de l'espace disque.
# Dans le rapport : cartes de synthèse, barres de volume, dossiers les plus touchés, déplacements regroupés par dossier (avant → après), puis les listes détaillées (500 lignes au plus par catégorie, pour garder le rapport léger).
RESUME_AWK='
function cl(s){ gsub(/[\001-\037\177]/,"?",s); return s }   # caractères de contrôle neutralisés (affichage)
function to(o, i,s){ i=1; o+=0; while (o>=1000 && i<5){o/=1000;i++} s=(i==1)?sprintf("%d",o):sprintf("%.1f",o); sub(/\./,",",s); return s " " U[i] }
function esc(s){ gsub(/&/,"\\&amp;",s); gsub(/</,"\\&lt;",s); gsub(/>/,"\\&gt;",s); gsub(/"/,"\\&quot;",s); return s }
function grp(p, a,n){ n=split(p,a,"/"); if (n==1) return "(racine)"; if (n==2) return a[1]; return a[1] "/" a[2] }
function dn(p){ if (index(p,"/")==0) return "(racine)"; sub(/\/[^\/]*$/,"",p); return p }
function ladate(t, z,era,doe,yoe,y,doy,mp,d,m,s){ if (t=="") return ""; t=t+TZ; s=t%86400; z=(t-s)/86400; if (s<0){s+=86400;z--}
  z+=719468; era=int((z>=0?z:z-146096)/146097); doe=z-era*146097; yoe=int((doe-int(doe/1460)+int(doe/36524)-int(doe/146096))/365)
  y=yoe+era*400; doy=doe-(365*yoe+int(yoe/4)-int(yoe/100)); mp=int((5*doy+2)/153); d=doy-int((153*mp+2)/5)+1; m=mp+(mp<10?3:-9); if (m<=2) y++
  return sprintf("%04d-%02d-%02d %02d:%02d", y, m, d, int(s/3600), int((s%3600)/60)) }
function ligne(c1,c2,c3,c4){ return "<tr><td>" c1 "</td><td>" c2 "</td>" (c3==""?"":"<td class=\"n\">" c3 "</td>") (c4==""?"":"<td class=\"n\">" c4 "</td>") "</tr>" }
function barre(v,max, w){ w=(max>0)?int(v*100/max+0.5):0; if (v>0 && w<1) w=1; return w }
BEGIN { FS=S; split("o ko Mo Go To",U," ") }
{ t=$1; sz=$2+0; osz=$4+0; p=$6; p2=$7
  if (t=="A") { nA++; bA+=sz; g=grp(p); plus[g]+=sz; tg[g]=1
    if (nA<=MAX) rA=rA ligne(esc(p), ladate($3), to(sz), "") }
  else if (t=="M") { nM++; bM+=sz; bMo+=osz; g=grp(p); plus[g]+=sz; moins[g]+=osz; tg[g]=1
    if (nM<=MAX) rM=rM ligne(esc(p), ladate($5) " → " ladate($3), to(osz) " → " to(sz), "") }
  else if (t=="C") { nC++; bC+=sz; k=dn(p2) SUBSEP dn(p); if (!(k in mv)) { nk++; ok_[nk]=k; mvf[k]=dn(p2); mvt[k]=dn(p) } mv[k]++; mvb[k]+=sz
    if (nC<=MAX) rC=rC ligne(esc(p2), esc(p), to(sz), "") }
  else if (t=="D") { nD++; bD+=sz; g=grp(p); moins[g]+=sz; tg[g]=1
    if (nD<=MAX) rD=rD ligne(esc(p), ladate($3), to(sz), "") }
  else if (t=="R") { nR++; if (nR<=100) lR=lR "<li>" esc(p) "</li>" }
  else if (t=="X") { nX++; if (nX<=100) lX=lX "<li>" esc(p) "</li>" } }
END {
  for (g in tg) { ng++; gk[ng]=g; gv[ng]=plus[g]+moins[g] }
  for (i=1;i<=ng && i<=10;i++) { m=i; for (j=i+1;j<=ng;j++) if (gv[j]>gv[m]) m=j; x=gk[i]; gk[i]=gk[m]; gk[m]=x; x=gv[i]; gv[i]=gv[m]; gv[m]=x }
  for (i=1;i<=nk && i<=15;i++) { m=i; for (j=i+1;j<=nk;j++) if (mv[ok_[j]]>mv[ok_[m]]) m=j; x=ok_[i]; ok_[i]=ok_[m]; ok_[m]=x }
  print (nA+0), (bA+0), (nM+0), (bM+0), (bMo+0), (nC+0), (bC+0), (nD+0), (bD+0), (nR+0), (nX+0) > STATS
  if (MODE=="texte") {
    if (nA+nM+nC+nD+nR+nX==0) { printf "    Aucun changement : %d fichier(s) déjà à jour\n", ID; exit }
    printf "    + %-8s nouveaux     %10s\n", nA+0, to(bA)
    printf "    ~ %-8s modifiés     %10s  (ancienne version → corbeille)\n", nM+0, to(bM)
    printf "    → %-8s déplacés     %10s  (sans recopie)\n", nC+0, to(bC)
    printf "    − %-8s supprimés    %10s  (→ corbeille)\n", nD+0, to(bD)
    printf "    = %-8s inchangés\n", ID+0
    if (nR+nX>0) printf "    Dossiers : %d créé(s), %d retiré(s)\n", nR, nX
    if (ng>0) { printf "    Plus touchés :"; for (i=1;i<=ng && i<=3;i++) printf "%s %s (+%s / −%s)", (i>1?",":""), cl(gk[i]), to(plus[gk[i]]), to(moins[gk[i]]); printf "\n" }
    if (nk>0) { printf "    Déplacements :\n"; for (i=1;i<=nk && i<=5;i++) printf "      %s → %s (%d)\n", cl(mvf[ok_[i]]), cl(mvt[ok_[i]]), mv[ok_[i]]
                if (nk>5) printf "      … et %d autre(s) : voir le rapport détaillé\n", nk-5 }
    exit }
  print "<section><h2>" esc(NOM) "</h2><p class=\"chemin\">" esc(SRC) " → " esc(DST) (EXCL==""?"":" · exclus : " esc(EXCL)) "</p>"
  if (nA+nM+nC+nD+nR+nX==0) { print "<p class=\"rien\">Aucun changement : " ID " fichiers déjà à jour.</p></section>"; exit }
  print "<div class=\"cartes\">"
  print "<div class=\"carte a\"><b>" nA+0 "</b><span>Nouveaux</span><i>" to(bA) "</i></div>"
  print "<div class=\"carte m\"><b>" nM+0 "</b><span>Modifiés</span><i>" to(bM) "</i></div>"
  print "<div class=\"carte c\"><b>" nC+0 "</b><span>Déplacés / renommés</span><i>" to(bC) " sans recopie</i></div>"
  print "<div class=\"carte d\"><b>" nD+0 "</b><span>Supprimés</span><i>" to(bD) " → corbeille</i></div>"
  print "<div class=\"carte i\"><b>" ID+0 "</b><span>Inchangés</span><i>&nbsp;</i></div></div>"
  mx=bA+bM; if (bC>mx) mx=bC; if (bD+bMo>mx) mx=bD+bMo
  print "<h3>Volume</h3><div class=\"vol\">"
  print "<div><span>Copié sur le disque</span><em class=\"a\" style=\"width:" barre(bA+bM,mx) "%\"></em><i>" to(bA+bM) "</i></div>"
  print "<div><span>Déplacé sur le disque</span><em class=\"c\" style=\"width:" barre(bC,mx) "%\"></em><i>" to(bC) "</i></div>"
  print "<div><span>Mis à la corbeille</span><em class=\"d\" style=\"width:" barre(bD+bMo,mx) "%\"></em><i>" to(bD+bMo) "</i></div></div>"
  if (ng>0) { gm=0; for (i=1;i<=ng && i<=10;i++) { v=plus[gk[i]]; if (moins[gk[i]]>v) v=moins[gk[i]]; if (v>gm) gm=v }
    print "<h3>Dossiers les plus touchés</h3><table class=\"grp\"><tr><th>Dossier</th><th>Ajouté</th><th>Retiré</th></tr>"
    for (i=1;i<=ng && i<=10;i++) { g=gk[i]
      print "<tr><td>" esc(g) "</td><td><em class=\"a\" style=\"width:" barre(plus[g],gm) "%\"></em> " to(plus[g]) "</td><td><em class=\"d\" style=\"width:" barre(moins[g],gm) "%\"></em> " to(moins[g]) "</td></tr>" }
    print "</table>" }
  if (nk>0) { print "<h3>Déplacements et renommages</h3><table><tr><th>Avant</th><th>Après</th><th class=\"n\">Fichiers</th><th class=\"n\">Taille</th></tr>"
    for (i=1;i<=nk && i<=15;i++) { k=ok_[i]; print ligne(esc(mvf[k]), esc(mvt[k]), mv[k], to(mvb[k])) }
    if (nk>15) print "<tr><td colspan=\"4\" class=\"plus\">… et " nk-15 " autres groupes (liste complète ci-dessous)</td></tr>"
    print "</table>" }
  if (nA) print "<details><summary>Nouveaux (" nA ")</summary><table><tr><th>Fichier</th><th>Date</th><th class=\"n\">Taille</th></tr>" rA (nA>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nA-MAX " autres</td></tr>":"") "</table></details>"
  if (nM) print "<details><summary>Modifiés (" nM ")</summary><table><tr><th>Fichier</th><th>Date avant → après</th><th class=\"n\">Taille avant → après</th></tr>" rM (nM>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nM-MAX " autres</td></tr>":"") "</table></details>"
  if (nC) print "<details><summary>Déplacés ou renommés (" nC ")</summary><table><tr><th>Avant</th><th>Après</th><th class=\"n\">Taille</th></tr>" rC (nC>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nC-MAX " autres</td></tr>":"") "</table></details>"
  if (nD) print "<details><summary>Supprimés (" nD ")</summary><table><tr><th>Fichier</th><th>Date</th><th class=\"n\">Taille</th></tr>" rD (nD>MAX?"<tr><td colspan=\"3\" class=\"plus\">… et " nD-MAX " autres</td></tr>":"") "</table></details>"
  if (nR) print "<details><summary>Dossiers créés (" nR ")</summary><ul>" lR (nR>100?"<li>…</li>":"") "</ul></details>"
  if (nX) print "<details><summary>Dossiers retirés (" nX ")</summary><ul>" lX (nX>100?"<li>…</li>":"") "</ul></details>"
  print "</section>" }'

resumer() {  # resumer MODE i   (plan trié par type, puis du plus gros au plus petit fichier)
  local i=$2
  sort -t "$SEP" -k1,1 -k2,2nr "$TMP/p$i" | awk -v S="$SEP" -v MODE=$1 -v MAX=500 -v TZ=$TZ_SEC -v STATS="$TMP/r$i" \
    -v ID="${IDENT[i]}" -v NOM="${NOMS[i]}" -v SRC="${SOURCES[i]}" -v DST="$DISQUE/${DESTINATIONS[i]}" -v EXCL="${EXCLUSIONS[i]}" "$RESUME_AWK"
}

# Début du rapport HTML : styles (clair et sombre automatiques), sans aucune ressource externe.
entete_html() {
  cat << HTML
<!doctype html><html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Analyse de sauvegarde</title><style>
:root{--fond:#fafaf8;--carte:#fff;--texte:#1d1d1b;--doux:#6b6b66;--bord:#e4e3de;--a:#1d9e75;--m:#ba7517;--c:#534ab7;--d:#d85a30;--i:#888780}
@media (prefers-color-scheme:dark){:root{--fond:#1a1a19;--carte:#242423;--texte:#ecebe6;--doux:#a3a29c;--bord:#3a3a37;--a:#5dcaa5;--m:#ef9f27;--c:#afa9ec;--d:#f0997b;--i:#b4b2a9}}
body{margin:0;padding:24px 16px 48px;background:var(--fond);color:var(--texte);font:15px/1.5 -apple-system,BlinkMacSystemFont,"Helvetica Neue",sans-serif}
main{max-width:1000px;margin:0 auto}h1{font-size:24px;font-weight:600;margin:0 0 4px}h2{font-size:19px;font-weight:600;margin:0 0 2px}
h3{font-size:14px;font-weight:600;margin:22px 0 8px;color:var(--doux);text-transform:none}.sous{color:var(--doux);margin:0 0 20px}
.total{display:flex;flex-wrap:wrap;gap:10px;margin:0 0 24px}.total div{background:var(--carte);border:1px solid var(--bord);border-radius:10px;padding:10px 14px}
.total b{display:block;font-size:18px}.total span{color:var(--doux);font-size:13px}
section{background:var(--carte);border:1px solid var(--bord);border-radius:14px;padding:20px;margin:0 0 20px}
.chemin{color:var(--doux);font-size:13px;margin:0 0 14px;word-break:break-all}.rien{color:var(--doux)}
.cartes{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px}
.carte{border-radius:10px;padding:10px 12px;border:1px solid var(--bord);border-top:4px solid var(--i)}
.carte b{display:block;font-size:22px}.carte span{display:block;font-size:13px}.carte i{font-style:normal;color:var(--doux);font-size:12px}
.carte.a{border-top-color:var(--a)}.carte.m{border-top-color:var(--m)}.carte.c{border-top-color:var(--c)}.carte.d{border-top-color:var(--d)}
.vol div{display:grid;grid-template-columns:170px 1fr 80px;align-items:center;gap:10px;margin:4px 0;font-size:13px}
em{display:inline-block;height:10px;border-radius:5px;vertical-align:middle;min-width:0}em.a{background:var(--a)}em.c{background:var(--c)}em.d{background:var(--d)}
.vol i{font-style:normal;text-align:right;color:var(--doux)}
table{width:100%;border-collapse:collapse;font-size:13px;margin:4px 0}th{text-align:left;font-weight:600;color:var(--doux);border-bottom:1px solid var(--bord);padding:6px 8px}
td{border-bottom:1px solid var(--bord);padding:5px 8px;word-break:break-word;vertical-align:top}.n{text-align:right;white-space:nowrap}
.grp td em{max-width:60%}.grp td:nth-child(2),.grp td:nth-child(3){width:30%;white-space:nowrap}
.plus{color:var(--doux);font-style:italic}details{margin:10px 0}summary{cursor:pointer;font-weight:600;font-size:14px;padding:6px 0}
ul{font-size:13px;margin:6px 0;padding-left:20px}.alerte{background:color-mix(in srgb,var(--d) 14%,transparent);border-radius:10px;padding:10px 14px;margin:0 0 16px}
</style></head><body><main>
HTML
}

# ───────────────────── Copie avec barre de progression ─────────────────────
# Variables partagées par la barre : TOTAL (octets à copier), FAIT (octets déjà copiés), IC / NBC (numéro du fichier / nombre de fichiers), T1 (heure de début).
typeset -i VITESSE=0 V_O=0; typeset -F V_T=0 T1=0
LARGEUR=$(tput cols 2>/dev/null); [[ $LARGEUR == <-> ]] || LARGEUR=80
trap 'LARGEUR=$(tput cols 2>/dev/null); [[ $LARGEUR == <-> ]] || LARGEUR=80' WINCH   # fenêtre redimensionnée pendant la copie

# Barre sur trois lignes, raccourcies à la largeur de la fenêtre :
#   1. barre, pourcentage, volume copié / total, vitesse actuelle ;
#   2. volume et nombre de fichiers restants, temps restant estimé (d'après la vitesse moyenne) ;
#   3. le chemin du fichier en cours, sur toute la largeur (raccourci par le début s'il est trop long, pour garder le nom du fichier).
# Le curseur est masqué pendant la copie. Sans NOM, la barre est terminée : les lignes 2 et 3 sont effacées et le curseur, de nouveau visible, reste au début de la 2e.
EN_BARRE=0
barre() {  # barre OCTETS_DU_FICHIER_EN_COURS NOM
  local -i cur=$(( FAIT + $1 )) pct=0 w=20 n
  (( TOTAL > 0 )) && pct=$(( cur * 100 / TOTAL )); (( pct > 100 )) && pct=100
  n=$(( pct * w / 100 ))
  local -F now=$EPOCHREALTIME el
  el=$(( now - T1 ))
  if (( now - V_T >= 2 )); then VITESSE=$(( (cur - V_O) / (now - V_T) )); V_T=$now; V_O=$cur; fi
  local plein="" vide="" ligne reste
  repeat $n plein+="█"; repeat $(( w - n )) vide+="░"
  local -i copie=$(( cur - ${DEJA:-0} )) faits=$(( IC - 1 - ${DEJA_N:-0} )) restants=$(( NBC - IC + 1 )) rest=$(( TOTAL > cur ? TOTAL - cur : 0 ))
  if [[ $UNITE == fichiers ]]; then   # vérification : avancement en nombre de fichiers lus
    ligne="[$plein$vide] $pct % • $cur / $TOTAL fichiers"; (( VITESSE > 0 )) && ligne+=" • $VITESSE fichiers/s"
    reste="Reste $rest fichiers • Temps restant : "
  else
    ligne="[$plein$vide] $pct % • $(taille $cur) / $(taille $TOTAL)"; (( VITESSE > 0 )) && ligne+=" • $(taille $VITESSE)/s"
    reste="Reste $(taille $rest) • $restants fichier(s) • Temps restant : "
  fi
  if (( copie > 0 && el > 3 )); then
    local -F eta=$(( rest * el / copie ))
    # Beaucoup de petits fichiers : chaque fichier a un coût fixe, et l'estimation d'après le nombre de fichiers restants est alors la plus juste. On garde la plus longue des deux.
    (( faits > 0 && restants * el / faits > eta )) && eta=$(( restants * el / faits ))
    reste+="~$(duree $eta)"
  else reste+="calcul…"; fi
  (( ${#ligne} >= LARGEUR )) && ligne=${ligne[1,$(( LARGEUR - 1 ))]}
  (( ${#reste} >= LARGEUR )) && reste=${reste[1,$(( LARGEUR - 1 ))]}
  local nom=${2//[[:cntrl:]]/?}; local -i place=$(( LARGEUR - 1 ))
  (( place > 1 && ${#nom} > place )) && nom="…${nom[-$(( place - 1 )),-1]}"
  # Un seul affichage par mise à jour, pour éviter tout scintillement.
  if [[ -n $2 ]]; then printf '\033[?25l\r\033[K%s\n\033[K%s\n\033[K%s\033[2A\r' "$ligne" "$reste" "$nom"; EN_BARRE=1   # retour au début de la 1re ligne
  else printf '\033[?25l\r\033[K%s\n\033[K\n\033[K\033[1A\033[?25h' "$ligne"; EN_BARRE=0; fi
}

# Tâches en arrière-plan (lectures, comparaison) : une ligne d'avancement est mise à jour pendant qu'elles tournent. Un Ctrl + C les arrête toutes (voir interrompre).
INV_PIDS=(); LIB=""; PREFS=()
en_fond() {  # en_fond AFFICHAGE COMMANDE… : lance COMMANDE en arrière-plan et appelle AFFICHAGE toutes les 0,3 s jusqu'à la fin
  local aff=$1; shift
  "$@" & INV_PIDS+=($!)
  while kill -0 ${INV_PIDS[-1]} 2>/dev/null; do $aff; sleep 0.3; done
  wait ${INV_PIDS[-1]} 2>/dev/null; INV_PIDS[-1]=()
}
# Deux lectures en même temps : les deux dossiers sont en général sur deux disques différents, la lecture prend alors le temps du plus lent au lieu de la somme des deux.
lire_deux() { inventaire "$1" "$2" "$3" & inventaire "$4" "$5" "$6" & wait; }   # lire_deux RACINE1 EXCL1 PREFIXE1 RACINE2 EXCL2 PREFIXE2
compte() { local -i n=0; local p; for p in $PREFS; do (( n += $(wc -l < "$p.f" 2>/dev/null || print 0) )); done; print $n; }   # fichiers déjà lus dans les listes PREFS
# Affichages : pendant l'analyse, une ligne qui tourne (fichiers lus et temps écoulé depuis le début de l'analyse) ; pendant la vérification, la barre de progression.
aff_lecture()     { printf '\r\033[K%s' "  $LIB : $(nombre $(compte)) fichiers lus · $(chrono $(( EPOCHREALTIME - TE )))"; }
aff_comparaison() { printf '\r\033[K%s' "  $LIB : comparaison des listes · $(chrono $(( EPOCHREALTIME - TE )))"; }
aff_verif()       { barre $(compte) "$LIB"; }
# Arrête un processus et tous ceux qu'il a lancés (lecture ou comparaison en arrière-plan, en cas de Ctrl + C). Il est d'abord suspendu, pour ne plus rien lancer.
tuer_arbre() { local p; kill -STOP $1 2>/dev/null; for p in $(pgrep -P $1 2>/dev/null); do tuer_arbre $p; done; kill -TERM $1 2>/dev/null; kill -CONT $1 2>/dev/null; }

# Copie un fichier en conservant sa date (indispensable pour la comparaison suivante).
# Les gros fichiers (plus de 50 Mo) sont copiés en arrière-plan pour faire avancer la barre pendant la copie. En cas d'échec, nouvel essai sans les attributs étendus (utile pour certains volumes : disques FAT ou exFAT, coffre Cryptomator).
copier_un() {  # copier_un SOURCE CIBLE TAILLE [NOM AFFICHÉ]
  local rc
  [[ -e $2 ]] && deverrouiller "$2"   # reste verrouillé d'une copie interrompue
  rm -f "$2"; FICHIER_TMP=$2
  if (( $3 > 50000000 )); then
    cp -p "$1" "$2" 2>>"$TMP/cp.err" & CP_PID=$!
    while kill -0 $CP_PID 2>/dev/null; do barre $(stat -c %s "$2" 2>/dev/null || print 0) "${4:-${1:t}}"; sleep 0.4; done
    wait $CP_PID; rc=$?; CP_PID=""
  else cp -p "$1" "$2" 2>>"$TMP/cp.err"; rc=$?; fi
  if (( rc != 0 )); then rm -f "$2"; cp --preserve=timestamps "$1" "$2" 2>>"$TMP/cp.err"; rc=$?; fi   # date seule (disques FAT, exFAT…)
  if (( rc != 0 )) || [[ $(stat -c %s "$2" 2>/dev/null) != $(stat -c %s "$1" 2>/dev/null) ]]; then rm -f "$2"; FICHIER_TMP=""; return 1; fi
  [[ $(stat -c %Y "$2") == $(stat -c %Y "$1") ]] || touch -r "$1" "$2"
  FICHIER_TMP=""
}

# ─────────────── Sauvegarde iPhone (étape facultative, à la fin) ───────────────
# La sauvegarde de chaque iPhone est enregistrée dans un dossier nommé d'après l'identifiant de l'appareil. Une sauvegarde iPhone n'a de valeur que complète : elle est donc toujours copiée en entier, d'abord sous un nom temporaire, puis renommée une fois vérifiée. Si le disque en contient déjà une, elle est d'abord mise à la corbeille.

# Lit une valeur simple dans un fichier .plist au format XML (vide si impossible).
info_plist() {  # info_plist DOSSIER CLÉ [FICHIER]
  awk -v K="<key>$2</key>" 'f { if (match($0,/<(string|date)>[^<]*</)) { v=substr($0,RSTART,RLENGTH-1); sub(/^<[a-z]+>/,"",v); print v }
       else if ($0 ~ /<true\/>/) print "true"; else if ($0 ~ /<false\/>/) print "false"; exit }
     index($0,K) { f=1; r=substr($0,index($0,K)+length(K)); if (r ~ /</) { $0=r; if (match($0,/<(string|date)>[^<]*</)) { v=substr($0,RSTART,RLENGTH-1); sub(/^<[a-z]+>/,"",v); print v; exit }
       if ($0 ~ /<true\/>/) { print "true"; exit } if ($0 ~ /<false\/>/) { print "false"; exit } } }' "$1/${3:-Info.plist}" 2>/dev/null
}

# Date d'une sauvegarde iPhone, en secondes : la « date de dernière sauvegarde » enregistrée lors de la sauvegarde, ou à défaut la date de modification de Info.plist (mis à jour à chaque fois).
date_iphone() {  # date_iphone DOSSIER
  local iso s
  iso=$(info_plist "$1" "Last Backup Date")
  if [[ -n $iso ]] && s=$(date -u -d "$iso" +%s 2>/dev/null); then print -r -- $s; return; fi
  stat -c %Y "$1/Info.plist" 2>/dev/null || stat -c %Y "$1"
}
# Taille réelle des fichiers d'un dossier (somme des tailles).
taille_dossier() { find "$1" -type f ! -name .DS_Store -print0 2>/dev/null | xargs -0 -r stat -c %s 2>/dev/null | awk '{s+=$1} END{print s+0}'; }
date_lisible() { date -d "@$1" '+%Y-%m-%d %H:%M' 2>/dev/null; }   # secondes → « 2026-12-06 18:22 »

# Copie les fichiers de LOT (un même sous-dossier) en une seule commande : bien plus rapide que fichier par fichier, une sauvegarde iPhone contenant des dizaines de milliers de fichiers.
LOT=(); LOT_DIR="."; typeset -i LOT_OCT=0
vider_lot() {  # vider_lot SOURCE CIBLE
  (( ${#LOT} )) || return 0
  cp -p "${LOT[@]}" "$2/$LOT_DIR/" 2>>"$TMP/cp.err" || cp --preserve=timestamps "${LOT[@]}" "$2/$LOT_DIR/" 2>>"$TMP/cp.err" \
    || ERR_IPHONE+=("$LOT_DIR (${#LOT} fichiers)")
  (( FAIT += LOT_OCT )); LOT=(); LOT_OCT=0
  barre 0 "$LOT_DIR"
}

# Copie complète d'un dossier avec la barre de progression. Les fichiers sont copiés par sous-dossier ; ceux de plus de 50 Mo un par un, pour que la barre avance pendant leur copie.
# Reprise : si la cible contient déjà des fichiers (copie interrompue), ceux qui sont identiques (même taille, même date) ne sont pas recopiés, et ceux qui n'existent plus à la source sont retirés.
copier_dossier() {  # copier_dossier SOURCE CIBLE
  local src=$1 dst=$2 sz mt p d
  liste_simple() {  # taille␟date␟chemin de chaque fichier d'un dossier, triés par chemin
    ( cd "$1" && find . -type f ! -name .DS_Store -print0 | xargs -0 -r stat -c $'%s\t%Y\t%n' 2>/dev/null ) \
      | awk -v S="$SEP" '{i=index($0,"\t");r=substr($0,i+1);j=index(r,"\t");p=substr(r,j+1);sub(/^\.\//,"",p);
                         print substr($0,1,i-1) S substr(r,1,j-1) S p}' | sort -t "$SEP" -k3
  }
  liste_simple "$src" > "$TMP/iphone.src"
  if [[ -n $(ls -A "$dst" 2>/dev/null) ]]; then liste_simple "$dst" > "$TMP/iphone.dst"; else : > "$TMP/iphone.dst"; fi
  # Répartition : fichiers déjà copiés (iphone.ok), à copier (iphone.liste), en trop dans la cible (iphone.trop)
  awk -v S="$SEP" -v DF="$TMP/iphone.dst" -v OK="$TMP/iphone.ok" -v TROP="$TMP/iphone.trop" '
    BEGIN { FS=S } FILENAME==DF { d[$3]=$1 S $2; next }
    { if (($3 in d) && d[$3]==$1 S $2) print $1 > OK; else print; vu[$3]=1 }
    END { for (p in d) if (!(p in vu)) print p > TROP }' "$TMP/iphone.dst" "$TMP/iphone.src" > "$TMP/iphone.liste"
  touch "$TMP/iphone.ok" "$TMP/iphone.trop"
  while IFS= read -r p; do rm -f "$dst/$p"; done < "$TMP/iphone.trop"
  ( cd "$src" && find . -type d ) | while IFS= read -r d; do mkdir -p "$dst/$d"; done
  TOTAL=$(awk -F"$SEP" '{s+=$1} END{print s+0}' "$TMP/iphone.src"); NBC=$(grep -c . "$TMP/iphone.src")
  FAIT=$(awk '{s+=$1} END{print s+0}' "$TMP/iphone.ok"); IC=$(grep -c . "$TMP/iphone.ok")
  (( IC )) && print -r -- "  Reprise : $(nombre $IC) fichiers ($(taille $FAIT)) déjà copiés ne seront pas recopiés."
  T1=$EPOCHREALTIME; V_T=$T1; V_O=$FAIT; VITESSE=0; LOT=(); LOT_DIR="."; LOT_OCT=0
  DEJA=$FAIT; DEJA_N=$IC   # déjà copiés avant une reprise : exclus du calcul du temps restant
  while IFS=$SEP read -r sz mt p; do
    (( ++IC ))
    d=${p:h}; [[ $p != */* ]] && d=.
    if (( sz > 50000000 )); then
      vider_lot "$src" "$dst"
      copier_un "$src/$p" "$dst/$p" $sz "$p" || ERR_IPHONE+=("$p")
      (( FAIT += sz )); barre 0 "$p"
    else
      [[ $d != $LOT_DIR ]] && vider_lot "$src" "$dst"
      LOT_DIR=$d; LOT+=("$src/$p"); (( LOT_OCT += sz ))
      (( ${#LOT} >= 400 || LOT_OCT >= 100000000 )) && vider_lot "$src" "$dst"
    fi
  done < "$TMP/iphone.liste"
  vider_lot "$src" "$dst"; barre 0 ""; DEJA=0; DEJA_N=0
}

etape_iphone() {
  [[ -n $IPHONE_SOURCE ]] || return 0
  titre "Sauvegarde iPhone"
  demander "Copier aussi la sauvegarde iPhone sur le disque ?" || return 0
  if ! ls "$IPHONE_SOURCE" > /dev/null 2>&1; then
    erreur "Impossible de lire $IPHONE_SOURCE (dossier absent ou autorisations insuffisantes)."
    return 1
  fi
  local -a appareils=( "$IPHONE_SOURCE"/*(N/) )
  (( ${#appareils} )) || { print -r -- "  Aucune sauvegarde iPhone trouvée dans $IPHONE_SOURCE."; return 0; }
  local cible="$DISQUE/$IPHONE_DESTINATION" a nom app chif ancien q mode tmpd corb avant
  local -i code=0 tl td dl dd libre nbd ocd
  for a in "${appareils[@]}"; do
    nom=${a:t}; ancien="$cible/$nom"
    app=$(info_plist "$a" "Device Name")
    chif=$(info_plist "$a" IsEncrypted Manifest.plist)
    case $chif in true) chif="chiffrée";; false) chif="non chiffrée";; *) chif="";; esac
    print -rn -- "  Calcul de la taille…"
    tl=$(taille_dossier "$a"); dl=$(date_iphone "$a")
    printf '\r\033[K'
    app=${app//[[:cntrl:]]/?}
    print -r -- "  ${B}$nom${N}${app:+  ($app)}"
    print -r -- "    Sur l'ordinateur : $(date_lisible $dl) · $(taille $tl)${chif:+ · $chif}"
    # Comparaison avec la sauvegarde du même nom sur le disque
    if [[ -d $ancien ]]; then
      td=$(taille_dossier "$ancien"); dd=$(date_iphone "$ancien")
      print -r -- "    Sur le disque    : $(date_lisible $dd) · $(taille $td)"
      if (( dl > dd )); then print -r -- "    ${V}La sauvegarde de l'ordinateur est plus récente.${N}"; q="Remplacer la sauvegarde du disque par celle de l'ordinateur ?"
      elif (( dl == dd )); then print -r -- "    La sauvegarde du disque est déjà à jour (même date)."; q="La remplacer quand même ?"
      else alerte "La sauvegarde du disque est plus récente que celle de l'ordinateur."; q="La remplacer quand même par celle de l'ordinateur, plus ancienne ?"; fi
    elif [[ -d "$cible/.~sauv-$nom" ]]; then
      td=0; print -r -- "    Sur le disque    : une copie interrompue ($(taille $(taille_dossier "$cible/.~sauv-$nom")) déjà copiés)"
      q="Reprendre la copie là où elle s'est arrêtée ?"
    else
      td=0; print -r -- "    Sur le disque    : aucune sauvegarde de cet appareil"; q="Copier cette sauvegarde sur le disque ?"
    fi
    demander "$q" || continue
    if [[ -L $ancien || -L "$cible/.~sauv-$nom" ]]; then erreur "iPhone : un lien symbolique remplace la sauvegarde sur le disque. Par sécurité, rien n'a été fait."; code=1; continue; fi
    # Espace : l'ancienne sauvegarde reste sur le disque (dans la corbeille) jusqu'à la prochaine exécution. S'il manque de la place, on propose de la supprimer définitivement à la place.
    libre=$(df -Pk "$DISQUE" | awk 'NR==2{print $4*1024}'); mode=corbeille
    if (( tl + 500000000 > libre )); then
      if (( td > 0 && tl + 500000000 <= libre + td )); then
        alerte "Pas assez de place pour garder l'ancienne sauvegarde dans la corbeille : $(taille $tl) nécessaires, plus 500 Mo de marge ; $(taille $libre) libres."
        demander "Supprimer définitivement l'ancienne sauvegarde du disque avant la copie ?" || continue
        mode=suppression
      else erreur "Espace insuffisant : $(taille $tl) nécessaires, plus 500 Mo de marge ; $(taille $libre) libres sur le disque."; code=1; continue; fi
    fi
    print -r -- "    ${G}Pendant la copie, ne lance pas de nouvelle sauvegarde de l'iPhone.${N}"
    # 1) L'ancienne sauvegarde du disque va à la corbeille, et on vérifie qu'elle y est bien.
    marque_pose iphone   # retiré seulement quand la nouvelle copie est complète et vérifiée
    if [[ -d $ancien ]]; then
      if [[ $mode == corbeille ]]; then
        if [[ ! -e "$CORBEILLE/_Journal.txt" ]]; then
          mkdir -p "$CORBEILLE" && print -r -- "Fichiers retirés de la sauvegarde (vidé à la prochaine exécution)" > "$CORBEILLE/_Journal.txt"
        fi
        corb="$CORBEILLE/iPhone/$nom"; [[ -e $corb ]] && corb="$corb $(date +%Y%m%d-%H%M%S)"
        mkdir -p "${corb:h}" && deplacer "$ancien" "$corb"
        if [[ ! -e $ancien && -d $corb ]]; then
          ok "Ancienne sauvegarde mise à la corbeille : $corb"
          print -r -- "ancienne sauvegarde iPhone ($(date_lisible $dd)) : ${corb#$CORBEILLE/}" >> "$CORBEILLE/_Journal.txt"
        else erreur "L'ancienne sauvegarde n'a pas pu être mise à la corbeille : rien d'autre n'a été fait."; code=1; continue; fi
      else
        [[ $ancien == "$cible/"?* ]] && supprimer "$ancien"
        [[ -e $ancien ]] && { erreur "L'ancienne sauvegarde n'a pas pu être supprimée : rien d'autre n'a été fait."; code=1; continue; }
        ok "Ancienne sauvegarde supprimée."
      fi
    fi
    # 2) Copie complète sous un nom temporaire caché, puis 3) vérification et renommage.
    # Une copie partielle existante est gardée : copier_dossier la complète au lieu de tout recopier.
    tmpd="$cible/.~sauv-$nom"; mkdir -p "$tmpd" || { erreur "Impossible de créer $tmpd"; code=1; continue; }
    if [[ -n $(find "$tmpd" -type l -print -quit 2>/dev/null) ]]; then
      erreur "La copie interrompue contient un lien symbolique : par sécurité, elle n'est pas reprise. Supprime $tmpd puis relance."; code=1; continue
    fi
    avant=$(stat -c %Y "$a/Status.plist" 2>/dev/null)
    ERR_IPHONE=()
    titre "Copie de la sauvegarde iPhone $nom ($(taille $tl))"
    copier_dossier "$a" "$tmpd"
    temps "Temps de copie" $T1
    nbd=$(find "$tmpd" -type f ! -name .DS_Store | wc -l | tr -d ' ')
    ocd=$(taille_dossier "$tmpd")
    if (( ${#ERR_IPHONE} == 0 && nbd == NBC && ocd == TOTAL )) && deplacer "$tmpd" "$ancien"; then
      ok "Sauvegarde iPhone copiée : $(nombre $nbd) fichiers, $(taille $ocd) → $ancien"
      marque_retire iphone
      [[ -n $avant && $(stat -c %Y "$a/Status.plist" 2>/dev/null) != $avant ]] \
        && alerte "La sauvegarde de l'ordinateur a changé pendant la copie : relance cette étape pour avoir la dernière version."
    else
      erreur "Copie incomplète ($(nombre $nbd) fichiers sur $(nombre $NBC), $(taille $ocd) sur $(taille $TOTAL))."
      print -r -- "  La copie partielle reste dans « ${tmpd:t} » (dossier caché) sur le disque${corb:+ ; l'ancienne sauvegarde est dans la corbeille}."
      print -r -- "  Relance le script : la copie reprendra là où elle s'est arrêtée, et la corbeille ne sera pas vidée."
      (( ${#ERR_IPHONE} )) && print -r -- "  ${G}Premier problème : $(propre "${ERR_IPHONE[1]}")${N}"
      code=1
    fi
  done
  return $code
}

# ═══════════════════════════════ DÉBUT ═══════════════════════════════
# Vérifications préalables : Linux, outils système, cohérence de la configuration.
[[ $(uname -s) == Linux ]] || { erreur "Ce script est prévu pour Linux."; exit 1; }
for outil in find stat xargs awk sort cp mv md5sum head tail df du mountpoint touch cut; do
  command -v $outil > /dev/null || { erreur "Outil système introuvable : $outil"; exit 1; }
done
(( NP > 0 && ${#SOURCES} == NP && ${#DESTINATIONS} == NP && ${#EXCLUSIONS} == NP )) \
  || { erreur "Configuration : NOMS, SOURCES, DESTINATIONS et EXCLUSIONS doivent avoir le même nombre d'éléments."; exit 1; }
# Décalage horaire actuel, pour afficher les dates du rapport à l'heure locale.
z=$(date +%z); TZ_SEC=$(( 10#${z:1:2} * 3600 + 10#${z:3:2} * 60 )); [[ ${z:0:1} == - ]] && TZ_SEC=$(( -TZ_SEC ))
ACTIF=(); IDENT=(); NL=(); for i in {1..$NP}; do ACTIF+=1; IDENT+=0; NL+=0; done

print -r -- "${B}Sauvegarde vers disque chiffré${N}  ${G}$(date '+%Y-%m-%d %H:%M')${N}"

# Contrôle des chemins : le script ne doit écrire que sur le disque de sauvegarde, et deux dossiers de sauvegarde ne doivent jamais se chevaucher.
valider() {
  local i j d d2 bon=1
  CORBEILLE="$DISQUE/$CORBEILLE_NOM"
  [[ $DISQUE == /?* && $DISQUE != */ ]] || { erreur "Le disque doit être indiqué par le chemin complet de son point de montage, sans / final (actuel : $DISQUE)."; bon=0; }
  [[ -n $CORBEILLE_NOM && $CORBEILLE_NOM != */* && $CORBEILLE_NOM != . && $CORBEILLE_NOM != .. ]] || { erreur "CORBEILLE_NOM doit être un simple nom de dossier."; bon=0; }
  [[ "/$DISQUE/" != */../* && "/$DISQUE/" != */./* ]] || { erreur "Le chemin du disque ne doit contenir ni « . » ni « .. » (actuel : $DISQUE)."; bon=0; }
  for i in {1..$NP}; do
    d="$DISQUE/${DESTINATIONS[i]}"
    # Les noms servent aussi de sous-dossiers dans la corbeille : un simple nom, sans « / ».
    [[ -n ${NOMS[i]} && ${NOMS[i]} != */* && ${NOMS[i]} != . && ${NOMS[i]} != .. ]] \
      || { erreur "NOMS : « ${NOMS[i]} » doit être un simple nom, sans « / »."; bon=0; }
    [[ -n ${DESTINATIONS[i]} && ${DESTINATIONS[i]} != /* && "/${DESTINATIONS[i]}/" != */../* && "/${DESTINATIONS[i]}/" != */./* ]] \
      || { erreur "${NOMS[i]} : destination « ${DESTINATIONS[i]} » invalide (elle doit être relative au disque)."; bon=0; }
    [[ ${SOURCES[i]} == /?* ]] || { erreur "${NOMS[i]} : la source doit être un chemin complet."; bon=0; }
    dans "${SOURCES[i]}" "$DISQUE" && { erreur "${NOMS[i]} : la source se trouve sur le disque de sauvegarde."; bon=0; }
    dans "$DISQUE" "${SOURCES[i]}" && { erreur "${NOMS[i]} : le disque de sauvegarde se trouve dans la source."; bon=0; }
    { dans "$d" "$CORBEILLE" || dans "$CORBEILLE" "$d"; } && { erreur "${NOMS[i]} : la destination et la corbeille se chevauchent."; bon=0; }
    for j in {1..$NP}; do
      (( i == j )) && continue; d2="$DISQUE/${DESTINATIONS[j]}"
      dans "$d" "$d2" && { erreur "Destinations imbriquées : ${NOMS[i]} et ${NOMS[j]}."; bon=0; }
      dans "${SOURCES[i]}" "${SOURCES[j]}" && alerte "${NOMS[i]} est dans ${NOMS[j]} : ses fichiers seront sauvegardés deux fois."
    done
  done
  if [[ -n $IPHONE_SOURCE ]]; then
    d="$DISQUE/$IPHONE_DESTINATION"
    [[ -n $IPHONE_DESTINATION && $IPHONE_DESTINATION != /* && "/$IPHONE_DESTINATION/" != */../* && "/$IPHONE_DESTINATION/" != */./* ]] \
      || { erreur "iPhone : destination « $IPHONE_DESTINATION » invalide (elle doit être relative au disque)."; bon=0; }
    { dans "$d" "$CORBEILLE" || dans "$CORBEILLE" "$d"; } && { erreur "iPhone : la destination et la corbeille se chevauchent."; bon=0; }
    for j in {1..$NP}; do
      d2="$DISQUE/${DESTINATIONS[j]}"
      { dans "$d" "$d2" || dans "$d2" "$d"; } && { erreur "iPhone : sa destination chevauche celle de ${NOMS[j]}."; bon=0; }
    done
  fi
  (( bon ))
}

# Le disque doit être branché (monté), accessible en écriture ; on vérifie s'il est chiffré.
etat_disque() {
  local rep fv
  while ! monte "$DISQUE"; do
    erreur "Disque de sauvegarde non branché ou verrouillé : $DISQUE"
    print -rn -- "Branche-le et déverrouille-le, puis Entrée (q = quitter) : "; read -r rep || exit 1
    [[ ${rep:l} == q ]] && exit 0
  done
  [[ -w $DISQUE ]] || { erreur "Le disque est en lecture seule : $DISQUE"; exit 1; }
  # Chiffrement LUKS (le standard sous Linux) : le volume monté repose sur un périphérique « crypt ».
  fv=$(findmnt -no SOURCE --mountpoint "$DISQUE" 2>/dev/null | head -1)
  if [[ -n $fv ]] && lsblk -s -no TYPE "$fv" 2>/dev/null | grep -qx crypt; then DISQUE_CHIFFRE=1; else DISQUE_CHIFFRE=0; fi
}

# Liens symboliques sur le disque de sauvegarde : le script les refuse. Un lien planté sur le disque (par quelqu'un qui y a eu accès) pourrait sinon faire écrire, déplacer ou supprimer des fichiers en dehors du disque. On vérifie chaque élément des chemins utilisés.
sans_lien() {  # sans_lien CHEMIN_RELATIF_AU_DISQUE → 1 si un élément existant est un lien
  local x=$DISQUE c
  for c in ${(s:/:)1}; do x="$x/$c"; [[ -L $x ]] && return 1; [[ -e $x ]] || return 0; done
  return 0
}
liens_disque() {
  local i bon=1
  for i in {1..$NP}; do
    sans_lien "${DESTINATIONS[i]}" || { erreur "${NOMS[i]} : le chemin de destination passe par un lien symbolique sur le disque ($DISQUE/${DESTINATIONS[i]})."; bon=0; }
  done
  sans_lien "$CORBEILLE_NOM" || { erreur "La corbeille est un lien symbolique : $CORBEILLE"; bon=0; }
  [[ -n $IPHONE_SOURCE ]] && { sans_lien "$IPHONE_DESTINATION" || { erreur "iPhone : le chemin de destination passe par un lien symbolique ($DISQUE/$IPHONE_DESTINATION)."; bon=0; }; }
  (( bon )) || print -r -- "  Supprime ou renomme ce lien sur le disque, puis relance le script. Par sécurité, rien n'a été fait."
  (( bon ))
}

# ─────────────── Confirmation 1 : emplacements ───────────────
# Affiche les emplacements. Si la réponse est non, chaque emplacement peut être changé pour cette fois (glisser un dossier, ou Entrée pour garder), puis on réaffiche.
while true; do
  valider || exit 1
  etat_disque
  liens_disque || exit 1
  titre "Confirmation 1/3 – Emplacements"
  if (( DISQUE_CHIFFRE )); then ok "Disque : $DISQUE (chiffré, LUKS)"; else alerte "Disque : $DISQUE – chiffrement LUKS non détecté"; fi
  for i in {1..$NP}; do
    print -r -- "  ${B}${NOMS[i]}${N}  ${SOURCES[i]}"
    print -r -- "      → $DISQUE/${DESTINATIONS[i]}${EXCLUSIONS[i]:+   ${G}(exclus : ${EXCLUSIONS[i]})${N}}"
  done
  [[ -n $IPHONE_SOURCE ]] && { print -r -- "  ${B}iPhone${N}  $IPHONE_SOURCE  ${G}(proposé à la fin)${N}"; print -r -- "      → $DISQUE/$IPHONE_DESTINATION"; }
  print -r -- "  ${G}Corbeille : $CORBEILLE${N}"
  if demander "Ces emplacements sont-ils corrects ?"; then break; fi
  print "Tape ou glisse un dossier dans la fenêtre puis Entrée, ou Entrée seule pour garder la valeur entre crochets."
  print "${G}(Changements valables pour cette fois. Pour les rendre permanents, modifie la CONFIGURATION en haut du script.)${N}"
  if lire_chemin v "Disque de sauvegarde [$DISQUE] :"; then DISQUE=$v; fi
  for i in {1..$NP}; do
    if lire_chemin v "${NOMS[i]} – source [${SOURCES[i]}] :"; then SOURCES[i]=$v; fi
    if lire_chemin v "${NOMS[i]} – destination [$DISQUE/${DESTINATIONS[i]}] :"; then
      if [[ $v != /* ]]; then DESTINATIONS[i]=$v
      elif [[ $v == "$DISQUE/"?* ]]; then DESTINATIONS[i]=${v#$DISQUE/}
      else alerte "La destination doit se trouver sur le disque $DISQUE : valeur inchangée."; fi
    fi
  done
  if [[ -n $IPHONE_SOURCE ]]; then
    if lire_chemin v "iPhone – source [$IPHONE_SOURCE] :"; then IPHONE_SOURCE=$v; fi
    if lire_chemin v "iPhone – destination [$DISQUE/$IPHONE_DESTINATION] :"; then
      if [[ $v != /* ]]; then IPHONE_DESTINATION=$v
      elif [[ $v == "$DISQUE/"?* ]]; then IPHONE_DESTINATION=${v#$DISQUE/}
      else alerte "La destination doit se trouver sur le disque $DISQUE : valeur inchangée."; fi
    fi
  fi
done
if (( ! DISQUE_CHIFFRE )); then
  alerte "Ce disque ne semble pas chiffré (LUKS) : la sauvegarde contiendra des fichiers en clair, dont ceux du coffre s'il y en a un."
  demander "Continuer quand même ?" || exit 0
fi

# ─────────────── Confirmation 2 : coffre Cryptomator ───────────────
# Le coffre doit être monté (déverrouillé) et non vide. Sinon : attendre qu'il le soit, le laisser de côté pour cette fois (i), ou quitter (q).
k=${NOMS[(ie)$COFFRE]}
if [[ -n $COFFRE ]] && (( k <= NP )); then
  titre "Confirmation 2/3 – Coffre Cryptomator « $COFFRE »"
  while true; do
    v=${SOURCES[k]}
    if monte "$v" && [[ -n $(ls -A "$v" 2>/dev/null) ]]; then
      ok "Coffre déverrouillé détecté : $v ($(ls -A "$v" | wc -l | tr -d ' ') éléments à la racine)"
      demander "C'est bien ton coffre « $COFFRE » déverrouillé ?" && break
      print -rn -- "Vérifie dans Cryptomator, puis Entrée pour revérifier (i = sauvegarder sans $COFFRE, q = quitter) : "
    else
      alerte "Coffre « $COFFRE » non déverrouillé : rien n'est monté sur $v."
      print -rn -- "Déverrouille-le dans Cryptomator, puis Entrée (i = sauvegarder sans $COFFRE, q = quitter) : "
    fi
    read -r rep || exit 1
    case ${rep:l} in
      i) ACTIF[k]=0; alerte "$COFFRE ne sera pas sauvegardé cette fois (sa sauvegarde existante n'est pas touchée)."; break;;
      q) exit 0;;
    esac
  done
else
  titre "Confirmation 2/3 – Coffre Cryptomator"; print "  Aucun coffre configuré (variable COFFRE)."
fi

# ─────────────── Analyse ───────────────
# Pour chaque dossier : inventaire de la source, inventaire de la sauvegarde, comparaison, confirmation des déplacements, puis contrôles (source vide, éléments illisibles, etc.).
# systemd-inhibit empêche l'ordinateur de se mettre en veille tant que le script tourne.
titre "Analyse des changements"
TE=$EPOCHREALTIME
command -v systemd-inhibit > /dev/null && { systemd-inhibit --what=sleep:idle --who=sauvegarde --why="Sauvegarde en cours" \
  tail --pid=$$ -f /dev/null > /dev/null 2>&1 & CAF_PID=$!; }
AVERT=()
for i in {1..$NP}; do
  (( ACTIF[i] )) || continue
  src=${SOURCES[i]}; dst="$DISQUE/${DESTINATIONS[i]}"
  if [[ ! -d $src || ! -r $src ]]; then
    erreur "${NOMS[i]} : source introuvable ou illisible ($src). Ce dossier est ignoré."; ACTIF[i]=0; continue
  fi
  # Source et sauvegarde sont lues en même temps.
  LIB=${NOMS[i]}; : > "$TMP/s$i.f"; : > "$TMP/d$i.f"
  if [[ -d $dst ]]; then PREFS=("$TMP/s$i" "$TMP/d$i"); en_fond aff_lecture lire_deux "$src" "${EXCLUSIONS[i]}" "$TMP/s$i" "$dst" "${EXCLUSIONS[i]}" "$TMP/d$i"
  else PREFS=("$TMP/s$i"); en_fond aff_lecture inventaire "$src" "${EXCLUSIONS[i]}" "$TMP/s$i"; : > "$TMP/d$i.d"; : > "$TMP/d$i.l"; : > "$TMP/d$i.err"; fi
  # Liens symboliques présents dans la sauvegarde (copiés autrefois par un autre outil, par exemple ceux d'un dossier node_modules) : le script ne sauvegarde jamais les liens, ils n'ont donc rien à faire là. Ils sont retirés au lancement, avant toute autre opération, pour qu'aucune écriture ne puisse passer par eux. Un lien ne contient aucune donnée : sa cible est notée dans le journal de la corbeille.
  NL[i]=$(grep -c . "$TMP/d$i.l")
  (( NL[i] )) && AVERT+=("${NOMS[i]} : $(nombre ${NL[i]}) lien(s) symbolique(s) dans la sauvegarde, retiré(s) au lancement (par ex. $(head -1 "$TMP/d$i.l")). Leur cible est notée dans le journal de la corbeille.")
  en_fond aff_comparaison comparer "$TMP/s$i" "$TMP/d$i" "$TMP/p$i"
  read -r IDENT[i] ns nd < <(tr "$SEP" ' ' < "$TMP/p$i.stats")
  printf '\r\033[K%s\n' "  ${NOMS[i]} : $(nombre $ns) fichier(s) à la source, $(nombre $nd) dans la sauvegarde"
  verifier_deplacements "$TMP/p$i" "$src" "$dst"
  if (( ns == 0 && nd > 0 )); then
    erreur "${NOMS[i]} : la source est vide alors que la sauvegarde contient $nd fichiers. Ce dossier est ignoré par sécurité."
    ACTIF[i]=0; continue
  fi
  e=$(grep -c . "$TMP/s$i.err"); (( e )) && AVERT+=("${NOMS[i]} : $e élément(s) illisible(s) ignoré(s), par ex. $(head -1 "$TMP/s$i.err")")
  e=$(grep -c . "$TMP/s$i.l"); (( e )) && AVERT+=("${NOMS[i]} : $e lien(s) symbolique(s) ignoré(s), par ex. $(head -1 "$TMP/s$i.l")")
  e=$(<"$TMP/s$i.nl"); (( e )) && AVERT+=("${NOMS[i]} : $e élément(s) dont le nom contient un retour à la ligne, ignoré(s) : renomme-les pour les sauvegarder")
  e=$(awk -F"$SEP" '$3 ~ /(^|\/)vault\.cryptomator$/' "$TMP/s$i.f" | head -1)
  [[ -n $e ]] && AVERT+=("${NOMS[i]} : un coffre Cryptomator chiffré sera copié tel quel (${${e##*$SEP}%/vault.cryptomator}). Ajoute-le aux EXCLUSIONS si ce n'est pas voulu.")
done
(( ${ACTIF[(I)1]} )) || { erreur "Aucun dossier à sauvegarder."; exit 1; }
temps "Temps d'analyse" $TE

# ─────────────── Résumé, rapport et contrôles ───────────────
# Résumé dans Terminal, rapport HTML, alerte en cas de nombreuses suppressions, et vérification de l'espace libre (en comptant la corbeille qui sera vidée).
TOTAL_COPIE=0; TOTAL_FICHIERS=0; TOTAL_CORB=0; TOTAL_CHANG=0
RAPPORT="$TMP/rapport.html"
entete_html > "$RAPPORT"
SECTIONS="$TMP/sections.html"; : > "$SECTIONS"
for i in {1..$NP}; do
  (( ACTIF[i] )) || continue
  titre "${NOMS[i]}  ${G}${SOURCES[i]} → $DISQUE/${DESTINATIONS[i]}${N}"
  resumer texte $i
  resumer html $i >> "$SECTIONS"
  read -r nA bA nM bM bMo nC bC nD bD nR nX < <(tr "$SEP" ' ' < "$TMP/r$i")
  (( TOTAL_COPIE += bA + bM, TOTAL_FICHIERS += nA + nM, TOTAL_CORB += bD + bMo, TOTAL_CHANG += nA + nM + nC + nD + nR + nX + NL[i] ))
  nd=$(grep -c . "$TMP/d$i.f")
  if (( nd >= 50 && nD * 100 / nd >= SEUIL_ALERTE )); then
    AVERT+=("${NOMS[i]} : $(( nD * 100 / nd )) % des fichiers de la sauvegarde seraient retirés ($nD sur $nd). Vérifie que la source est complète.")
  fi
done

LIBRE=$(df -Pk "$DISQUE" | awk 'NR==2{print $4*1024}')
CORB_ACT=0; [[ -d $CORBEILLE ]] && CORB_ACT=$(du -sk "$CORBEILLE" | awk '{print $1*1024}')
# Si une opération précédente a été interrompue, la corbeille ne sera pas vidée : sa place ne compte pas.
REPRISE=0; CORB_LIBERE=$CORB_ACT
if interrompue; then REPRISE=1; CORB_LIBERE=0; fi
CORB_NB=0;  [[ -d $CORBEILLE ]] && CORB_NB=$(find "$CORBEILLE" -type f ! -name _Journal.txt ! -name ".en_cours_*" | wc -l | tr -d ' ')

{
  print -r -- "<h1>Analyse de sauvegarde</h1><p class=\"sous\">$(date '+%Y-%m-%d %H:%M') · ${${${DISQUE//&/&amp;}//</&lt;}//>/&gt;}</p><div class=\"total\">"
  print -r -- "<div><b>$(nombre $TOTAL_FICHIERS)</b><span>fichiers à copier</span></div><div><b>$(taille $TOTAL_COPIE)</b><span>à copier</span></div>"
  print -r -- "<div><b>$(taille $TOTAL_CORB)</b><span>vers la corbeille</span></div><div><b>$(taille $LIBRE)</b><span>libres sur le disque</span></div></div>"
  for a in "${AVERT[@]}"; do print -r -- "<p class=\"alerte\">⚠️ ${${${a//&/&amp;}//</&lt;}//>/&gt;}</p>"; done
  cat "$SECTIONS"
  print -r -- "<p class=\"sous\">Rapport temporaire, supprimé à la fin du script.</p></main></body></html>"
} >> "$RAPPORT"

for a in "${AVERT[@]}"; do print ""; alerte "$a"; done
if (( TOTAL_CHANG == 0 )); then
  print ""; ok "Rien à sauvegarder : tout est déjà à jour."
  marque_retire dossiers   # une sauvegarde interrompue est donc terminée ; la corbeille sera vidée la prochaine fois
  etape_iphone; exit $?
fi
if (( TOTAL_COPIE + 500000000 > LIBRE + CORB_LIBERE )); then
  print ""; erreur "Espace insuffisant : $(taille $TOTAL_COPIE) à copier, plus 500 Mo de marge ; $(taille $(( LIBRE + CORB_LIBERE ))) disponibles."; exit 1
fi
# Le rapport est ouvert dans le navigateur s'il y a un affichage graphique. Il est d'abord copié dans le dossier personnel, car un navigateur installé en snap (Firefox sous Ubuntu) ne lit pas /tmp.
if [[ -n $DISPLAY$WAYLAND_DISPLAY ]] && command -v xdg-open > /dev/null; then
  # Nom imprévisible et fichier lisible par toi seul (mktemp crée le fichier en mode 600).
  RAPPORT_VUE=$(mktemp --suffix=.html "$HOME/sauvegarde-rapport-XXXXXXXX" 2>/dev/null) && cp "$RAPPORT" "$RAPPORT_VUE" 2>/dev/null \
    || { [[ -n $RAPPORT_VUE ]] && rm -f "$RAPPORT_VUE"; RAPPORT_VUE="$RAPPORT"; }
  xdg-open "$RAPPORT_VUE" > /dev/null 2>&1 && print "" && print -r -- "  ${G}Rapport détaillé ouvert dans ton navigateur : $RAPPORT_VUE (supprimé à la fin du script).${N}"
  [[ $RAPPORT_VUE == $RAPPORT ]] && RAPPORT_VUE=""
else
  print ""; print -r -- "  ${G}Rapport détaillé : $RAPPORT (supprimé à la fin du script)${N}"
fi

# ─────────────── Confirmation 3 : lancement ───────────────
# Seule la réponse « oui » lance la sauvegarde. Jusqu'ici, rien n'a été modifié.
titre "Confirmation 3/3 – Lancement"
print -r -- "  À copier : $(nombre $TOTAL_FICHIERS) fichiers, $(taille $TOTAL_COPIE) · espace libre : $(taille $LIBRE)"
if (( REPRISE )); then
  print -r -- "  ${J}La sauvegarde précédente n'a pas été terminée : elle va être reprise là où elle s'est arrêtée.${N}"
  print -r -- "  ${J}La corbeille ($(nombre $CORB_NB) fichiers, $(taille $CORB_ACT)) est conservée cette fois, et complétée.${N}"
elif (( CORB_NB > 0 )); then
  print -r -- "  ${J}La corbeille de la sauvegarde précédente ($(nombre $CORB_NB) fichiers, $(taille $CORB_ACT)) sera vidée définitivement.${N}"
fi
print -rn -- "${B}Tape oui pour lancer la sauvegarde${N} (toute autre réponse annule) : "
read -r rep || exit 1
[[ ${rep:l} == oui ]] || { print "Sauvegarde des dossiers annulée : rien n'a été modifié."; etape_iphone; exit $?; }

# ═══════════════════════════════ EXÉCUTION ═══════════════════════════════
# Ordre des opérations :
#   0. vider la corbeille de la sauvegarde précédente ;
#   1. mettre à la corbeille ce qui a été supprimé, et déplacer ce qui a été déplacé ;
#   2. copier les fichiers nouveaux et modifiés (barre de progression) ;
#   3. créer ou retirer les dossiers vides ;
#   puis tout revérifier.
T0=$EPOCHREALTIME
ERREURS=()
NB_CORB=0; NB_DEP=0; NB_COP=0; NB_LIENS=0

# 0) Corbeille précédente : vidée seulement maintenant, après la confirmation, et jamais après une opération interrompue (reprise).
if (( REPRISE )); then
  [[ -z $(find "$CORBEILLE" -type l -print -quit 2>/dev/null) ]] || { erreur "La corbeille contient un lien symbolique : par sécurité, rien n'a été fait. Vérifie $CORBEILLE."; exit 1; }
  print -r -- "Reprise : la corbeille est conservée."
  print -r -- "Reprise du $(date '+%Y-%m-%d %H:%M')" >> "$CORBEILLE/_Journal.txt"
elif [[ -d $CORBEILLE ]]; then
  print -r -- "Vidage de la corbeille précédente…"; TE=$EPOCHREALTIME
  [[ $CORBEILLE == "$DISQUE/"?* && $CORBEILLE != */.. ]] || { erreur "Chemin de corbeille inattendu : $CORBEILLE"; exit 1; }
  supprimer "$CORBEILLE" || { erreur "Impossible de vider la corbeille : $CORBEILLE"; echec_suppression "$CORBEILLE"; print -r -- "  Supprime-la toi-même dans ton gestionnaire de fichiers, puis relance le script."; exit 1; }
  temps "Temps de vidage" $TE
fi
mkdir -p "$CORBEILLE" || { erreur "Impossible de créer la corbeille : $CORBEILLE"; exit 1; }
(( REPRISE )) || print -r -- "Sauvegarde du $(date '+%Y-%m-%d %H:%M') – fichiers retirés de la sauvegarde (vidé à la prochaine exécution)" > "$CORBEILLE/_Journal.txt"
marque_pose dossiers   # retiré à la fin des copies ; s'il reste, la prochaine exécution sera une reprise

# Déplace un fichier de la sauvegarde vers la corbeille, en gardant son arborescence, et l'inscrit dans _Journal.txt. Tout reste sur le même disque : c'est instantané.
vers_corbeille() {  # vers_corbeille NOM RACINE_DEST CHEMIN MOTIF
  local cible="$CORBEILLE/$1/$3"
  mkdir -p "${cible:h}" || return 1
  [[ -e $cible ]] && cible="$cible.$(date +%H%M%S)"
  deplacer "$2/$3" "$cible" || return 1
  print -r -- "$4 : $1/$3" >> "$CORBEILLE/_Journal.txt"; (( ++NB_CORB ))
}

# 1) Suppressions et déplacements (instantanés : tout reste sur le disque)
#    Si un déplacement échoue, le fichier est simplement recopié depuis la source.
: > "$TMP/copies"; TE=$EPOCHREALTIME
for i in {1..$NP}; do
  (( ACTIF[i] )) || continue
  src=${SOURCES[i]}; dst="$DISQUE/${DESTINATIONS[i]}"
  mkdir -p "$dst" || { ERREURS+=("${NOMS[i]} : impossible de créer $dst"); ACTIF[i]=0; continue; }
  # Liens symboliques de la sauvegarde retirés en premier (le lien seul, jamais sa cible).
  while IFS= read -r p; do
    [[ -L "$dst/$p" ]] || continue
    l=$(readlink "$dst/$p")
    if rm -f "$dst/$p"; then print -r -- "lien symbolique retiré : ${NOMS[i]}/$p → $l" >> "$CORBEILLE/_Journal.txt"; (( ++NB_LIENS ))
    else ERREURS+=("${NOMS[i]} : impossible de retirer le lien $p"); fi
  done < "$TMP/d$i.l"
  find "$dst" -name '.~sauv-*' -type f -print0 2>/dev/null | while IFS= read -r -d '' p; do deverrouiller "$p"; rm -f "$p"; done
  print -rn -- "  ${NOMS[i]} : suppressions et déplacements…"
  while IFS=$SEP read -r t sz mt osz omt p p2; do
    [[ $t == D ]] && { vers_corbeille "${NOMS[i]}" "$dst" "$p" "supprimé" || ERREURS+=("${NOMS[i]} : impossible de retirer $p"); }
  done < "$TMP/p$i"
  while IFS=$SEP read -r t sz mt osz omt p p2; do
    case $t in
      C) if [[ ! -e "$dst/$p" ]] && mkdir -p "$dst/${p:h}" 2>/dev/null && deplacer "$dst/$p2" "$dst/$p"; then (( ++NB_DEP ))
         else print -r -- "$i${SEP}A$SEP$sz$SEP$p" >> "$TMP/copies"
              [[ -e "$dst/$p2" ]] && { vers_corbeille "${NOMS[i]}" "$dst" "$p2" "déplacé (recopié)" || ERREURS+=("${NOMS[i]} : impossible de retirer $p2"); }; fi;;
      A|M) print -r -- "$i$SEP$t$SEP$sz$SEP$p" >> "$TMP/copies";;
    esac
  done < "$TMP/p$i"
  printf '\r\033[K%s\n' "  ${NOMS[i]} : suppressions et déplacements effectués"
done
temps "Temps des suppressions et déplacements" $TE

# 2) Copies, avec barre de progression
#    Chaque fichier est copié sous un nom temporaire caché (.~sauv-…), contrôlé (taille, date), puis renommé. Un fichier à moitié copié ne remplace donc jamais une bonne version.
TOTAL=$(awk -F"$SEP" '{s+=$3} END{print s+0}' "$TMP/copies"); NBC=$(grep -c . "$TMP/copies"); FAIT=0; IC=0
if (( NBC > 0 )); then
  titre "Copie de $(nombre $NBC) fichiers ($(taille $TOTAL))"
  T1=$EPOCHREALTIME; V_T=$T1; V_O=0; VITESSE=0
  while IFS=$SEP read -r i t sz p; do
    (( ++IC )); src=${SOURCES[i]}; dst="$DISQUE/${DESTINATIONS[i]}"
    barre 0 "${NOMS[i]}/$p"
    tmpf="$dst/${p:h}/.~sauv-${p:t}"; [[ $p != */* ]] && tmpf="$dst/.~sauv-$p"
    if ! mkdir -p "${tmpf:h}" 2>/dev/null; then ERREURS+=("${NOMS[i]} : dossier impossible à créer pour $p")
    elif ! copier_un "$src/$p" "$tmpf" $sz "${NOMS[i]}/$p"; then ERREURS+=("${NOMS[i]} : copie impossible de $p")
    else
      if [[ -e "$dst/$p" ]]; then vers_corbeille "${NOMS[i]}" "$dst" "$p" "ancienne version" || { rm -f "$tmpf"; ERREURS+=("${NOMS[i]} : ancienne version impossible à retirer : $p"); (( FAIT += sz )); continue; }; fi
      deplacer "$tmpf" "$dst/$p" && (( ++NB_COP )) || ERREURS+=("${NOMS[i]} : copie impossible de $p")
    fi
    (( FAIT += sz ))
  done < "$TMP/copies"
  barre 0 ""
  temps "Temps de copie" $T1
fi

# 3) Dossiers vides : création et retrait (les plus profonds d'abord). Un dossier absent de la source qui contient encore des fichiers ignorés par le script (nom avec retour à la ligne, fichier système…) n'est jamais supprimé : il est mis à la corbeille.
for i in {1..$NP}; do
  (( ACTIF[i] )) || continue
  dst="$DISQUE/${DESTINATIONS[i]}"
  awk -F"$SEP" '$1=="R"{print $6}' "$TMP/p$i" | while IFS= read -r p; do mkdir -p "$dst/$p"; done
  awk -F"$SEP" '$1=="X"{print gsub(/\//,"/",$6) "\037" $6}' "$TMP/p$i" | sort -t "$SEP" -k1,1nr | cut -d "$SEP" -f2- \
    | while IFS= read -r p; do
        [[ -d "$dst/$p" ]] || continue
        rm -f "$dst/$p/.DS_Store"
        rmdir "$dst/$p" 2>/dev/null || vers_corbeille "${NOMS[i]}" "$dst" "$p" "dossier retiré avec des fichiers ignorés par le script (nom avec retour à la ligne, fichier système…)" || ERREURS+=("${NOMS[i]} : dossier non vide conservé : $p")
      done
done

marque_retire dossiers   # toutes les étapes de la sauvegarde des dossiers ont été parcourues

# ─────────────── Vérification finale ───────────────
# Nouvel inventaire des deux côtés : il ne doit plus rester aucune différence.
titre "Vérification"
VERIF_OK=1; TE=$EPOCHREALTIME
# Avancement : fichiers lus sur le nombre attendu (les fichiers de chaque source, comptés deux fois : source et sauvegarde).
UNITE=fichiers; TOTAL=0; FAIT=0; IC=0; NBC=0; DEJA=0; DEJA_N=0; T1=$EPOCHREALTIME; V_T=$T1; V_O=0; VITESSE=0
for i in {1..$NP}; do (( ACTIF[i] )) && { read -r x n x < <(tr "$SEP" ' ' < "$TMP/p$i.stats"); (( TOTAL += 2 * n )); }; done
for i in {1..$NP}; do
  (( ACTIF[i] )) || continue
  LIB="${NOMS[i]} : lecture de la source et de la sauvegarde"; PREFS=("$TMP/vs$i" "$TMP/vd$i"); : > "$TMP/vs$i.f"; : > "$TMP/vd$i.f"
  en_fond aff_verif lire_deux "${SOURCES[i]}" "${EXCLUSIONS[i]}" "$TMP/vs$i" "$DISQUE/${DESTINATIONS[i]}" "${EXCLUSIONS[i]}" "$TMP/vd$i"
  (( FAIT += $(compte) ))
done
TOTAL=$FAIT; barre 0 ""; UNITE=
for i in {1..$NP}; do
  (( ACTIF[i] )) || continue
  comparer "$TMP/vs$i" "$TMP/vd$i" "$TMP/vp$i"
  nf=$(grep -c "^[AMCD]$SEP" "$TMP/vp$i"); nsrc=$(grep -c . "$TMP/vs$i.f"); ndst=$(grep -c . "$TMP/vd$i.f")
  if (( nf == 0 )); then ok "${NOMS[i]} : $(nombre $ndst) fichier(s) sauvegardé(s), identique(s) à la source ($(nombre $nsrc))."
  else VERIF_OK=0; alerte "${NOMS[i]} : $nf différence(s) entre la source ($(nombre $nsrc)) et la sauvegarde ($(nombre $ndst)) – fichiers modifiés pendant la copie ? Relance le script."; fi
done
temps "Temps de vérification" $TE

titre "Résultat"
print -r -- "  Copiés : $(nombre $NB_COP) · déplacés sans recopie : $(nombre $NB_DEP) · mis à la corbeille : $(nombre $NB_CORB)$( (( NB_LIENS )) && print -r -- " · liens retirés : $(nombre $NB_LIENS)") · durée totale : $(chrono $(( EPOCHREALTIME - T0 )))"
print -r -- "  ${G}Corbeille : $CORBEILLE (vidée à la prochaine sauvegarde)${N}"
if (( ${#ERREURS} )); then
  print ""; alerte "${#ERREURS} erreur(s) :"
  for e in "${ERREURS[@]:0:20}"; do print -r -- "   • $(propre "$e")"; done
  (( ${#ERREURS} > 20 )) && print -r -- "   … et $(( ${#ERREURS} - 20 )) autres"
  [[ -s $TMP/cp.err ]] && print -r -- "  ${G}Détail système : $(propre "$(tail -1 "$TMP/cp.err")")${N}"
fi
print ""
if (( ${#ERREURS} == 0 && VERIF_OK )); then print -r -- "${V}${B}✅ Sauvegarde réussie.${N}"; CODE=0
else print -r -- "${J}${B}⚠️  Sauvegarde terminée avec des avertissements : relis les lignes ci-dessus.${N}"; CODE=2; fi
etape_iphone || CODE=2
exit $CODE
